-- ProgressObjective: the single next-goal line on the HUD (server-authoritative).

local ProgressObjective = require("../../src/shared/ProgressObjective")
local expect = require("../lib/expect")

return {
	{
		Name = "Rebirth ready wins over everything",
		Run = function()
			local obj = ProgressObjective.pick({
				CE = 500_000_000,
				RebirthCost = 400_000_000,
				Rebirths = 1,
				AffordableShopBuys = 3,
				DiscoveredCount = 12,
				CodexTotal = 92,
			})
			expect.equal(obj and obj.Kind, "Rebirth", "rebirth")
			expect.truthy(obj and string.find(obj.Text, "Rebirth 2", 1, true), obj and obj.Text)
		end,
	},
	{
		Name = "affordable shop buys point at upgrades",
		Run = function()
			local obj = ProgressObjective.pick({
				CE = 1_000,
				RebirthCost = 400_000_000,
				AffordableShopBuys = 2,
				DiscoveredCount = 12,
				CodexTotal = 92,
			})
			expect.equal(obj and obj.Kind, "Upgrade", "upgrade")
		end,
	},
	{
		Name = "RebirthSave once the shop is quiet and CE is 15%+ of the cost",
		Run = function()
			local save = ProgressObjective.pick({
				CE = 80_000_000,
				RebirthCost = 400_000_000,
				IncomePerSec = 20_000,
				AffordableShopBuys = 0,
			})
			expect.equal(save and save.Kind, "RebirthSave", "save")
			expect.truthy(save and string.find(save.Text, "20%", 1, true), save and save.Text)
			expect.truthy(save and save.Detail and string.find(save.Detail, "income", 1, true), save and save.Detail)

			local shopOpen = ProgressObjective.pick({
				CE = 80_000_000,
				RebirthCost = 400_000_000,
				IncomePerSec = 20_000,
				AffordableShopBuys = 2,
			})
			expect.truthy(shopOpen and shopOpen.Kind ~= "RebirthSave", "shop buys block save")
		end,
	},
	{
		Name = "early game points at sealing and the Index",
		Run = function()
			local obj = ProgressObjective.pick({
				DiscoveredCount = 12,
				CodexTotal = 92,
				AffordableShopBuys = 0,
				CE = 1_000,
				RebirthCost = 400_000_000,
			})
			expect.equal(obj and obj.Kind, "Scan", "seal/index")
			expect.truthy(obj and string.find(obj.Text, "12/92", 1, true), obj and obj.Text)
		end,
	},
	{
		Name = "full Index falls back to keep sealing",
		Run = function()
			local obj = ProgressObjective.pick({
				DiscoveredCount = 92,
				CodexTotal = 92,
				AffordableShopBuys = 0,
				CE = 1_000,
				RebirthCost = 400_000_000,
			})
			expect.equal(obj and obj.Id, "Seal", "seal")
		end,
	},
}
