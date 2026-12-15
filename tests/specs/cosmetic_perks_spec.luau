-- Lantern and title perks, Wardrobe sets (Config.CosmeticPerks / CosmeticSets, shared/CosmeticPerks).

local Config = require("../../src/shared/Config")
local CosmeticPerks = require("../../src/shared/CosmeticPerks")
local expect = require("../lib/expect")

local perks = Config.CosmeticPerks :: any

-- Every title the game can give (the same sources TitleService lists).
local function allTitles(): { [string]: boolean }
	local titles = {}
	for _, zone in Config.Mastery.Zones do
		titles[zone.Title] = true
	end
	for _, zone in Config.Curse.Zones do
		titles[zone.Title] = true
	end
	for _, feat in Config.Feats :: any do
		if feat.Title then
			titles[feat.Title] = true
		end
	end
	for _, gift in Config.PlaytimeGifts :: any do
		if gift.Title then
			titles[gift.Title] = true
		end
	end
	-- Dec 15: login calendar gifts and collection goal track ends.
	for _, gift in Config.LoginCalendar :: any do
		if gift.Title then
			titles[gift.Title] = true
		end
	end
	for _, track in Config.CollectionGoals.Tracks :: any do
		if track.Final and track.Final.Title then
			titles[track.Final.Title] = true
		end
	end
	for _, reward in Config.Codes :: any do
		if reward.Title then
			titles[reward.Title] = true
		end
	end
	titles[(Config.Shop.Starter :: any).RewardTitle] = true
	return titles
end

local function lanternIds(): { [string]: boolean }
	local ids = {}
	for _, lantern in Config.Lanterns.List do
		ids[lantern.Id] = true
	end
	return ids
end

return {
	{
		Name = "every perk names a real lantern or title, a known kind and a size inside the caps",
		Run = function()
			local lanterns, titles = lanternIds(), allTitles()
			local kinds = {}
			for _, kind in CosmeticPerks.Kinds do
				kinds[kind] = true
			end
			for group, list in { Lanterns = perks.Lanterns, Titles = perks.Titles } do
				for id, perk in list do
					local real = if group == "Lanterns" then lanterns[id] else titles[id]
					expect.truthy(real, `{group} perk {id} is not a real item`)
					expect.truthy(kinds[perk.Kind], `{id}: unknown kind {perk.Kind}`)
					expect.truthy(perk.Percent > 0 and perk.Percent <= perks.MaxPercent, `{id}: {perk.Percent}% outside 1..{perks.MaxPercent}`)
					if perk.Paid then
						expect.truthy(perk.Percent <= perks.PaidMaxPercent, `paid {id} is above the paid cap`)
					end
				end
			end
			expect.equal(perks.Lanterns[Config.Lanterns.Default], nil, "the default lantern has no perk")
			expect.equal(perks.Titles.Tester, nil, "Tester has no perk yet (Denis Dec 15: not yet)")
		end,
	},
	{
		Name = "paid items are marked: the Starter Pack lantern and title",
		Run = function()
			local starter = Config.Shop.Starter :: any
			expect.truthy(perks.Lanterns[starter.Lantern].Paid, "Starter lantern is Paid")
			expect.truthy(perks.Titles[starter.RewardTitle].Paid, "Starter title is Paid")
		end,
	},
	{
		Name = "lantern and title of one kind add, other kinds do nothing, factors point the right way",
		Run = function()
			-- Abyss lantern (Luck 12) + Abyss Walker (Luck 12) = +24% luck, the highest stack.
			expect.near(CosmeticPerks.total("Abyss", "Abyss Walker", "Luck"), 0.24, 1e-9)
			expect.near(CosmeticPerks.total("Abyss", "Spirit Magnate", "Luck"), 0.12, 1e-9)
			expect.near(CosmeticPerks.total(nil, nil, "Luck"), 0, 1e-9)
			local f = CosmeticPerks.factors("Ofuda", "Exorcist")
			expect.near(f.Haste, 1 / 1.08, 1e-9)
			expect.near(f.Bind, 0.9, 1e-9)
			expect.near(f.Luck, 1, 1e-9)
			local g = CosmeticPerks.factors("ForestHeart", "Forest Purifier")
			expect.near(g.Spawns, 1 / 1.22, 1e-9)
			expect.equal(CosmeticPerks.label(perks.Lanterns.Arcane), "+8% Luck")
			expect.equal(CosmeticPerks.label(nil), nil)
		end,
	},
	{
		Name = "no pair stacks one kind above 24%",
		Run = function()
			for _, kind in CosmeticPerks.Kinds do
				local best = 0
				for lantern in perks.Lanterns do
					for title in perks.Titles do
						best = math.max(best, CosmeticPerks.total(lantern, title, kind))
					end
				end
				expect.truthy(best <= 0.24 + 1e-9, `{kind} stacks to {best * 100}%`)
			end
		end,
	},
	{
		Name = "sets: unique ids, real parts with perks, owned only with both parts",
		Run = function()
			local lanterns, titles = lanternIds(), allTitles()
			local seen = {}
			for _, set in CosmeticPerks.Sets do
				expect.truthy(not seen[set.Id], `duplicate set {set.Id}`)
				seen[set.Id] = true
				expect.truthy(lanterns[set.Lantern], `{set.Id}: lantern {set.Lantern}`)
				expect.truthy(titles[set.Title], `{set.Id}: title {set.Title}`)
				expect.truthy(perks.Lanterns[set.Lantern] and perks.Titles[set.Title], `{set.Id}: both parts give a perk`)
				expect.truthy(CosmeticPerks.setLabel(set) ~= "", `{set.Id} label`)
			end
			local set = CosmeticPerks.SetsById.Abyss
			local yes = function()
				return true
			end
			local no = function()
				return false
			end
			expect.truthy(CosmeticPerks.setOwned(set, yes, yes), "both parts")
			expect.truthy(not CosmeticPerks.setOwned(set, yes, no), "title missing")
			expect.equal(CosmeticPerks.setParts(set, yes, no), 1)
			expect.equal(CosmeticPerks.setLabel(set), "+24% Luck")
			expect.equal(CosmeticPerks.setLabel(CosmeticPerks.SetsById.Titan), "+8% Luck, +10% Income")
		end,
	},
}
