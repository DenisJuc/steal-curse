-- Dec 11 sink study (Denis's all-passes playtest): per Rebirth stage, how much of it each upgrade
-- group has nothing left to buy, WAIT = every group but Resonance at once and no pedestal slot to
-- buy (Showcase levels are not counted), and each group's share of the CE spent. Stage lengths
-- average the seeds that reached the stage. The alarm the Rebirth-time tuners never had.
-- Run: lune run tests/sinkStudy [denis|regular] [seeds=6]. Evidence: SIMULATION only.
local process = require("@lune/process")
local BalanceTrials = require("../src/shared/BalanceTrials")
local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local SkillConfig = require("../src/shared/SkillConfig")
local CoreLoop = require("./lib/coreLoopSim")

local MODE = process.args[1] or "denis"
local SEEDS = tonumber(process.args[2]) or 6
local GROUPS = { "Pedestals", "CoreLuck", "Resonance", "Sanctuary", "BindingArts" }

local function capped(state: any, group: string): boolean
	if group == "Pedestals" then
		local cap = Economy.maxLevel(Config.Economy, state.Rebirths)
		for i = 1, state.Slots do
			if (state.PedLevels[i] or 0) < cap then return false end
		end
		return true
	end
	for _, node in SkillConfig.Nodes do
		if CoreLoop.SinkGroup[node.Id] == group and BalanceTrials.skillNodeEnabled(node.Id) then
			if (state.Skills[node.Id] or 0) < BalanceTrials.skillMaxRank(node.Id, state.Rebirths) then return false end
		end
	end
	return true
end

local function regular(state: any): ...number
	local session = state.Session
	if session == 0 then return 8 * 3600, 20 * 60, 0 end
	if session % 3 ~= 0 then return 6 * 3600 - 20 * 60, 20 * 60, 0 end
	return 24 * 3600 - 2 * 6 * 3600 - 20 * 60, 20 * 60, 0
end

local STAGES = 8
local cappedMin = {} -- [stage][group] = list of capped minutes
local stageLen = {}
local stageSeeds = {} -- [stage] = seeds that spent time in it
local spend = {}
local times = {}
for s = 1, SEEDS do
	local perMin = {}
	local opts: any = {
		Minutes = if MODE == "denis" then 400 else 1500,
		Seed = 4000 + s * 31,
		OnMinute = function(state)
			local row = { R = state.Rebirths }
			for _, g in GROUPS do row[g] = capped(state, g) end
			local slotOpen = state.Slots < 6 and state.Rebirths >= Economy.slotRebirths(Config.Economy, state.Slots + 1)
			row.Wait = row.Pedestals and row.CoreLuck and row.Sanctuary and row.BindingArts and not slotOpen
			table.insert(perMin, row)
			return true
		end,
	}
	if MODE == "denis" then
		opts.Cohort = "Pass"; opts.Passes = { AutoEquip = true }; opts.BuyScale = 1.5; opts.ShopEvery = 4
		opts.NextSession = function(st) if st.Session == 0 then return 0, 400 * 60, 0 end return nil end
	else
		opts.Cohort = "Scan"; opts.NextSession = regular
	end
	local r = CoreLoop.run(opts)
	table.insert(times, r.RebirthTimes)
	local seen = {}
	for _, row in perMin do
		local st = row.R + 1
		if st <= STAGES and not seen[st] then
			seen[st] = true
			stageSeeds[st] = (stageSeeds[st] or 0) + 1
		end
		if st <= STAGES then
			stageLen[st] = (stageLen[st] or 0) + 1
			cappedMin[st] = cappedMin[st] or {}
			for _, g in { "Pedestals", "CoreLuck", "Resonance", "Sanctuary", "BindingArts", "Wait" } do
				if row[g] then cappedMin[st][g] = (cappedMin[st][g] or 0) + 1 end
			end
		end
	end
	for st, t in r.SpendByStage or {} do
		spend[st] = spend[st] or {}
		for g, v in t do spend[st][g] = (spend[st][g] or 0) + v end
	end
end
print(`mode {MODE}, {SEEDS} seeds. Rebirth minutes (median):`)
local med = {}
for n = 1, STAGES do
	local l = {}
	for _, t in times do table.insert(l, t[n] or math.huge) end
	table.sort(l)
	med[n] = l[math.ceil(#l / 2)]
end
local m = {}
for n = 1, STAGES do table.insert(m, string.format("R%d %.0f", n, med[n])) end
print(table.concat(m, "  "))
print("stage  len(min) | % of stage with nothing left to buy: " .. table.concat(GROUPS, " / ") .. " | spend share")
for st = 1, STAGES do
	if stageLen[st] then
		local parts, total = {}, 0
		for _, g in { "Wait" } do table.insert(parts, string.format("WAIT %3.0f%%  ", 100 * (cappedMin[st][g] or 0) / stageLen[st])) end
		local sp = spend[st] or {}
		for _, v in sp do total += v end
		local sh = {}
		for _, g in { "Pedestals", "CoreLuck", "Resonance", "Sanctuary", "BindingArts", "Slots", "Showcase" } do
			if sp[g] and total > 0 then table.insert(sh, string.format("%s %.0f%%", g:sub(1, 4), 100 * sp[g] / total)) end
		end
		print(string.format("S%d %7.0f  | %s | %s", st, stageLen[st] / stageSeeds[st], table.concat(parts, " ") .. (function() local q = {} for _, g in GROUPS do table.insert(q, string.format("%3.0f%%", 100 * (cappedMin[st][g] or 0) / stageLen[st])) end return table.concat(q, " ") end)(), table.concat(sh, " ")))
	end
end
