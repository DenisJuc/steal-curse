-- Economy baseline (docs/ECONOMY_PLAN_DEC6.md step 1): what the LIVE balance does today, for three
-- cohorts (F2P scan-first, F2P hunter, pass owner), as p10 / p50 / p90 over seeds.
-- Prints prices, tier odds by luck, milestone times, CE by source, purchase gaps, and Denis's
-- Dec 6 playtest beside the pass cohort for calibration. Later steps compare against this.
-- Run: lune run tests/economyBaseline [seeds=30] [hours=10] [longSeeds=8]
-- Evidence: SIMULATION only.

local process = require("@lune/process")

local BalanceTrials = require("../src/shared/BalanceTrials")
local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local Format = require("../src/shared/Format")
local Rebirth = require("../src/shared/Rebirth")
local SkillConfig = require("../src/shared/SkillConfig")
local CoreLoop = require("./lib/coreLoopSim")
local SimRuntime = require("./lib/simRuntime")
local SoftCapRarity = require("./lib/softCapRarity")

local SEEDS = tonumber(process.args[1]) or 30
local HOURS = tonumber(process.args[2]) or 10
local LONG_SEEDS = tonumber(process.args[3]) or 8
local COHORTS = { "Scan", "Hunt", "Pass" }
local TIERS = { "Epic", "Legendary", "Mythic", "Celestial", "Cosmic" }
local CHECKPOINTS = { 20, 60, 180, 600, 1800 }

local timer = SimRuntime.start("economyBaseline")
local pct = CoreLoop.percentile
local n = Format.number

local function fmtMin(m: number?): string
	if not m then
		return "-"
	end
	if m < 90 then
		return string.format("%.0fm", m)
	end
	return string.format("%.1fh", m / 60)
end

-- p10/p50/p90 of a list that may miss some runs (nil = not reached): "p50 (reached k/n)".
local function spread(values: { number? }, total: number): string
	local got = {}
	for i = 1, total do
		local v = values[i]
		if v then
			table.insert(got, v)
		end
	end
	if #got == 0 then
		return string.format("%-20s 0/%d", "never", total)
	end
	local text = string.format("%s / %s / %s", fmtMin(pct(got, 0.1)), fmtMin(pct(got, 0.5)), fmtMin(pct(got, 0.9)))
	return string.format("%-20s %d/%d", text, #got, total)
end

-- Activate the live trial once so prices and odds read the shipped numbers.
BalanceTrials.AllowNonStudioActive = true
BalanceTrials.Active = "SoftCap_P5_Size"
SoftCapRarity.syncFromTrials()
SoftCapRarity.invalidateSampler()

print("=== ECONOMY BASELINE (live balance, SIMULATION) ===")
print(string.format("Seeds %d x %dh per cohort, %d x 30h; sessions of 120 min (gifts/dailies reset)\n", SEEDS, HOURS, LONG_SEEDS))

------------------------------------------------------------------ prices
print("--- PRICES (live) ---")
do
	local override = BalanceTrials.coreLuckCostOverride()
	local cl = SkillConfig.ById.CoreLuck
	local total, at18 = 0, 0
	for rank = 0, BalanceTrials.skillMaxRank("CoreLuck", 99) - 1 do
		total += SkillConfig.cost(cl, rank, override, 0) or 0
		if rank == 17 then
			at18 = total
		end
	end
	print(string.format("Core Luck: ranks 1-18 %s, 1-%d %s CE (caps %d before R1, %d after)", n(at18), BalanceTrials.skillMaxRank("CoreLuck", 99), n(total), BalanceTrials.skillMaxRank("CoreLuck", 0), BalanceTrials.skillMaxRank("CoreLuck", 99)))
	local eco = Config.Economy
	local one = Economy.upgradeCostRange(eco, 1, eco.PedestalMaxLevel)
	print(string.format("Pedestal 1->%d: %s each, all six %s; slots 4/5/6 %s / %s / %s", eco.PedestalMaxLevel, n(one), n(one * 6), n(eco.SlotPrices[4]), n(eco.SlotPrices[5]), n(eco.SlotPrices[6])))
	for _, rb in { 0, 2, 4, 7 } do
		local tree = 0
		for _, node in SkillConfig.Nodes do
			if node.Id ~= "CoreLuck" and BalanceTrials.skillNodeEnabled(node.Id) then
				for rank = 0, BalanceTrials.skillMaxRank(node.Id, rb) - 1 do
					tree += SkillConfig.cost(node, rank, nil, rb) or 0
				end
			end
		end
		print(string.format("Rest of skill tree bought fresh at R%d: %s CE", rb, n(tree)))
	end
	local rs = BalanceTrials.rebirthSettings(Config.Rebirth)
	local costs = {}
	for i = 0, 9 do
		table.insert(costs, `R{i + 1} {n(Rebirth.cost(rs, i))}`)
	end
	print("Rebirth: " .. table.concat(costs, ", "))
end

------------------------------------------------------------------ odds
print("\n--- TIER ODDS (1 roll in N) by full luck ---")
do
	local header = string.format("%-8s", "Luck")
	for _, tier in TIERS do
		header ..= string.format("%12s", tier)
	end
	print(header)
	for _, luck in { 1, 10, 100, 300, 1000, 2000, 1e4, 1e5, 1e6 } do
		local _, byTier = SoftCapRarity.probabilities(luck)
		local row = string.format("%-8s", n(luck))
		for _, tier in TIERS do
			local p = byTier[tier] or 0
			row ..= string.format("%12s", if p > 0 then n(1 / p) else "-")
		end
		print(row)
	end
end

------------------------------------------------------------------ cohorts
local function runCohort(cohort: string, seeds: number, minutes: number, friends: number?): { CoreLoop.Result }
	local rows = {}
	for s = 1, seeds do
		table.insert(
			rows,
			CoreLoop.run({
				Minutes = minutes,
				Seed = 5000 + s * 37,
				Cohort = cohort :: any,
				SnapshotEvery = 10,
				Friends = friends,
			})
		)
	end
	return rows
end

local function snapAt(r: CoreLoop.Result, minute: number): CoreLoop.Snapshot?
	for _, snap in r.Snapshots or {} do
		if math.abs(snap.Min - minute) < 1 then
			return snap
		end
	end
	return nil
end

local function report(cohort: string, rows: { CoreLoop.Result }, minutes: number)
	local total = #rows
	print(`\n=== {cohort} ({total} x {fmtMin(minutes)}) ===`)
	print("Milestone            p10 / p50 / p90      reached")
	for i = 1, 8 do
		local vals = {}
		for k, r in rows do
			vals[k] = r.RebirthTimes[i]
		end
		print(string.format("  Rebirth %-11d %s", i, spread(vals, total)))
	end
	for _, tier in TIERS do
		local vals = {}
		for k, r in rows do
			vals[k] = (r.FirstTierMin :: any)[tier]
		end
		print(string.format("  First %-13s %s", tier, spread(vals, total)))
	end
	local clVals, emptyVals, treeVals = {}, {}, {}
	for k, r in rows do
		clVals[k] = r.CoreLuckCapMin
		emptyVals[k] = r.ShopEmptyMin
		treeVals[k] = r.TreeDoneMin
	end
	print(string.format("  %-19s %s", "Core Luck capped", spread(clVals, total)))
	print(string.format("  %-19s %s", "Tree but luck done", spread(treeVals, total)))
	print(string.format("  %-19s %s", "Shop empty", spread(emptyVals, total)))

	print("At       luck p50   income/s p50   CE p50     rebirths  unique   rewards share")
	for _, minute in CHECKPOINTS do
		if minute <= minutes then
			local luck, income, ce, reb, uniq, share = {}, {}, {}, {}, {}, {}
			for _, r in rows do
				local snap = snapAt(r, minute)
				if snap then
					table.insert(luck, snap.Luck)
					table.insert(income, snap.Income)
					table.insert(ce, snap.CE)
					table.insert(reb, snap.Rebirths)
					table.insert(uniq, snap.Unique)
					local src = snap.Sources
					local all = 0
					for _, v in src do
						all += v
					end
					table.insert(share, (src.Gifts + src.Bounties + src.Offerings) / math.max(1, all))
				end
			end
			if #luck > 0 then
				print(string.format(
					"  %-6s %-10s %-14s %-10s %-9.1f %-8.0f %.0f%%",
					fmtMin(minute),
					n(pct(luck, 0.5)),
					n(pct(income, 0.5)),
					n(pct(ce, 0.5)),
					pct(reb, 0.5),
					pct(uniq, 0.5),
					pct(share, 0.5) * 100
				))
			end
		end
	end

	local sums: { [string]: number } = {}
	local grand = 0
	for _, r in rows do
		for source, v in r.CEBySource :: any do
			sums[source] = (sums[source] or 0) + v
			grand += v
		end
	end
	local parts = {}
	for _, source in { "Pedestal", "Gifts", "Bounties", "Offerings", "Offline", "Sell" } do
		table.insert(parts, string.format("%s %.1f%%", source, (sums[source] or 0) / math.max(1, grand) * 100))
	end
	print("CE by source (whole run): " .. table.concat(parts, ", "))

	local maxGaps, allGaps = {}, {}
	for _, r in rows do
		table.insert(maxGaps, r.MaxPurchaseGapMin :: number)
		for _, g in r.PurchaseGaps :: { number } do
			table.insert(allGaps, g)
		end
	end
	print(string.format(
		"Purchase gaps: p90 of all gaps %s; longest gap per run p50 %s, p90 %s (target p90 <= 30m)",
		fmtMin(pct(allGaps, 0.9)),
		fmtMin(pct(maxGaps, 0.5)),
		fmtMin(pct(maxGaps, 0.9))
	))
end

local results: { [string]: { CoreLoop.Result } } = {}
for _, cohort in COHORTS do
	results[cohort] = runCohort(cohort, SEEDS, HOURS * 60)
	report(cohort, results[cohort], HOURS * 60)
end
if LONG_SEEDS > 0 then
	for _, cohort in COHORTS do
		report(cohort, runCohort(cohort, LONG_SEEDS, 1800), 1800)
	end
end
-- Friends (economy step 4): the Scan cohort again with three friends in the server.
report("Scan + 3 friends", runCohort("Scan", SEEDS, HOURS * 60, 3), HOURS * 60)

------------------------------------------------------------------ calibration
print("\n--- CALIBRATION: Denis, Dec 6 (passes, live server, started at R2) vs Pass cohort ---")
print("Denis: R2 at 0 (luck 749, 53 found) -> R4 17m, R5 29m, R6 ~45-49m, R7 82m; CE 1.3e11 at 102m;")
print("       luck 1,539 (R4) / 1,842 (R6) / 1,957 (R7); 66/100 found, no Mythic; ~0.94 rolls/s")
do
	local fromR2 = { R4 = {}, R5 = {}, R6 = {}, R7 = {} }
	for _, r in results.Pass do
		local t = r.RebirthTimes
		if t[2] then
			for i = 4, 7 do
				if t[i] then
					table.insert((fromR2 :: any)[`R{i}`], t[i] - t[2])
				end
			end
		end
	end
	local parts = {}
	for i = 4, 7 do
		local list = (fromR2 :: any)[`R{i}`]
		table.insert(parts, string.format("R%d %s", i, if #list > 0 then fmtMin(pct(list, 0.5)) else "-"))
	end
	print("Sim Pass, minutes after its own R2 (p50): " .. table.concat(parts, ", "))
	print("Sim Pass has no friends; Denis's luck after R4 was about x1.4 above pass + potion + Codex + Showcase,")
	print("which matched 2-3 friends at the old +10% a friend (+20% with Kindred). Friends now give at most x1.15.")
end

print(SimRuntime.report(timer))
