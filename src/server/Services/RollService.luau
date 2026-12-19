-- Server-side relic rolls. Owns each player's RNG; clients never roll.
-- Luck = product of the "Luck" multiplier stack, then capped by Rarity Focus. Signal Frequency
-- reweights families inside a tier. Mutations roll after the relic (GDD 5, 8).
-- The context used here is built by RollMath.contextFor, the same function the UI uses for odds.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local BeginnerLuck = require(ReplicatedStorage.Shared.BeginnerLuck)
local CodexFill = require(ReplicatedStorage.Shared.CodexFill)
local Config = require(ReplicatedStorage.Shared.Config)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RollMath = require(ReplicatedStorage.Shared.RollMath)
local RollRules = require(ReplicatedStorage.Shared.RollRules)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local MultiplierService = require(script.Parent.MultiplierService)

local RollService = {}

export type RollResult = {
	Id: string,
	Mutation: string?,
	Size: string?,
}

local rngs: { [Player]: Random } = {}
local debugLuck: { [Player]: number } = {}
-- Studio only (DebugCommands /showcase, Dec 19): the player's next own rolls come out as these, in
-- order, for recording the game-page video. Never filled outside Studio.
local showcaseQueue: { [Player]: { RollResult } } = {}

local function rngFor(player: Player): Random
	local rng = rngs[player]
	if not rng then
		rng = Random.new()
		rngs[player] = rng
	end
	return rng
end

local function numberSource(rng: Random): () -> number
	return function()
		return rng:NextNumber()
	end
end

function RollService.Init()
	local problems = RollMath.validate(RarityConfig.Tiers, RelicConfig.Relics)
	if #problems > 0 then
		error("[RollService] Invalid relic config:\n" .. table.concat(problems, "\n"))
	end

	MultiplierService.DefineKind("Luck", "Product")
	MultiplierService.Register("Luck", "CoreLuck", function(player)
		local data = DataService.Get(player)
		local trial = BalanceTrials.current()
		local divisor = if trial then trial.LuckDivisor else nil
		return Formulas.coreLuck(if data then data.Skills.CoreLuck else 0, divisor)
	end)
	-- Running world events (Blood Moon x1.5) count for everyone in the server, anywhere (Dec 8).
	MultiplierService.Register("Luck", "Event", function()
		return require(script.Parent.ZoneEventService).Factors().Luck
	end)
	MultiplierService.Register("Luck", "Debug", function(player)
		return debugLuck[player] or 1
	end)

	GameEvents.On("MultipliersChanged", function(player: Player)
		RollService.RefreshAttributes(player)
	end)
	DataService.OnPlayerLoaded(function(player)
		MultiplierService.Refresh(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		rngs[player] = nil
		debugLuck[player] = nil
		showcaseQueue[player] = nil
	end)
end

function RollService.GetFullLuck(player: Player): number
	return MultiplierService.Get(player, "Luck")
end

-- Extra factors for one batch (hunt captures): LuckFactor joins the full luck before Rarity Focus
-- caps it; MutationFactor scales the mutation chance (still 0 until Mutation Resonance is bought).
-- Running world events apply to every batch on their own (Event luck source, mutation below).
export type RollOptions = {
	LuckFactor: number?,
	MutationFactor: number?,
	-- Hunt captures: undiscovered relics weigh Config.Hunt.UndiscoveredWeight inside the rolled tier
	-- (every other roll uses Config.CodexFill.UndiscoveredWeight).
	FavourUndiscovered: boolean?,
	-- Reward rolls (bounties, offerings): not the player's own, so beginner's luck neither counts
	-- them nor spends itself on them (the funnel's First Rare+ counts only Scan, Capture, Bonus).
	Reward: boolean?,
}

function RollService.BuildContext(player: Player, options: RollOptions?): RollMath.Context
	local data = DataService.Get(player)
	local CollectionService = require(script.Parent.CollectionService)
	local attuneFocus = CollectionService.AttuneFocusOverride(player)
	local mutationRank = if data then data.Skills.MutationResonance else 0
	-- Mutation Focus craft: temporary +1 effective resonance while charges remain.
	if CollectionService.HasUnlock(player, "MutationFocus") then
		local state = CollectionService.Get(player)
		if state and (state.MutationFocusScansLeft or 0) > 0 then
			mutationRank += 1
		end
	end
	local familyAttune = CollectionService.FamilyAttuneBonus(player)
	local ctx = RollMath.contextFor(RollRules, {
		FullLuck = RollService.GetFullLuck(player) * (if options and options.LuckFactor then options.LuckFactor else 1),
		-- Rarity Focus removed 2026-11-08 (full luck always); only the Attune craft still focuses.
		RarityFocus = attuneFocus or "MaxLuck",
		-- Family focus was removed for players (Dec 9 cleanup); only the retired Attune craft could set one.
		Frequency = familyAttune or "All",
		FrequencyRank = 0, -- Frequency Focus was removed (Dec 8)
		MutationRank = mutationRank,
		Sampler = BalanceTrials.raritySampler(),
	})
	local eventMutation = require(script.Parent.ZoneEventService).Factors().Mutation
	local mutationFactor = eventMutation * (if options and options.MutationFactor then options.MutationFactor else 1)
	if mutationFactor ~= 1 then
		ctx.MutationChance = math.min(1, ctx.MutationChance * mutationFactor)
	end
	-- Missing relics first (CodexFill, Dec 9): every roll, more on hunts.
	if data then
		ctx.Discovered = data.Discovered
		ctx.UndiscoveredWeight = if options and options.FavourUndiscovered
			then Config.Hunt.UndiscoveredWeight
			else Config.CodexFill.UndiscoveredWeight
	end
	return ctx
end

-- A relic of `tier` not in `discovered`, by its usual relative odds (CodexFill guarantee).
local function pickMissing(ctx: RollMath.Context, tier: string, discovered: { [string]: any }, nextNumber: () -> number): RollMath.Relic?
	local chances = if ctx.Sampler == "SoftCap"
		then require(ReplicatedStorage.Shared.SoftCapRarity).probabilities(
			ctx.Luck,
			ctx.Frequency,
			ctx.FrequencyMultiplier,
			ctx.HuntQuarryId,
			ctx.HuntQuarryMult
		)
		else nil
	local function weightOf(entry: RollMath.Relic): number
		if chances then
			return chances[entry.Id] or 0
		end
		return RollMath.relicWeight(ctx, entry)
	end
	-- Only relics that can roll normally (GPT 6.2 review: never hand out a zero-chance relic).
	local candidates = {}
	for _, relic in ctx.ByTier[tier] or {} do
		if discovered[relic.Id] == nil and weightOf(relic) > 0 then
			table.insert(candidates, relic)
		end
	end
	if #candidates == 0 then
		return nil
	end
	return RollMath.pickWeighted(candidates, weightOf, nextNumber)
end

-- Rolls `count` discoveries with one shared context (a capture batch can't change luck mid-way).
function RollService.RollMany(player: Player, count: number, options: RollOptions?): { RollResult }
	local ctx = RollService.BuildContext(player, options)
	local nextNumber = numberSource(rngFor(player))
	local results = table.create(count)
	local CollectionService = require(script.Parent.CollectionService)
	local data = DataService.Get(player)
	local skills = if data then data.Skills else {}
	local hugeMult = SkillConfig.hugeChanceMult(skills.HugeAttunement or 0)
	local titanicMult = SkillConfig.titanicChanceMult(skills.TitanicAttunement or 0)
	-- Huge order rules (SizeConfig.gate): what this batch has found so far counts too.
	local discovered = setmetatable({}, { __index = if data then data.Discovered else {} })
	-- Missing-first weighting sees this batch's own finds too, so one batch doesn't favour the same
	-- missing relic over and over.
	if ctx.Discovered then
		ctx.Discovered = discovered
	end
	local pity: CodexFill.Pity? = nil
	if data then
		if type(data.CodexPity) ~= "table" then
			data.CodexPity = {}
		end
		pity = data.CodexPity
	end
	local codexSizes = if data then data.CodexSizes or {} else {}
	local hugeTiers: { [string]: boolean } = {}
	local function hugeInTier(tier: string): boolean
		if hugeTiers[tier] == nil then
			hugeTiers[tier] = false
			for _, relic in RollRules.ByTier[tier] or {} do
				local seen = codexSizes[relic.Id]
				if seen and (seen.Huge or seen.Titanic) then
					hugeTiers[tier] = true
					break
				end
			end
		end
		return hugeTiers[tier]
	end
	local function tierIds(tier: string): { string }
		local ids = {}
		for _, relic in RollRules.ByTier[tier] or {} do
			table.insert(ids, relic.Id)
		end
		return ids
	end
	local beginner: BeginnerLuck.State? = nil
	local floorIndex = RollMath.tierIndexOf(ctx.Tiers, Config.BeginnerLuck.FloorTier)
	if data and Config.BeginnerLuck.Enabled and floorIndex and not (options and options.Reward) then
		if type(data.BeginnerLuck) ~= "table" then
			data.BeginnerLuck = { Rolls = 0, Done = false }
		end
		if not data.BeginnerLuck.Done then
			beginner = data.BeginnerLuck
		end
	end
	local queue = if options and options.Reward then nil else showcaseQueue[player]
	for index = 1, count do
		-- Studio showcase: a queued roll replaces this one as is (no guarantees, no size rules).
		local queued = if queue then table.remove(queue, 1) else nil
		if queued then
			discovered[queued.Id] = true
			results[index] = { Id = queued.Id, Mutation = queued.Mutation, Size = queued.Size }
			continue
		end
		local relic, mutation = RollMath.roll(ctx, nextNumber)
		-- Beginner's luck: no Rare+ by roll ByRoll -> this roll is at least Rare (once per account).
		if beginner then
			local reached = (RollMath.tierIndexOf(ctx.Tiers, relic.Tier) or 1) >= (floorIndex :: number)
			if BeginnerLuck.step(beginner, reached, Config.BeginnerLuck.ByRoll) then
				relic, mutation = RollMath.rollAtLeast(ctx, Config.BeginnerLuck.FloorTier, nextNumber)
			end
			if beginner.Done then
				beginner = nil
			end
		end
		local ids = tierIds(relic.Tier)
		-- Guarantee: too many repeats in a rarity with gaps -> this find is one of the missing.
		if pity then
			local hasMissing = #CodexFill.missing(ids, discovered) > 0
			local force = CodexFill.step(
				pity,
				relic.Tier,
				discovered[relic.Id] == nil,
				hasMissing,
				Config.CodexFill.RepeatsBeforeMissing
			)
			if force then
				relic = pickMissing(ctx, relic.Tier, discovered, nextNumber) or relic
			end
		end
		local rolled = SizeConfig.roll(relic.Tier, nextNumber, hugeMult, titanicMult)
		local size = SizeConfig.gate(rolled, relic.Tier, relic.Id, discovered, ids, hugeInTier(relic.Tier))
		local isNew = discovered[relic.Id] == nil
		-- A relic's first find is always plain: a mutated one only once you have found it
		-- (Dec 11, Denis: "can we unlock a mutation object without finding the original object?
		-- this should not be a thing in the game").
		if isNew then
			mutation = nil
		end
		discovered[relic.Id] = true
		-- That find completed the set: drop its count from the save (GPT 6.2 review).
		if isNew and pity and pity[relic.Tier] ~= nil and #CodexFill.missing(ids, discovered) == 0 then
			pity[relic.Tier] = nil
		end
		-- The find that completes your Commons comes out Huge: your first Huge, in order.
		if isNew and relic.Tier == "Common" and SizeConfig.enabled() and SizeConfig.allowed("Common", relic.Id, discovered, ids) then
			size = size or "Huge"
		end
		if size then
			hugeTiers[relic.Tier] = true
		end
		results[index] = { Id = relic.Id, Mutation = mutation, Size = size }
		CollectionService.ConsumeAttuneScan(player)
		CollectionService.ConsumeMutationFocus(player)
	end
	return results
end

-- Studio only: queue the next own rolls (DebugCommands /showcase). Ignored in a live server.
function RollService.QueueShowcase(player: Player, rolls: { RollResult })
	if not game:GetService("RunService"):IsStudio() then
		return
	end
	showcaseQueue[player] = table.clone(rolls)
end

function RollService.Roll(player: Player): RollResult
	return RollService.RollMany(player, 1)[1]
end

-- A Fortune Slip (free gifts): one roll that can't land below `floorTier`, with the player's luck
-- and mutation chance (RollMath.rollAtLeast). Never Huge or Titanic, so the Huge order rules stay
-- whole; nil for an unknown tier.
function RollService.RollSlip(player: Player, floorTier: string): RollResult?
	local ctx = RollService.BuildContext(player)
	if not RollMath.tierIndexOf(ctx.Tiers, floorTier) then
		return nil
	end
	local relic, mutation = RollMath.rollAtLeast(ctx, floorTier, numberSource(rngFor(player)))
	-- Plain the first time, as in RollMany.
	local data = DataService.Get(player)
	if not (data and data.Discovered[relic.Id]) then
		mutation = nil
	end
	return { Id = relic.Id, Mutation = mutation }
end

-- Debug only: picks a relic of the given tier directly (normal frequency weights, no mutation).
function RollService.RollFromTier(player: Player, tierId: string): string?
	local list = RollRules.ByTier[tierId]
	if not list then
		return nil
	end
	local ctx = RollService.BuildContext(player)
	return RollMath.pickWeighted(list, function(relic)
		return RollMath.relicWeight(ctx, relic)
	end, numberSource(rngFor(player))).Id
end

-- Debug: extra luck multiplier on top of purchased luck (nil clears it).
function RollService.SetDebugLuck(player: Player, multiplier: number?)
	debugLuck[player] = multiplier
	MultiplierService.Refresh(player)
end

-- Mirrors everything the odds UI needs to rebuild the exact same context on the client.
function RollService.RefreshAttributes(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local ctx = RollService.BuildContext(player)
	player:SetAttribute("FullLuck", RollService.GetFullLuck(player))
	player:SetAttribute("EffectiveLuck", ctx.Luck)
	player:SetAttribute("RarityFocus", data.Settings.RarityFocus)
	player:SetAttribute("MutationRank", data.Skills.MutationResonance)
	player:SetAttribute("RaritySampler", ctx.Sampler)
end

return RollService
