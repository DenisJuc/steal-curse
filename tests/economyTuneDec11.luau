-- Dec 11 sink tuner (Denis's all-passes playtest, docs/playtest/DENIS_PLAYTEST_DEC11.md): prices
-- the skill ranks newly gated behind Rebirths 1-7 (Energy Conduction 13-20, the rest of Sanctuary,
-- Binding Arts) so each costs a share of the CE a REGULAR player (1 h a day as 3 x 20 min, F2P,
-- scans only) earns in the stage it opens in, like tests/economyTune7 does for later ranks.
-- Rebirth 3-12 prices are refitted (as in economyTune7) so the regular still reaches each Rebirth
-- on the step-7 calendar: CE the new sinks take comes off the Rebirth price. Rebirths 1-2 stay
-- pinned; later ones keep their price (only kept above Rebirth 12 x 1.25). Prints the RankCosts
-- and Config.Rebirth.Costs.
-- Run: lune run tests/economyTuneDec11 [rounds=4] [seeds=8]
-- Evidence: SIMULATION only.

local process = require("@lune/process")

local Config = require("../src/shared/Config")
local SkillConfig = require("../src/shared/SkillConfig")
local CoreLoop = require("./lib/coreLoopSim")

local ROUNDS = tonumber(process.args[1]) or 4
local SEEDS = tonumber(process.args[2]) or 8
local SNAP = 5

-- Same calendar as tests/economyTune7 (play hours of Rebirth n for the regular).
local TARGET_H = { 0.25, 0.55, 1.4, 2.1, 3, 4, 5.4, 7, 8.3, 9.6, 11, 12.5, 14 }
local FIT = 12
local TARGETS = {}
for n, h in TARGET_H do
	TARGETS[n] = h * 60
end
local HORIZON = TARGETS[FIT + 1] * 1.1
local costs = table.clone(Config.Rebirth.Costs :: { number })
local startCosts = table.clone(costs)

-- Share of the opening stage's CE per rank.
local SHARE = {
	EnergyConduction = 0.05,
	PedestalMastery = 0.03,
	SpiritMerchant = 0.015,
	SpiritReservoir = 0.03,
	Kindred = 0.015,
	SpiritSight = 0.02,
	BindingEfficiency = 0.02,
	ResonantHarvest = 0.02,
	SwiftStep = 0.015,
}
local MAX_GATE = { EnergyConduction = 4 }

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

-- Ranks to price: { node, rank, gate }, gates 1..(MAX_GATE or 7).
local PRICED = {}
for nodeId in SHARE do
	local node = SkillConfig.ById[nodeId]
	local list = {}
	for rank, gate in node.RankRebirths or {} do
		if gate >= 1 and gate <= (MAX_GATE[nodeId] or 7) then
			table.insert(list, { rank, gate })
		end
	end
	table.sort(list, function(a, b)
		return a[1] < b[1]
	end)
	PRICED[nodeId] = list
	node.RankCosts = node.RankCosts or {}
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
		return medianEarned(TARGETS[n]) - medianEarned(TARGETS[n - 1] or 0)
	end
	local line = {}
	local actual = {}
	for n = 1, FIT do
		local list = {}
		for _, r in runs do
			table.insert(list, r.RebirthTimes[n] or math.huge)
		end
		actual[n] = pct(list, 0.5)
	end
	for n = 1, FIT do
		local list = {}
		for _, r in runs do
			table.insert(list, r.RebirthTimes[n] or math.huge)
		end
		local a = pct(list, 0.5)
		table.insert(line, string.format("R%d %s/%s", n, if a == math.huge then "-" else string.format("%.2f", a / 60), tostring(TARGET_H[n])))
	end
	print(`round {round}: ` .. table.concat(line, "  "))

	-- Rebirth prices (economyTune7's rule), Rebirths 3..FIT.
	for n = 3, FIT do
		local ratio
		if actual[n] == math.huge then
			ratio = 0.4
		else
			local prevActual = if actual[n - 1] ~= math.huge then actual[n - 1] else TARGETS[n - 1]
			local gotStage = medianEarned(actual[n]) - medianEarned(prevActual)
			ratio = if gotStage > 0 then stage(n) / gotStage else 1
		end
		costs[n] = costs[n] * math.clamp(ratio, 0.25, 4) ^ 0.6
		costs[n] = math.max(costs[n], costs[n - 1] * 1.25)
	end
	for n = FIT + 1, #costs do
		costs[n] = math.max(startCosts[n], costs[n - 1] * 1.25)
	end

	for nodeId, list in PRICED do
		local node = SkillConfig.ById[nodeId]
		local prev = 0
		for _, entry in list do
			local rank, gate = entry[1], entry[2]
			-- The formula price of the rank below, so a gated rank never undercuts it.
			local below = if rank > 1 and not (node.RankCosts :: any)[rank - 1]
				then SkillConfig.cost(node, rank - 2, nil, 0) or 0
				else 0
			local want = SHARE[nodeId] * stage(gate + 1)
			local old = (node.RankCosts :: any)[rank]
			if old then
				want = old ^ 0.4 * want ^ 0.6
			end
			want = math.max(want, prev * 1.1, below * 1.5)
			;(node.RankCosts :: any)[rank] = want
			prev = want
		end
	end
end

local function sig(x: number): string
	local scale = 10 ^ (math.floor(math.log10(x)) - 1)
	return string.format("%.4g", math.floor(x / scale + 0.5) * scale)
end
for nodeId, list in PRICED do
	local node = SkillConfig.ById[nodeId]
	local p = {}
	for _, entry in list do
		table.insert(p, `[{entry[1]}] = {sig((node.RankCosts :: any)[entry[1]])}`)
	end
	print(`@{nodeId} ` .. table.concat(p, ", "))
end

local out = {}
for n = 1, #costs do
	table.insert(out, sig(costs[n]))
end
print("@Rebirth " .. table.concat(out, ", "))
