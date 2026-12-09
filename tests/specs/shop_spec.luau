-- Shop config (Config.Shop, Config.GamePasses): every card points at a real pass, product, potion
-- or lantern, and the Starter Pack is worth more than the Potion Bundle.

local fs = require("@lune/fs")

local Config = require("../../src/shared/Config")
local ItemConfig = require("../../src/shared/ItemConfig")
local MutationConfig = require("../../src/shared/MutationConfig")
local RelicConfig = require("../../src/shared/RelicConfig")
local expect = require("../lib/expect")

local SHOP = Config.Shop

return {
	{
		Name = "Starter Pack: a pass key, real potions, a real lantern and a title",
		Run = function()
			local starter = SHOP.Starter
			expect.truthy(Config.GamePasses[starter.Name] ~= nil, "StarterPack pass key")
			local count = 0
			for id, n in starter.Potions do
				expect.truthy(ItemConfig.ById[id] ~= nil, `{id} is a potion`)
				count += n
			end
			local bundle = 0
			for _, n in SHOP.PotionBundle do
				bundle += n
			end
			expect.truthy(count > bundle, "more potions than the Potion Bundle")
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
				local multiplier = `x{string.format("%g", mutation.IncomeMultiplier)}`
				expect.truthy(string.find(text or "", multiplier, 1, true) ~= nil, `{id} line names {multiplier}`)
			end
			expect.equal(MutationConfig.effectText("Corrupted"), "Corrupted: x2 income from this relic", "wording")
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
}
