-- Economy step 3 tuner (docs/ECONOMY_PLAN_DEC6.md): fits Rebirth prices and late Core Luck rank
-- prices so the F2P scan-first cohort reaches each Rebirth near its target time. Prints Luau
-- tables to paste into Config.Rebirth.Costs and SkillConfig.CoreLuckCosts.
--   Rebirth n: scaled each round by (stage CE earned by the target time) / (stage CE earned by
--              the actual median time), damped.
--   Luck ranks unlocked at Rebirth n-1: 20% of stage n's CE (by the target times), split
--              1.35^(j-1) across the new ranks, never cheaper than the rank before.
-- Run: lune run tests/economyTune [rounds=6] [seeds=10]
-- Evidence: SIMULATION only.

local process = require("@lune/process")

local BalanceTrials = require("../src/shared/BalanceTrials")
local Config = require("../src/shared/Config")
local SkillConfig = require("../src/shared/SkillConfig")
local CoreLoop = require("./lib/coreLoopSim")

local ROUNDS = tonumber(process.args[1]) or 6
local SEEDS = tonumber(process.args[2]) or 10
local HORIZON = 1800
local SNAP = 5
local LUCK_SHARE = 0.2

-- Target minute of Rebirth n (p50, F2P scan-first).
local TARGETS = { 17, 55, 95, 135, 180 }
for n = 6, 17 do
	TARGETS[n] = 180 + 135 * (n - 5)
end
-- TARGETS[17] only prices the last luck ranks (unlocked at Rebirth 16).

local pct = CoreLoop.percentile

local function earnedAt(snaps: { CoreLoop.Snapshot }, minute: number): number
	local function total(s: CoreLoop.Snapshot): number
		local sum = 0
		for _, v in s.Sources do
			sum += v
		end
		return sum
	end
	local prev = snaps[1]
	for _, s in snaps do
		if s.Min >= minute then
			if s == prev or s.Min == prev.Min then
				return total(s)
			end
			local t = (minute - prev.Min) / (s.Min - prev.Min)
			return total(prev) + (total(s) - total(prev)) * t
		end
		prev = s
	end
	return total(snaps[#snaps])
end

local costs = table.clone(Config.Rebirth.Costs :: { number })
local caps = SkillConfig.CoreLuckCaps

for round = 1, ROUNDS do
	Config.Rebirth.Costs = costs
	local runs = {}
	for s = 1, SEEDS do
		table.insert(runs, CoreLoop.run({ Minutes = HORIZON, Seed = 9000 + s * 53, Cohort = "Scan", SnapshotEvery = SNAP }))
	end

	-- Median earned-CE curve and median Rebirth times.
	local function medianEarned(minute: number): number
		local list = {}
		for _, r in runs do
			table.insert(list, earnedAt(r.Snapshots :: any, minute))
		end
		return pct(list, 0.5)
	end
	local actual = {}
	for n = 1, 16 do
		local list = {}
		for _, r in runs do
			table.insert(list, r.RebirthTimes[n] or math.huge)
		end
		actual[n] = pct(list, 0.5)
	end

	local line = {}
	for n = 1, 16 do
		table.insert(line, string.format("R%d %s/%d", n, if actual[n] == math.huge then "-" else string.format("%.0f", actual[n]), TARGETS[n]))
	end
	print(`round {round}: ` .. table.concat(line, "  "))

	-- Rebirth prices.
	local newCosts = {}
	for n = 1, 16 do
		local wantStage = medianEarned(TARGETS[n]) - medianEarned(TARGETS[n - 1] or 0)
		local ratio
		if actual[n] == math.huge then
			ratio = 0.4
		else
			local prevActual = if n > 1 and actual[n - 1] ~= math.huge then actual[n - 1] else (TARGETS[n - 1] or 0)
			local gotStage = medianEarned(actual[n]) - medianEarned(prevActual)
			ratio = if gotStage > 0 then wantStage / gotStage else 1
		end
		ratio = math.clamp(ratio, 0.25, 4)
		newCosts[n] = costs[n] * ratio ^ 0.6
	end
	for n = 2, 16 do
		newCosts[n] = math.clamp(newCosts[n], newCosts[n - 1] * 1.3, newCosts[n - 1] * (if n == 2 then 400 else 20))
	end
	newCosts[1] = 5e5 -- first Rebirth stays 500K (step 3 target is checked, not fitted)
	costs = newCosts

	-- Late Core Luck ranks.
	local luckCosts: { [number]: number } = {}
	local prevCost = SkillConfig.cost(SkillConfig.ById.CoreLuck, 17, BalanceTrials.coreLuckCostOverride(), 0) or 0
	for n = 2, #caps do
		local from, to = caps[n - 1] + 1, caps[n]
		if to >= from then
			local stage = medianEarned(TARGETS[n]) - medianEarned(TARGETS[n - 1])
			local budget = LUCK_SHARE * stage
			local weights, sum = {}, 0
			for j = 1, to - from + 1 do
				weights[j] = 1.35 ^ (j - 1)
				sum += weights[j]
			end
			for j = 1, to - from + 1 do
				-- Damped toward the previous round, and a steady 10-60% step over the rank before.
				local want = budget * weights[j] / sum
				local old = SkillConfig.CoreLuckCosts[from + j - 1]
				if old then
					want = old ^ 0.4 * want ^ 0.6
				end
				local c = math.clamp(want, prevCost * 1.1, prevCost * 1.6)
				luckCosts[from + j - 1] = c
				prevCost = c
			end
		end
	end
	SkillConfig.CoreLuckCosts = luckCosts
end

local function sig(x: number): string
	local digits = 2
	local scale = 10 ^ (math.floor(math.log10(x)) - digits + 1)
	local v = math.floor(x / scale + 0.5) * scale
	return string.format("%.4g", v)
end

print("\n-- Config.Rebirth.Costs")
local out = {}
for n = 1, 16 do
	table.insert(out, sig(costs[n]))
end
print("Costs = { " .. table.concat(out, ", ") .. " },")
print("\n-- SkillConfig.CoreLuckCosts")
local ranks = {}
for rank in SkillConfig.CoreLuckCosts do
	table.insert(ranks, rank)
end
table.sort(ranks)
local parts = {}
for _, rank in ranks do
	table.insert(parts, `[{rank}] = {sig(SkillConfig.CoreLuckCosts[rank])}`)
end
print("SkillConfig.CoreLuckCosts = { " .. table.concat(parts, ", ") .. " }")
