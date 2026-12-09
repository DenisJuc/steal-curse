-- Shop config (Config.Shop, Config.GamePasses): every card points at a real pass, product, potion
-- or lantern, and the Starter Pack is worth more than the Potion Bundle.

local Config = require("../../src/shared/Config")
local ItemConfig = require("../../src/shared/ItemConfig")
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
