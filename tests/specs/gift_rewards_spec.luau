-- Free gift rewards (Dec 9): Fortune Slips (a roll with a rarity floor), Mystery pools and their
-- shown odds, and the gift config itself.

local Config = require("../../src/shared/Config")
local GiftRewards = require("../../src/shared/GiftRewards")
local ItemConfig = require("../../src/shared/ItemConfig")
local MutationConfig = require("../../src/shared/MutationConfig")
local RarityConfig = require("../../src/shared/RarityConfig")
local RelicConfig = require("../../src/shared/RelicConfig")
local RollMath = require("../../src/shared/RollMath")
local expect = require("../lib/expect")
local rules = require("../lib/rules")

local function seeded(seed: number): () -> number
	math.randomseed(seed)
	return math.random
end

local function constant(value: number): () -> number
	return function()
		return value
	end
end

local function tierOf(relicId: string): number
	return RarityConfig.IndexById[RelicConfig.ById[relicId].Tier]
end

return {
	{
		Name = "fortune slip: never below its floor, and the walk from the floor up keeps the usual odds",
		Run = function()
			local ctx = RollMath.contextFor(rules, { FullLuck = 1 })
			local epic = RarityConfig.IndexById.Epic
			-- A high number never climbs: the floor tier itself.
			local relic = RollMath.rollAtLeast(ctx, "Epic", constant(0.999999))
			expect.equal(tierOf(relic.Id), epic, "lands on the floor tier")
			local next = seeded(9)
			local above, rolls = 0, 40000
			for _ = 1, rolls do
				local found = RollMath.rollAtLeast(ctx, "Epic", next)
				local tier = tierOf(found.Id)
				expect.truthy(tier >= epic, "never below Epic")
				if tier > epic then
					above += 1
				end
			end
			-- P(Legendary or better | Epic or better) at 1x luck = 500 / 25000 = 2%.
			expect.near(above / rolls, 500 / 25000, 0.004, "share above the floor")
		end,
	},
	{
		Name = "fortune slip on the SoftCap sampler: never below its floor, rarer tiers keep their share",
		Run = function()
			local SoftCapRarity = require("../../src/shared/SoftCapRarity")
			local ctx = RollMath.contextFor(rules, { FullLuck = 1e6, Sampler = "SoftCap" })
			local rare = RarityConfig.IndexById.Rare
			local chances = SoftCapRarity.probabilities(ctx.Luck, ctx.Frequency, ctx.FrequencyMultiplier)
			local floorMass, highMass = 0, 0
			for _, relic in RelicConfig.Relics do
				local tier = tierOf(relic.Id)
				if tier >= rare then
					floorMass += chances[relic.Id] or 0
				end
				if tier >= RarityConfig.IndexById.Mythic then
					highMass += chances[relic.Id] or 0
				end
			end
			local next = seeded(21)
			local high, rolls = 0, 20000
			for _ = 1, rolls do
				local tier = tierOf(RollMath.rollAtLeast(ctx, "Rare", next).Id)
				expect.truthy(tier >= rare, "never below Rare")
				if tier >= RarityConfig.IndexById.Mythic then
					high += 1
				end
			end
			local expected = highMass / floorMass
			expect.near(high / rolls, expected, math.max(0.01, expected * 0.2), "Mythic+ share given Rare+")
		end,
	},
	{
		Name = "fortune slip: the plain walk from tier 1 is the normal roll",
		Run = function()
			local ctx = RollMath.contextFor(rules, { FullLuck = 1 })
			for _, value in { 0, 0.3, 0.9, 0.999 } do
				expect.equal(
					RollMath.rollTierIndex(ctx.Tiers, 1, constant(value)),
					RollMath.rollTierIndexFrom(ctx.Tiers, 1, 1, constant(value)),
					`same walk at {value}`
				)
			end
		end,
	},
	{
		Name = "mystery pick follows the weights and the shown odds add up to 100%",
		Run = function()
			local pool = Config.MysteryGifts.Gift
			local counts = {}
			local next = seeded(4)
			local total = 20000
			for _ = 1, total do
				local _, index = GiftRewards.pick(pool, next)
				counts[index] = (counts[index] or 0) + 1
			end
			local weight = 0
			for _, outcome in pool do
				weight += outcome.Weight
			end
			for index, outcome in pool do
				expect.near((counts[index] or 0) / total, outcome.Weight / weight, 0.012, `outcome {index}`)
			end
			local sum = 0
			for _, group in GiftRewards.odds(pool) do
				sum += group.Chance
			end
			expect.near(sum, 1, 1e-9, "odds sum")
			local odds = GiftRewards.odds(pool)
			expect.equal(odds[1].Kind, "Potion", "potions first")
			expect.equal(odds[1].Item, "LuckPotion", "each potion has its own odds")
			expect.equal(GiftRewards.percent(odds[1].Chance), "20%", "Luck Potion 20%")
			expect.equal(#odds, 6, "three potions, CE, two slip tiers")
			expect.equal(GiftRewards.percent(0.005), "0.5%", "small odds keep a decimal")
		end,
	},
	{
		Name = "gift config: every tier, pool, lantern and potion exists; the login relic is exclusive",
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
			local problems = {}
			for _, list in {
				GiftRewards.validate(Config.PlaytimeGifts, known, "PlaytimeGifts"),
				GiftRewards.validate(Config.LoginCalendar, known, "LoginCalendar"),
				GiftRewards.validate(Config.MysteryGifts.Gift, known, "MysteryGifts.Gift"),
			} do
				for _, problem in list do
					table.insert(problems, problem)
				end
			end
			expect.equal(table.concat(problems, "; "), "", "no config problems")
			for _, outcome in Config.MysteryGifts.Gift do
				expect.truthy(outcome.Mystery == nil, "a mystery outcome never opens another mystery")
				local kinds = 0
				for _ in outcome.Potions or {} do
					kinds += 1
				end
				-- The tile shows one icon and chance per potion outcome (GiftRewards.odds).
				expect.truthy(kinds <= 1, "a mystery outcome holds at most one kind of potion")
			end
			local relic = Config.LoginRelic
			expect.truthy(RelicConfig.ById[relic.Id] ~= nil, "login relic exists")
			expect.truthy(MutationConfig.isExclusive(relic.Mutation), "login relic variant is exclusive")
		end,
	},
	{
		Name = "fortune slip floor rises with Rebirths, never lowers a gift's own tier (Dec 11)",
		Run = function()
			local ids = {}
			for _, tier in RarityConfig.Tiers do
				table.insert(ids, tier.Id)
			end
			local floors = Config.SlipFloors
			expect.equal(GiftRewards.slipTier("Rare", 0, floors, ids), "Rare", "Rare before any Rebirth")
			expect.equal(GiftRewards.slipTier("Rare", 1, floors, ids), "Epic", "Epic from Rebirth 1")
			expect.equal(GiftRewards.slipTier("Epic", 2, floors, ids), "Epic", "Epic at Rebirth 2")
			expect.equal(GiftRewards.slipTier("Rare", 3, floors, ids), "Legendary", "Legendary from Rebirth 3")
			expect.equal(GiftRewards.slipTier("Legendary", 0, floors, ids), "Legendary", "a higher gift tier wins")
			expect.equal(GiftRewards.slipTier("Legendary", 9, floors, ids), "Legendary", "still Legendary at Rebirth 9")
			expect.equal(GiftRewards.slipTier("Rare", 10, floors, ids), "Mythic", "Mythic from Rebirth 10")
			expect.equal(GiftRewards.slipTier("Rare", 10, floors, ids, true), "Legendary", "a held slip never turns Mythic")
			expect.equal(GiftRewards.slipTier("Mythic", 0, floors, ids, true), "Mythic", "a held Mythic stays")
			for _, floor in floors do
				expect.truthy(table.find(ids, floor.Tier) ~= nil, `floor tier {floor.Tier} exists`)
			end
		end,
	},
}
