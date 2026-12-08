-- Player population (Dec 7 2026): many simulated players who behave like people, not robots, on
-- top of the exact Core Loop economy (tests/lib/coreLoopSim). Each player gets an archetype, a
-- random play schedule (sessions per day, days skipped, AFK stretches), sloppy shopping (slow and
-- skipped shop visits, late Rebirths) and a quit model that reacts to what happened in game: a
-- boredom meter that rewards push down ends a session early, and the chance to quit after a
-- session rises after dull sessions and falls after good ones.
-- Archetypes, quit model and scoring were designed by GPT 6.2 (docs/economy/PLAYERS_DEC7.md); the
-- quit model is calibrated so a game with neutral pacing gets average Roblox simulator retention
-- (12% / 2.5% / 0.9% on days 1 / 7 / 30).
-- Modes:
--   pop          every archetype, quits on, 31 days (retention, fun, reach by day)
--   replay       no tourists, no passes, nobody quits for good, up to 76 h played or 730 days
--                (milestone timings, purchase gaps, empty shop)
--   pass:<arm>   replay players to 9 h played; arm = Free, Luck, Rolls, Income, AutoEquip or All,
--                bought at minute 20 (what each game pass changes)
-- Writes one JSON line per player; tests/playerPopulationReport.py summarises.
-- Run: lune run tests/playerPopulation <mode> [players=400] [shard=0] [shards=1] [out=path] [Section.Key=n ...]
-- Evidence: SIMULATION only.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Config = require("../src/shared/Config")
local CoreLoop = require("./lib/coreLoopSim")

local MODE = process.args[1] or "pop"
local PLAYERS = tonumber(process.args[2]) or 400
local SHARD = tonumber(process.args[3]) or 0
local SHARDS = tonumber(process.args[4]) or 1
local OUT = process.args[5] or "population.jsonl"

-- Optional what-if overrides after the out path, e.g. Offline.Rate=0.1 (numbers only).
for i = 6, #process.args do
	local section, key, value = string.match(process.args[i], "^(%a+)%.(%a+)=([%d%.e%-]+)$")
	if section and Config[section] and tonumber(value) then
		Config[section][key] = tonumber(value)
		print(`override Config.{section}.{key} = {value}`)
	end
end

local ARM = string.match(MODE, "^pass:(%a+)$")
local REPLAY = MODE == "replay" or ARM ~= nil
local DAYS = if REPLAY then 730 else 31
local CAP_MIN = if ARM then 540 elseif REPLAY then 4560 else 400 * 60
-- Rebirths go on past the price list (x CostGrowth each); gaps are measured up to the last listed one.
local MAX_REBIRTH = #Config.Rebirth.Costs
local DAY_MIN = 1440

-- GPT 6.2 archetypes. LN = { median, log sd, min, max }; ZB = { chance of any, alpha, beta };
-- PerDay = chances of 1/2/3/4 sessions on a day played; Friends = chances of 0/1/2/3.
-- Quit = reference quit chance per day played on day 0, days 1-6, 7-29, 30+.
local ARCHETYPES = {
	{
		Id = "Tourist",
		Share = 0.60,
		Planned = { 4.5, 0.82, 0.35, 25 },
		PerDay = { 0.92, 0.075, 0.005, 0 },
		PlayDay = 0.16,
		Afk = { 0.15, 1.2, 8 },
		Hunt = { 0.12, 1.5, 5 },
		Shop = { 150, 0.8, 30, 600 },
		Hesitation = { 1.65, 0.36, 1, 4 },
		Skip = { 4, 6 },
		Friends = { 0.88, 0.10, 0.017, 0.003 },
		Group = 0.03,
		Pass = 0.002,
		Patience = { 3.6, 0.55, 1.2, 14 },
		Quit = { 0.83375, 0.75, 0.28, 0.28 },
	},
	{
		Id = "Casual",
		Share = 0.25,
		Planned = { 11, 0.64, 2, 50 },
		PerDay = { 0.72, 0.22, 0.05, 0.01 },
		PlayDay = 0.32,
		Afk = { 0.45, 1.6, 5.4 },
		Hunt = { 0.36, 1.8, 5.2 },
		Shop = { 95, 0.70, 20, 420 },
		Hesitation = { 1.35, 0.27, 1, 3 },
		Skip = { 3, 9 },
		Friends = { 0.75, 0.19, 0.05, 0.01 },
		Group = 0.16,
		Pass = 0.018,
		Patience = { 7.5, 0.50, 2.5, 25 },
		Quit = { 0.58, 0.70, 0.14, 0.14 },
	},
	{
		Id = "Regular",
		Share = 0.09,
		Planned = { 22, 0.70, 4, 110 },
		PerDay = { 0.48, 0.34, 0.14, 0.04 },
		PlayDay = 0.60,
		Afk = { 0.65, 2.2, 4.8 },
		Hunt = { 0.56, 2.2, 5 },
		Shop = { 65, 0.58, 15, 240 },
		Hesitation = { 1.12, 0.17, 1, 2 },
		Skip = { 2, 15 },
		Friends = { 0.64, 0.25, 0.085, 0.025 },
		Group = 0.35,
		Pass = 0.05,
		Patience = { 12, 0.48, 4, 38 },
		Quit = { 0.28, 0.46, 0.065, 0.065 },
	},
	{
		Id = "AfkFarmer",
		Share = 0.04,
		Planned = { 55, 0.90, 8, 300 },
		PerDay = { 0.55, 0.28, 0.12, 0.05 },
		PlayDay = 0.75,
		Afk = { 0.97, 7, 2.2 },
		Hunt = { 0.16, 1.4, 6 },
		Shop = { 50, 0.62, 10, 210 },
		Hesitation = { 1.08, 0.15, 1, 1.8 },
		Skip = { 1.5, 18.5 },
		Friends = { 0.78, 0.16, 0.045, 0.015 },
		Group = 0.42,
		Pass = 0.07,
		Patience = { 19, 0.55, 5, 60 },
		Quit = { 0.20, 0.38, 0.047, 0.047 },
	},
	{
		Id = "Hunter",
		Share = 0.02,
		Planned = { 25, 0.65, 5, 100 },
		PerDay = { 0.57, 0.29, 0.11, 0.03 },
		PlayDay = 0.54,
		Afk = { 0.35, 1.5, 6 },
		Hunt = { 0.94, 6, 3 },
		Shop = { 110, 0.70, 20, 420 },
		Hesitation = { 1.24, 0.22, 1, 2.5 },
		Skip = { 2.5, 12.5 },
		Friends = { 0.60, 0.26, 0.105, 0.035 },
		Group = 0.30,
		Pass = 0.045,
		Patience = { 11, 0.50, 3.5, 36 },
		Quit = { 0.30, 0.50, 0.09, 0.09 },
	},
}

-- Reward weights (GPT 6.2). Tier index 1-8 = Common .. Cosmic.
local NEW = { 0.25, 0.45, 0.75, 1.2, 2, 3.2, 5, 7.5 }
local FIRST = { 0.35, 0.40, 0.65, 0.90, 1.40, 2, 3, 4 }
local FLAT = {
	Huge = 2.5,
	Titanic = 6.5,
	Variant = 0.25,
	Buy = 1,
	Rebirth = 4.5,
	Slot = 3,
	Bounty = 0.75,
	Gift = 0.30,
}
local FIND = { New = true, First = true, Huge = true, Titanic = true, Variant = true }
local MEANINGFUL = 0.75
local MINUTE_CAP = 12 -- burst cap (8 per 30 attended seconds), applied per minute

local function weightOf(m: CoreLoop.Moment): number
	if m.K == "New" then
		return NEW[math.clamp(m.V, 1, 8)]
	elseif m.K == "First" then
		return FIRST[math.clamp(m.V, 1, 8)]
	end
	return FLAT[m.K] or 0
end

local function lcg(seed: number): () -> number
	local state = (seed * 2654435761 + 12345) % 4294967296
	return function()
		state = (state * 1664525 + 1013904223) % 4294967296
		return (state + 0.5) / 4294967296
	end
end

local function normal(r: () -> number): number
	return math.sqrt(-2 * math.log(r())) * math.cos(2 * math.pi * r())
end

local function ln(r: () -> number, spec: { number }): number
	return math.clamp(spec[1] * math.exp(spec[2] * normal(r)), spec[3], spec[4])
end

local function gamma(r: () -> number, k: number): number
	if k < 1 then
		return gamma(r, k + 1) * r() ^ (1 / k)
	end
	local d = k - 1 / 3
	local c = 1 / math.sqrt(9 * d)
	while true do
		local x = normal(r)
		local v = (1 + c * x) ^ 3
		if v > 0 and math.log(r()) < 0.5 * x * x + d - d * v + d * math.log(v) then
			return d * v
		end
	end
end

local function beta(r: () -> number, a: number, b: number): number
	local x = gamma(r, a)
	return x / (x + gamma(r, b))
end

local function zb(r: () -> number, spec: { number }): number
	if r() >= spec[1] then
		return 0
	end
	return beta(r, spec[2], spec[3])
end

local function cat(r: () -> number, probs: { number }): number
	local x = r()
	local acc = 0
	for i, p in probs do
		acc += p
		if x < acc then
			return i
		end
	end
	return #probs
end

local function logit(p: number): number
	return math.log(p / (1 - p))
end

local function sigmoid(x: number): number
	return 1 / (1 + math.exp(-x))
end

local function log2(x: number): number
	return math.log(x) / math.log(2)
end

-- Which archetypes this mode draws from (replay leaves tourists out and renormalises).
local POOL = {}
do
	local total = 0
	for _, a in ARCHETYPES do
		if not REPLAY or a.Id ~= "Tourist" then
			total += a.Share
		end
	end
	for _, a in ARCHETYPES do
		if not REPLAY or a.Id ~= "Tourist" then
			table.insert(POOL, { Arch = a, Share = a.Share / total })
		end
	end
end

local PASS_ARMS = {
	Free = {},
	Luck = { Luck = true },
	Rolls = { Rolls = true },
	Income = { Income = true },
	AutoEquip = { AutoEquip = true },
	All = { Luck = true, Rolls = true, Income = true, AutoEquip = true },
}
local BUNDLES = {
	{ Luck = true },
	{ Rolls = true },
	{ Income = true },
	{ AutoEquip = true },
	{ Luck = true, Rolls = true },
	{ Luck = true, Rolls = true, Income = true, AutoEquip = true },
}

local function round(x: number?): number?
	return if x then math.floor(x * 10) / 10 else nil
end

local function simulatePlayer(index: number)
	local r = lcg(index * 7 + 1)
	local arch = POOL[#POOL].Arch
	do
		local x = r()
		local acc = 0
		for _, entry in POOL do
			acc += entry.Share
			if x < acc then
				arch = entry.Arch
				break
			end
		end
	end
	local habit = ln(r, { 1, 0.35, 0.5, 2 })
	local hesitation = ln(r, arch.Hesitation)
	local skip = beta(r, arch.Skip[1], arch.Skip[2])
	local group = r() < arch.Group
	local friends = cat(r, arch.Friends) - 1
	local shopSec = math.clamp(arch.Shop[1] / math.sqrt(habit), arch.Shop[3], arch.Shop[4])
	-- Per-player hunt share (the sim hunts the same share of every 30-minute block).
	local huntShare = zb(r, arch.Hunt)
	local passes: { [string]: boolean } = {}
	local passBought = false
	local passRoll = r()
	local bundleRoll = cat(r, { 0.40, 0.13, 0.17, 0.14, 0.11, 0.05 })
	if ARM then
		passes = PASS_ARMS[ARM]
	elseif not REPLAY and passRoll < arch.Pass then
		passBought = true
		passes = BUNDLES[bundleRoll]
	end

	-- Calendar plan for the current day: sessions { start minute in the day, planned length }.
	local dayPlan: { { number } } = {}
	local planI = 0
	local day = 0
	local function planDay()
		local n = cat(r, arch.PerDay)
		local lens = {}
		local used = 0
		for i = 1, n do
			lens[i] = math.clamp(ln(r, arch.Planned) * habit, arch.Planned[3], arch.Planned[4])
			used += lens[i]
		end
		local free = math.max(0, DAY_MIN - used - 20 * (n - 1))
		local points = {}
		for i = 1, n do
			points[i] = r() * free
		end
		table.sort(points)
		dayPlan = {}
		local offset = 0
		for i = 1, n do
			table.insert(dayPlan, { points[i] + offset, lens[i] })
			offset += lens[i] + 20
		end
		planI = 0
	end

	-- Meters for the session being played (attended minutes; AFK freezes them).
	local cursor = 1
	local boredom = 0
	local sinceMeaningful = 0
	local attended = 0
	local weightSum = 0
	local longestDry = 0
	local lastRebirthAtt = -100
	local patience = 0
	local early = false
	local startIncome = 0
	local playedDays: { [number]: boolean } = {}
	local sessionsLog = {}
	local quitReason = "survived"
	-- Fun window: the first 30 attended minutes, up to day 7.
	local fun = { A = 0, M = 0, G = {}, First2 = false }
	local totalAttended = 0
	-- Attended minutes between progress (purchase, slot, Rebirth) from Rebirth 1 to the last one.
	local gapClock = 0
	local gaps = {}
	local emptyMin, afterR1Min = 0, 0
	local firstBuy: number? = nil

	local function readMoments(state: CoreLoop.LiveState): (number, number)
		local list = state.Moments
		local total, meaningful = 0, 0
		local revealT, revealW = -1, 0
		local progress = false
		while cursor <= #list do
			local m = list[cursor]
			cursor += 1
			local w = weightOf(m)
			total += w
			if m.K == "Buy" or m.K == "Rebirth" or m.K == "Slot" then
				progress = true
				if not firstBuy and m.K ~= "Rebirth" then
					firstBuy = m.T / 60
				end
			end
			if m.K == "Rebirth" then
				lastRebirthAtt = attended
			end
			-- Finds on one roll add up to one reveal; other actions take their largest weight.
			if m.T == revealT then
				revealW = if FIND[m.K] then revealW + w else math.max(revealW, w)
			else
				if revealW >= MEANINGFUL then
					meaningful += 1
				end
				revealT, revealW = m.T, w
			end
		end
		if revealW >= MEANINGFUL then
			meaningful += 1
		end
		if progress then
			if state.Rebirths >= 1 and state.Rebirths < MAX_REBIRTH and gapClock > 0 then
				table.insert(gaps, gapClock)
			end
			gapClock = 0
		end
		return math.min(total, MINUTE_CAP), meaningful
	end

	local function onMinute(state: CoreLoop.LiveState): boolean
		local w, meaningful = readMoments(state)
		attended += 1
		totalAttended += 1
		weightSum += w
		if meaningful > 0 then
			sinceMeaningful = 0
		else
			sinceMeaningful += 1
		end
		longestDry = math.max(longestDry, sinceMeaningful)
		if state.Rebirths >= 1 and state.Rebirths < MAX_REBIRTH then
			gapClock += 1
			afterR1Min += 1
			if state.ShopEmpty then
				emptyMin += 1
			end
		end
		if day <= 7 and fun.A < 30 then
			fun.A += 1
			fun.M += meaningful
			table.insert(fun.G, sinceMeaningful)
			if totalAttended <= 2 and meaningful > 0 and #sessionsLog == 0 then
				fun.First2 = true
			end
		end
		-- Boredom (GPT 6.2): a grace period, then faster the longer since a good moment.
		if attended > 0.75 then
			boredom += 1 + 0.35 * math.min(sinceMeaningful / 5, 3)
		end
		boredom = math.max(-2, boredom - 1.4 * w)
		if boredom >= patience then
			early = true
			return false
		end
		return true
	end

	local function beginSession(state: CoreLoop.LiveState, gapMin: number, len: number): ...number
		boredom = 0
		sinceMeaningful = 0
		attended = 0
		weightSum = 0
		longestDry = 0
		early = false
		patience = ln(r, arch.Patience)
		startIncome = state.Income
		playedDays[day] = true
		return gapMin * 60, len * 60, zb(r, arch.Afk)
	end

	local function nextSession(state: CoreLoop.LiveState): ...number
		if state.Session == 0 then
			planDay()
			planI = 1
			return beginSession(state, dayPlan[1][1], dayPlan[1][2])
		end
		-- Score the session that just ended (GPT 6.2 experience formula).
		local w = readMoments(state)
		weightSum += w
		local A = attended
		local R = 10 * (weightSum + 1.5) / (A + 5)
		local D = longestDry
		local I = log2(math.max(1, state.Income) / math.max(1, startIncome))
		local T = math.clamp(
			math.max(0, hesitation * state.RebirthCost - state.CE) / (60 * math.max(1, state.Income)),
			0,
			45
		)
		if A - lastRebirthAtt <= 3 then
			T = 12
		end
		local S = 0.55 * math.clamp(log2((R + 1) / 4), -2, 2)
			+ 0.40 * math.clamp((math.min(5, 0.55 * A) - D) / 5, -2, 1)
			+ 0.30 * math.clamp(I - 0.5 * math.min(A, 10) / 10, -1.5, 2)
			+ 0.30 * math.clamp((12 - T) / 12, -1.5, 1)
		table.insert(sessionsLog, {
			D = day,
			Play = round((state.PlaySec - state.SessionStart) / 60),
			A = A,
			R = math.floor(R * 100) / 100,
			Dry = D,
			S = math.floor(S * 100) / 100,
			T = math.floor(T),
			Early = early,
			Reb = state.Rebirths,
			U = state.Unique,
		})
		local band = if day == 0 then 1 elseif day <= 6 then 2 elseif day <= 29 then 3 else 4
		local q = sigmoid(logit(arch.Quit[band]) - S)
		local qSession = 1 - (1 - q) ^ (1 / #dayPlan)
		if not REPLAY and r() < qSession then
			quitReason = if early then "bored" elseif T >= 45 and state.Rebirths >= 1 then "far" else "drift"
			return nil :: any
		end
		lastRebirthAtt = -100
		-- Next session: later today, or on the next day this player plays.
		local nowMin = state.CalSec / 60
		if planI < #dayPlan then
			planI += 1
			local startMin = day * DAY_MIN + dayPlan[planI][1]
			return beginSession(state, math.max(1, startMin - nowMin), dayPlan[planI][2])
		end
		repeat
			day += 1
		until day >= DAYS or r() < arch.PlayDay
		if day >= DAYS then
			quitReason = "survived"
			return nil :: any
		end
		planDay()
		planI = 1
		local startMin = day * DAY_MIN + dayPlan[1][1]
		return beginSession(state, math.max(1, startMin - nowMin), dayPlan[1][2])
	end

	local result = CoreLoop.run({
		Minutes = CAP_MIN,
		Seed = index,
		Cohort = (if huntShare > 0 then "Hunt" else "Scan") :: any,
		HuntShare = huntShare,
		Friends = friends,
		Group = group,
		ShopEvery = shopSec,
		SkipShop = skip,
		RebirthHesitation = hesitation,
		NextSession = nextSession,
		OnMinute = onMinute,
		Passes = passes,
		PassAtMinute = if ARM or passBought then 20 else 0,
	})
	if result.Minutes >= CAP_MIN - 1e-6 then
		quitReason = "cap"
	end
	if gapClock > 0 and result.Rebirths >= 1 and result.Rebirths < MAX_REBIRTH then
		table.insert(gaps, -gapClock) -- still open at the end (negative = censored)
	end

	local ft = {}
	for tier, minute in result.FirstTierMin or {} do
		ft[tier] = round(minute)
	end
	local rt = {}
	for i, minute in result.RebirthTimes do
		rt[i] = round(minute)
	end
	local days = {}
	for d in playedDays do
		table.insert(days, d)
	end
	table.sort(days)
	-- Unique Rare+ found by 180 minutes played (game pass check).
	local rarePlus180 = 0
	for _, m in result.Moments or {} do
		if m.K == "New" and m.V >= 3 and m.T <= 180 * 60 then
			rarePlus180 += 1
		end
	end
	return {
		I = index,
		A = arch.Id,
		Pass = if passBought or ARM then passes else nil,
		F = friends,
		H = math.floor(huntShare * 100) / 100,
		Quit = quitReason,
		Days = days,
		PlayMin = round(result.Minutes),
		AttMin = totalAttended,
		Reb = result.Rebirths,
		U = result.Unique,
		RP180 = rarePlus180,
		Tree = round(result.TreeDoneMin),
		ShopEmpty = round(result.ShopEmptyMin),
		FirstBuy = round(firstBuy),
		Slot4 = round((result.SlotTimes or {})[4]),
		RT = rt,
		FT = ft,
		Fun = fun,
		Gaps = gaps,
		Empty = { emptyMin, afterR1Min },
		Src = result.CEBySource,
		S = sessionsLog,
	}
end

local lines = {}
local started = os.clock()
for index = 1, PLAYERS do
	if (index - 1) % SHARDS == SHARD then
		table.insert(lines, serde.encode("json", simulatePlayer(index)))
		if #lines % 50 == 0 then
			print(string.format("%s shard %d: %d players, %.0fs", MODE, SHARD, #lines, os.clock() - started))
		end
	end
end
fs.writeFile(OUT, table.concat(lines, "\n") .. "\n")
print(string.format("%s shard %d done: %d players in %.0fs -> %s", MODE, SHARD, #lines, os.clock() - started, OUT))
