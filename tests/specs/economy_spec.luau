-- Shrine economy formulas (GDD 6): pedestal costs and multipliers, income, selling, offline pay,
-- the Equip Best assignment, and the pacing targets of the progression sim (tests/lib/economySim).

local Config = require("../../src/shared/Config")
local Economy = require("../../src/shared/Economy")
local expect = require("../lib/expect")
local EconomySim = require("../lib/economySim")

local settings = Config.Economy

-- The sim is deterministic per seed; three seeds cover a lucky, a typical and a slow start.
local SEEDS = { 1, 2, 3 }
local simResults: { [number]: EconomySim.Result } = {}
local function sim(seed: number): EconomySim.Result
	if not simResults[seed] then
		simResults[seed] = EconomySim.run({ Seed = seed, Hours = 2 })
	end
	return simResults[seed]
end

local function snapshotAt(result: EconomySim.Result, minute: number): EconomySim.Snapshot
	for _, snapshot in result.Snapshots do
		if snapshot.Minute == minute then
			return snapshot
		end
	end
	error(`no snapshot at {minute} min`)
end

return {
	{
		Name = "pedestal upgrades: whole-CE costs follow the level segments, later slots cost more",
		Run = function()
			-- Factor of the step from `level` to `level + 1` (the segment holding `level`).
			local function segment(level: number)
				local found = settings.LevelSegments[1]
				for _, seg in settings.LevelSegments do
					if level >= seg.From then
						found = seg
					end
				end
				return found
			end
			expect.equal(Economy.upgradeCost(settings, 1), settings.FirstUpgradeCost, "level 1 -> 2")
			for level = 2, settings.PedestalMaxLevel - 1 do
				local cost = Economy.upgradeCost(settings, level)
				local previous = Economy.upgradeCost(settings, level - 1)
				local growth = segment(level - 1).Cost
				expect.equal(cost, math.floor(cost), `level {level} cost is whole`)
				expect.truthy(cost > previous, `level {level} costs more`)
				expect.near(cost / previous, growth, 0.05, `level {level} growth`)
			end
			-- Dec 11: the levels Rebirths 1-4 open (31-54) cost a real part of each stage (was x1.28 a
			-- level to 42, so they took seconds), landing back near the step-7 price by level 56.
			local to30 = Economy.upgradeCostRange(settings, 1, 31)
			local mid = Economy.upgradeCostRange(settings, 31, 43)
			expect.truthy(to30 > 1e5 and to30 < 1e6, `pedestal 1 to level 30 costs {to30}`)
			expect.truthy(mid > 300 * to30, `levels 31-42 cost over 300x the first 30 ({mid})`)
			local at56 = Economy.upgradeCost(settings, 56)
			expect.truthy(at56 > 1.2e10 and at56 < 1.8e10, `level 56 stays near step 7's 1.56e10 ({at56})`)
			for slot = 2, 6 do
				expect.near(
					Economy.upgradeCost(settings, 10, slot) / Economy.upgradeCost(settings, 10, slot - 1),
					settings.SlotCostGrowth,
					0.01,
					`slot {slot} costs SlotCostGrowth x slot {slot - 1}`
				)
			end
		end,
	},
	{
		Name = "level cap rises with Rebirths (+6 to R4, +3 to R15, then +2); slots 5 and 6 wait for Rebirths 1 and 3",
		Run = function()
			expect.equal(Economy.maxLevel(settings, 0), 30, "cap 30 at the start")
			expect.equal(Economy.maxLevel(settings, 4), 54, "cap 54 at Rebirth 4 (+6 a Rebirth)")
			expect.equal(Economy.maxLevel(settings, 5), 57, "cap 57 at Rebirth 5 (+3 a Rebirth)")
			expect.equal(Economy.maxLevel(settings, 15), 87, "cap 87 at Rebirth 15")
			expect.equal(Economy.maxLevel(settings, 16), 89, "cap 89 at Rebirth 16 (+2 a Rebirth)")
			expect.equal(Economy.maxLevel(settings, 35), settings.PedestalMaxLevel, "hard cap at Rebirth 35")
			expect.equal(Economy.maxLevel(settings, 60), settings.PedestalMaxLevel, "never past the hard cap")
			expect.equal(Economy.slotRebirths(settings, 4), 0, "slot 4 any time")
			expect.equal(Economy.slotRebirths(settings, 5), 1, "slot 5 at Rebirth 1")
			expect.equal(Economy.slotRebirths(settings, 6), 3, "slot 6 at Rebirth 3")
			local levels = Economy.maxAffordableUpgrades(settings, 25, math.huge, 1, Economy.maxLevel(settings, 0))
			expect.equal(levels, 5, "max buy stops at the cap")
			local ten = Economy.bulkUpgrades(settings, 28, 10, 1, 30)
			expect.equal(ten, 2, "x10 stops at the cap")
		end,
	},
	{
		Name = "pedestal multiplier is x1 at level 1, then each level's segment income growth",
		Run = function()
			expect.equal(Economy.pedestalMultiplier(settings, 1), 1, "level 1")
			for level = 2, settings.PedestalMaxLevel do
				local growth = settings.LevelSegments[1].Income
				for _, seg in settings.LevelSegments do
					if level - 1 >= seg.From then
						growth = seg.Income
					end
				end
				expect.near(
					Economy.pedestalMultiplier(settings, level) / Economy.pedestalMultiplier(settings, level - 1),
					growth,
					1e-9,
					`level {level}`
				)
			end
			local at50 = Economy.pedestalMultiplier(settings, 50)
			expect.truthy(at50 > 50 and at50 < 200, `level 50 is about x100 (got x{at50})`)
		end,
	},
	{
		Name = "x10 buy costs exactly the ten normal level prices and stops at max level",
		Run = function()
			local levels, cost = Economy.bulkUpgrades(settings, 3, 10)
			expect.equal(levels, 10, "ten levels")
			expect.equal(cost, Economy.upgradeCostRange(settings, 3, 13), "same as ten single buys")
			local top = settings.PedestalMaxLevel
			levels, cost = Economy.bulkUpgrades(settings, top - 4, 10)
			expect.equal(levels, 4, "only the levels left")
			expect.equal(cost, Economy.upgradeCostRange(settings, top - 4, top), "cost of the levels left")
			levels, cost = Economy.bulkUpgrades(settings, top, 10)
			expect.equal(levels, 0, "already max")
			expect.equal(cost, 0, "nothing to pay")
		end,
	},
	{
		Name = "max-buy checks every intermediate cost",
		Run = function()
			local first, second = Economy.upgradeCost(settings, 1), Economy.upgradeCost(settings, 2)
			local levels, cost = Economy.maxAffordableUpgrades(settings, 1, first + second - 1)
			expect.equal(levels, 1, "one CE short of two levels")
			expect.equal(cost, first, "one level cost")
			levels, cost = Economy.maxAffordableUpgrades(settings, 1, first + second)
			expect.equal(levels, 2, "exact budget buys two")
			expect.equal(cost, first + second, "two levels cost")
			levels, cost = Economy.maxAffordableUpgrades(settings, 1, 1e30)
			expect.equal(levels, settings.PedestalMaxLevel - 1, "huge budget stops at max level")
			expect.equal(cost, Economy.upgradeCostRange(settings, 1, settings.PedestalMaxLevel), "full cost")
			levels = Economy.maxAffordableUpgrades(settings, settings.PedestalMaxLevel, 1e30)
			expect.equal(levels, 0, "already max")
			levels = Economy.maxAffordableUpgrades(settings, 3, 0)
			expect.equal(levels, 0, "no CE")
		end,
	},
	{
		Name = "only slots 4-6 cost anything, each much more than the last",
		Run = function()
			for slot = 1, Config.Plots.StartingPedestals do
				expect.equal(settings.SlotPrices[slot], nil, `slot {slot} is free`)
			end
			expect.equal(Config.Plots.MaxPedestals, 6, "six pedestals max")
			for slot = Config.Plots.StartingPedestals + 2, Config.Plots.MaxPedestals do
				expect.truthy(settings.SlotPrices[slot] >= 10 * settings.SlotPrices[slot - 1], `slot {slot} price jump`)
			end
		end,
	},
	{
		Name = "income: relic x mutation x pedestal, summed, then one global multiplier",
		Run = function()
			expect.equal(Economy.relicIncome(42, 1), 42, "plain")
			expect.equal(Economy.relicIncome(42, 3), 126, "mutated")
			local contributions = {
				Economy.relicIncome(100, 2) * Economy.pedestalMultiplier(settings, 1),
				Economy.relicIncome(5, 1) * Economy.pedestalMultiplier(settings, 1),
			}
			expect.near(Economy.totalIncome(contributions, 1), 205, 1e-9, "no global bonus")
			expect.near(Economy.totalIncome(contributions, 1.2), 246, 1e-9, "+20% global")
			expect.equal(Economy.totalIncome({}, 2), 0, "nothing displayed")
		end,
	},
	{
		Name = "selling pays SellSeconds of the relic's income and keeps fractions",
		Run = function()
			expect.equal(settings.SellSeconds, 30, "30 seconds")
			expect.near(Economy.sellValue(settings, 5.1, 0), 153, 1e-9, "Common at 5.1/s")
			expect.near(Economy.sellValue(settings, 0.05, 0), 1.5, 1e-12, "fractions kept")
			expect.near(Economy.sellValue(settings, 100, 0.5), 4500, 1e-9, "+50% merchant")
		end,
	},
	{
		Name = "offline pays 15% of the per-second snapshot, capped at 2 hours, nothing under a minute",
		Run = function()
			local offline = Config.Offline
			expect.near(Economy.offlineEarnings(offline, 30, 3600), 0.15 * 30 * 3600, 1e-9, "1 hour")
			expect.near(Economy.offlineEarnings(offline, 30, 36000), 0.15 * 30 * 7200, 1e-9, "10 hours capped")
			expect.equal(Economy.offlineEarnings(offline, 30, 59), 0, "under a minute")
			expect.equal(Economy.offlineEarnings(offline, 30, -500), 0, "clock went backwards")
			expect.equal(Economy.offlineEarnings(offline, 0, 3600), 0, "nothing displayed")
		end,
	},
	{
		Name = "Equip Best puts the best relics on the highest pedestals and skips locked ones",
		Run = function()
			local slots = {
				{ Locked = false, Multiplier = 1 },
				{ Locked = true, Multiplier = 2 },
				{ Locked = false, Multiplier = 1.5 },
				{ Locked = false, Multiplier = 1 },
			}
			local candidates = {
				{ Key = 1, Income = 10 },
				{ Key = 2, Income = 600 },
				{ Key = 3, Income = 75 },
				{ Key = 4, Income = 200 },
			}
			local plan = Economy.equipBest(slots, candidates)
			expect.equal(plan[2], nil, "locked slot untouched")
			expect.equal(plan[3], 2, "best relic on the highest unlocked multiplier")
			expect.equal(plan[1], 4, "second best on the next slot (lower index wins ties)")
			expect.equal(plan[4], 3, "third best on the last slot")

			local few = Economy.equipBest(slots, { { Key = 9, Income = 5 } })
			expect.equal(few[3], 9, "a single relic goes on the best slot")
			expect.equal(few[1], nil, "other unlocked slots stay empty")

			local tie = Economy.equipBest({ { Locked = false, Multiplier = 1 } }, {
				{ Key = 1, Income = 10 },
				{ Key = 2, Income = 10, Shown = true },
			})
			expect.equal(tie[1], 2, "on equal income the already-equipped copy stays")

			-- The Golden Pedestal (Prefer) wins a tie with a bought pedestal at the same level.
			local golden = Economy.equipBest({
				{ Locked = false, Multiplier = 3.45 },
				{ Locked = false, Multiplier = 2.9 },
				{ Locked = false, Multiplier = 3.45, Prefer = true },
			}, { { Key = 1, Income = 10 }, { Key = 2, Income = 300 }, { Key = 3, Income = 50 } })
			expect.equal(golden[3], 2, "best relic on the Golden Pedestal")
			expect.equal(golden[1], 3, "second best on the tied bought pedestal")
		end,
	},
	{
		Name = "Equip Best stacks copies on one pedestal and still picks the most income",
		Run = function()
			local rule = { Max = 3, Share = 0.2 }
			local slots = {
				{ Locked = false, Multiplier = 2 },
				{ Locked = false, Multiplier = 1 },
				{ Locked = false, Multiplier = 1 },
			}
			-- Three copies of a 100 relic, two of an 80 relic, one 30 relic.
			local candidates = {
				{ Key = 1, Income = 100, Group = "Cap|" },
				{ Key = 2, Income = 100, Group = "Cap|" },
				{ Key = 3, Income = 100, Group = "Cap|" },
				{ Key = 4, Income = 80, Group = "Blade|" },
				{ Key = 5, Income = 80, Group = "Blade|" },
				{ Key = 6, Income = 30, Group = "Fruit|" },
			}
			local plan, stacks = Economy.equipBest(slots, candidates, rule)
			expect.equal(plan[1], 1, "the best relic on the best pedestal")
			expect.equal(#stacks[1], 2, "both other copies stack on it")
			expect.equal(plan[2], 4, "the next relic takes the next pedestal")
			expect.equal(stacks[2][1], 5, "its copy stacks")
			expect.equal(plan[3], 6, "a third different relic fills the last pedestal")
			expect.equal(#stacks[3], 0, "nothing to stack")

			local main = Economy.stackIncome(100, { 100, 100 }, 0.2)
			expect.near(main, 140, 1e-9, "main + 20% of each stacked copy")

			-- Inside a group the best copy (e.g. a Golden one rolled better) is on top.
			local mixed = Economy.equipBest({ { Locked = false, Multiplier = 1 } }, {
				{ Key = 1, Income = 100, Group = "Cap||Huge" },
				{ Key = 2, Income = 250, Group = "Cap||Huge" },
			}, rule)
			expect.equal(mixed[1], 2, "the best copy is on top")

			-- A Huge copy is its own group: it never stacks with a Normal one.
			local sized, sizedStacks = Economy.equipBest({
				{ Locked = false, Multiplier = 1 },
				{ Locked = false, Multiplier = 1 },
			}, {
				{ Key = 1, Income = 100, Group = "Cap||" },
				{ Key = 2, Income = 250, Group = "Cap||Huge" },
			}, rule)
			expect.equal(sized[1], 2, "the Huge Cap takes the best pedestal")
			expect.equal(sized[2], 1, "the Normal Cap takes its own pedestal")
			expect.equal(#sizedStacks[1], 0, "nothing stacked on the Huge copy")

			-- Without a rule (or Group) every copy is its own relic, as before.
			local flat = Economy.equipBest(slots, candidates)
			expect.equal(flat[2], 2, "copies fill separate pedestals without stacking")
		end,
	},
	{
		Name = "pacing helper only makes strictly positive swaps and never touches locked slots",
		Run = function()
			local slots = {
				{ Locked = false, Income = 75, Multiplier = 1 },
				{ Locked = true, Income = 0, Multiplier = 2 },
				{ Locked = false, Income = 0, Multiplier = 1 },
			}
			local slot, gain = Economy.bestDisplaySlot(slots, 25)
			expect.equal(slot, 3, "fills the empty unlocked slot, not the locked one")
			expect.equal(gain, 25, "gain")

			slots[3].Income = 25
			expect.equal(Economy.bestDisplaySlot(slots, 25), nil, "equal income is not an improvement")
			expect.equal(Economy.bestDisplaySlot(slots, 10), nil, "worse relic is never displayed")

			local upgraded = {
				{ Locked = false, Income = 0, Multiplier = 1 },
				{ Locked = false, Income = 10, Multiplier = 2 },
			}
			slot = Economy.bestDisplaySlot(upgraded, 200)
			expect.equal(slot, 2, "prefers the higher-level pedestal when that raises CE/sec more")

			local allLocked = { { Locked = true, Income = 0, Multiplier = 1 } }
			expect.equal(Economy.bestDisplaySlot(allLocked, 1e9), nil, "locked slots are never replaced")
		end,
	},
	{
		-- 2026-11-09: with the cheap first Rebirth (500K) this sim saves for it before buying slot 4,
		-- so slot 4 can slip past 10 minutes.
		Name = "pacing: luck stays modest early and pedestal 4 comes within a few minutes",
		Run = function()
			expect.truthy(EconomySim.allPriced(), "every relic has an income")
			for _, seed in SEEDS do
				local result = sim(seed)
				local five = snapshotAt(result, 5)
				expect.truthy(five.Luck <= 20, `seed {seed}: luck x{five.Luck} at 5 min`)
				local slot4 = result.SlotBoughtAt[4]
				-- Slot 4 costs 5K since Dec 7 (was 2.5K).
				expect.truthy(slot4 ~= nil and slot4 <= 15 * 60, `seed {seed}: pedestal 4 at {(slot4 or 0) / 60} min`)
			end
		end,
	},
	{
		-- Sanity check only. Pacing targets live in tests/economyBaseline (core-loop sim, cohorts, p10-p90);
		-- this older sim keeps the first Rebirth at 500K (5-30 min) and CE growing.
		Name = "pacing: millions by 20 min, first Rebirth in 5-30 min, billions by 2 h",
		Run = function()
			for _, seed in SEEDS do
				local result = sim(seed)
				local twenty = snapshotAt(result, 20)
				expect.truthy(twenty.LifetimeCE >= 1e6, `seed {seed}: {twenty.LifetimeCE} CE by 20 min`)
				local first = result.FirstRebirthAt
				expect.truthy(first ~= nil, `seed {seed}: no Rebirth in 2 hours`)
				expect.truthy(
					(first :: number) >= 5 * 60 and (first :: number) <= 30 * 60,
					`seed {seed}: first Rebirth at {(first :: number) / 60} min`
				)
				expect.truthy(snapshotAt(result, 120).LifetimeCE >= 1e9, `seed {seed}: billions by 2 h`)
			end
		end,
	},
	{
		Name = "safeCE keeps huge, infinite and NaN balances finite",
		Run = function()
			expect.equal(Economy.safeCE(1234.5), 1234.5)
			expect.equal(Economy.safeCE(tonumber("5e555")), Economy.MaxCE)
			expect.equal(Economy.safeCE(-math.huge), 0)
			expect.equal(Economy.safeCE(0 / 0), 0)
			expect.equal(Economy.safeCE(0 / 0, 77), 77)
			expect.equal(Economy.safeCE("lots"), 0)
			expect.truthy(Economy.safeCE(math.huge) + 1e300 < math.huge, "capped value still has room to add")
		end,
	},
	{
		Name = "pacing: selling is a drip, far below pedestal income",
		Run = function()
			for _, seed in SEEDS do
				local result = sim(seed)
				expect.truthy(result.SoldCE < 0.05 * result.PedestalCE, `seed {seed}: sold {result.SoldCE}`)
			end
		end,
	},
	{
		Name = "size x mutation overlap: each alone pays in full, Titanic Abyssal is x28.5",
		Run = function()
			expect.equal(Economy.variantMultiplier(1, 1), 1, "plain")
			expect.equal(Economy.variantMultiplier(15, 1), 15, "Titanic alone")
			expect.equal(Economy.variantMultiplier(1, 4), 4, "Abyssal alone")
			expect.near(Economy.variantMultiplier(15, 4), 28.5, 1e-9, "Titanic Abyssal")
			expect.near(Economy.variantMultiplier(5, 1.5), 6.0, 1e-9, "Huge Golden")
			expect.truthy(Economy.variantMultiplier(15, 4) < 15 * 4, "less than the old product")
		end,
	},
}
