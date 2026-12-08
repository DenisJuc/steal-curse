-- Rebirth gap diagnosis (Dec 8 2026): for each Rebirth interval, how long it lasts, how many
-- worthwhile purchases happen in it, and how much of it is spent with the shop empty (everything
-- the current Rebirth allows already bought, only the next Rebirth left).
-- Two schedules: "Long" = 2 h a day (the bot the economy was tuned on), "Short" = 3 x 20 min a day
-- (a realistic regular, one offline payout per session).
-- Run: lune run tests/rebirthGapDiagnose [seeds=6]
-- Evidence: SIMULATION only.
local process = require("@lune/process")
local CoreLoop = require("./lib/coreLoopSim")

local SEEDS = tonumber(process.args[1]) or 6

local function run(label: string, sessionMin: number, gapMin: number)
	-- rows[k] = list over seeds of { len, buys, emptyMin, firstEmptyAfter }
	local rows: { [number]: { { number } } } = {}
	for seed = 1, SEEDS do
		local cur = { start = 0, buys = 0, empty = 0, firstEmpty = nil :: number?, reb = 0 }
		local cursor = 1
		local function close(state)
			local k = cur.reb + 1
			rows[k] = rows[k] or {}
			local len = state.PlaySec / 60 - cur.start
			table.insert(rows[k], {
				len,
				cur.buys,
				cur.empty,
				cur.firstEmpty or len,
				state.PlaySec / 60,
				state.CalSec / 86400,
				state.BoardHuge,
				state.BoardTitanic,
				state.BoardTop,
				state.Unique,
			})
		end
		CoreLoop.run({
			Minutes = 100 * 60,
			Seed = seed,
			NextSession = function(state)
				if state.Session == 0 then
					return 0, sessionMin * 60, 0
				end
				return gapMin * 60, sessionMin * 60, 0
			end,
			OnMinute = function(state)
				local list = state.Moments
				while cursor <= #list do
					local m = list[cursor]
					cursor += 1
					if m.K == "Rebirth" then
						close(state)
						cur = { start = m.T / 60, buys = 0, empty = 0, firstEmpty = nil, reb = m.V }
					elseif m.K == "Buy" or m.K == "Slot" then
						cur.buys += 1
					end
				end
				if state.ShopEmpty then
					cur.empty += 1
					if not cur.firstEmpty then
						cur.firstEmpty = state.PlaySec / 60 - cur.start
					end
				end
				return true
			end,
		})
	end
	print(`\n== {label}: {sessionMin} min sessions, {gapMin} min apart, {SEEDS} seeds (medians) ==`)
	print("Rebirth  interval  purchases  empty after  empty%   at (play)   day   board H/T  top tier  index")
	local TIER = { "Com", "Unc", "Rare", "Epic", "Leg", "Myth", "Cel", "Cos" }
	for k = 1, 30 do
		local list = rows[k]
		if not list or #list < SEEDS // 2 then
			break
		end
		local function med(i)
			local v = {}
			for _, row in list do
				table.insert(v, row[i])
			end
			table.sort(v)
			return v[math.max(1, math.ceil(#v / 2))]
		end
		local len = med(1)
		print(
			string.format(
				"%2d -> %-2d  %5.0f m  %9d  %8.0f m  %5.0f%%  %7.1f h  %5.1f   %3d/%-3d     %-5s  %5d",
				k - 1,
				k,
				len,
				med(2),
				med(4),
				100 * med(3) / math.max(1, len),
				med(5) / 60,
				med(6),
				med(7),
				med(8),
				TIER[med(9)] or "-",
				med(10)
			)
		)
	end
end

run("Long", 120, 22 * 60)
run("Short", 20, 6 * 60)
