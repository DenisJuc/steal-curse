-- Pure shrine economy formulas (GDD 6). Settings are passed in (Config.Economy / Config.Offline),
-- so Lune tests and simulations use exactly the same math as the server. Income is per second.

local Economy = {}

export type EconomySettings = {
	IncomeScale: number,
	IncomeExponent: number,
	SlotPrices: { [number]: number },
	PedestalMaxLevel: number,
	LevelGrowth: number,
	FirstUpgradeCost: number,
	UpgradeCostGrowth: number,
	SellSeconds: number,
	-- Dec 7 economy step 3 (all optional; without them the old flat curve applies):
	-- Rebirths a slot needs before it can be bought.
	SlotRebirths: { [number]: number }?,
	-- Pedestal k's levels cost SlotCostGrowth^(k-1) times pedestal 1's.
	SlotCostGrowth: number?,
	-- From SoftLevel up, income grows LateLevelGrowth per level and cost UpgradeCostLateGrowth.
	SoftLevel: number?,
	LateLevelGrowth: number?,
	UpgradeCostLateGrowth: number?,
	-- Level cap = LevelCapBase + LevelCapPerRebirth x Rebirths, at most PedestalMaxLevel.
	LevelCapBase: number?,
	LevelCapPerRebirth: number?,
	-- Dec 8 economy step 7 (optional, override the two above):
	-- Level curve in segments, sorted by From: levels From.. grow income by Income and cost by
	-- Cost per level, until the next segment.
	LevelSegments: { { From: number, Cost: number, Income: number } }?,
	-- Cap growth per Rebirth in segments: Step levels per Rebirth up to Rebirth UpTo, in order.
	LevelCapSteps: { { UpTo: number, Step: number } }?,
}

-- Product of `field` over the level steps 1 -> 2 ... (level-1) -> level of the segment curve.
local function segmentProduct(segments: { { From: number, Cost: number, Income: number } }, level: number, field: string): number
	local product = 1
	for i, seg in segments do
		local nextFrom = if segments[i + 1] then segments[i + 1].From else math.huge
		-- Steps that land on levels seg.From+1 .. min(nextFrom, level) use this segment's factor
		-- (the step from L to L+1 is priced by the segment holding L).
		local first = math.max(seg.From, 1)
		local last = math.min(nextFrom, level) - 1
		if last >= first then
			product *= (seg :: any)[field] ^ (last - first + 1)
		end
	end
	return product
end

export type OfflineSettings = {
	Rate: number,
	CapSeconds: number,
	MinSeconds: number,
}

-- Rounds to 2 significant figures below 10 and 3 from 10 up (5.1, 13.7, 42.6, 167, 1.67K...), so
-- incomes read cleanly while neighbours in a tier stay different.
local function roundIncome(value: number): number
	if value <= 0 then
		return 0
	end
	local digits = if value < 10 then 2 else 3
	local scale = 10 ^ (math.floor(math.log10(value)) - digits + 1)
	return math.floor(value / scale + 0.5) * scale
end

-- Base CE/sec of a relic from its base odds (1 in `oneIn` at luck 1): rarer relics earn more, also
-- inside a tier. `bonus` is an optional per-relic factor (RelicConfig IncomeBonus).
function Economy.relicBaseIncome(settings: EconomySettings, oneIn: number, bonus: number?): number
	if oneIn ~= oneIn or oneIn <= 0 or oneIn == math.huge then
		return 0
	end
	return roundIncome(settings.IncomeScale * oneIn ^ settings.IncomeExponent * (bonus or 1))
end

-- CE/sec of one relic before its pedestal and global multipliers.
function Economy.relicIncome(baseIncome: number, mutationMultiplier: number): number
	return baseIncome * mutationMultiplier
end

-- Combined multiplier of a size (S) and a mutation (M). Each alone pays in full; together they
-- overlap: 1 + (S-1) + (M-1) + 0.25(S-1)(M-1), so a Titanic Abyssal is x28.5, not x60
-- (Dec 6 decision 4).
function Economy.variantMultiplier(sizeMult: number, mutationMult: number): number
	local s, m = sizeMult - 1, mutationMult - 1
	return 1 + s + m + 0.25 * s * m
end

-- Level 1 -> x1; every level multiplies by LevelGrowth (LateLevelGrowth from SoftLevel up).
function Economy.pedestalMultiplier(settings: EconomySettings, level: number): number
	if settings.LevelSegments then
		return segmentProduct(settings.LevelSegments, level, "Income")
	end
	local soft = settings.SoftLevel
	if soft and settings.LateLevelGrowth and level > soft then
		return settings.LevelGrowth ^ (soft - 1) * settings.LateLevelGrowth ^ (level - soft)
	end
	return settings.LevelGrowth ^ (level - 1)
end

-- Highest level a pedestal can reach after `rebirths` Rebirths.
function Economy.maxLevel(settings: EconomySettings, rebirths: number?): number
	if not settings.LevelCapBase then
		return settings.PedestalMaxLevel
	end
	if settings.LevelCapSteps then
		local cap, done = settings.LevelCapBase, 0
		local have = math.max(0, math.floor(rebirths or 0))
		for _, step in settings.LevelCapSteps do
			local n = math.min(have, step.UpTo) - done
			if n <= 0 then
				break
			end
			cap += n * step.Step
			done += n
		end
		return math.min(settings.PedestalMaxLevel, cap)
	end
	local cap = settings.LevelCapBase + (settings.LevelCapPerRebirth or 0) * math.max(0, rebirths or 0)
	return math.min(settings.PedestalMaxLevel, cap)
end

-- Rebirths needed before pedestal slot `slot` can be bought (0 = any time).
function Economy.slotRebirths(settings: EconomySettings, slot: number): number
	return if settings.SlotRebirths then settings.SlotRebirths[slot] or 0 else 0
end

-- CE to go from `level` to `level + 1` on pedestal `slot` (1 when omitted).
function Economy.upgradeCost(settings: EconomySettings, level: number, slot: number?): number
	local soft = settings.SoftLevel
	local cost = settings.FirstUpgradeCost * (settings.SlotCostGrowth or 1) ^ math.max(0, (slot or 1) - 1)
	if settings.LevelSegments then
		return math.ceil(cost * segmentProduct(settings.LevelSegments, level, "Cost") - 1e-9)
	end
	if soft and settings.UpgradeCostLateGrowth and level >= soft then
		cost *= settings.UpgradeCostGrowth ^ (soft - 1) * settings.UpgradeCostLateGrowth ^ (level - soft)
	else
		cost *= settings.UpgradeCostGrowth ^ (level - 1)
	end
	return math.ceil(cost - 1e-9)
end

-- Total CE to go from `fromLevel` up to `toLevel` on pedestal `slot`.
function Economy.upgradeCostRange(settings: EconomySettings, fromLevel: number, toLevel: number, slot: number?): number
	local total = 0
	for level = fromLevel, toLevel - 1 do
		total += Economy.upgradeCost(settings, level, slot)
	end
	return total
end

-- Up to `count` levels from `level` (stops at `cap`, default max level) and their total cost,
-- whatever the budget.
function Economy.bulkUpgrades(
	settings: EconomySettings,
	level: number,
	count: number,
	slot: number?,
	cap: number?
): (number, number)
	local levels = math.clamp(count, 0, math.max(0, (cap or settings.PedestalMaxLevel) - level))
	return levels, Economy.upgradeCostRange(settings, level, level + levels, slot)
end

-- How many levels `budget` buys from `level` (each intermediate cost is checked, stops at `cap`),
-- and the total cost.
function Economy.maxAffordableUpgrades(
	settings: EconomySettings,
	level: number,
	budget: number,
	slot: number?,
	cap: number?
): (number, number)
	local levels, cost = 0, 0
	while level + levels < (cap or settings.PedestalMaxLevel) do
		local nextCost = Economy.upgradeCost(settings, level + levels, slot)
		if cost + nextCost > budget then
			break
		end
		cost += nextCost
		levels += 1
	end
	return levels, cost
end

-- contributions = relic income x pedestal multiplier for each displayed relic.
function Economy.totalIncome(contributions: { number }, incomeMultiplier: number): number
	local sum = 0
	for _, value in contributions do
		sum += value
	end
	return sum * incomeMultiplier
end

-- Selling pays SellSeconds of the relic's own income (mutation included, pedestals not).
function Economy.sellValue(settings: EconomySettings, relicIncome: number, merchantBonus: number): number
	return settings.SellSeconds * relicIncome * (1 + merchantBonus)
end

function Economy.offlineEarnings(settings: OfflineSettings, incomePerSec: number, elapsedSeconds: number): number
	if elapsedSeconds < settings.MinSeconds or incomePerSec <= 0 then
		return 0
	end
	local paidSeconds = math.min(elapsedSeconds, settings.CapSeconds)
	return settings.Rate * incomePerSec * paidSeconds
end

export type SlotView = {
	Locked: boolean,
	-- Relic income of the currently displayed relic (0 when empty).
	Income: number,
	Multiplier: number,
}

-- The slot where `newIncome` raises CE/sec the most (the Relics menu's Equip button). Locked slots
-- are never touched. Returns nil unless the improvement is strictly positive.
function Economy.bestDisplaySlot(slots: { SlotView }, newIncome: number): (number?, number)
	local bestSlot, bestGain = nil, 0
	for index, slot in slots do
		if not slot.Locked then
			local gain = (newIncome - slot.Income) * slot.Multiplier
			if gain > bestGain then
				bestSlot, bestGain = index, gain
			end
		end
	end
	return bestSlot, bestGain
end

-- Prefer: wins ties with an equal Multiplier (the Golden Pedestal, a showpiece at the best level,
-- takes the best relic: Dec 12, Denis).
export type EquipSlot = { Locked: boolean, Multiplier: number, Prefer: boolean? }
-- Key identifies the relic (its Uid); Shown = currently on a pedestal (kept first on ties).
-- Group = the relic + mutation it is a copy of (copies stack, see StackRule); nil = its own group.
export type EquipCandidate = { Key: number, Income: number, Shown: boolean?, Group: string? }
-- Copy stacking (Dec 5): a relic shows on one pedestal only; up to Max - 1 more copies of it stack
-- on that pedestal and each earns Share of its own income.
export type StackRule = { Max: number, Share: number }

-- Income of a relic that keeps up with its owner's best one (the Starter Pack's, MutationConfig
-- MatchBest): `share` of the best other relic's income, never less than its own. No share = `own`.
function Economy.matchedIncome(own: number, bestOther: number, share: number?): number
	return if share then math.max(own, bestOther * share) else own
end

-- Relic income of a pedestal: its main relic plus `share` of every stacked copy.
function Economy.stackIncome(main: number, extras: { number }, share: number): number
	local total = main
	for _, income in extras do
		total += income * share
	end
	return total
end

local function byIncome(a: EquipCandidate, b: EquipCandidate): boolean
	if a.Income ~= b.Income then
		return a.Income > b.Income
	end
	if (a.Shown == true) ~= (b.Shown == true) then
		return a.Shown == true
	end
	return a.Key < b.Key
end

-- Equip Best: the largest total CE/sec. With `stack`, candidates are grouped by Group: each group
-- can fill one pedestal with its best copy on top and its next best copies stacked, so a group is
-- worth its stacked income; the most valuable groups go on the unlocked slots, the best on the
-- highest pedestal multiplier. Without `stack` every candidate is its own group. Locked slots are
-- skipped (their relics must not be in `candidates`). Returns [slot] = main Key for every unlocked
-- slot that gets a relic (missing slots stay empty) and [slot] = the stacked Keys, best first.
function Economy.equipBest(
	slots: { EquipSlot },
	candidates: { EquipCandidate },
	stack: StackRule?
): ({ [number]: number }, { [number]: { number } })
	local open = {}
	for index, slot in slots do
		if not slot.Locked then
			table.insert(open, index)
		end
	end
	table.sort(open, function(a, b)
		if slots[a].Multiplier ~= slots[b].Multiplier then
			return slots[a].Multiplier > slots[b].Multiplier
		end
		if (slots[a].Prefer == true) ~= (slots[b].Prefer == true) then
			return slots[a].Prefer == true
		end
		return a < b
	end)
	local groups: { [string]: { EquipCandidate } } = {}
	for _, candidate in candidates do
		local key = if stack and candidate.Group then candidate.Group else `#{candidate.Key}`
		groups[key] = groups[key] or {}
		table.insert(groups[key], candidate)
	end
	type Option = { Top: EquipCandidate, Extras: { EquipCandidate }, Value: number }
	local options: { Option } = {}
	for _, copies in groups do
		table.sort(copies, byIncome)
		local extras, extraIncomes = {}, {}
		for index = 2, if stack then math.min(stack.Max, #copies) else 1 do
			table.insert(extras, copies[index])
			table.insert(extraIncomes, copies[index].Income)
		end
		local value = Economy.stackIncome(copies[1].Income, extraIncomes, if stack then stack.Share else 0)
		table.insert(options, { Top = copies[1], Extras = extras, Value = value })
	end
	table.sort(options, function(a, b)
		if a.Value ~= b.Value then
			return a.Value > b.Value
		end
		return byIncome(a.Top, b.Top)
	end)
	local plan, stacks = {}, {}
	for rank, slot in open do
		local option = options[rank]
		if option then
			plan[slot] = option.Top.Key
			local keys = {}
			for _, extra in option.Extras do
				table.insert(keys, extra.Key)
			end
			stacks[slot] = keys
		end
	end
	return plan, stacks
end

-- Highest CE balance the game keeps. Doubles end near 1.8e308; past that a value becomes infinity,
-- which breaks every sum and display (inf - inf = NaN, shown as 0) and cannot be saved as JSON.
Economy.MaxCE = 1e300

-- A CE amount that is always a finite number in 0..MaxCE: infinity is capped, NaN and junk become
-- `fallback` (default 0).
function Economy.safeCE(value: any, fallback: number?): number
	if type(value) ~= "number" or value ~= value then
		return fallback or 0
	end
	return math.clamp(value, 0, Economy.MaxCE)
end

return Economy
