-- Paid random items policy (Dec 15): the Shop's Details popup shows every rarity's chance as a
-- percentage, now and with the boost. These are the numbers it draws (LuckOdds).

local BalanceTrials = require("../../src/shared/BalanceTrials")
local Config = require("../../src/shared/Config")
local ItemConfig = require("../../src/shared/ItemConfig")
local LuckOdds = require("../../src/shared/LuckOdds")
local RollMath = require("../../src/shared/RollMath")
local SoftCapRarity = require("../../src/shared/SoftCapRarity")
local rules = require("../lib/rules")
local expect = require("../lib/expect")

local function sum(rows): number
	local total = 0
	for _, row in rows do
		total += row.Probability
	end
	return total
end

local function context(luck: number, sampler): RollMath.Context
	return RollMath.contextFor(rules, { FullLuck = luck, RarityFocus = "MaxLuck", Sampler = sampler })
end

return {
	{
		Name = "luck odds: every shop item that changes a roll is regulated, and only those",
		Run = function()
			for _, name in { "DoubleLuck", "StarterPack", "PotionBundle", "LuckPotion", "ServerLuck", "EventBloodMoon", "EventStarFall", "EventSpiritStorm", "FasterSeal" } do
				expect.truthy(LuckOdds.isRegulated(name), `{name} changes what a roll gives`)
				local effect = LuckOdds.effectOf(name)
				expect.truthy(effect.Kind == "Luck" or effect.Kind == "Mutation" or effect.Kind == "Rolls", `{name} kind`)
				expect.truthy(type(effect.Text) == "string" and #effect.Text > 0, `{name} explains itself`)
				if effect.Kind == "Luck" or effect.Kind == "Mutation" then
					expect.truthy(type(effect.Factor) == "number" and effect.Factor > 1, `{name} factor`)
				end
				if effect.Event then
					local found = false
					for _, event in Config.ZoneEvents.Events do
						found = found or event.Id == effect.Event
					end
					expect.truthy(found, `{name} names a real event`)
				end
			end
			for _, name in { "MoreIncome", "AutoEquip", "GoldenPedestal" } do
				expect.equal(LuckOdds.isRegulated(name), false, `{name} doesn't touch the odds`)
			end
			-- Every shop item is either regulated or listed above as not.
			local shopNames = { Config.Shop.Starter.Name, Config.Shop.ServerLuck.Name }
			for _, list in { Config.Shop.Passes, Config.Shop.Products, Config.Shop.Events } do
				for _, entry in list do
					table.insert(shopNames, entry.Name)
				end
			end
			for _, name in shopNames do
				local known = LuckOdds.isRegulated(name) or name == "MoreIncome" or name == "AutoEquip" or name == "GoldenPedestal"
				expect.truthy(known, `new shop item {name}: decide whether it is a paid random item`)
			end
		end,
	},
	{
		Name = "luck odds: the factors match what the game really does",
		Run = function()
			local potion = ItemConfig.ById.LuckPotion
			for _, name in { "StarterPack", "PotionBundle", "LuckPotion" } do
				expect.equal(LuckOdds.effectOf(name).Factor, potion.Value, `{name} potion factor`)
			end
			expect.equal(LuckOdds.effectOf("StarterPack").Potions, Config.Shop.Starter.Potions.LuckPotion, "Starter Pack luck potions")
			expect.equal(LuckOdds.effectOf("PotionBundle").Potions, Config.Shop.PotionBundle.LuckPotion, "bundle luck potions")
			expect.equal(LuckOdds.effectOf("DoubleLuck").Factor, Config.Shop.DoubleLuckFactor, "pass")
			expect.equal(LuckOdds.effectOf("ServerLuck").Factor, Config.Shop.ServerLuckFactor, "server luck")
		end,
	},
	{
		Name = "luck odds: rarity rows add up to 100% on both samplers, and more luck moves odds up",
		Run = function()
			SoftCapRarity.syncFromTrials()
			for _, sampler in { "Ladder", BalanceTrials.raritySampler() } do
				for _, luck in { 1, 2, 40, 1e6 } do
					local rows = LuckOdds.tierRows(context(luck, sampler))
					expect.truthy(math.abs(sum(rows) - 1) < 1e-9, `{sampler} luck {luck} sums to {sum(rows)}`)
				end
				local base = LuckOdds.tierRows(context(10, sampler))
				local doubled = LuckOdds.tierRows(context(20, sampler))
				local last = #base
				expect.truthy(doubled[last].Probability > base[last].Probability, `{sampler}: x2 luck makes Cosmic likelier`)
				expect.truthy(doubled[1].Probability <= base[1].Probability, `{sampler}: x2 luck never makes Common likelier`)
			end
		end,
	},
	{
		Name = "luck odds: a boost replaces its source, an event stacks under the cap, a running one adds no luck",
		Run = function()
			local sources = { { Name = "CoreLuck", Value = 5 }, { Name = "Potion", Value = 2 }, { Name = "Event", Value = 1 } }
			expect.equal(LuckOdds.luckWith(10, sources, "Potion", 2, true), 10, "potion already running")
			expect.equal(LuckOdds.luckWith(10, sources, "Potion", 2), 10, "a second potion doesn't stack")
			expect.equal(LuckOdds.luckWith(10, sources, "ServerLuck", 2), 20, "server luck doubles")
			expect.equal(LuckOdds.luckWith(10, sources, "Event", 1.5), 15, "blood moon x1.5")
			local capped = { { Name = "Event", Value = Config.Luck.MaxEvent } }
			expect.equal(LuckOdds.luckWith(9, capped, "Event", 1.5), 9, "events stay under Config.Luck.MaxEvent")
		end,
	},
	{
		Name = "luck odds: percentages keep 4 digits under 1% and never round to 0 or 100",
		Run = function()
			expect.equal(LuckOdds.percent(0), "0%", "zero")
			expect.equal(LuckOdds.percent(1), "100%", "all")
			expect.equal(LuckOdds.percent(0.5), "50.00%", "half")
			expect.equal(LuckOdds.percent(0.0525), "5.25%", "a few percent")
			expect.equal(LuckOdds.percent(0.0042), "0.4200%", "under one percent")
			expect.equal(LuckOdds.percent(1 / 5.5e15), "0.00000000000001818%", "a Cosmic")
			expect.equal(LuckOdds.percent(0.99999), "99.99%", "almost all is not 100%")
		end,
	},
	{
		Name = "luck odds: relic rows add up to their rarity, favour missing relics, and first finds stay plain",
		Run = function()
			SoftCapRarity.syncFromTrials()
			local ctx = context(2, BalanceTrials.raritySampler())
			ctx.MutationRank = 3
			ctx.MutationChance = 0.1
			local tiers = LuckOdds.tierRows(ctx)
			-- Found: every Common but one, nothing else.
			local discovered = {}
			local commons = {}
			for _, relic in require("../../src/shared/RelicConfig").Relics do
				if relic.Tier == "Common" then
					table.insert(commons, relic.Id)
				end
			end
			for index = 2, #commons do
				discovered[commons[index]] = 1
			end
			local relics, mutations = LuckOdds.relicRows(ctx, discovered, 5)
			for _, tier in tiers do
				local total = 0
				for _, row in relics[tier.Id] do
					total += row.Probability
				end
				expect.truthy(math.abs(total - tier.Probability) < 1e-12, `{tier.Id} relics sum to the rarity`)
			end
			local plain, _ = LuckOdds.relicRows(ctx, discovered, 1)
			local missing, missingPlain = 0, 0
			for _, row in relics.Common do
				if row.Id == commons[1] then
					missing = row.Probability
				end
			end
			for _, row in plain.Common do
				if row.Id == commons[1] then
					missingPlain = row.Probability
				end
			end
			expect.truthy(missing > missingPlain, "the missing Common weighs more")
			local mutated = 0
			for _, p in mutations do
				mutated += p
			end
			expect.truthy(mutated > 0, "found relics can mutate")
			local found = 0
			for _, rows in relics do
				for _, row in rows do
					if row.Found then
						found += row.Probability
					end
				end
			end
			expect.truthy(mutated < found, "a first find is never mutated")
		end,
	},
}
