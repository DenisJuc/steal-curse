-- Shop config (Config.Shop, Config.GamePasses): every card points at a real pass, product, potion
-- or lantern, the Starter Pack is worth more than the Potion Bundle, what its relic and the Golden
-- Pedestal earn, and how an opening of the Shop is counted (ShopFunnel).

local fs = require("@lune/fs")

local Config = require("../../src/shared/Config")
local Economy = require("../../src/shared/Economy")
local ItemConfig = require("../../src/shared/ItemConfig")
local MutationConfig = require("../../src/shared/MutationConfig")
local RarityConfig = require("../../src/shared/RarityConfig")
local RelicConfig = require("../../src/shared/RelicConfig")
local ShopFunnel = require("../../src/shared/ShopFunnel")
local expect = require("../lib/expect")
local RelicIncome = require("../lib/relicIncome")

local SHOP = Config.Shop

return {
	{
		Name = "Starter Pack: a pass key, real potions, a real lantern and a title",
		Run = function()
			local starter = SHOP.Starter
			expect.truthy(Config.GamePasses[starter.Name] ~= nil, "StarterPack pass key")
			for id in starter.Potions do
				expect.truthy(ItemConfig.ById[id] ~= nil, `{id} is a potion`)
			end
			-- The pack costs less than the bundle and has its relic too, so it never has fewer potions.
			for id, n in SHOP.PotionBundle do
				expect.truthy((starter.Potions[id] or 0) >= n, `at least the bundle's {id}s`)
			end
			local lantern = false
			for _, each in Config.Lanterns.List do
				lantern = lantern or each.Id == starter.Lantern
			end
			expect.truthy(lantern, "lantern exists")
			expect.truthy(type(starter.RewardTitle) == "string" and starter.RewardTitle ~= "", "title")
		end,
	},
	{
		Name = "Starter Pack relic: a real relic in an exclusive variant that never rolls",
		Run = function()
			local relic = SHOP.Starter.Relic
			expect.truthy(RelicConfig.ById[relic.Id] ~= nil, `{relic.Id} is a relic`)
			local mutation = MutationConfig.ById[relic.Mutation]
			expect.truthy(mutation ~= nil, `{relic.Mutation} is a variant`)
			expect.truthy(MutationConfig.isExclusive(relic.Mutation), "variant is exclusive")
			for _, rolled in MutationConfig.Mutations do
				expect.truthy(rolled.Id ~= relic.Mutation, "exclusive variant is not in the roll list")
				expect.truthy(not MutationConfig.isExclusive(rolled.Id), `{rolled.Id} is not exclusive`)
			end
			expect.truthy(mutation.IncomeMultiplier > 1, "it earns more than the plain relic")
			-- Dec 30: a relic only the pack gives, called by its own name alone.
			expect.truthy(RelicConfig.isExclusive(relic.Id), "nothing else gives it")
			expect.equal(MutationConfig.prefix(relic.Mutation), "", "no variant word in front")
			expect.equal(MutationConfig.prefix("Golden"), "Golden ", "rolled variants keep theirs")
			expect.equal(MutationConfig.prefix(nil), "", "plain relics have none")
			expect.equal(fs.isFile(`assets/RelicModels/{relic.Id}.rbxmx`), true, "its model is in the game")
		end,
	},
	{
		Name = "Starter Pack relic: earns as much as the best other relic, never less than its own",
		Run = function()
			local pack = SHOP.Starter.Relic
			local share = MutationConfig.matchShare(pack.Mutation)
			expect.equal(share, 1, "the pack's relic keeps up with the best one")
			local own = RelicIncome.of(pack.Id, pack.Mutation)
			expect.equal(Economy.matchedIncome(own, 0, share), own, "alone: its own income")
			expect.equal(Economy.matchedIncome(own, own / 2, share), own, "a weaker best relic: its own income")
			-- Next to a better relic it earns exactly as much as that one.
			local followed = 0
			for _, relic in RelicConfig.Relics do
				for _, size in { "Normal", "Huge", "Titanic" } do
					local best = RelicIncome.of(relic.Id, "Abyssal", if size == "Normal" then nil else size)
					local earns = Economy.matchedIncome(own, best, share)
					expect.equal(earns, math.max(own, best), `{size} {relic.Id}`)
					if best > own then
						followed += 1
					end
				end
			end
			expect.truthy(followed > 0, "some relics are better than its own income")
			-- Nothing that rolls follows the best relic.
			for _, rolled in MutationConfig.Mutations do
				expect.equal(MutationConfig.matchShare(rolled.Id), nil, `{rolled.Id} earns its own income`)
			end
			expect.equal(MutationConfig.matchShare(nil), nil, "a plain relic earns its own income")
			expect.equal(Economy.matchedIncome(5, 100, nil), 5, "no share: its own income")
		end,
	},
	{
		Name = "Golden Pedestal: what it shows earns more, and Equip Best puts the best relic there",
		Run = function()
			expect.equal(SHOP.GoldenIncomeFactor, 1.5, "+50%, as its card and the store page say")
			local views = {}
			for slot = 1, 6 do
				views[slot] = { Locked = false, Multiplier = 4 }
			end
			views[Config.Plots.GoldenSlot] = { Locked = false, Multiplier = 4 * SHOP.GoldenIncomeFactor, Prefer = true }
			local candidates = {}
			for key = 1, 8 do
				table.insert(candidates, { Key = key, Income = key * 10, Group = tostring(key) })
			end
			local plan = Economy.equipBest(views, candidates, { Max = 3, Share = 0.5 })
			expect.equal(plan[Config.Plots.GoldenSlot], 8, "the best relic goes on the Golden Pedestal")
		end,
	},
	{
		Name = "Potion Bundle: three of each, on the shelf once the Starter Pack is owned",
		Run = function()
			for _, item in ItemConfig.Items do
				expect.equal(SHOP.PotionBundle[item.Id], 3, `3 {item.Name}s`)
			end
			local bundle = nil
			for _, entry in SHOP.Products do
				expect.truthy(entry.Name ~= "LuckPotion", "the single Luck Potion is off the shelf")
				if entry.Name == "PotionBundle" then
					bundle = entry
				end
			end
			assert(bundle, "the bundle has a card")
			expect.equal(bundle.NeedsPass, SHOP.Starter.Name, "waits for the Starter Pack")
			expect.truthy(Config.GamePasses[bundle.NeedsPass] ~= nil, "NeedsPass is a pass")
			for index, content in bundle.Contents do
				expect.equal(content.Text, "x3", `content {index} says x3`)
			end
			-- Kept as a product: a late receipt and the testers' code still grant it.
			expect.truthy((Config.DevProducts.LuckPotion or 0) > 0, "Luck Potion product id kept")
		end,
	},
	{
		Name = "Starter Pack relic: its variant has its own installed aura, rolled variants have none",
		Run = function()
			local layers = MutationConfig.auraFor(SHOP.Starter.Relic.Mutation)
			expect.truthy(layers ~= nil and #layers > 0, "exclusive variant has aura layers")
			for _, layer in layers or {} do
				expect.equal(fs.isFile(`assets/VFX/Auras/{layer.Effect}.rbxmx`), true, `{layer.Effect} installed`)
				if layer.Tint then
					expect.truthy(string.match(layer.Tint, "^#%x%x%x%x%x%x$") ~= nil, `{layer.Effect} tint is a hex colour`)
				end
			end
			for _, rolled in MutationConfig.Mutations do
				expect.equal(MutationConfig.auraFor(rolled.Id), nil, `{rolled.Id} keeps the relic's own aura`)
			end
			expect.equal(MutationConfig.auraFor(nil), nil, "plain relic has no variant aura")
		end,
	},
	{
		Name = "every variant explains what it does, with its income multiplier",
		Run = function()
			for id, mutation in MutationConfig.ById do
				local text = MutationConfig.effectText(id)
				expect.truthy(text ~= nil, `{id} has an effect line`)
				-- One that keeps up with the best relic says so instead of its own (lower) multiplier.
				local says = if mutation.MatchBest then "best relic" else `x{string.format("%g", mutation.IncomeMultiplier)}`
				expect.truthy(string.find(text or "", says, 1, true) ~= nil, `{id} line names {says}`)
				expect.equal(MutationConfig.incomeTag(id), if mutation.MatchBest then "= BEST" else says, `{id} tag`)
			end
			expect.equal(MutationConfig.effectText("Corrupted"), "Corrupted: x2 income from this relic", "wording")
			expect.equal(MutationConfig.effectText("Treasure"), "Treasure: always earns as much as your best relic", "wording")
			expect.equal(MutationConfig.incomeTag(nil), "", "plain relic has no tag")
			expect.equal(MutationConfig.effectText(nil), nil, "plain relic has no line")
		end,
	},
	{
		Name = "every shop card names a configured pass or product",
		Run = function()
			for _, entry in SHOP.Passes do
				expect.truthy(Config.GamePasses[entry.Name] ~= nil, `{entry.Name} pass`)
			end
			for _, entry in SHOP.Products do
				expect.truthy(Config.DevProducts[entry.Name] ~= nil, `{entry.Name} product`)
			end
			for _, entry in SHOP.Events do
				expect.truthy(Config.DevProducts[entry.Name] ~= nil, `{entry.Name} product`)
			end
			expect.truthy(Config.DevProducts[SHOP.ServerLuck.Name] ~= nil, "Server Luck product")
			expect.equal(SHOP.Passes[1].Name, "DoubleLuck", "2x Luck is the first pass")
		end,
	},
	{
		Name = "shop funnel: each step once per opening, in order, a skipped one filled in",
		Run = function()
			local try = ShopFunnel.open("a", "Button", 100)
			assert(try, "the Shop button is a source")
			expect.equal(try.Source, "Shop button", "what the dashboard shows")
			expect.equal(table.concat(ShopFunnel.reach(try, "Opened"), ","), "1", "opened")
			expect.equal(#ShopFunnel.reach(try, "Opened"), 0, "opened only once")
			expect.equal(table.concat(ShopFunnel.reach(try, "Bought"), ","), "2,3", "bought counts the tap too")
			expect.equal(#ShopFunnel.reach(try, "Tapped"), 0, "nothing goes out twice or backwards")
			expect.equal(#ShopFunnel.reach(try, "Nope"), 0, "an unknown step sends nothing")
			expect.truthy(ShopFunnel.isOpen(try, 100 + ShopFunnel.TrySeconds), "still the same visit")
			expect.truthy(not ShopFunnel.isOpen(try, 101 + ShopFunnel.TrySeconds), "a later purchase is not this visit's")
			expect.truthy(not ShopFunnel.isOpen(nil, 0), "never opened")
			expect.truthy(ShopFunnel.isReopen(try, 99 + ShopFunnel.ReopenSeconds), "shut and opened again: one visit")
			expect.truthy(not ShopFunnel.isReopen(try, 100 + ShopFunnel.ReopenSeconds), "a new visit")
			expect.truthy(not ShopFunnel.isReopen(nil, 0), "the first visit")
		end,
	},
	{
		Name = "shop funnel: only our own sources count, and the stages split newcomers from regulars",
		Run = function()
			for _, wrong in { "Nope", "", 5, true, {} } :: { any } do
				expect.equal(ShopFunnel.open("a", wrong, 0), nil, `source {tostring(wrong)}`)
			end
			expect.equal(ShopFunnel.open("a", nil, 0), nil, "no source")
			local stages = {}
			for _, rebirths in { 0, 1, 4, 5, 19, 20, 60 } do
				table.insert(stages, ShopFunnel.stage(rebirths))
			end
			expect.equal(
				table.concat(stages, "|"),
				"Before Rebirth 1|Rebirth 1-4|Rebirth 1-4|Rebirth 5-19|Rebirth 5-19|Rebirth 20+|Rebirth 20+",
				"stages"
			)
			expect.truthy(Config.RemoteLimits.ShopOpened ~= nil, "the remote has its own limit")
		end,
	},
	{
		Name = "Exclusive relics: never rolled or counted, but real relics with a real income",
		Run = function()
			local rolled = {}
			for _, relic in RelicConfig.Relics do
				rolled[relic.Id] = true
				expect.truthy(relic.Exclusive == nil, `{relic.Id} rolls, so it isn't exclusive`)
			end
			for _, relic in RelicConfig.Exclusive do
				expect.truthy(rolled[relic.Id] == nil, `{relic.Id} never rolls`)
				expect.equal(RelicConfig.ById[relic.Id], relic)
				expect.equal(RelicConfig.isExclusive(relic.Id), true)
				expect.truthy(relic.Exclusive ~= nil, `{relic.Id} says where it comes from`)
				expect.truthy(rolled[relic.IncomeLike :: string] == true, `{relic.Id} is priced like a rolled relic`)
				expect.truthy(RarityConfig.IndexById[relic.Tier] ~= nil, `{relic.Id} tier`)
			end
			expect.equal(RelicConfig.isExclusive("Kunay"), false)
			expect.equal(RelicConfig.isExclusive(nil), false)
		end,
	},
}
