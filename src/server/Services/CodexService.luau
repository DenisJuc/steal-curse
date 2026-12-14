-- Codex milestones (GDD 7). Discovery itself is recorded by the DiscoveryPipeline; this service
-- marks milestones as ready, lets the player claim them (ClaimCodex), applies the claimed
-- bonuses through MultiplierService ("Codex" Luck factor and Income bonus) and owns Signal
-- Frequency unlocks. Ready and claimed milestones are saved and never removed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Codex = require(ReplicatedStorage.Shared.Codex)
local CodexBook = require(ReplicatedStorage.Shared.CodexBook)
local CodexPages = require(ReplicatedStorage.Shared.CodexPages)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local MultiplierService = require(script.Parent.MultiplierService)
local RemoteGuard = require(script.Parent.RemoteGuard)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetCodex = Remotes:WaitForChild("GetCodex") :: RemoteFunction
local ClaimCodex = Remotes:WaitForChild("ClaimCodex") :: RemoteFunction
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent

-- "Almost there" toast when a milestone is this close after a new Codex entry.
local CLOSE_TO_MILESTONE = 3

local CodexService = {}

local function stateOf(data: any): Codex.State
	return { Discovered = data.Discovered, Mutations = data.CodexMutations }
end

local function bonuses(player: Player): (number, number)
	local data = DataService.Get(player)
	if not data then
		return 0, 0
	end
	return Codex.bonuses(CodexBook, data.CodexMilestones)
end

local function claimableCount(data: any): number
	local count = 0
	for id in data.CodexReady do
		if data.CodexMilestones[id] == nil and CodexBook.ById[id] then
			count += 1
		end
	end
	return count
end

local function mirror(player: Player, data: any)
	local essential = 0
	for _, relicId in CodexBook.Pool do
		if data.Discovered[relicId] ~= nil then
			essential += 1
		end
	end
	player:SetAttribute("CodexEssential", essential)
	player:SetAttribute("CodexClaimable", claimableCount(data))
	-- Every Codex page (HUD chip): sizes and mutations too, not just the 100 base relics.
	local rolling = {}
	for _, mutation in MutationConfig.Mutations do
		table.insert(rolling, mutation.Id)
	end
	local found, total = CodexPages.count(
		{ Discovered = data.Discovered, Sizes = data.CodexSizes, Variants = data.CodexVariants },
		CodexBook.AllIds,
		function(id)
			local relic = RelicConfig.ById[id]
			return relic and relic.Tier
		end,
		if SizeConfig.enabled() then SizeConfig.ChanceByTier :: any else nil,
		{ "Huge", "Titanic" },
		rolling
	)
	player:SetAttribute("CodexPagesFound", found)
	player:SetAttribute("CodexPagesTotal", total)
end

-- Marks newly reached milestones as ready to claim. Call after anything that adds Codex entries.
-- After a new Codex entry: the closest unreached milestone, if only a few relics away.
function CodexService.NudgeClosest(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = stateOf(data)
	local best, bestLeft = nil, math.huge
	for _, milestone in CodexBook.Milestones do
		if milestone.Need > 0 and data.CodexMilestones[milestone.Id] == nil and data.CodexReady[milestone.Id] == nil then
			local left = milestone.Need - Codex.progress(milestone, state)
			if left > 0 and left < bestLeft then
				best, bestLeft = milestone, left
			end
		end
	end
	if best and bestLeft <= CLOSE_TO_MILESTONE then
		Notify:FireClient(
			player,
			`Codex: {bestLeft} more relic{if bestLeft == 1 then "" else "s"} \u{2192} {Codex.rewardText(best)}`,
			"Item"
		)
	end
end

function CodexService.Evaluate(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local changed = false
	for _, id in Codex.earned(CodexBook, stateOf(data)) do
		if data.CodexMilestones[id] == nil and data.CodexReady[id] == nil then
			data.CodexReady[id] = os.time()
			changed = true
		end
	end
	mirror(player, data)
	if changed then
		DataService.RequestSave(player)
		GameEvents.Fire("CodexChanged", player)
	end
end

-- Records a mutation found at a size (nil = Normal) for the Codex's size x variant filter.
-- Returns true for a pairing not seen before.
function CodexService.MarkVariant(data: any, relicId: string, size: string?, mutationId: string, now: number): boolean
	if type(data.CodexVariants) ~= "table" then
		data.CodexVariants = {}
	end
	local bySize = data.CodexVariants[relicId]
	if not bySize then
		bySize = {}
		data.CodexVariants[relicId] = bySize
	end
	local key = size or "Normal"
	local seen = bySize[key]
	if not seen then
		seen = {}
		bySize[key] = seen
	end
	if seen[mutationId] == nil then
		seen[mutationId] = now
		return true
	end
	return false
end

local function snapshot(player: Player)
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	return {
		Discovered = data.Discovered,
		Mutations = data.CodexMutations,
		Exclusive = data.CodexExclusive,
		Ready = data.CodexReady,
		Claimed = data.CodexMilestones,
		Sizes = data.CodexSizes,
		Variants = data.CodexVariants,
	}
end

-- Claims one ready milestone, or every ready one with "All". Returns the claimed ids + fresh snapshot.
local function claim(player: Player, which: any)
	local data = DataService.Get(player)
	if not data or type(which) ~= "string" then
		return nil
	end
	local claimed = {}
	for id in data.CodexReady do
		if (which == "All" or which == id) and data.CodexMilestones[id] == nil and CodexBook.ById[id] then
			data.CodexMilestones[id] = os.time()
			table.insert(claimed, id)
		end
	end
	if #claimed > 0 then
		MultiplierService.Refresh(player)
		mirror(player, data)
		DataService.RequestSave(player)
		GameEvents.Fire("CodexClaimed", player, claimed)
	end
	return { Claimed = claimed, Snapshot = snapshot(player) }
end

function CodexService.Init()
	MultiplierService.Register("Luck", "Codex", function(player)
		local luck = bonuses(player)
		return 1 + luck
	end)
	MultiplierService.Register("Income", "Codex", function(player)
		local _, income = bonuses(player)
		return income
	end)
	RemoteGuard.Function(GetCodex, snapshot, "Inventory")
	RemoteGuard.Function(ClaimCodex, claim, "Inventory")

	DataService.OnPlayerLoaded(function(player: Player)
		-- Exclusive relics owned before their finds were recorded (Dec 11) get their Codex mark.
		local data = DataService.Get(player)
		if data and type(data.Inventory) == "table" then
			if type(data.CodexExclusive) ~= "table" then
				data.CodexExclusive = {}
			end
			for _, item in data.Inventory do
				if item.Mutation and MutationConfig.isExclusive(item.Mutation) then
					local seen = data.CodexExclusive[item.Id] or {}
					data.CodexExclusive[item.Id] = seen
					seen[item.Mutation] = seen[item.Mutation] or item.At or os.time()
				elseif item.Mutation then
					-- Size x variant finds (Dec 11) for what is still owned. Older finds already sold
					-- left no size behind, so they are not guessed (GPT 6.2 review): only exact ones.
					CodexService.MarkVariant(data, item.Id, item.Size, item.Mutation, item.At or os.time())
				end
			end
		end
		CodexService.Evaluate(player)
	end)
	GameEvents.On("DataReset", function(player: Player)
		CodexService.Evaluate(player)
	end)
end

return CodexService
