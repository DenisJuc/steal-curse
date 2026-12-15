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

	-- Roll speed worn when the current roll started charging. Taking roll-speed gear off (to put
	-- luck gear on before the roll lands) starts the roll over; putting it on only speeds up the
	-- rest of the charge (Dec 15, GPT 6.3 review of the perks).
	local haste: { [Player]: number } = {}
	local function watch(player: Player)
		haste[player] = total(player, "Haste")
		for _, name in { "Lantern", "Title" } do
			player:GetAttributeChangedSignal(name):Connect(function()
				MultiplierService.Refresh(player)
				local now = total(player, "Haste")
				local before = haste[player] or 0
				haste[player] = now
				if now < before - 1e-9 then
					ScanService.ResetCharge(player)
				else
					ScanService.RefreshInterval(player)
				end
			end)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		haste[player] = nil
	end)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return CosmeticPerkService
