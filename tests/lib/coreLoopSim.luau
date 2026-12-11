-- End-to-end Core Loop simulator: Seal -> Index -> Equip -> Luck/Income -> Rebirth.
-- SoftCap_P5_Size (the live ShipTrial). Mirrors the live economy (Dec 6 baseline,
-- docs/ECONOMY_PLAN_DEC6.md step 1): skill prices with the per-Rebirth growth, every skill node,
-- Codex and Showcase bonuses, pedestal copy stacks, playtime gifts, daily bounties and streak
-- chests, potions, offline pay between sessions, passes and a simple hunt (captures, bonus rolls,
-- lightning luck, offering boxes). Cohorts: "Scan" (F2P, scans only), "Hunt" (F2P, hunts a share
-- of the time), "Pass" (scans only, owns 2x Luck, Faster Rolls and +50% Income).
-- Friends: Options.Friends (0-3, default 0) Roblox friends in the server, with Kindred Spirits.
-- Hunt captures favour undiscovered relics (Config.Hunt.UndiscoveredWeight).
-- Not modelled: zone events, Server Luck, the Attune craft, Signal Frequency.
local BalanceTrials = require("../../src/shared/BalanceTrials")
local CodexConfig = require("../../src/shared/CodexConfig")
local Config = require("../../src/shared/Config")
local Economy = require("../../src/shared/Economy")
local Formulas = require("../../src/shared/Formulas")
local IncomeWindow = require("../../src/shared/IncomeWindow")
local ItemConfig = require("../../src/shared/ItemConfig")
local MutationConfig = require("../../src/shared/MutationConfig")
local RarityConfig = require("../../src/shared/RarityConfig")
local Rebirth = require("../../src/shared/Rebirth")
local RelicConfig = require("../../src/shared/RelicConfig")
local ShowcaseConfig = require("../../src/shared/ShowcaseConfig")
local Showcases = require("../../src/shared/Showcases")
local SizeConfig = require("../../src/shared/SizeConfig")
local SkillConfig = require("../../src/shared/SkillConfig")
local SoftCapRarity = require("./softCapRarity")
local relicIncome = require("./relicIncome")

local CoreLoop = {}

export type Result = {
	Minutes: number,
	Seed: number,
	Unique: number,
	UniqueByTier: { [string]: number },
	ValuableDiscoveries: number, -- new Rare+ unique, first-of-tier, Huge/Titanic, new mut on board
	AvgValuableGapMin: number,
	EquipUpgrades: number,
	AvgEquipGapMin: number,
	IncomeStart: number,
	IncomeEnd: number,
	LuckStart: number,
	LuckEnd: number,
	PRarePlusStart: number,
	PRarePlusEnd: number,
	CoreLuckEnd: number,
	ScanRankEnd: number,
	EnergyEnd: number,
	SlotsEnd: number,
	PedMinLevel: number,
	PedAvgLevel: number,
	CE: number,
	Rebirths: number,
	MinToFirstRebirth: number?,
	RebirthTimes: { number }, -- minute of each Rebirth, in order
	RebirthPathOk: boolean,
	DeadEnd: boolean, -- shop empty + CE << rebirth + income flat
	Huge: number,
	Titanic: number,
	Mutations: number,
	VariantUniques: number, -- unique id×mut×size keys beyond base id
	CodexFrac: number,
	GoalsLeft: string, -- human summary of remaining chase
	Evidence: "SIMULATION",
	-- Dec 6 baseline additions (nil from aggregate()).
	Cohort: string?,
	CEBySource: { [string]: number }?,
	FirstTierMin: { [string]: number }?,
	-- Minutes between worthwhile purchases, including the open gap from the last one to the end.
	PurchaseGaps: { number }?,
	MaxPurchaseGapMin: number?,
	-- First minute every sink except Rebirth was maxed out, and total minutes spent that way.
	ShopEmptyMin: number?,
	ShopEmptyTotalMin: number?,
	CoreLuckCapMin: number?,
	-- First minute every enabled node but Core Luck sat at its full MaxRank.
	TreeDoneMin: number?,
	Rolls: number?,
	Captures: number?,
	Snapshots: { Snapshot }?,
	-- CE spent in Rebirth stage n (before Rebirth n) per upgrade group (CoreLoop.SinkGroup).
	SpendByStage: { [number]: { [string]: number } }?,
	-- Schedule runs only (NextSession).
	Moments: { Moment }?,
	Sessions: number?,
	CalSec: number?,
	SlotTimes: { [number]: number }?,
}

export type Snapshot = {
	Min: number,
	Luck: number,
	Income: number,
	CE: number,
	Rebirths: number,
	Unique: number,
	CoreLuck: number,
	Sources: { [string]: number },
}

export type Cohort = "Scan" | "Hunt" | "Pass"

export type Options = {
	Minutes: number,
	Seed: number,
	Cohort: Cohort?,
	-- Play this long, then a "day" passes: offline pay, new gifts and dailies. Default 120.
	SessionMinutes: number?,
	-- Joined the Roblox group (3 Luck Potions at the start). Default true.
	Group: boolean?,
	-- Hunt cohort: share of each 30-minute block spent hunting. Default 0.3.
	HuntShare: number?,
	-- Snapshot every this many minutes (0 = none). Default 0.
	SnapshotEvery: number?,
	-- Roblox friends in the same server (capped at Config.Friends.MaxFriends). Default 0.
	Friends: number?,
	-- Realistic-player hooks (tests/playerPopulation). All optional; leaving them out keeps the
	-- efficient player above.
	-- Seconds between shop visits while active, jittered x0.5-1.5 (default 8, no jitter).
	ShopEvery: number?,
	-- Chance a shop visit buys nothing even when something is affordable. Default 0.
	SkipShop: number?,
	-- Rebirth only once CE >= cost x this. Default 1.
	RebirthHesitation: number?,
	-- Scales every spend share in the shop (0.5 = thrifty, 1.5 = spends freely). Default 1.
	BuyScale: number?,
	-- Session schedule. Called before the first session and at the end of each one with the live
	-- state; returns (seconds away before the next session, its length in seconds, AFK share at
	-- its end) or nil to quit. While AFK rolls continue but nothing is bought or swapped; better
	-- finds wait for Equip Best on return. Replaces SessionMinutes; Minutes stays the cap.
	NextSession: ((state: LiveState) -> (number, number, number)?)?,
	-- Called every 60 s of play; return false to leave the session early.
	OnMinute: ((state: LiveState) -> boolean)?,
	-- Dec 8 Huge study: may cancel a rolled size (e.g. only for relics already discovered).
	SizeGate: ((id: string, tier: string, size: string, discovered: { [string]: boolean }) -> string?)?,
	-- Single game passes (Cohort "Pass" owns Luck, Rolls and Income). AutoEquip swaps better finds
	-- in while AFK too.
	Passes: { Luck: boolean?, Rolls: boolean?, Income: boolean?, AutoEquip: boolean? }?,
	-- Passes start working at this minute of play (bought mid-session). Default 0.
	PassAtMinute: number?,
}

-- Reward moments, in order: T = play seconds, K = kind, V = tier index, Rebirth or slot number.
-- Kinds: New (new relic), First (first relic of a tier), Huge / Titanic (first of that relic in
-- that size), Variant (first with that mutation), Buy (worthwhile purchase), Slot, Rebirth,
-- Bounty, Gift. Finds carry their tier index.
export type Moment = { T: number, K: string, V: number }

export type LiveState = {
	PlaySec: number,
	CalSec: number,
	Session: number,
	SessionStart: number,
	SessionStartIncome: number,
	Rebirths: number,
	Unique: number,
	Income: number,
	CE: number,
	RebirthCost: number,
	Luck: number,
	-- Lasting Luck (Core Luck, Rebirth, Codex, Showcases, 2x Luck pass): what zone gates check.
	LastingLuck: number,
	ShopEmpty: boolean,
	Slots: number,
	Moments: { Moment },
	-- Pedestals showing a Huge / Titanic, and the highest tier index on the board.
	BoardHuge: number,
	BoardTitanic: number,
	BoardTop: number,
	PedLevelMin: number,
	-- Live tables (read only): skill ranks by node id, pedestal levels by slot.
	Skills: { [string]: number },
	PedLevels: { number },
}

-- Upgrade groups for the Dec 11 sink study: each skill node's tree, Core Luck on its own.
local SINK_GROUP: { [string]: string } = { CoreLuck = "CoreLuck" }
for _, node in SkillConfig.Nodes do
	if node.Id ~= "CoreLuck" then
		SINK_GROUP[node.Id] = node.Branch or node.Id
	end
end
CoreLoop.SinkGroup = SINK_GROUP

local TIER_I = RarityConfig.IndexById
local RARE_I = TIER_I.Rare or 3
local ECO = Config.Economy
local REBIRTH_SETTINGS = Config.Rebirth

-- Relic ids per tier, for the live Huge order rule (SizeConfig.gate, as RollService applies it).
local idsByTier: { [string]: { string } } = {}
for _, relic in RelicConfig.Relics do
	idsByTier[relic.Tier] = idsByTier[relic.Tier] or {}
	table.insert(idsByTier[relic.Tier], relic.Id)
end

local frozenBase: { [string]: number } = {}
for _, relic in RelicConfig.Relics do
	frozenBase[relic.Id] = relicIncome.base(relic.Id)
end

local essentialPool = 0
for _, relic in RelicConfig.Relics do
	if (TIER_I[relic.Tier] or 0) <= (TIER_I[CodexConfig.EssentialMaxTier] or 2) then
		essentialPool += 1
	end
end

local function mulberry32(seed: number): () -> number
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function()
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
end

local function pickRelic(sampler, rng): (string, string)
	local target = rng() * sampler.Total
	local id, tier = sampler.Ids[#sampler.Ids], sampler.Tiers[#sampler.Tiers]
	local acc = 0
	for i = 1, #sampler.Weights do
		acc += sampler.Weights[i]
		if target < acc then
			return sampler.Ids[i], sampler.Tiers[i]
		end
	end
	return id, tier
end

local function pRarePlus(luck: number): number
	local _, byTier = SoftCapRarity.probabilities(luck)
	local p = 0
	for tier, share in byTier do
		if (TIER_I[tier] or 0) >= RARE_I then
			p += share
		end
	end
	return p
end

local SHOP = Config.Shop
local POTIONS = { "LuckPotion", "HastePotion", "FortunePotion" }
local SEAL_EVENTS = { Sealed = true }

-- Weighted pick from a { [key]: weight } map with a fixed key order.
local function pickWeighted(keys: { string }, weights: { [string]: number }, rng: () -> number): string
	local total = 0
	for _, key in keys do
		total += weights[key] or 0
	end
	local target = rng() * total
	for _, key in keys do
		target -= weights[key] or 0
		if target < 0 then
			return key
		end
	end
	return keys[#keys]
end

local function percentileOf(list: { number }, q: number): number
	if #list == 0 then
		return 0
	end
	local sorted = table.clone(list)
	table.sort(sorted)
	local index = math.clamp(math.ceil(q * #sorted), 1, #sorted)
	return sorted[index]
end
CoreLoop.percentile = percentileOf

local bountyPool: { [string]: { any } } = {}
for _, entry in Config.Bounties.Pool do
	bountyPool[entry.Difficulty] = bountyPool[entry.Difficulty] or {}
	table.insert(bountyPool[entry.Difficulty], entry)
end

function CoreLoop.run(options: Options): Result
	BalanceTrials.AllowNonStudioActive = true
	BalanceTrials.Active = "SoftCap_P5_Size"
	BalanceTrials.CollectionPrototype = true
	BalanceTrials.StudioCoreLoopPresentation = true
	SoftCapRarity.syncFromTrials()
	SoftCapRarity.invalidateSampler()
	SizeConfig.syncFromTrials()
	relicIncome.syncFromTrials()

	local cohort: Cohort = options.Cohort or "Scan"
	local hunts = cohort == "Hunt"
	local pass = cohort == "Pass"
	local passes = options.Passes or {}
	local passLuckOn = pass or passes.Luck == true
	local passRollsOn = pass or passes.Rolls == true
	local passIncomeOn = pass or passes.Income == true
	local autoEquip = passes.AutoEquip == true
	local passAtSec = (options.PassAtMinute or 0) * 60
	local passActive = passAtSec <= 0
	local sessionSec = (options.SessionMinutes or 120) * 60
	local huntShare = if hunts then (options.HuntShare or 0.3) else 0
	local friendCount = math.clamp(options.Friends or 0, 0, Config.Friends.MaxFriends)
	local snapEvery = (options.SnapshotEvery or 0) * 60
	local nextSession = options.NextSession
	local onMinute = options.OnMinute
	local shopEvery = options.ShopEvery
	local skipShop = options.SkipShop or 0
	local hesitation = options.RebirthHesitation or 1
	local buyScale = options.BuyScale or 1
	local moments: { Moment } = {}
	local slotTimes: { [number]: number } = {}
	local afk = false
	local sessionN = 0
	local sessionStart = 0.0
	local sessionStartIncome = 0
	local calSec = 0.0
	local pendingEquip: { { any } } = {}
	local function moment(t: number, kind: string, v: number)
		if nextSession then
			table.insert(moments, { T = t, K = kind, V = v })
		end
	end

	local minutes = options.Minutes
	local duration = minutes * 60
	local rng = mulberry32(options.Seed * 7919 + minutes * 13 + 42)

	local skills: { [string]: number } = {}
	for _, node in SkillConfig.Nodes do
		skills[node.Id] = 0
	end
	local rebirths = 0
	local ce = 0.0
	local slots = Config.Plots.StartingPedestals
	local pedLevels = { 1, 1, 1, 1, 1, 1 }
	local pedRelic: { string? } = { nil, nil, nil, nil, nil, nil }
	local pedMut: { string? } = { nil, nil, nil, nil, nil, nil }
	local pedSize: { string? } = { nil, nil, nil, nil, nil, nil }
	local pedStack = { 0, 0, 0, 0, 0, 0 }
	local stackMax = math.max(1, ECO.PedestalStackMax or 1)
	local stackShare = ECO.PedestalStackShare or 0
	local showcaseLevel = 0 -- 0 = none unlocked yet

	local buffs: { [string]: number } = {}
	local lightningLeft = 0
	local rewardWindow = IncomeWindow.new(ECO.RewardAverageSeconds or 300)

	local discovered: { [string]: boolean } = {}
	local uniqueByTier: { [string]: number } = {}
	local variantKeys: { [string]: boolean } = {}
	local unique = 0
	local essentialUnique = 0
	local valuable = 0
	local valuableGaps = 0
	local lastValuableSec = 0
	local equipUps = 0
	local equipGaps = 0
	local lastEquipSec = 0
	local hugeN, titanicN, mutN = 0, 0, 0
	-- Tiers that have produced a Huge or Titanic (the live gate makes a tier's first one Huge).
	local hugeTiers: { [string]: boolean } = {}
	local firstTier: { [string]: number } = {}
	local minToR1: number? = nil
	local rebirthTimes: { number } = {}
	local saving = false
	local rolls, captures = 0, 0
	local ceBySource: { [string]: number } = {
		Pedestal = 0,
		Sell = 0,
		Offline = 0,
		Gifts = 0,
		Bounties = 0,
		Offerings = 0,
	}
	local purchaseTimes: { number } = {}
	local shopEmptyAt: number? = nil
	local shopEmptySec = 0
	local clCapAt: number? = nil
	local treeDoneAt: number? = nil
	local snapshots: { Snapshot } = {}
	local spendByStage: { [number]: { [string]: number } } = {}

	local luckDiv = 12
	do
		local trial = BalanceTrials.current()
		if trial and trial.LuckDivisor then
			luckDiv = trial.LuckDivisor
		end
	end

	local function addPotion(id: string)
		local item = ItemConfig.ById[id]
		if item then
			buffs[item.Effect] = (ItemConfig.addTime(buffs[item.Effect] or 0, item.DurationSeconds, ItemConfig.MaxBuffSeconds))
		end
	end
	local function addPotions(map: { [string]: number }?)
		for id, count in map or {} do
			for _ = 1, count do
				addPotion(id)
			end
		end
	end

	local function codexBonuses(): (number, number)
		local frac = essentialUnique / math.max(1, essentialPool)
		local luck, income = 0, 0
		for _, entry in CodexConfig.Essential do
			if frac + 1e-12 >= entry.Fraction then
				luck += entry.Luck
				income += entry.Income or 0
			end
		end
		return math.min(luck, Config.Luck.CodexMaxBonus), income
	end

	local function showcaseStats(): (number, number)
		local stats = ShowcaseConfig.Levels[showcaseLevel]
		if not stats then
			return 0, 0
		end
		return stats.Income, stats.Luck
	end

	local function fullLuck(): number
		local core = Formulas.coreLuck(skills.CoreLuck, luckDiv)
		local reb = Rebirth.luckMultiplier(REBIRTH_SETTINGS, rebirths)
		local codexLuckBonus = codexBonuses()
		local _, showLuck = showcaseStats()
		local potion = if (buffs.Luck or 0) > 0 then math.min(Config.Luck.MaxConsumable, 2) else 1
		local passLuck = if passLuckOn and passActive then SHOP.DoubleLuckFactor else 1
		local lightning = if lightningLeft > 0 then Config.WildFinds.Strike.Luck else 1
		local perFriend = Config.Friends.LuckPerFriend + SkillConfig.kindredBonus(skills.Kindred or 0)
		local friendLuck = 1 + friendCount * perFriend
		return core * reb * (1 + codexLuckBonus) * (1 + showLuck) * potion * passLuck * lightning * friendLuck
	end

	local function lastingLuck(): number
		local core = Formulas.coreLuck(skills.CoreLuck, luckDiv)
		local reb = Rebirth.luckMultiplier(REBIRTH_SETTINGS, rebirths)
		local _, showLuck = showcaseStats()
		local passLuck = if passLuckOn and passActive then SHOP.DoubleLuckFactor else 1
		return core * reb * (1 + codexBonuses()) * (1 + showLuck) * passLuck
	end

	local function scanInterval(): number
		local interval = SkillConfig.scanInterval(skills.ScanSpeed)
		if (buffs.Haste or 0) > 0 then
			interval *= ItemConfig.ById.HastePotion.Value
		end
		if passRollsOn and passActive then
			interval *= SHOP.FasterSealFactor
		end
		return interval
	end

	local function relicRate(id: string, mut: string?, size: string?): number
		return relicIncome.of(id, mut, size)
	end

	local function pedestalRate(i: number): number
		local id = pedRelic[i]
		if not id then
			return 0
		end
		local base = relicRate(id, pedMut[i], pedSize[i])
		local stack = 1 + stackShare * math.max(0, pedStack[i] - 1)
		return base * stack * Economy.pedestalMultiplier(ECO, pedLevels[i])
	end

	-- Live: Income additive stack (Energy, Codex, Showcase, pass, Fortune) x Rebirth; mastery is per pedestal.
	local function incomePerSec(withFortune: boolean?): number
		local sum = 0
		for i = 1, slots do
			sum += pedestalRate(i)
		end
		local _, codexIncome = codexBonuses()
		local showIncome = showcaseStats()
		local additive = 1
			+ SkillConfig.incomeBonus(skills.EnergyConduction)
			+ codexIncome
			+ showIncome
			+ (if passIncomeOn and passActive then SHOP.MoreIncomeBonus else 0)
			+ (if withFortune ~= false and (buffs.Fortune or 0) > 0 then ItemConfig.ById.FortunePotion.Value else 0)
		local mastery = BalanceTrials.pedestalMasteryIncomeMult(skills.PedestalMastery)
		local reb = Rebirth.incomeMultiplier(REBIRTH_SETTINGS, rebirths)
		return sum * additive * mastery * reb
	end

	-- "N minutes of income" rewards leave the Fortune potion out (EconomyService.GetRewardIncomePerSec).
	local function payMinutes(source: string, cemin: number, minCE: number?)
		local rate = IncomeWindow.rewardRate(rewardWindow, incomePerSec(false))
		local amount = math.max(minCE or 0, rate * 60 * cemin)
		ce += amount
		ceBySource[source] += amount
	end

	local function notePurchase(sec: number, cost: number, always: boolean?, group: string?)
		-- Dec 11 sink study: CE spent per Rebirth stage on each group of upgrades.
		local stageSpend = spendByStage[rebirths + 1]
		if not stageSpend then
			stageSpend = {}
			spendByStage[rebirths + 1] = stageSpend
		end
		local key = group or "Other"
		stageSpend[key] = (stageSpend[key] or 0) + cost
		if always or cost >= incomePerSec() * 30 then
			table.insert(purchaseTimes, sec)
			moment(sec, "Buy", 0)
		end
	end

	local function equipAt(i: number, id: string, mut: string?, size: string?, sec: number)
		pedRelic[i] = id
		pedMut[i] = mut
		pedSize[i] = size
		pedStack[i] = 1
		equipUps += 1
		if lastEquipSec > 0 then
			equipGaps += (sec - lastEquipSec)
		end
		lastEquipSec = sec
	end

	-- Returns true when the find went onto a pedestal (shown or stacked) and should not be sold.
	local function tryEquip(id: string, mut: string?, size: string?, sec: number): boolean
		for i = 1, slots do
			if pedRelic[i] == id and pedMut[i] == mut and pedSize[i] == size then
				if pedStack[i] < stackMax then
					pedStack[i] += 1
					return true
				end
				return false
			end
		end
		for i = 1, slots do
			if not pedRelic[i] then
				equipAt(i, id, mut, size, sec)
				return true
			end
		end
		-- Replace weakest if clearly better (~15%: imperfect player)
		local weakI, weakR = 1, math.huge
		for i = 1, slots do
			local r = pedestalRate(i)
			if r < weakR then
				weakR = r
				weakI = i
			end
		end
		local newR = relicRate(id, mut, size) * Economy.pedestalMultiplier(ECO, pedLevels[weakI])
		if newR > weakR * 1.15 then
			equipAt(weakI, id, mut, size, sec)
			return true
		end
		return false
	end

	local function skillCost(id: string, rank: number): number?
		local node = SkillConfig.ById[id]
		if not node or not BalanceTrials.skillNodeEnabled(id) then
			return nil
		end
		local maxR = BalanceTrials.skillMaxRank(id, rebirths)
		if rank >= maxR then
			return nil
		end
		local override = if id == "CoreLuck" then BalanceTrials.coreLuckCostOverride() else nil
		return SkillConfig.cost(node, rank, override, rebirths)
	end

	local function buySkill(id: string, maxSpendFrac: number, sec: number): boolean
		local rank = skills[id] or 0
		local cost = skillCost(id, rank)
		if not cost or cost > ce then
			return false
		end
		maxSpendFrac = math.min(1, maxSpendFrac * buyScale)
		if cost > ce * maxSpendFrac and cost > incomePerSec() * 45 then
			return false
		end
		ce -= cost
		skills[id] = rank + 1
		notePurchase(sec, cost, id == "CoreLuck", SINK_GROUP[id] or id)
		if id == "CoreLuck" and not clCapAt and skills.CoreLuck >= BalanceTrials.skillMaxRank("CoreLuck", 99) then
			clCapAt = sec / 60
		end
		if id ~= "CoreLuck" and not treeDoneAt then
			local done = true
			for _, node in SkillConfig.Nodes do
				if node.Id ~= "CoreLuck" and BalanceTrials.skillNodeEnabled(node.Id) then
					if (skills[node.Id] or 0) < BalanceTrials.skillMaxRank(node.Id, 99) then
						done = false
						break
					end
				end
			end
			if done then
				treeDoneAt = sec / 60
			end
		end
		return true
	end

	local function buyPedestalUpgrades(budgetFrac: number, sec: number)
		local budget = ce * math.min(1, budgetFrac * buyScale)
		local spent = 0
		-- Greedy cheapest next level (playtest dumps into pedestals)
		local cap = Economy.maxLevel(ECO, rebirths)
		for _ = 1, 40 do
			local bestI, bestCost = nil, math.huge
			for i = 1, slots do
				if pedLevels[i] < cap then
					local c = Economy.upgradeCost(ECO, pedLevels[i], i)
					if c < bestCost and spent + c <= budget and c <= ce then
						bestCost = c
						bestI = i
					end
				end
			end
			if not bestI then
				break
			end
			ce -= bestCost
			spent += bestCost
			pedLevels[bestI] += 1
		end
		if spent > 0 then
			notePurchase(sec, spent, nil, "Pedestals")
		end
	end

	local function maybeBuySlot(sec: number)
		local nextSlot = slots + 1
		local price = ECO.SlotPrices[nextSlot]
		if price and ce >= price and nextSlot <= 6 and rebirths >= Economy.slotRebirths(ECO, nextSlot) then
			-- Playtest bought slot 4 early; slot 5 mid
			if nextSlot == 4 or (nextSlot == 5 and incomePerSec() > 5000) or (nextSlot == 6 and incomePerSec() > 5e5) then
				ce -= price
				slots = nextSlot
				notePurchase(sec, price, true, "Slots")
				slotTimes[nextSlot] = sec / 60
				moment(sec, "Slot", nextSlot)
			end
		end
	end

	local function maybeBuyShowcase(sec: number)
		if showcaseLevel == 0 then
			-- Free unlock at Codex Essential60 (Bastion), or buy the CE one (Trickster, 500K) when cheap.
			if essentialUnique / math.max(1, essentialPool) >= 0.6 then
				showcaseLevel = 1
			elseif ce >= 500000 * 4 then
				ce -= 500000
				showcaseLevel = 1
				notePurchase(sec, 500000, true, "Showcase")
			end
			return
		end
		local cost = Showcases.upgradeCost(ShowcaseConfig.Levels, showcaseLevel)
		if cost and ce >= cost * 3 then
			ce -= cost
			showcaseLevel += 1
			notePurchase(sec, cost, true, "Showcase")
		end
	end

	local CORE_NODES = {
		CoreLuck = true,
		EnergyConduction = true,
		ScanSpeed = true,
		PedestalMastery = true,
		SpiritMerchant = true,
		MutationResonance = true,
	}

	local function shopIsEmpty(): boolean
		if slots < 6 then
			return false
		end
		local cap = Economy.maxLevel(ECO, rebirths)
		for i = 1, 6 do
			if pedLevels[i] < cap then
				return false
			end
		end
		if showcaseLevel < #ShowcaseConfig.Levels then
			return false
		end
		for _, node in SkillConfig.Nodes do
			if skillCost(node.Id, skills[node.Id]) then
				return false
			end
		end
		return true
	end

	local function shopTick(sec: number)
		local rate = incomePerSec()
		local rCost = Rebirth.cost(REBIRTH_SETTINGS, rebirths)
		-- Start saving when halfway to Rebirth and next CL is a big chunk of the cost
		local nextCL = skillCost("CoreLuck", skills.CoreLuck)
		if ce >= rCost * 0.45 and nextCL and nextCL > rCost * 0.2 then
			saving = true
		end
		if ce >= rCost * hesitation then
			-- SoftCap B+: CE=0 only; skills / pedestals / Index kept (Rebirth.apply BPlus).
			rebirths += 1
			ce = 0
			saving = false
			table.insert(rebirthTimes, sec / 60)
			table.insert(purchaseTimes, sec)
			moment(sec, "Rebirth", rebirths)
			if not minToR1 then
				minToR1 = sec / 60
			end
			return
		end
		if saving then
			-- Only cheap pedestal top-ups while saving
			buyPedestalUpgrades(0.05, sec)
			return
		end
		-- Playtest-like priority: CL -> Energy -> pedestals -> slots -> ScanSpeed -> Mastery -> rest
		for _ = 1, 8 do
			if not buySkill("CoreLuck", 0.55, sec) then
				break
			end
		end
		for _ = 1, 4 do
			if not buySkill("EnergyConduction", 0.4, sec) then
				break
			end
		end
		buyPedestalUpgrades(0.5, sec)
		maybeBuySlot(sec)
		buySkill("ScanSpeed", 0.35, sec)
		if BalanceTrials.pedestalMasteryEnabled() then
			buySkill("PedestalMastery", 0.25, sec)
		end
		maybeBuyShowcase(sec)
		-- Occasional merchant / mut res late
		if skills.CoreLuck >= 12 then
			buySkill("SpiritMerchant", 0.15, sec)
		end
		if skills.CoreLuck >= 14 and rate > 1e4 then
			buySkill("MutationResonance", 0.1, sec)
		end
		-- Everything else in the tree, a rank at a time when it is cheap.
		for _, node in SkillConfig.Nodes do
			if not CORE_NODES[node.Id] then
				buySkill(node.Id, 0.15, sec)
			end
		end
	end

	local function rollMutation(tier: string): string?
		local mutRank = skills.MutationResonance
		local mutChance = MutationConfig.chanceFor(MutationConfig.ChanceAt(mutRank), tier)
		if mutRank <= 0 or mutChance <= 0 or rng() >= mutChance then
			return nil
		end
		local ids, weights = {}, {}
		for _, m in MutationConfig.Mutations do
			if m.UnlockRank <= mutRank then
				table.insert(ids, m.Id)
				weights[m.Id] = m.Weight or 1
			end
		end
		if #ids == 0 then
			return nil
		end
		return pickWeighted(ids, weights, rng)
	end

	-- Bounty slots for the current "day": each { Entry, Progress, Done }.
	local daily: { any } = {}
	local weekly: any = nil
	local bountyStreak = 0
	local function pickBounty(difficulty: string, exclude: string?): any
		local pool = bountyPool[difficulty] or {}
		local list = {}
		for _, entry in pool do
			if entry.Id ~= exclude then
				table.insert(list, entry)
			end
		end
		return list[math.clamp(math.floor(rng() * #list) + 1, 1, #list)]
	end
	-- Can this cohort make progress on it? Scan-only players only finish "Sealed" bounties.
	local function canDo(entry: any): boolean
		return hunts or SEAL_EVENTS[entry.Event] == true
	end
	local function newDay(day: number)
		daily = {}
		local rerolled = false
		for _, difficulty in { "Easy", "Medium", "Hard" } do
			local entry = pickBounty(difficulty)
			if not canDo(entry) and not rerolled then
				rerolled = true
				entry = pickBounty(difficulty, entry.Id)
			end
			table.insert(daily, { Entry = entry, Progress = 0, Done = false, Difficulty = difficulty })
		end
		if (day - 1) % 7 == 0 then
			weekly = { Entry = pickBounty("Weekly"), Progress = 0, Done = false, Difficulty = "Weekly" }
		end
	end

	local doRolls: (count: number, sec: number, hunt: boolean?) -> ()

	local function payBounty(slot: any, sec: number)
		slot.Done = true
		moment(sec, "Bounty", 0)
		local reward = Config.Bounties.Rewards[slot.Difficulty]
		payMinutes("Bounties", reward.CEMinutes or 0, Config.Bounties.MinCE)
		if reward.Potion then
			addPotion(POTIONS[math.clamp(math.floor(rng() * #POTIONS) + 1, 1, #POTIONS)])
		end
		addPotions(reward.Potions)
		if reward.Rolls then
			doRolls(reward.Rolls, sec)
		end
		if slot.Difficulty ~= "Weekly" then
			local allDone = true
			for _, other in daily do
				allDone = allDone and other.Done
			end
			if allDone then
				bountyStreak += 1
				for _, chest in Config.Bounties.Chests do
					if chest.Day == bountyStreak then
						payMinutes("Bounties", chest.CEMinutes, Config.Bounties.MinCE)
						addPotions(chest.Potions)
					end
				end
				if bountyStreak >= Config.Bounties.Chests[#Config.Bounties.Chests].Day then
					bountyStreak = 0
				end
			end
		end
	end

	-- Hunters finish non-seal bounties as captures add up (a stand-in for each goal's own event).
	local function bountyEvent(event: string, tier: string?, size: string?, sec: number)
		local all = table.clone(daily)
		if weekly then
			table.insert(all, weekly)
		end
		for _, slot in all do
			local entry = slot.Entry
			if not slot.Done and canDo(entry) then
				local counts = false
				if event == "Sealed" and entry.Event == "Sealed" then
					local filter = entry.Filter or {}
					counts = true
					if filter.MinTier and (TIER_I[tier or ""] or 0) < (TIER_I[filter.MinTier] or 0) then
						counts = false
					end
					if filter.MinSize and size ~= "Huge" and size ~= "Titanic" then
						counts = false
					end
				elseif event == "Captured" and entry.Event ~= "Sealed" then
					counts = true
				end
				if counts then
					slot.Progress += 1
					local goal = if entry.Event == "Sealed" then entry.Goal else math.max(entry.Goal, 4)
					if slot.Progress >= goal then
						payBounty(slot, sec)
					end
				end
			end
		end
	end

	local function oneRoll(sec: number, hunt: boolean?)
		rolls += 1
		local L = fullLuck()
		local sampler = SoftCapRarity.samplerFor(L)
		local id, tier = pickRelic(sampler, rng)
		if hunt then
			id, tier = SoftCapRarity.favourUndiscovered(sampler, id, tier, discovered, Config.Hunt.UndiscoveredWeight, rng)
		end
		local size = SizeConfig.roll(
			tier,
			rng,
			SkillConfig.hugeChanceMult(skills.HugeAttunement),
			SkillConfig.titanicChanceMult(skills.TitanicAttunement)
		)
		if options.SizeGate then
			if size then
				size = options.SizeGate(id, tier, size, discovered)
			end
		elseif SizeConfig.enabled() then
			-- Live rule (Dec 8 hybrid gate): set tiers need the whole set, later tiers the relic
			-- itself; the find that completes the Commons is the first Huge.
			local ids = idsByTier[tier] or {}
			size = SizeConfig.gate(size, tier, id, discovered, ids, hugeTiers[tier] == true)
			if not discovered[id] and tier == "Common" then
				discovered[id] = true
				if SizeConfig.allowed("Common", id, discovered, ids) then
					size = size or "Huge"
				end
				discovered[id] = nil
			end
			if size then
				hugeTiers[tier] = true
			end
		end
		local mut = rollMutation(tier)
		if mut then
			mutN += 1
		end
		if size == "Huge" then
			hugeN += 1
		elseif size == "Titanic" then
			titanicN += 1
		end

		local isNew = not discovered[id]
		local tierIdx = TIER_I[tier] or 0
		local valuableHit = false
		if isNew then
			discovered[id] = true
			unique += 1
			uniqueByTier[tier] = (uniqueByTier[tier] or 0) + 1
			if tierIdx <= (TIER_I[CodexConfig.EssentialMaxTier] or 2) then
				essentialUnique += 1
			end
			if not firstTier[tier] then
				firstTier[tier] = sec / 60
				valuableHit = true
				moment(sec, "First", tierIdx)
			end
			if tierIdx >= RARE_I then
				valuableHit = true
			end
			moment(sec, "New", tierIdx)
		end
		if size == "Huge" or size == "Titanic" then
			valuableHit = true
		end
		local vkey = `{id}|{mut or "-"}|{size or "Normal"}`
		if not variantKeys[vkey] then
			variantKeys[vkey] = true
			if mut or (size and size ~= "Normal") then
				valuableHit = true
				-- First time this relic shows up in this size (or with this mutation).
				moment(sec, if size == "Huge" or size == "Titanic" then size else "Variant", tierIdx)
			end
		end
		if valuableHit then
			valuable += 1
			if lastValuableSec > 0 then
				valuableGaps += (sec - lastValuableSec)
			end
			lastValuableSec = sec
		end

		local kept
		if afk and not autoEquip then
			-- AFK: only empty slots and stacks fill by themselves; a better find waits for Equip Best.
			kept = false
			for i = 1, slots do
				if not pedRelic[i] or (pedRelic[i] == id and pedMut[i] == mut and pedSize[i] == size) then
					kept = tryEquip(id, mut, size, sec)
					break
				end
			end
			if not kept and #pendingEquip < 60 then
				local weak = math.huge
				for i = 1, slots do
					weak = math.min(weak, pedestalRate(i))
				end
				if relicRate(id, mut, size) > weak * 1.15 then
					table.insert(pendingEquip, { id, mut, size, isNew })
					kept = true -- held in the inventory, decided on return
				end
			end
		else
			kept = tryEquip(id, mut, size, sec)
		end
		-- Duplicates that don't reach a pedestal get sold (Sell All / auto-sell).
		if not isNew and not kept then
			local sell = relicRate(id, mut, size) * (ECO.SellSeconds or 30)
			local merch = 1 + SkillConfig.sellBonus(skills.SpiritMerchant)
			ce += sell * merch
			ceBySource.Sell += sell * merch
		end
		bountyEvent("Sealed", tier, size, sec)
	end

	doRolls = function(count: number, sec: number, hunt: boolean?)
		for _ = 1, count do
			oneRoll(sec, hunt)
		end
	end

	-- Hunt state (Hunt cohort only).
	local signals = Config.Signals.StartCount
	local signalRegen = 0.0
	local tripCaptures = 0
	local huntSec = 0.0
	local nextOfferingHunt = Config.WildFinds.Offering.FirstAfter
	local function isHunting(sec: number): boolean
		if not hunts or sec < 120 or afk then
			return false
		end
		return (sec % 1800) < 1800 * huntShare
	end
	local spiritKeys = Config.Spirits.Order
	local spiritWeights = Config.Spirits.SpawnWeights[2].Weights

	local function capture(sec: number)
		captures += 1
		signals -= 1
		tripCaptures += 1
		local kind = pickWeighted(spiritKeys, spiritWeights, rng)
		local streak = math.min(Config.HuntStreak.Max, 1 + Config.Spirits.StreakGain * (tripCaptures - 1))
		local mult = math.min(Config.Hunt.MaxBonusMultiplier, streak)
		local bonus = math.min(Config.Spirits.MaxBonusRolls, math.floor(Config.Spirits.Types[kind].Bonus * mult + 0.5))
		-- About one capture in six is near a lightning strike.
		if rng() < 1 / 6 then
			local strike = Config.WildFinds.Strike
			lightningLeft = math.min(strike.LuckMaxSeconds, lightningLeft + strike.LuckSeconds)
		end
		doRolls(bonus, sec, true)
		bountyEvent("Captured", nil, nil, sec)
	end

	local function openOffering(sec: number)
		local o = Config.Offerings
		local tierWeights, tierIds = {}, {}
		for _, t in o.Tiers do
			table.insert(tierIds, t.Id)
			tierWeights[t.Id] = t.Weight
		end
		local tier = pickWeighted(tierIds, tierWeights, rng)
		local rewards = o.Rewards[tier]
		local keys, weights = {}, {}
		for i, r in rewards do
			keys[i] = tostring(i)
			weights[tostring(i)] = r.Weight
		end
		local reward = rewards[tonumber(pickWeighted(keys, weights, rng)) :: number]
		if reward.CE then
			local lo, hi = reward.CE[1], reward.CE[2]
			payMinutes("Offerings", lo + (hi - lo) * rng(), o.MinCE)
		end
		if reward.Rolls then
			doRolls(math.floor(reward.Rolls[1] + (reward.Rolls[2] - reward.Rolls[1]) * rng()), sec)
		end
		if reward.Potion then
			addPotion(reward.Potion[math.clamp(math.floor(rng() * #reward.Potion) + 1, 1, #reward.Potion)])
		end
		addPotions(reward.Bundle)
	end

	if options.Group ~= false then
		addPotions(Config.Group.Reward)
	end

	local luckStart = fullLuck()
	local pStart = pRarePlus(luckStart)
	local incomeStart = 0

	local sec = 0.0
	local nextScan = 0.0
	local nextShop = 2.0
	local nextCapture = math.huge
	local nextSnap = if snapEvery > 0 then 0 else math.huge
	local day = 1
	local dayStart = 0.0
	local giftIndex = 1
	newDay(day)

	-- Schedule runs (NextSession): session end, AFK start and the per-minute check.
	local sessionEnd = math.huge
	local afkAt = math.huge
	local nextMinute = math.huge

	local function boardCount(size: string): number
		local n = 0
		for i = 1, slots do
			if pedRelic[i] and pedSize[i] == size then
				n += 1
			end
		end
		return n
	end
	local function boardTop(): number
		local top = 0
		for i = 1, slots do
			local relic = pedRelic[i] and RelicConfig.ById[pedRelic[i] :: string]
			if relic then
				top = math.max(top, TIER_I[relic.Tier] or 0)
			end
		end
		return top
	end
	local function pedLevelMin(): number
		local low = math.huge
		for i = 1, slots do
			low = math.min(low, pedLevels[i])
		end
		return low
	end

	local function liveState(): LiveState
		return {
			PlaySec = sec,
			CalSec = calSec,
			Session = sessionN,
			SessionStart = sessionStart,
			SessionStartIncome = sessionStartIncome,
			Rebirths = rebirths,
			Unique = unique,
			Income = incomePerSec(),
			CE = ce,
			RebirthCost = Rebirth.cost(REBIRTH_SETTINGS, rebirths),
			Luck = fullLuck(),
			LastingLuck = lastingLuck(),
			ShopEmpty = shopIsEmpty(),
			Slots = slots,
			Moments = moments,
			BoardHuge = boardCount("Huge"),
			BoardTitanic = boardCount("Titanic"),
			BoardTop = boardTop(),
			PedLevelMin = pedLevelMin(),
			Skills = skills,
			PedLevels = pedLevels,
		}
	end

	-- Equip Best on return from AFK: best held finds first; held duplicates that miss get sold.
	local function equipPending(at: number)
		if #pendingEquip == 0 then
			return
		end
		table.sort(pendingEquip, function(a, b)
			return relicRate(a[1], a[2], a[3]) > relicRate(b[1], b[2], b[3])
		end)
		for _, held in pendingEquip do
			if not tryEquip(held[1], held[2], held[3], at) and not held[4] then
				local sell = relicRate(held[1], held[2], held[3]) * (ECO.SellSeconds or 30)
				local merch = 1 + SkillConfig.sellBonus(skills.SpiritMerchant)
				ce += sell * merch
				ceBySource.Sell += sell * merch
			end
		end
		table.clear(pendingEquip)
	end

	local function startSession(at: number, gap: number, len: number, afkShare: number)
		if sessionN > 0 and gap >= Config.Offline.MinSeconds then
			local away = math.min(gap, SkillConfig.offlineCapSeconds(skills.SpiritReservoir or 0))
			local offline = incomePerSec(false) * Config.Offline.Rate * away
			ce += offline
			ceBySource.Offline += offline
		end
		local dayBefore = math.floor(calSec / 86400)
		calSec += gap
		local dayNow = math.floor(calSec / 86400)
		if sessionN > 0 and dayNow > dayBefore then
			-- A new UTC day: gifts start over (they count daily playtime), fresh bounties.
			day += dayNow - dayBefore
			dayStart = at
			giftIndex = 1
			newDay(day)
		end
		sessionN += 1
		signals = Config.Signals.StartCount
		tripCaptures = 0
		afk = false
		sessionStart = at
		sessionStartIncome = incomePerSec()
		sessionEnd = at + len
		afkAt = if afkShare > 0 then at + len * (1 - afkShare) else math.huge
		nextMinute = at + 60
		equipPending(at)
	end

	if nextSession then
		local gap, len, afkShare = nextSession(liveState())
		assert(gap, "NextSession must return the first session")
		startSession(0, gap, len :: number, afkShare :: number)
	end

	while sec < duration do
		local hunting = isHunting(sec)
		if hunting and nextCapture == math.huge then
			nextCapture = sec + 25
		elseif not hunting and nextCapture ~= math.huge then
			nextCapture = math.huge
			tripCaptures = 0
		end
		local gift = Config.PlaytimeGifts[giftIndex]
		local nextGift = if gift then dayStart + gift.Minutes * 60 else math.huge
		local nextDay = if nextSession then math.huge else dayStart + sessionSec
		local nextEvent = math.min(duration, nextScan, nextShop, nextCapture, nextGift, nextDay, nextSnap)
		if nextSession then
			nextEvent = math.min(nextEvent, sessionEnd, afkAt, nextMinute)
		end
		for _, left in buffs do
			if left > 0 then
				nextEvent = math.min(nextEvent, sec + left)
			end
		end
		if lightningLeft > 0 then
			nextEvent = math.min(nextEvent, sec + lightningLeft)
		end
		local dt = nextEvent - sec
		if dt > 0 then
			local inc = incomePerSec()
			ce += inc * dt
			ceBySource.Pedestal += inc * dt
			IncomeWindow.add(rewardWindow, dt, incomePerSec(false))
			for effect, left in buffs do
				local now = left - dt
				buffs[effect] = if now > 1e-6 then now else 0
			end
			lightningLeft = if lightningLeft - dt > 1e-6 then lightningLeft - dt else 0
			if shopEmptyAt then
				shopEmptySec += dt
			end
			if signals < Config.Signals.MaxCount then
				signalRegen += dt
				while signalRegen >= Config.Signals.RegenSeconds and signals < Config.Signals.MaxCount do
					signalRegen -= Config.Signals.RegenSeconds
					signals += 1
				end
			else
				signalRegen = 0
			end
			if hunting then
				huntSec += dt
			end
			sec = nextEvent
		end
		if sec >= duration then
			break
		end
		if not passActive and sec >= passAtSec then
			passActive = true
		end

		if nextSession then
			if sec + 1e-9 >= afkAt then
				afk = true
				afkAt = math.huge
			end
			if sec + 1e-9 >= nextMinute then
				nextMinute = sec + 60
				if onMinute and not afk and not onMinute(liveState()) then
					sessionEnd = sec
				end
			end
			if sec + 1e-9 >= sessionEnd then
				local gap, len, afkShare = nextSession(liveState())
				if not gap then
					duration = sec
					break
				end
				startSession(sec, gap, len :: number, afkShare :: number)
			end
		end

		if sec + 1e-9 >= nextSnap then
			table.insert(snapshots, {
				Min = sec / 60,
				Luck = fullLuck(),
				Income = incomePerSec(),
				CE = ce,
				Rebirths = rebirths,
				Unique = unique,
				CoreLuck = skills.CoreLuck,
				Sources = table.clone(ceBySource),
			})
			nextSnap = #snapshots * snapEvery
		end

		if sec + 1e-9 >= nextDay and nextDay < duration - 1e-6 then
			-- Away until the next day: offline pay (capped), then fresh gifts, dailies and signals.
			local offline = incomePerSec(false)
				* Config.Offline.Rate
				* SkillConfig.offlineCapSeconds(skills.SpiritReservoir or 0)
			ce += offline
			ceBySource.Offline += offline
			day += 1
			dayStart = sec
			giftIndex = 1
			signals = Config.Signals.StartCount
			newDay(day)
		end

		if gift and sec + 1e-9 >= nextGift then
			moment(sec, "Gift", 0)
			if gift.CEMinutes then
				payMinutes("Gifts", gift.CEMinutes, Config.Bounties.MinCE)
			end
			addPotions(gift.Potions)
			giftIndex += 1
		end

		if sec + 1e-9 >= nextShop then
			if not afk and not (skipShop > 0 and rng() < skipShop) then
				shopTick(sec)
			end
			-- imperfect: opens shop every ~8s of play, not every frame
			nextShop = sec + (if shopEvery then shopEvery * (0.5 + rng()) else 8)
			if shopIsEmpty() then
				shopEmptyAt = shopEmptyAt or sec / 60
			end
		end

		if sec + 1e-9 >= nextCapture then
			if signals >= 1 then
				capture(sec)
				nextCapture = sec + 25
			else
				nextCapture = sec + math.max(1, Config.Signals.RegenSeconds - signalRegen)
			end
			if huntSec >= nextOfferingHunt then
				openOffering(sec)
				local every = Config.WildFinds.Offering.Every
				nextOfferingHunt = huntSec + every[1] + (every[2] - every[1]) * rng()
			end
		end

		if sec + 1e-9 >= nextScan then
			oneRoll(sec)
			nextScan = sec + scanInterval()
		end
	end

	if nextSession then
		minutes = duration / 60
	end

	-- Flush remaining income to end
	if sec < duration then
		local inc = incomePerSec()
		ce += inc * (duration - sec)
		ceBySource.Pedestal += inc * (duration - sec)
	end

	if snapEvery > 0 then
		table.insert(snapshots, {
			Min = minutes,
			Luck = fullLuck(),
			Income = incomePerSec(),
			CE = ce,
			Rebirths = rebirths,
			Unique = unique,
			CoreLuck = skills.CoreLuck,
			Sources = table.clone(ceBySource),
		})
	end

	local luckEnd = fullLuck()
	local incomeEnd = incomePerSec()
	if incomeStart <= 0 then
		incomeStart = math.max(incomeEnd * 0.01, 1e-6)
	end

	local pedMin, pedSum = 50, 0
	for i = 1, slots do
		pedMin = math.min(pedMin, pedLevels[i])
		pedSum += pedLevels[i]
	end

	local rCost = Rebirth.cost(REBIRTH_SETTINGS, rebirths)
	local shopLeft = false
	for _, node in SkillConfig.Nodes do
		local c = skillCost(node.Id, skills[node.Id] or 0)
		if c and c <= ce then
			shopLeft = true
			break
		end
	end
	local deadEnd = (not shopLeft)
		and ce < rCost * 0.05
		and incomeEnd > 0
		and (rCost / incomeEnd) > 20 * 3600 -- >20h to rebirth at current rate while broke

	local variantCount = 0
	for _ in variantKeys do
		variantCount += 1
	end

	local goals = {}
	if rebirths < 1 then
		table.insert(goals, "first Rebirth")
	else
		table.insert(goals, `Rebirth {rebirths + 1}`)
	end
	local missingRare = 0
	for _, relic in RelicConfig.Relics do
		if (TIER_I[relic.Tier] or 0) >= RARE_I and not discovered[relic.Id] then
			missingRare += 1
		end
	end
	if missingRare > 0 then
		table.insert(goals, `{missingRare} Rare+ Index`)
	end
	if unique < #RelicConfig.Relics then
		table.insert(goals, `{#RelicConfig.Relics - unique} Index left`)
	end

	local gaps = {}
	local last = 0
	for _, t in purchaseTimes do
		table.insert(gaps, (t - last) / 60)
		last = t
	end
	table.insert(gaps, (duration - last) / 60)
	local maxGap = 0
	for _, g in gaps do
		maxGap = math.max(maxGap, g)
	end

	return {
		Minutes = minutes,
		Seed = options.Seed,
		Unique = unique,
		UniqueByTier = uniqueByTier,
		ValuableDiscoveries = valuable,
		AvgValuableGapMin = if valuable > 1 then (valuableGaps / (valuable - 1)) / 60 else minutes,
		EquipUpgrades = equipUps,
		AvgEquipGapMin = if equipUps > 1 then (equipGaps / (equipUps - 1)) / 60 else minutes,
		IncomeStart = incomeStart,
		IncomeEnd = incomeEnd,
		LuckStart = luckStart,
		LuckEnd = luckEnd,
		PRarePlusStart = pStart,
		PRarePlusEnd = pRarePlus(luckEnd),
		CoreLuckEnd = skills.CoreLuck,
		ScanRankEnd = skills.ScanSpeed,
		EnergyEnd = skills.EnergyConduction,
		SlotsEnd = slots,
		PedMinLevel = pedMin,
		PedAvgLevel = pedSum / math.max(1, slots),
		CE = ce,
		Rebirths = rebirths,
		MinToFirstRebirth = minToR1,
		RebirthTimes = rebirthTimes,
		RebirthPathOk = minToR1 ~= nil or (incomeEnd > 0 and (rCost / incomeEnd) < 12 * 3600),
		DeadEnd = deadEnd,
		Huge = hugeN,
		Titanic = titanicN,
		Mutations = mutN,
		VariantUniques = variantCount,
		CodexFrac = unique / math.max(1, #RelicConfig.Relics),
		GoalsLeft = table.concat(goals, "; "),
		Evidence = "SIMULATION",
		Cohort = cohort,
		CEBySource = ceBySource,
		FirstTierMin = firstTier,
		PurchaseGaps = gaps,
		MaxPurchaseGapMin = maxGap,
		ShopEmptyMin = shopEmptyAt,
		ShopEmptyTotalMin = shopEmptySec / 60,
		CoreLuckCapMin = clCapAt,
		TreeDoneMin = treeDoneAt,
		Rolls = rolls,
		Captures = captures,
		Snapshots = snapshots,
		SpendByStage = spendByStage,
		Moments = if nextSession then moments else nil,
		Sessions = if nextSession then sessionN else nil,
		CalSec = if nextSession then calSec else nil,
		SlotTimes = slotTimes,
	}
end

function CoreLoop.aggregate(results: { Result }): Result
	local n = #results
	local function avg(key: string): number
		local s = 0
		for _, r in results do
			s += (r :: any)[key] or 0
		end
		return s / n
	end
	local r1Count = 0
	local r1Sum = 0
	local dead = 0
	local pathOk = 0
	for _, r in results do
		if r.MinToFirstRebirth then
			r1Count += 1
			r1Sum += r.MinToFirstRebirth
		end
		if r.DeadEnd then
			dead += 1
		end
		if r.RebirthPathOk then
			pathOk += 1
		end
	end
	local sample = results[1]
	return {
		Minutes = sample.Minutes,
		Seed = 0,
		Unique = avg("Unique"),
		UniqueByTier = sample.UniqueByTier,
		ValuableDiscoveries = avg("ValuableDiscoveries"),
		AvgValuableGapMin = avg("AvgValuableGapMin"),
		EquipUpgrades = avg("EquipUpgrades"),
		AvgEquipGapMin = avg("AvgEquipGapMin"),
		IncomeStart = avg("IncomeStart"),
		IncomeEnd = avg("IncomeEnd"),
		LuckStart = avg("LuckStart"),
		LuckEnd = avg("LuckEnd"),
		PRarePlusStart = avg("PRarePlusStart"),
		PRarePlusEnd = avg("PRarePlusEnd"),
		CoreLuckEnd = avg("CoreLuckEnd"),
		ScanRankEnd = avg("ScanRankEnd"),
		EnergyEnd = avg("EnergyEnd"),
		SlotsEnd = avg("SlotsEnd"),
		PedMinLevel = avg("PedMinLevel"),
		PedAvgLevel = avg("PedAvgLevel"),
		CE = avg("CE"),
		Rebirths = avg("Rebirths"),
		RebirthTimes = {},
		MinToFirstRebirth = if r1Count > 0 then r1Sum / r1Count else nil,
		RebirthPathOk = pathOk / n >= 0.5,
		DeadEnd = dead / n >= 0.5,
		Huge = avg("Huge"),
		Titanic = avg("Titanic"),
		Mutations = avg("Mutations"),
		VariantUniques = avg("VariantUniques"),
		CodexFrac = avg("CodexFrac"),
		GoalsLeft = sample.GoalsLeft,
		Evidence = "SIMULATION",
	}
end

return CoreLoop
