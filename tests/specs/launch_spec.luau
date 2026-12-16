-- The launch switch (Dec 13, Denis: prep for launch). Config.Launch.Live = true must turn off every
-- tester-only system at once, and with WipeSaves start everyone on a store no playtest ever used.

local Config = require("../../src/shared/Config")
local GiftRewards = require("../../src/shared/GiftRewards")
local ItemConfig = require("../../src/shared/ItemConfig")
local OnboardingFunnel = require("../../src/shared/OnboardingFunnel")
local RarityConfig = require("../../src/shared/RarityConfig")
local expect = require("../lib/expect")

-- Every save store the playtests have written (Config.Save history): the public game must not reuse one.
local PLAYTEST_STORES = { "PlayerData_v1", "PlayerData_v2", "PlayerData_v3", "PlayerData_v4" }

return {
	{
		Name = "launch switch: tester phase keeps the tester systems and the playtest save",
		Run = function()
			local profile = Config.launchProfile(false, true)
			expect.equal(profile.TesterSystems, true, "notes, session log and grant codes on while testing")
			expect.equal(profile.StoreName, "PlayerData_v4", "testers keep their save")
			expect.equal(profile.LeaderboardVersion, 3, "testers keep their boards")
		end,
	},
	{
		Name = "launch switch: Live turns every tester system off and opens a fresh store",
		Run = function()
			local profile = Config.launchProfile(true, true)
			expect.equal(profile.TesterSystems, false, "tester systems off at launch")
			for _, old in PLAYTEST_STORES do
				expect.truthy(profile.StoreName ~= old, `launch store must be new (not {old})`)
			end
			expect.truthy(#profile.StoreName <= 50, "ProfileStore name length limit")
			expect.truthy(profile.LeaderboardVersion > 3, "hub boards start empty")
		end,
	},
	{
		Name = "launch switch: Live without WipeSaves keeps the store but still drops tester systems",
		Run = function()
			local profile = Config.launchProfile(true, false)
			expect.equal(profile.TesterSystems, false, "tester systems off")
			expect.equal(profile.StoreName, "PlayerData_v4", "same store")
			expect.equal(profile.LeaderboardVersion, 3, "same boards")
		end,
	},
	{
		Name = "launch switch: carried testers keep the playtest store only when the wipe opens a new one",
		Run = function()
			expect.equal(Config.launchProfile(true, true, true).CarryStoreName, "PlayerData_v4", "friends keep v4")
			expect.equal(Config.launchProfile(true, true, false).CarryStoreName, nil, "carry off: everyone fresh")
			expect.equal(Config.launchProfile(false, true, true).CarryStoreName, nil, "tester phase: one store")
			expect.equal(Config.launchProfile(true, false, true).CarryStoreName, nil, "no wipe: one store")
			local launch = Config.launchProfile(true, true, true)
			expect.truthy(launch.CarryStoreName ~= launch.StoreName, "carried store differs from the launch store")
		end,
	},
	{
		Name = "launch switch: every tester system reads the switch",
		Run = function()
			local profile = Config.launchProfile(Config.Launch.Live, Config.Launch.WipeSaves, Config.Launch.CarryTesters)
			expect.equal(Config.Feedback.Enabled, profile.TesterSystems, "Notes button")
			expect.equal(Config.PlaytestLog.Enabled, profile.TesterSystems, "session recorder")
			expect.equal(Config.TesterGrants.Enabled, profile.TesterSystems, "tester grant codes")
			expect.equal(Config.Save.StoreName, profile.StoreName, "save store")
			expect.equal(Config.Save.LeaderboardVersion, profile.LeaderboardVersion, "leaderboards")
			expect.equal(Config.Save.CarryStoreName, profile.CarryStoreName, "carried testers' store")
		end,
	},
	{
		Name = "onboarding funnel: steps numbered 1..n in order, unique keys and names",
		Run = function()
			local keys, names = {}, {}
			for index, step in OnboardingFunnel.Steps do
				expect.equal(OnboardingFunnel.numberOf(step.Key), index, `{step.Key} number`)
				expect.truthy(not keys[step.Key], `duplicate key {step.Key}`)
				expect.truthy(not names[step.Name], `duplicate name {step.Name}`)
				keys[step.Key], names[step.Name] = true, true
			end
			expect.equal(OnboardingFunnel.Steps[1].Key, "Joined", "anchored on joining")
			expect.truthy(#OnboardingFunnel.Steps <= 100, "Roblox step limit")
			expect.equal(OnboardingFunnel.numberOf("Nope"), nil, "unknown step")
		end,
	},
	{
		Name = "codes: every public code pays real gift parts and rolls a Fortune Slip",
		Run = function()
			local known = { Tiers = {}, Pools = {}, Lanterns = {}, Items = {} }
			for _, tier in RarityConfig.Tiers do
				known.Tiers[tier.Id] = true
			end
			for id in Config.MysteryGifts do
				known.Pools[id] = true
			end
			for _, lantern in Config.Lanterns.List do
				known.Lanterns[lantern.Id] = true
			end
			for _, item in ItemConfig.Items do
				known.Items[item.Id] = true
			end
			for code, reward in Config.Codes do
				expect.equal(code, string.upper(code), `{code} is upper-case`)
				local problems = GiftRewards.validate({ reward :: any }, known, code)
				expect.equal(#problems, 0, table.concat(problems, "; "))
				-- Dec 13, Denis: potion-only codes are dull; every code plays a roll.
				expect.truthy((reward :: any).Slip ~= nil, `{code} rolls a Fortune Slip`)
			end
			expect.truthy(Config.Codes.LAUNCH ~= nil and Config.Codes.SEALED ~= nil, "the codes the store page advertises")
		end,
	},
	{
		Name = "codes: the LAUNCH lantern is given by nothing else",
		Run = function()
			local lantern = (Config.Codes.LAUNCH :: any).Lantern
			expect.truthy(lantern ~= nil, "LAUNCH gives a lantern")
			for _, gift in Config.PlaytimeGifts do
				expect.truthy(gift.Lantern ~= lantern, "not a playtime gift")
			end
			for _, gift in Config.LoginCalendar do
				expect.truthy((gift :: any).Lantern ~= lantern, "not a login gift")
			end
			expect.truthy(Config.Shop.Starter.Lantern ~= lantern, "not the Starter Pack")
			expect.truthy(table.find(Config.Offerings.Lanterns, lantern) == nil, "not an Offering")
		end,
	},
	{
		Name = "onboarding funnel: steps go out strictly in order; an early step waits for the ones before it",
		Run = function()
			local state = OnboardingFunnel.newState()
			local function sent(key: string): string
				return table.concat(OnboardingFunnel.release(state, key), ",")
			end
			expect.equal(sent("Joined"), "1", "joined")
			expect.equal(sent("FirstBind"), "", "bind before the intro waits")
			expect.equal(sent("IntroDone"), "2", "intro")
			expect.equal(sent("FirstRoll"), "3", "roll")
			expect.equal(sent("FirstRoll"), "", "a step is sent once")
			expect.equal(sent("FirstUpgrade"), "", "upgrade waits for a Rare+")
			expect.equal(sent("FirstRare"), "4,5,6", "the Rare+ releases the upgrade and the bind behind it")
			expect.equal(sent("Nope"), "", "unknown step")
			expect.equal(state.Sent, 6, "sent count")
		end,
	},
	{
		Name = "codes: a retired code stays listed so its title keeps showing",
		Run = function()
			for code, reward in Config.Codes do
				local retired = (reward :: any).Retired
				expect.truthy(retired == nil or retired == true, `{code} Retired is true or absent`)
			end
		end,
	},
}
