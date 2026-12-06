-- Badges (release review S2): which badges a save has earned, and which get awarded.

local Badges = require("../../src/shared/Badges")
local Config = require("../../src/shared/Config")
local RarityConfig = require("../../src/shared/RarityConfig")
local RelicConfig = require("../../src/shared/RelicConfig")
local expect = require("../lib/expect")

local ctx = {
	tierOf = function(id: string): string?
		local relic = RelicConfig.ById[id]
		return relic and relic.Tier
	end,
	rankOf = RarityConfig.IndexById,
}

-- The first `count` relic ids of a tier.
local function idsOf(tier: string, count: number): { string }
	local out = {}
	for _, relic in RelicConfig.Relics do
		if relic.Tier == tier and #out < count then
			table.insert(out, relic.Id)
		end
	end
	assert(#out == count, `only {#out} {tier} relics`)
	return out
end

local function state(found: { string }?, overrides: { [string]: any }?): any
	local discovered = {}
	for _, id in found or {} do
		discovered[id] = 1
	end
	local result = { Discovered = discovered, Rebirths = 0, ShowcasesOwned = {}, BestStreak = 0 }
	for key, value in overrides or {} do
		result[key] = value
	end
	return result
end

local function has(keys: { string }, key: string): boolean
	return table.find(keys, key) ~= nil
end

local function allIds(): { string }
	local out = {}
	for _, relic in RelicConfig.Relics do
		table.insert(out, relic.Id)
	end
	return out
end

return {
	{
		Name = "Config.Badges lists exactly the 10 rule keys",
		Run = function()
			expect.equal(#Badges.Rules, 10, "rule count")
			for _, rule in Badges.Rules do
				expect.equal(type((Config.Badges :: any)[rule.Key]), "number", rule.Key)
			end
			local count = 0
			for _ in Config.Badges do
				count += 1
			end
			expect.equal(count, 10, "config count")
		end,
	},
	{
		Name = "a fresh save has earned nothing",
		Run = function()
			expect.equal(#Badges.earned(state(), ctx), 0, "fresh")
		end,
	},
	{
		Name = "Codex badges count distinct known relics; unknown ids don't count",
		Run = function()
			local commons = idsOf("Common", 1)
			local one = Badges.earned(state(commons), ctx)
			expect.equal(has(one, "FirstSeal"), true, "first seal")
			expect.equal(has(one, "Codex25"), false, "not 25 yet")
			local ids = allIds()
			local twentyFour = table.move(ids, 1, 24, 1, {})
			table.insert(twentyFour, "NotARelic")
			expect.equal(Badges.codexCount(state(twentyFour), ctx), 24, "unknown id ignored")
			expect.equal(has(Badges.earned(state(table.move(ids, 1, 25, 1, {})), ctx), "Codex25"), true, "25")
			local all = Badges.earned(state(ids), ctx)
			expect.equal(has(all, "Codex50"), true, "50")
			expect.equal(has(all, "Codex100"), #ids >= 100, "100")
		end,
	},
	{
		Name = "a rarer find also earns the easier rarity badges",
		Run = function()
			local mythic = Badges.earned(state(idsOf("Mythic", 1)), ctx)
			expect.equal(has(mythic, "FirstMythic"), true, "mythic")
			expect.equal(has(mythic, "FirstLegendary"), true, "legendary too")
			expect.equal(has(mythic, "FirstCosmic"), false, "not cosmic")
			local epic = Badges.earned(state(idsOf("Epic", 1)), ctx)
			expect.equal(has(epic, "FirstLegendary"), false, "epic is not legendary")
			expect.equal(has(Badges.earned(state(idsOf("Cosmic", 1)), ctx), "FirstCosmic"), true, "cosmic")
		end,
	},
	{
		Name = "Rebirth, Showcase and hunt streak badges",
		Run = function()
			local keys = Badges.earned(state(nil, { Rebirths = 1, ShowcasesOwned = { SimpleStance = 1 }, BestStreak = 2 }), ctx)
			expect.equal(has(keys, "FirstRebirth"), true, "rebirth")
			expect.equal(has(keys, "FirstShowcase"), true, "showcase")
			expect.equal(has(keys, "HuntStreak2"), true, "streak")
			expect.equal(has(Badges.earned(state(nil, { BestStreak = 1.9 }), ctx), "HuntStreak2"), false, "x1.9")
		end,
	},
	{
		Name = "only badges with a real id, not yet awarded, are awarded",
		Run = function()
			local earned = { "FirstSeal", "Codex25", "FirstRebirth" }
			local ids = { FirstSeal = 111, Codex25 = 0, FirstRebirth = 333 }
			local out = Badges.toAward(earned, ids, { FirstRebirth = true })
			expect.equal(#out, 1, "count")
			expect.equal(out[1], "FirstSeal", "id 0 and already awarded skipped")
			local none = {}
			for key in Config.Badges do
				none[key] = 0
			end
			expect.equal(#Badges.toAward(earned, none :: any, {}), 0, "all ids 0: nothing")
		end,
	},
}
