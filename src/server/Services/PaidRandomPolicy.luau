-- Paid random items policy (Config.PaidRandom; Dec 15, Denis: "grey out for restricted and add
-- details too"). On join, asks PolicyService whether this player's region restricts paid random
-- items and mirrors the answer as the PaidRandomRestricted attribute (the Shop greys those cards out
-- from it). The Shop's buy button for a paid random item doesn't prompt Roblox itself: it sends
-- RequestPurchase, and the server prompts only when the player is allowed. Until the answer is
-- known, and when PolicyService keeps failing, the player counts as restricted.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local LuckOdds = require(ReplicatedStorage.Shared.LuckOdds)
local GamePassService = require(script.Parent.GamePassService)
local RemoteGuard = require(script.Parent.RemoteGuard)

local PaidRandomPolicy = {}

local ATTRIBUTE = "PaidRandomRestricted"
local ATTEMPTS = 3

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
-- Never wait for it: a place synced before this remote was added (Rojo not restarted) would hang
-- the whole server boot here, before the map is built (Dec 15: Denis fell forever in Studio).
local RequestPurchase = Remotes:FindFirstChild("RequestPurchase") :: RemoteEvent?
if not RequestPurchase then
	local created = Instance.new("RemoteEvent")
	created.Name = "RequestPurchase"
	created.Parent = Remotes
	RequestPurchase = created
end
assert(RequestPurchase and RequestPurchase:IsA("RemoteEvent"), "[PaidRandomPolicy] RequestPurchase must be a RemoteEvent")

local function check(player: Player)
	player:SetAttribute(ATTRIBUTE, true)
	for attempt = 1, ATTEMPTS do
		local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
		if not player.Parent then
			return
		end
		-- Only a real yes/no counts; anything else retries and stays restricted (GPT rev23).
		if ok and type(info) == "table" and type(info.ArePaidRandomItemsRestricted) == "boolean" then
			player:SetAttribute(ATTRIBUTE, info.ArePaidRandomItemsRestricted)
			return
		end
		if attempt < ATTEMPTS then
			task.wait(2 * attempt)
		else
			warn(`[PaidRandomPolicy] PolicyService failed for {player.UserId}; paid random items stay off: {info}`)
		end
	end
end

function PaidRandomPolicy.IsRestricted(player: Player): boolean
	return player:GetAttribute(ATTRIBUTE) ~= false
end

-- Prompts Roblox's purchase for a paid random shop item (pass or product) if the player may buy it.
local function request(player: Player, name: unknown)
	if type(name) ~= "string" or not LuckOdds.isRegulated(name) then
		return
	end
	if PaidRandomPolicy.IsRestricted(player) then
		return
	end
	local passId = Config.GamePasses[name]
	if type(passId) == "number" and passId > 0 then
		if not GamePassService.Owns(player, name) then
			MarketplaceService:PromptGamePassPurchase(player, passId)
		end
		return
	end
	local productId = Config.DevProducts[name]
	if type(productId) == "number" and productId > 0 then
		MarketplaceService:PromptProductPurchase(player, productId)
	end
end

function PaidRandomPolicy.Init()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(check, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(check, player)
	end
	RemoteGuard.Event(RequestPurchase, request, "Settings")
end

return PaidRandomPolicy
