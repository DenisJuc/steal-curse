-- Lantern and title perks (Dec 15, Config.CosmeticPerks / shared CosmeticPerks). The worn lantern
-- ("Lantern" attribute, LanternService) and the shown title ("Title" attribute, TitleService) each
-- give one small perk; the two add per kind and apply once:
--   Luck    the "Wardrobe" Luck source (not Lasting Luck: swapping a lantern never opens a zone)
--   Income  the "Wardrobe" Income source (additive, like every income bonus)
--   Haste   a ScanService interval hook
--   Spawns  SignalService regen (CosmeticPerkService.SpawnFactor)
--   Bind    BindService hold time (CosmeticPerkService.BindFactor)
-- Both attributes are set only by the server, so they are trusted here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CosmeticPerks = require(ReplicatedStorage.Shared.CosmeticPerks)
local MultiplierService = require(script.Parent.MultiplierService)
local ScanService = require(script.Parent.ScanService)

local CosmeticPerkService = {}

local function worn(player: Player): (string?, string?)
	local lantern = player:GetAttribute("Lantern")
	local title = player:GetAttribute("Title")
	return if type(lantern) == "string" then lantern else nil, if type(title) == "string" then title else nil
end

local function total(player: Player, kind: CosmeticPerks.Kind): number
	local lantern, title = worn(player)
	return CosmeticPerks.total(lantern, title, kind)
end

-- Multiplies the spirit regen time (1 / 1.12 with +12% spawns).
function CosmeticPerkService.SpawnFactor(player: Player): number
	return 1 / (1 + total(player, "Spawns"))
end

-- Multiplies the bind hold time (0.9 with +10% faster binds).
function CosmeticPerkService.BindFactor(player: Player): number
	return 1 - total(player, "Bind")
end

function CosmeticPerkService.Init()
	MultiplierService.Register("Luck", "Wardrobe", function(player)
		return 1 + total(player, "Luck")
	end)
	MultiplierService.Register("Income", "Wardrobe", function(player)
		return total(player, "Income")
	end)
	ScanService.SetIntervalHook("Wardrobe", function(player)
		return 1 / (1 + total(player, "Haste"))
	end)

	local function watch(player: Player)
		for _, name in { "Lantern", "Title" } do
			player:GetAttributeChangedSignal(name):Connect(function()
				MultiplierService.Refresh(player)
				ScanService.RefreshInterval(player)
			end)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return CosmeticPerkService
