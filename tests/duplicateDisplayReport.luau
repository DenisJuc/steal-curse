-- How often Equip Best fills the pedestals with copies of the same relic, and what each variety
-- rule would cost in income. Research for Denis's Dec 5 note ("2 Jotaro's Caps and 2 Benihimes on
-- 4 pedestals, same aura twice"). Run from the repo root: lune run tests/duplicateDisplayReport
--
-- Model: roll N times at a fixed luck (live Ladder odds, mutations at rank 0), keep everything
-- (the default auto-sell rules keep all), then fill P pedestals with the highest-income relics,
-- like Economy.equipBest. Pedestal level multipliers are left out: they scale every plan alike.

local RelicConfig = require("../src/shared/RelicConfig")
local RollMath = require("../src/shared/RollMath")
local relicIncome = require("./lib/relicIncome")
local rules = require("./lib/rules")

local SEEDS = 300
-- Rough stand-ins for early, mid and late first-run play (rolls made so far, full luck).
local STAGES = {
	{ Name = "early", Rolls = 150, Luck = 2 },
	{ Name = "mid", Rolls = 600, Luck = 6 },
	{ Name = "late", Rolls = 2000, Luck = 20 },
}
local PEDESTALS = { 4, 6, 8 }

local nameOf = {}
for _, relic in RelicConfig.Relics do
	nameOf[relic.Id] = relic.Name
end

type Item = { Id: string, Mutation: string?, Income: number }

-- `protect`: duplicate protection. A roll that lands on a relic you already own `c` copies of is
-- re-drawn inside the same tier (by weight) with chance 1 - protect^c (nil = off, today's game).
local byTier: { [string]: { any } } = {}
for _, relic in RelicConfig.Relics do
	byTier[relic.Tier] = byTier[relic.Tier] or {}
	table.insert(byTier[relic.Tier], relic)
end
local function drawInTier(tier: string, nextNumber: () -> number): any
	local list = byTier[tier]
	local total = 0
	for _, relic in list do
		total += relic.Weight
	end
	local pick = nextNumber() * total
	for _, relic in list do
		pick -= relic.Weight
		if pick <= 0 then
			return relic
		end
	end
	return list[#list]
end

local function rollInventory(seed: number, rolls: number, luck: number, protect: number?): { Item }
	-- Park-Miller generator, like tests/lib/economySim (Lune has no Random).
	local state = (seed * 7919 + 12345) % 2147483647
	local function nextNumber(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	local ctx = RollMath.contextFor(rules, { FullLuck = luck })
	local items = {}
	local copiesOwned: { [string]: number } = {}
	for _ = 1, rolls do
		local relic, mutation = RollMath.roll(ctx, nextNumber)
		if protect then
			local owned = copiesOwned[relic.Id] or 0
			if owned > 0 and nextNumber() > protect ^ owned then
				relic = drawInTier(relic.Tier, nextNumber)
			end
		end
		copiesOwned[relic.Id] = (copiesOwned[relic.Id] or 0) + 1
		table.insert(items, { Id = relic.Id, Mutation = mutation, Income = relicIncome.of(relic.Id, mutation) })
	end
	table.sort(items, function(a, b)
		return a.Income > b.Income
	end)
	return items
end

-- Today's rule: the top P by income, copies allowed.
local function best(items: { Item }, slots: number): { Item }
	return table.move(items, 1, math.min(slots, #items), 1, {})
end

-- Option A: one copy of each relic on display (a mutated copy counts as the same relic).
local function uniqueIds(items: { Item }, slots: number): { Item }
	local plan, seen = {}, {}
	for _, item in items do
		if #plan >= slots then
			break
		end
		if not seen[item.Id] then
			seen[item.Id] = true
			table.insert(plan, item)
		end
	end
	return plan
end

-- Option B: one copy of each relic + mutation identity (a Golden Cap may sit next to a plain one).
local function uniqueIdentity(items: { Item }, slots: number): { Item }
	local plan, seen = {}, {}
	for _, item in items do
		if #plan >= slots then
			break
		end
		local key = `{item.Id}|{item.Mutation or ""}`
		if not seen[key] then
			seen[key] = true
			table.insert(plan, item)
		end
	end
	return plan
end

-- Option C: Equip Best prefers a new relic when it earns at least `share` of the copy it replaces.
local function preferVariety(items: { Item }, slots: number, share: number): { Item }
	local plan = best(items, slots)
	local used = {}
	for _, item in plan do
		used[item] = true
	end
	-- Walk the plan from the weakest slot; swap a repeat for the best unused new relic in range.
	for index = #plan, 1, -1 do
		local item = plan[index]
		local copies = 0
		for _, other in plan do
			if other.Id == item.Id then
				copies += 1
			end
		end
		if copies > 1 then
			for _, candidate in items do
				if not used[candidate] and candidate.Income >= item.Income * share then
					local fresh = true
					for _, other in plan do
						if other.Id == candidate.Id then
							fresh = false
							break
						end
					end
					if fresh then
						used[item] = nil
						used[candidate] = true
						plan[index] = candidate
						break
					end
				elseif candidate.Income < item.Income * share then
					break
				end
			end
		end
	end
	return plan
end

-- Option D: each extra copy of a relic on display earns half (the plan maximizes that income).
local function penaltyIncome(plan: { Item }): number
	local copies, total = {}, 0
	local sorted = table.clone(plan)
	table.sort(sorted, function(a, b)
		return a.Income > b.Income
	end)
	for _, item in sorted do
		copies[item.Id] = (copies[item.Id] or 0) + 1
		total += if copies[item.Id] == 1 then item.Income else item.Income * 0.5
	end
	return total
end
local function penaltyPlan(items: { Item }, slots: number): { Item }
	-- Greedy is exact here: an item's value only drops with its own earlier copies.
	local plan, copies = {}, {}
	local pool = table.clone(items)
	while #plan < slots and #pool > 0 do
		local bestIndex, bestValue = 1, -1
		for index, item in pool do
			local value = if (copies[item.Id] or 0) == 0 then item.Income else item.Income * 0.5
			if value > bestValue then
				bestIndex, bestValue = index, value
			end
		end
		local item = table.remove(pool, bestIndex) :: Item
		copies[item.Id] = (copies[item.Id] or 0) + 1
		table.insert(plan, item)
	end
	return plan
end

local function income(plan: { Item }): number
	local total = 0
	for _, item in plan do
		total += item.Income
	end
	return total
end

local function distinct(plan: { Item }): number
	local seen, count = {}, 0
	for _, item in plan do
		if not seen[item.Id] then
			seen[item.Id] = true
			count += 1
		end
	end
	return count
end

print("Equip Best and duplicates (" .. SEEDS .. " seeds per row; income as % of today's Equip Best)\n")
for _, stage in STAGES do
	for _, slots in PEDESTALS do
		local anyDup, distinctSum = 0, 0
		local share = { A = 0, B = 0, C = 0, D = 0 }
		local distinctC = 0
		local repeats: { [string]: number } = {}
		for seed = 1, SEEDS do
			local items = rollInventory(seed * 7919 + slots, stage.Rolls, stage.Luck)
			local plan = best(items, slots)
			local base = income(plan)
			local d = distinct(plan)
			distinctSum += d
			if d < #plan then
				anyDup += 1
				local counted = {}
				for _, item in plan do
					counted[item.Id] = (counted[item.Id] or 0) + 1
				end
				for id, n in counted do
					if n > 1 then
						repeats[id] = (repeats[id] or 0) + 1
					end
				end
			end
			share.A += income(uniqueIds(items, slots)) / base
			share.B += income(uniqueIdentity(items, slots)) / base
			local c = preferVariety(items, slots, 0.8)
			share.C += income(c) / base
			distinctC += distinct(c)
			share.D += penaltyIncome(penaltyPlan(items, slots)) / base
		end
		local top = {}
		for id, n in repeats do
			table.insert(top, { Id = id, N = n })
		end
		table.sort(top, function(a, b)
			return a.N > b.N
		end)
		local names = {}
		for index = 1, math.min(3, #top) do
			table.insert(names, `{nameOf[top[index].Id]} {math.floor(top[index].N / SEEDS * 100 + 0.5)}%`)
		end
		print(
			string.format(
				"%-5s %4d rolls luck x%-3d %d pedestals | a repeat on display: %3d%% | distinct %.1f/%d | A one-per-relic %5.1f%% | B one-per-relic+mutation %5.1f%% | C prefer new >=80%% %5.1f%% (distinct %.1f) | D half pay per extra copy %5.1f%% | most repeated: %s",
				stage.Name,
				stage.Rolls,
				stage.Luck,
				slots,
				math.floor(anyDup / SEEDS * 100 + 0.5),
				distinctSum / SEEDS,
				slots,
				share.A / SEEDS * 100,
				share.B / SEEDS * 100,
				share.C / SEEDS * 100,
				distinctC / SEEDS,
				share.D / SEEDS * 100,
				table.concat(names, ", ")
			)
		)
	end
end

-- Options that keep Equip Best honest (it still picks the most income) and add no variety bonus
-- (Denis, Dec 5): copies stack on one pedestal, and duplicate protection on rolls.

-- Stacking: up to `stack` copies of one relic (same mutation) share a pedestal, shown once with a
-- count; each extra copy earns `share` of its income. Equip Best = the true best plan: rank each
-- relic by what its pedestal would earn (best copy + stacked extras) and take the top P.
local function stackPlan(items: { Item }, slots: number, stack: number, share: number): (number, number)
	local groups: { [string]: { number } } = {}
	local ids: { [string]: string } = {}
	for _, item in items do
		local key = `{item.Id}|{item.Mutation or ""}`
		groups[key] = groups[key] or {}
		ids[key] = item.Id
		table.insert(groups[key], item.Income)
	end
	local values = {}
	for key, incomes in groups do
		table.sort(incomes, function(a, b)
			return a > b
		end)
		local value = incomes[1]
		for index = 2, math.min(stack, #incomes) do
			value += incomes[index] * share
		end
		table.insert(values, { Key = key, Value = value })
	end
	table.sort(values, function(a, b)
		return a.Value > b.Value
	end)
	local total, seen, distinctIds = 0, {}, 0
	for index = 1, math.min(slots, #values) do
		total += values[index].Value
		local id = ids[values[index].Key]
		if not seen[id] then
			seen[id] = true
			distinctIds += 1
		end
	end
	return total, distinctIds
end

print("Honest options (Equip Best still maximizes income, no variety bonus); income as % of today")
for _, stage in STAGES do
	for _, slots in PEDESTALS do
		local base, distinctToday = 0, 0
		local s3full, s3half, s3quarter, s3tenth, d3 = 0, 0, 0, 0, 0
		local prot, dProt, protStack, dProtStack = 0, 0, 0, 0
		for seed = 1, SEEDS do
			local inventorySeed = seed * 7919 + slots
			local items = rollInventory(inventorySeed, stage.Rolls, stage.Luck)
			local today = income(best(items, slots))
			base += today
			distinctToday += distinct(best(items, slots))
			local full, dFull = stackPlan(items, slots, 3, 1)
			s3full += full / today
			d3 += dFull
			s3half += (stackPlan(items, slots, 3, 0.5)) / today
			s3quarter += (stackPlan(items, slots, 3, 0.25)) / today
			s3tenth += (stackPlan(items, slots, 3, 0.1)) / today
			local protected = rollInventory(inventorySeed, stage.Rolls, stage.Luck, 0.5)
			local plan = best(protected, slots)
			prot += income(plan) / today
			dProt += distinct(plan)
			local ps, dps = stackPlan(protected, slots, 3, 0.5)
			protStack += ps / today
			dProtStack += dps
		end
		print(
			string.format(
				"%-5s %d ped | today distinct %.1f | STACK x3 pay 100%% %5.1f%% 50%% %5.1f%% 25%% %5.1f%% 10%% %5.1f%% (distinct %.1f) | DUPE PROTECTION %5.1f%% (distinct %.1f) | BOTH (half pay) %5.1f%% (distinct %.1f)",
				stage.Name,
				slots,
				distinctToday / SEEDS,
				s3full / SEEDS * 100,
				s3half / SEEDS * 100,
				s3quarter / SEEDS * 100,
				s3tenth / SEEDS * 100,
				d3 / SEEDS,
				prot / SEEDS * 100,
				dProt / SEEDS,
				protStack / SEEDS * 100,
				dProtStack / SEEDS
			)
		)
	end
end
