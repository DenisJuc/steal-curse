-- Progression map (Dec 15, Denis: "map me out progression ... at every 2-3 rebirths what is there to
-- do", and "i absolutely do not want the game to finish faster"). For each player type: median
-- played hours to each Rebirth, and the order of the big firsts (first relic of a tier, first Huge
-- and first Titanic of a tier) with the Rebirth the player was on. Run it on today's build and on the
-- tester build to compare pace. Evidence: SIMULATION only.
-- Run: lune run tests/progressionMap [seeds=6] [hours=150] [profile|all] [variant]
-- Variants (what made today's build faster than the tester one): Live (default), NoEtherealIncome
-- (Ethereals earn like a plain relic of their rarity: IncomeBonus off), NoGentle (the Core Luck cap
-- stops at Rebirth 16 again, as before Dec 14).

local process = require("@lune/process")
local RarityConfig = require("../src/shared/RarityConfig")
local RelicConfig = require("../src/shared/RelicConfig")
local SkillConfig = require("../src/shared/SkillConfig")

local SEEDS = tonumber(process.args[1]) or 6
local HOURS = tonumber(process.args[2]) or 150
local ONLY = if process.args[3] == "" or process.args[3] == "all" then nil else process.args[3]
local VARIANT = process.args[4] or "Live"

-- Before the sim loads its income tables.
if VARIANT == "NoEtherealIncome" then
	for _, relic in RelicConfig.Relics do
		if relic.Tier == "Ethereal" then
			(relic :: any).IncomeBonus = nil
		end
	end
elseif VARIANT == "NoGentle" and SkillConfig.CoreLuckCaps then
	SkillConfig.CoreLuckCaps = table.move(SkillConfig.CoreLuckCaps, 1, 17, 1, {})
end
local CoreLoop = require("./lib/coreLoopSim")

-- Relics per tier, for "all of a tier" and the full Codex.
local tierSize: { [number]: number } = {}
for _, relic in RelicConfig.Relics do
	local i = RarityConfig.IndexById[relic.Tier]
	tierSize[i] = (tierSize[i] or 0) + 1
end

local ALL_PASSES = { AutoEquip = true }

-- Same schedules as tests/progressionRestructure (fitted to the Dec 13-14 playtests).
local PROFILES = {
	{
		Name = "Regular (free, 20 min 3x a day)",
		Key = "Regular",
		Options = function(seed)
			return {
				Cohort = "Scan",
				NextSession = function(st)
					if st.Session == 0 then
						return 8 * 3600, 20 * 60, 0
					end
					if st.Session % 3 ~= 0 then
						return 6 * 3600 - 20 * 60, 20 * 60, 0
					end
					return 24 * 3600 - 2 * 6 * 3600 - 20 * 60, 20 * 60, 0
				end,
				Seed = seed,
			}
		end,
	},
	{
		Name = "Hunter (free, 1 h a day, half hunting)",
		Key = "Hunter",
		Options = function(seed)
			return {
				Cohort = "Hunt",
				HuntShare = 0.5,
				NextSession = function(st)
					if st.Session == 0 then
						return 0, 60 * 60, 0
					end
					return 23 * 3600, 60 * 60, 0
				end,
				Seed = seed,
			}
		end,
	},
	{
		Name = "Active payer (all passes, 4 h a day, spends freely)",
		Key = "Denis",
		Options = function(seed)
			return {
				Cohort = "Pass",
				Passes = ALL_PASSES,
				BuyScale = 1.5,
				ShopEvery = 4,
				NextSession = function(st)
					if st.Session == 0 then
						return 0, 400 * 60, 0
					end
					return 20 * 3600, 240 * 60, 0
				end,
				Seed = seed,
			}
		end,
	},
	{
		Name = "AFK payer (all passes, long days mostly AFK, like leCamer)",
		Key = "leCamer",
		Options = function(seed)
			return {
				Cohort = "Pass",
				Passes = ALL_PASSES,
				ShopEvery = 8,
				NextSession = function(st)
					if st.Session == 0 then
						return 0, 200 * 60, 0.1
					end
					if st.Session % 8 == 0 then
						return 30, 40 * 60, 0.2
					end
					if st.Session % 40 == 0 then
						return 9 * 3600, 17 * 60, 1
					end
					return 30, 17 * 60, 1
				end,
				Seed = seed,
			}
		end,
	},
}

local TIERS = { "Legendary", "Mythic", "Ethereal", "Celestial", "Cosmic" }
local TIER_I = RarityConfig.IndexById

local function median(list: { number }): number?
	if #list * 2 <= SEEDS then
		return nil -- most seeds never got there
	end
	table.sort(list)
	return list[math.ceil(#list / 2)]
end

local function rebirthAt(times: { number }, minute: number): number
	local r = 0
	for i, t in times do
		if t <= minute then
			r = i
		end
	end
	return r
end

for _, profile in PROFILES do
	if ONLY and profile.Key ~= ONLY then
		continue
	end
	local rebirthMin: { [number]: { number } } = {}
	local events: { [string]: { min: { number }, r: { number } } } = {}
	local ends = {}
	local function note(key: string, minute: number, times: { number })
		local e = events[key]
		if not e then
			e = { min = {}, r = {} }
			events[key] = e
		end
		table.insert(e.min, minute)
		table.insert(e.r, rebirthAt(times, minute))
	end
	for s = 1, SEEDS do
		local opts = profile.Options(31000 + s * 11)
		opts.Minutes = HOURS * 60
		local result = CoreLoop.run(opts)
		for i, minute in result.RebirthTimes do
			rebirthMin[i] = rebirthMin[i] or {}
			table.insert(rebirthMin[i], minute)
		end
		local firsts: { [string]: number } = {}
		local newByTier: { [number]: number } = {}
		local newTotal = 0
		for _, m in result.Moments or {} do
			if m.K == "New" then
				newByTier[m.V] = (newByTier[m.V] or 0) + 1
				newTotal += 1
				for _, tier in TIERS do
					if TIER_I[tier] == m.V and newByTier[m.V] == tierSize[m.V] and not firsts["All " .. tier] then
						firsts["All " .. tier] = m.T / 60
					end
				end
				if newTotal == #RelicConfig.Relics and not firsts["Codex done"] then
					firsts["Codex done"] = m.T / 60
				end
			end
			if m.K == "First" or m.K == "Huge" or m.K == "Titanic" then
				for _, tier in TIERS do
					if TIER_I[tier] == m.V then
						local key = (if m.K == "First" then "" else m.K .. " ") .. tier
						if not firsts[key] then
							firsts[key] = m.T / 60
						end
					end
				end
			end
		end
		for key, minute in firsts do
			note(key, minute, result.RebirthTimes)
		end
		table.insert(ends, result.Rebirths)
	end
	print(`\n== {profile.Name} ==  {SEEDS} seeds, {HOURS} h played, variant {VARIANT}`)
	local line = {}
	for r = 1, 30 do
		local list = rebirthMin[r]
		local m = list and median(table.clone(list))
		if m then
			table.insert(line, string.format("R%d %.1fh", r, m / 60))
		end
	end
	print("Rebirths (median played hours): " .. table.concat(line, ", "))
	table.sort(ends)
	print(`Rebirth after {HOURS} h: R{ends[math.ceil(#ends / 2)]}`)
	local rows = {}
	for key, e in events do
		local m = median(table.clone(e.min))
		local r = median(table.clone(e.r))
		table.insert(rows, { key = key, m = m, r = r, n = #e.min })
	end
	table.sort(rows, function(a, b)
		return (a.m or math.huge) < (b.m or math.huge)
	end)
	for _, row in rows do
		if row.m then
			local e = events[row.key]
			local sorted = table.clone(e.min)
			table.sort(sorted)
			print(string.format("  %-18s %6.1f h  at R%-3d (%d/%d seeds; fastest %.0f h, slowest %s)", row.key, row.m / 60, row.r or 0, row.n, SEEDS, sorted[1] / 60, if #sorted == SEEDS then string.format("%.0f h", sorted[#sorted] / 60) else `not by {HOURS} h`))
		else
			print(string.format("  %-18s  not by %d h for most seeds (%d/%d got it)", row.key, HOURS, row.n, SEEDS))
		end
	end
end
