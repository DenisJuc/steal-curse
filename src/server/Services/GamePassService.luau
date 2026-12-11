-- Game passes (Config.GamePasses: name -> pass id). Ownership is checked when a player joins (a
-- failed lookup is retried a few times, so a paid pass is not lost for the session) and again after
-- an in-game purchase, mirrored as a "Pass<Name>" attribute for the client and announced with
-- GameEvents "GamePassChanged" (player, name, owned, purchased). `purchased` is true only for a buy
-- made this session (and the Studio /gamepass command), not for a pass found at join, so listeners
-- can do one-time "just bought" things (Auto Equip switches itself on) without overriding saved
-- settings on every join.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GameEvents = require(script.Parent.GameEvents)

local GamePassService = {}

local owned: { [Player]: { [string]: boolean } } = {}
-- Passes whose ownership is settled for this player (the lookup answered, or gave up).
local known: { [Player]: { [string]: boolean } } = {}

function GamePassService.Owns(player: Player, name: string): boolean
	local passes = owned[player]
	return passes ~= nil and passes[name] == true
end

-- Whether `name`'s ownership is settled for this player: false while Roblox's lookup is still
-- running or retrying (Owns says false then too). PedestalService keeps the Golden Pedestal's
-- relic safe from selling until this is true (Dec 11 review).
function GamePassService.Known(player: Player, name: string): boolean
	local passes = known[player]
	return passes ~= nil and passes[name] == true
end

-- Seconds to wait before each retry of a failed ownership lookup.
local RETRY_WAITS = { 2, 5, 15 }

-- Purchases, the join check and the Studio /gamepass command. `purchased`: bought just now.
function GamePassService.SetOwned(player: Player, name: string, on: boolean, purchased: boolean?)
	local passes = owned[player]
	if not passes or Config.GamePasses[name] == nil or passes[name] == on then
		return
	end
	passes[name] = on
	player:SetAttribute(`Pass{name}`, on)
	GameEvents.Fire("GamePassChanged", player, name, on, purchased == true)
	-- After the listeners ran (PedestalService rebuilds the board with the Golden Pedestal in it).
	if known[player] then
		known[player][name] = true
	end
end

local function check(player: Player)
	owned[player] = {}
	known[player] = {}
	local settled = known[player]
	for name, id in Config.GamePasses do
		player:SetAttribute(`Pass{name}`, false)
		if id > 0 then
			task.spawn(function()
				for attempt = 0, #RETRY_WAITS do
					if attempt > 0 then
						task.wait(RETRY_WAITS[attempt])
					end
					if not player.Parent then
						return
					end
					local ok, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, id)
					if ok then
						if result == true then
							GamePassService.SetOwned(player, name, true)
						end
						settled[name] = true
						return
					end
					warn(`[GamePassService] Could not check pass {name} for {player.Name} (try {attempt + 1}): {result}`)
				end
				settled[name] = true
			end)
		else
			settled[name] = true
		end
	end
end

function GamePassService.Init()
	Players.PlayerAdded:Connect(check)
	for _, player in Players:GetPlayers() do
		check(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		known[player] = nil
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for name, id in Config.GamePasses do
			if id == passId then
				GamePassService.SetOwned(player, name, true, true)
			end
		end
	end)
end

return GamePassService
