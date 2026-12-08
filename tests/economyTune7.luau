-- Economy step 7 tuner (Dec 8 2026, docs/economy/STEP7_DEC8.md): fits Rebirth prices and the
-- prices of Rebirth-gated skill ranks to a calendar curve for a REGULAR player (1 h a day as 3 x
-- 20 min, one offline payout per session), so the middle of the game is upgrades, not waiting.
--   Rebirth n: scaled each round by (stage CE earned by the target time) / (stage CE earned by
--              the actual median time), damped.
--   Ranks opened at Rebirth g are bought during stage g+1 and cost a share of that stage's CE
--   (by the target times): Core Luck 15% (split 1.35^(j-1) over its new ranks), Energy
--   Conduction 7% / 13% for its two mid-game ranks and 15% for each late one, Huge Attunement
--   8%, Titanic Attunement 8%. Ranks opening after the last fitted Rebirth grow x CostGrowth.
-- Prints Luau to paste into Config.Rebirth.Costs, SkillConfig.CoreLuckCosts and RankCosts.
-- Run: lune run tests/economyTune7 [rounds=6] [seeds=8]
-- Evidence: SIMULATION only.

local process = require("@lune/process")

local BalanceTrials = require("../src/shared/BalanceTrials")
local Config = require("../src/shared/Config")
local SkillConfig = require("../src/shared/SkillConfig")
local CoreLoop = require("./lib/coreLoopSim")

local ROUNDS = tonumber(process.args[1]) or 6
local SEEDS = tonumber(process.args[2]) or 8
local FIT = 25 -- Rebirths fitted; later ones follow Config.Rebirth.CostGrowth
local SNAP = 5

-- Target play hours of Rebirth n for the regular (1 h a day, so hours ~ days).
local TARGET_H = {
	0.25, 0.55, 1.4, 2.1, 3, 4, 5.4, 7, 8.3, 9.6,
	11, 12.5, 14, 16, 18, 20.5, 23, 25.5, 28, 30,
	38, 48, 60, 90, 125,
}
local TARGETS = {}
for n, h in TARGET_H do
	TARGETS[n] = h * 60
end
local HORIZON = TARGETS[FIT] * 1.15

local SHARES = {
	CoreLuck = 0.15,
	HugeAttunement = 0.08,
	TitanicAttunement = 0.08,
}
local ENERGY_SHARES = { 0.07, 0.13 }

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

-- Regular schedule: 3 x 20 min, 6 h apart, then the next morning.
local function regular(state: CoreLoop.LiveState): ...number
	local session = state.Session
	if session == 0 then
		return 8 * 3600, 20 * 60, 0
	end
	if session % 3 ~= 0 then
		return 6 * 3600 - 20 * 60, 20 * 60, 0
	end
	return 24 * 3600 - 2 * 6 * 3600 - 20 * 60, 20 * 60, 0
end

local costs = table.clone(Config.Rebirth.Costs :: { number })
local caps = SkillConfig.CoreLuckCaps

-- Gated ranks per node: rank -> Rebirth gate (only gates >= the first one we price).
local function gatedRanks(nodeId: string, minGate: number): { { number } }
	local node = SkillConfig.ById[nodeId]
	local list = {}
	for rank, gate in node.RankRebirths or {} do
		if gate >= minGate then
			table.insert(list, { rank, gate })
		end
	end
	table.sort(list, function(a, b)
		return a[1] < b[1]
	end)
	return list
end
local PRICED = {
	EnergyConduction = gatedRanks("EnergyConduction", 5),
	HugeAttunement = gatedRanks("HugeAttunement", 3),
	TitanicAttunement = gatedRanks("TitanicAttunement", 5),
}

-- Start any unpriced gated rank at 10% of the Rebirth after its gate.
for nodeId, list in PRICED do
	local node = SkillConfig.ById[nodeId]
	node.RankCosts = node.RankCosts or {}
	for _, entry in list do
		local rc = node.RankCosts :: any
		rc[entry[1]] = rc[entry[1]] or 0.1 * (costs[entry[2] + 1] or costs[#costs])
	end
end

for round = 1, ROUNDS do
	for n, c in costs do
		Config.Rebirth.Costs[n] = c
	end
	local runs = {}
	for s = 1, SEEDS do
		table.insert(
			runs,
			CoreLoop.run({
				Minutes = HORIZON,
				Seed = 9000 + s * 53,
				Cohort = "Scan",
				SnapshotEvery = SNAP,
				NextSession = regular,
			})
		)
	end

	local function medianEarned(minute: number): number
		local list = {}
		for _, r in runs do
			table.insert(list, earnedAt(r.Snapshots :: any, minute))
		end
		return pct(list, 0.5)
	end
	local function stage(n: number): number
		return medianEarned(TARGETS[n] or TARGETS[FIT]) - medianEarned(TARGETS[n - 1] or 0)
	end
	local actual = {}
	for n = 1, FIT do
		local list = {}
		for _, r in runs do
			table.insert(list, r.RebirthTimes[n] or math.huge)
		end
		actual[n] = pct(list, 0.5)
	end

	local line = {}
	for n = 1, FIT do
		table.insert(
			line,
			string.format(
				"R%d %s/%s",
				n,
				if actual[n] == math.huge then "-" else string.format("%.1f", actual[n] / 60),
				tostring(TARGET_H[n])
			)
		)
	end
	print(`round {round}: ` .. table.concat(line, "  "))

	-- Rebirth prices.
	local newCosts = {}
	for n = 1, FIT do
		local wantStage = stage(n)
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
	for n = 2, FIT do
		newCosts[n] = math.clamp(newCosts[n], newCosts[n - 1] * 1.25, newCosts[n - 1] * (if n == 2 then 400 else 20))
	end
	newCosts[1] = 5e5
	newCosts[2] = 1.5e8 -- pinned (Dec 8): a dearer Rebirth 2 was where most early quits happened
	for n = FIT + 1, #costs do
		newCosts[n] = newCosts[n - 1] * Config.Rebirth.CostGrowth
	end
	costs = newCosts

	-- Gated skill ranks: a share of the stage they open in.
	for nodeId, list in PRICED do
		local node = SkillConfig.ById[nodeId]
		local byGate: { [number]: { number } } = {}
		for _, entry in list do
			byGate[entry[2]] = byGate[entry[2]] or {}
			table.insert(byGate[entry[2]], entry[1])
		end
		local prev = 0
		local ranks = {}
		for _, entry in list do
			table.insert(ranks, entry[1])
		end
		for _, rank in ranks do
			local gate = list[table.find(ranks, rank) :: number][2]
			local group = byGate[gate]
			local j = table.find(group, rank) :: number
			local share = if nodeId == "EnergyConduction"
				then (if gate >= 15 then 0.15 else ENERGY_SHARES[j] or 0.1)
				else SHARES[nodeId]
			local want
			if gate + 1 > FIT then
				-- Past the fitted Rebirths: follow the late Rebirth price growth.
				want = prev * Config.Rebirth.CostGrowth
			else
				want = share * stage(gate + 1)
				local old = (node.RankCosts :: any)[rank]
				if old then
					want = old ^ 0.4 * want ^ 0.6
				end
			end
			want = math.max(want, prev * 1.1)
			;(node.RankCosts :: any)[rank] = want
			prev = want
		end
	end

	-- Core Luck ranks opened at Rebirth n-1.
	local luckCosts: { [number]: number } = {}
	local prevCost = SkillConfig.cost(SkillConfig.ById.CoreLuck, 17, BalanceTrials.coreLuckCostOverride(), 0) or 0
	for n = 2, #caps do
		local from, to = caps[n - 1] + 1, caps[n]
		if to >= from then
			local budget = SHARES.CoreLuck * stage(n)
			local weights, sum = {}, 0
			for j = 1, to - from + 1 do
				weights[j] = 1.35 ^ (j - 1)
				sum += weights[j]
			end
			for j = 1, to - from + 1 do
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
	local scale = 10 ^ (math.floor(math.log10(x)) - 1)
	return string.format("%.4g", math.floor(x / scale + 0.5) * scale)
end

local function rows(values: { string }, perLine: number, indent: string): string
	local out = {}
	for i = 1, #values, perLine do
		table.insert(out, indent .. table.concat(values, ", ", i, math.min(#values, i + perLine - 1)) .. ",")
	end
	return table.concat(out, "\n")
end

print("\n-- Config.Rebirth.Costs")
local out = {}
for n = 1, #costs do
	table.insert(out, sig(costs[n]))
end
print("Costs = {\n" .. rows(out, 8, "\t") .. "\n},")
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
print("SkillConfig.CoreLuckCosts = {\n" .. rows(parts, 6, "\t") .. "\n}")
for nodeId, list in PRICED do
	local node = SkillConfig.ById[nodeId]
	local p = {}
	for _, entry in list do
		table.insert(p, `[{entry[1]}] = {sig((node.RankCosts :: any)[entry[1]])}`)
	end
	print(`\n-- {nodeId} RankCosts\nRankCosts = \{\n` .. rows(p, 5, "\t") .. "\n},")
end
