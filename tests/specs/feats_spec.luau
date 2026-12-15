-- Feats (Config.Feats): stats read from a profile, earned titles and lanterns.

local Config = require("../../src/shared/Config")
local Feats = require("../../src/shared/Feats")
local expect = require("../lib/expect")

local list = Config.Feats :: any

local function profile(): any
	return {
		TotalScans = 0,
		TotalCaptures = 0,
		Rebirths = 0,
		LifetimeCE = 0,
		CodexSizes = {},
		CodexMutations = {},
		Discovered = {},
	}
end

return {
	{
		Name = "every feat has a known stat, a positive need and gives something real",
		Run = function()
			local stats = Feats.stats(profile())
			local lanterns = {}
			for _, lantern in Config.Lanterns.List do
				lanterns[lantern.Id] = true
			end
			local ids, titles = {}, {}
			for _, feat in list do
				expect.truthy(stats[feat.Stat] ~= nil, `{feat.Id}: unknown stat {feat.Stat}`)
				expect.truthy(feat.Need > 0, `{feat.Id}: need`)
				expect.truthy(feat.Title ~= nil or feat.Lantern ~= nil, `{feat.Id}: gives nothing`)
				expect.truthy(feat.Lantern == nil or lanterns[feat.Lantern], `{feat.Id}: lantern {feat.Lantern} not in Config.Lanterns`)
				expect.truthy(not ids[feat.Id], `{feat.Id}: duplicate id`)
				ids[feat.Id] = true
				if feat.Title then
					expect.truthy(not titles[feat.Title], `{feat.Id}: duplicate title`)
					titles[feat.Title] = true
				end
			end
		end,
	},
	{
		Name = "a fresh profile has earned nothing",
		Run = function()
			local stats = Feats.stats(profile())
			expect.equal(#Feats.titles(list, stats), 0, "titles")
			expect.equal(#Feats.lanterns(list, stats), 0, "lanterns")
			expect.equal(Feats.doneCount(list, stats), 0, "done")
		end,
	},
	{
		Name = "stats count different Huge/Titanic relics and rolled mutations only",
		Run = function()
			local data = profile()
			data.CodexSizes = {
				A = { Huge = 1 },
				B = { Huge = 2, Titanic = 3 },
				C = { Big = 1 },
			}
			data.CodexMutations = {
				A = { Golden = 1, Moonlit = 1 },
				B = { Golden = 1, Abyssal = 2 },
				C = { Corrupted = 1, Bloodmoon = 1, Divine = 1 },
			}
			local stats = Feats.stats(data)
			expect.equal(stats.Huge, 2, "two relics found Huge")
			expect.equal(stats.Titanic, 1, "one Titanic")
			expect.equal(stats.Mutations, 5, "all five rolled mutations, Moonlit ignored")
			expect.equal(stats.Abyssal, 1, "one relic found Abyssal")
		end,
	},
	{
		Name = "crossing a need earns the title and lantern; text fills in the number",
		Run = function()
			local data = profile()
			data.TotalScans = 60000
			data.CodexSizes = { X = { Titanic = 1 } }
			local stats = Feats.stats(data)
			local titles = Feats.titles(list, stats)
			expect.truthy(table.find(titles, "Endless Ofuda") ~= nil, "50K rolls")
			expect.truthy(table.find(titles, "Titan Slayer") ~= nil, "Titanic")
			expect.equal(stats.Huge, 1, "a Titanic counts as Huge")
			local lanterns = Feats.lanterns(list, stats)
			expect.truthy(table.find(lanterns, "Ofuda") ~= nil, "Ofuda lantern")
			expect.truthy(table.find(lanterns, "Colossus") ~= nil, "Colossus lantern")
			for _, feat in list do
				if feat.Id == "Scans50k" then
					expect.equal(Feats.text(feat), "Roll 50K charms", "text")
					expect.equal(Feats.have(feat, stats), 50000, "have capped at need")
				end
			end
		end,
	},
	{
		-- Dec 14: every styled title exists somewhere, and every title has a known style.
		Name = "title styles: every listed title is real",
		Run = function()
			local TitleStyle = require("../../src/shared/TitleStyle")
			local Config = require("../../src/shared/Config")
			local CodexConfig = require("../../src/shared/CodexConfig")
			local real: { [string]: boolean } = {}
			for _, feat in Config.Feats do
				if feat.Title then
					real[feat.Title] = true
				end
			end
			for _, zone in Config.Mastery.Zones do
				real[zone.Title] = true
			end
			for _, zone in Config.Curse.Zones do
				real[zone.Title] = true
			end
			for _, entry in CodexConfig.Collection do
				real[entry.Title] = true
			end
			for _, entry in CodexConfig.MutatedTier do
				real[entry.Title] = true
			end
			real[CodexConfig.Themes.CompletionTitle] = true
			real[Config.Shop.Starter.RewardTitle] = true
			for _, reward in Config.Codes do
				if reward.Title then
					real[reward.Title] = true
				end
			end
			real["Tester"] = true -- the secret testers' code
			-- Dec 15: login calendar gifts and collection goal track ends.
			for _, gift in Config.LoginCalendar :: any do
				if gift.Title then
					real[gift.Title] = true
				end
			end
			for _, track in Config.CollectionGoals.Tracks :: any do
				if track.Final and track.Final.Title then
					real[track.Final.Title] = true
				end
			end
			for title, style in TitleStyle.ByTitle do
				expect.truthy(real[title], `{title} is a real title`)
				expect.truthy(TitleStyle.Styles[style] ~= nil, `{style} is a style`)
			end
		end,
	},
}
