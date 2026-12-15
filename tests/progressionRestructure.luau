-- Dec 14 progression restructure study (Denis asked for "changes 2 and 3" in the sim, with tester
-- profiles). Change 2 = fix the Rebirth 6-8 luck plateau (GPT 6.3's version: cheaper Core Luck);
-- change 3 = keep raising the Core Luck cap +2 ranks a Rebirth to Rebirth 20 (today it stops at
-- 16, rank 60). Profiles are fitted to the Dec 13-14 playtests (work/playtests, consented testers):
--   leCamer  all passes, long days mostly AFK (73% AFK), rejoins every ~17 min, spends only when back
--   Iceman   all passes, 11 h sessions rolling actively (96% scanning)
--   Denis    all passes + Auto Equip, active, spends freely (the Dec 11 sinkStudy "denis" player)
--   Regular  free player, scans only, 20-min sessions 3 times a day (sinkStudy "regular")
--   Hunter   free player, hunts half the time, one 60-min session a day
-- Variants: Base, Cheap (Core Luck ranks 41+ at half price), Extend (caps 62..68 at R17..R20),
-- Both. Prints median played hours to each Rebirth, luck there and first Ethereal/Celestial/Cosmic.
-- Run: lune run tests/progressionRestructure [seeds=6] [hours=120]. Evidence: SIMULATION only.

local process = require("@lune/process")
local SkillConfig = require("../src/shared/SkillConfig")
local Format = require("../src/shared/Format")
local CoreLoop = require("./lib/coreLoopSim")

local SEEDS = tonumber(process.args[1]) or 6
local HOURS = tonumber(process.args[2]) or 120
-- "cosmic" mode (GPT 6.3's check): Base vs Extend only, the share of seeds with a Cosmic by
-- 40/60/90/120 h, Cosmics found, all four, final Rebirth and hours from Rebirth 20 to 25.
-- Optional 4th arg: run only this profile (to shard runs across processes).
local MODE = process.args[3] or "table"
local ONLY = process.args[4]
-- Optional 5th arg: comma-separated variants for "cosmic" mode (default Base,Extend).
local COSMIC_VARIANTS = string.split(process.args[5] or "Base,Extend", ",")

-- Base = the pre-Dec 14 table (cap stops at R16, rank 60). Gentle shipped on Dec 14, so the live
-- table now goes on to rank 68; the variants are built on top of the old one.
local BASE_CAPS = table.move(SkillConfig.CoreLuckCaps, 1, 17, 1, {})
local BASE_COSTS = {}
for rank, price in SkillConfig.CoreLuckCosts do
	if rank <= 60 then
		BASE_COSTS[rank] = price
	end
end

local function setVariant(name: string)
	SkillConfig.CoreLuckCaps = table.clone(BASE_CAPS)
	SkillConfig.CoreLuckCosts = table.clone(BASE_COSTS)
	if name == "Cheap" or name == "Both" then
		for rank = 41, 60 do
			SkillConfig.CoreLuckCosts[rank] = BASE_COSTS[rank] * 0.5
		end
	end
	if name == "Gentle" then
		-- +1 rank a Rebirth from R17 to R24 (same rank 68 at the end, reached later).
		for cap = 61, 68 do
			table.insert(SkillConfig.CoreLuckCaps, cap)
		end
		local price = SkillConfig.CoreLuckCosts[60]
		for rank = 61, 68 do
			price *= 1.6
			SkillConfig.CoreLuckCosts[rank] = price
		end
	end
	if name == "Extend" or name == "Both" then
		-- R17..R20 add 2 ranks each; prices keep the table's ~x1.6 a rank past rank 60.
		for _, cap in { 62, 64, 66, 68 } do
			table.insert(SkillConfig.CoreLuckCaps, cap)
		end
		local price = SkillConfig.CoreLuckCosts[60]
		for rank = 61, 68 do
			price *= 1.6
			SkillConfig.CoreLuckCosts[rank] = price
		end
	end
end

type Profile = { Name: string, Options: (seed: number) -> any }

local ALL_PASSES = { AutoEquip = true }

local PROFILES: { Profile } = {
	{
		Name = "leCamer",
		Options = function(seed)
			return {
				Cohort = "Pass",
				Passes = ALL_PASSES,
				ShopEvery = 8,
				NextSession = function(st)
					if st.Session == 0 then
						return 0, 200 * 60, 0.1
					end
					-- A 17-min anti-AFK hop; every 8th one he is back at the keyboard.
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
	{
		-- The same days, but he spends his pad CE at every rejoin (what a nudge would aim for).
		Name = "leCamerBuys",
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
						return 9 * 3600, 17 * 60, 0.8
					end
					return 30, 17 * 60, 0.8
				end,
				Seed = seed,
			}
		end,
	},
	{
		Name = "Iceman",
		Options = function(seed)
			return {
				Cohort = "Pass",
				Passes = ALL_PASSES,
				ShopEvery = 10,
				NextSession = function(st)
					if st.Session == 0 then
						return 0, 660 * 60, 0.03
					end
					return 13 * 3600, 660 * 60, 0.03
				end,
				Seed = seed,
			}
		end,
	},
	{
		Name = "Denis",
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
		Name = "Regular",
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
		Name = "Hunter",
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
}

local MARKS = { 6, 8, 10, 12, 14, 16, 18, 20 }
local VARIANTS = { "Base", "Cheap", "Extend", "Both" }

local function median(list: { number }): number?
	if #list == 0 then
		return nil
	end
	table.sort(list)
	return list[math.ceil(#list / 2)]
end

local function hours(minutes: number?): string
	if not minutes then
		return "  -  "
	end
	return string.format("%5.1f", minutes / 60)
end

if MODE == "cosmic" then
	for _, profile in PROFILES do
		if ONLY and profile.Name ~= ONLY then
			continue
		end
		print(`\n== {profile.Name} ==  {SEEDS} seeds, {HOURS} h. Cosmic by 40/60/90/120 h | Cosmics found (avg) | all 4 | R at end | h R20->R25`)
		for _, variant in COSMIC_VARIANTS do
			setVariant(variant)
			local by = { [40] = 0, [60] = 0, [90] = 0, [120] = 0 }
			local found, all4, ends, gap = 0, 0, {}, {}
			for s = 1, SEEDS do
				local opts = profile.Options(20000 + s * 13)
				opts.Minutes = HOURS * 60
				local result = CoreLoop.run(opts)
				local m = result.FirstTierMin and result.FirstTierMin.Cosmic
				for h in by do
					if m and m <= h * 60 then
						by[h] += 1
					end
				end
				local n = result.UniqueByTier and result.UniqueByTier.Cosmic or 0
				found += n
				if n >= 4 then
					all4 += 1
				end
				table.insert(ends, result.Rebirths)
				local t = result.RebirthTimes
				if t[20] and t[25] then
					table.insert(gap, (t[25] - t[20]) / 60)
				end
			end
			local pct = function(n)
				return string.format("%3.0f%%", 100 * n / SEEDS)
			end
			local g = median(gap)
			print(string.format("%-7s %s %s %s %s | %4.2f | %s | R%d | %s", variant, pct(by[40]), pct(by[60]), pct(by[90]), pct(by[120]), found / SEEDS, pct(all4), median(ends) or 0, if g and #gap * 2 > SEEDS then string.format("%.1f h", g) else "-"))
		end
	end
	setVariant("Base")
	return
end

print(`progression restructure: {SEEDS} seeds, up to {HOURS} h played. SIMULATION only.`)
for _, profile in PROFILES do
	print(`\n== {profile.Name} ==  (h played to reach each Rebirth | luck there | first finds, h)`)
	print("variant   " .. table.concat((function()
		local t = {}
		for _, r in MARKS do
			table.insert(t, string.format("  R%-3d", r))
		end
		return t
	end)(), "") .. " | luck R8   R12   R16   R20  | Ether Celes Cosmic | R@end")
	for _, variant in VARIANTS do
		setVariant(variant)
		local at: { [number]: { number } } = {}
		local luckAt: { [number]: { number } } = {}
		local first: { [string]: { number } } = { Ethereal = {}, Celestial = {}, Cosmic = {} }
		local ends = {}
		for s = 1, SEEDS do
			local opts = profile.Options(9000 + s * 17)
			opts.Minutes = HOURS * 60
			local lastR = 0
			opts.OnMinute = function(st)
				if st.Rebirths ~= lastR then
					lastR = st.Rebirths
					luckAt[lastR] = luckAt[lastR] or {}
					-- Lasting luck right after the Rebirth plus a little shopping happens later;
					-- take the next minutes' value via the last write.
				end
				luckAt[st.Rebirths] = luckAt[st.Rebirths] or {}
				luckAt[st.Rebirths][s] = st.LastingLuck or st.Luck
				return true
			end
			local result = CoreLoop.run(opts)
			for i, minute in result.RebirthTimes do
				at[i] = at[i] or {}
				table.insert(at[i], minute)
			end
			for tier, list in first do
				local m = result.FirstTierMin and result.FirstTierMin[tier]
				if m then
					table.insert(list, m)
				end
			end
			table.insert(ends, result.Rebirths)
		end
		local cells = {}
		for _, r in MARKS do
			-- Median over all seeds; a seed that never got there counts as "never".
			local list = at[r] or {}
			table.insert(cells, if #list * 2 > SEEDS then hours(median(table.clone(list))) .. " " else "  >   ")
		end
		local lucks = {}
		for _, r in { 8, 12, 16, 20 } do
			local l = {}
			for _, v in luckAt[r] or {} do
				table.insert(l, v)
			end
			local m = median(l)
			table.insert(lucks, string.format("%-5s", if m then Format.number(m) else "-"))
		end
		local finds = {}
		for _, tier in { "Ethereal", "Celestial", "Cosmic" } do
			local list = first[tier]
			table.insert(finds, if #list * 2 > SEEDS then hours(median(list)) else "  >  ")
		end
		print(string.format("%-8s %s | %s | %s | R%d", variant, table.concat(cells, ""), table.concat(lucks, " "), table.concat(finds, " "), median(ends) or 0))
	end
end
setVariant("Base")
