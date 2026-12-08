-- Progression curve by calendar day (Dec 8 2026, economy step 7): what a regular (1 h a day as
-- 3 x 20 min) and a grinder (3 h a day as 3 x 60 min) have on days 1, 3, 7, 14, 30, 60 and 90:
-- Rebirths, hours played, Huge / Titanic on the board, best tier on the board, Index, Core Luck.
-- Then, per stage, how full the shop is between Rebirths (purchases, share of the interval with
-- only the next Rebirth left to buy). One offline payout per session, as in the live game.
-- Run: lune run tests/progressionCurve [seeds=5] [days=90]
-- Evidence: SIMULATION only.
local process = require("@lune/process")
local CoreLoop = require("./lib/coreLoopSim")

local SEEDS = tonumber(process.args[1]) or 5
local DAYS = tonumber(process.args[2]) or 90
local CHECK_DAYS = { 1, 3, 7, 14, 30, 60, 90 }
local TIER = { "Com", "Unc", "Rare", "Epic", "Leg", "Myth", "Cel", "Cos" }
local STAGES = { { 1, 5 }, { 6, 10 }, { 11, 15 }, { 16, 20 }, { 21, 99 } }

local function median(list: { number }): number
	if #list == 0 then
		return 0
	end
	local v = table.clone(list)
	table.sort(v)
	return v[math.max(1, math.ceil(#v / 2))]
end

local function run(label: string, sessionMin: number, perDay: number)
	local atDay: { [number]: { { number } } } = {}
	local stageRows: { [number]: { { number } } } = {}
	for seed = 1, SEEDS do
		local cursor = 1
		local cur = { start = 0, buys = 0, empty = 0, reb = 0 }
		local nextCheck = 1
		local inDay = 0
		local function snapshot(state, day: number)
			atDay[day] = atDay[day] or {}
			table.insert(atDay[day], {
				state.Rebirths,
				state.PlaySec / 3600,
				state.BoardHuge,
				state.BoardTitanic,
				state.BoardTop,
				state.Unique,
				state.PedLevelMin,
			})
		end
		CoreLoop.run({
			Minutes = DAYS * perDay * sessionMin + 60,
			Seed = seed,
			NextSession = function(state)
				local day = math.floor(state.CalSec / 86400)
				-- After the last session of day n (1-based), snapshot it if it is a checked day.
				if state.Session > 0 and inDay >= perDay and CHECK_DAYS[nextCheck] == day + 1 then
					snapshot(state, day + 1)
					nextCheck += 1
				end
				if state.Session == 0 then
					inDay = 1
					return 8 * 3600, sessionMin * 60, 0
				end
				if inDay < perDay then
					inDay += 1
					return (16 * 60 / perDay) * 60 - sessionMin * 60, sessionMin * 60, 0
				end
				if day + 1 >= DAYS then
					return nil :: any
				end
				inDay = 1
				local nextStart = (day + 1) * 86400 + 8 * 3600
				return nextStart - state.CalSec, sessionMin * 60, 0
			end,
			OnMinute = function(state)
				local list = state.Moments
				while cursor <= #list do
					local m = list[cursor]
					cursor += 1
					if m.K == "Rebirth" then
						local k = cur.reb + 1
						for s, range in STAGES do
							if k >= range[1] and k <= range[2] then
								stageRows[s] = stageRows[s] or {}
								local len = math.max(1, m.T / 60 - cur.start)
								table.insert(stageRows[s], { len, cur.buys, cur.empty / len })
							end
						end
						cur = { start = m.T / 60, buys = 0, empty = 0, reb = m.V }
					elseif m.K == "Buy" or m.K == "Slot" then
						cur.buys += 1
					end
				end
				if state.ShopEmpty then
					cur.empty += 1
				end
				return true
			end,
		})
	end
	print(`\n== {label}: {perDay} x {sessionMin} min a day, {SEEDS} seeds (medians) ==`)
	print("Day   Rebirths  played   board Huge/Titanic  best tier  Index  pedestal lvl")
	for _, day in CHECK_DAYS do
		local rows = atDay[day]
		if rows then
			local function col(i)
				local v = {}
				for _, r in rows do
					table.insert(v, r[i])
				end
				return median(v)
			end
			print(
				string.format(
					"%3d   %8d  %5.1f h        %d/%d            %-5s    %4d   %4d",
					day,
					col(1),
					col(2),
					col(3),
					col(4),
					TIER[col(5)] or "-",
					col(6),
					col(7)
				)
			)
		end
	end
	print("Stage (Rebirth n)  intervals  median length  purchases  shop empty")
	for s, range in STAGES do
		local rows = stageRows[s]
		if rows and #rows > 0 then
			local lens, buys, empty = {}, {}, {}
			for _, r in rows do
				table.insert(lens, r[1])
				table.insert(buys, r[2])
				table.insert(empty, r[3])
			end
			print(
				string.format(
					"%2d-%-2d              %5d      %6.0f min   %7.0f    %5.0f%%",
					range[1],
					math.min(range[2], 99),
					#rows,
					median(lens),
					median(buys),
					100 * median(empty)
				)
			)
		end
	end
end

run("Regular", 20, 3)
run("Grinder", 60, 3)
