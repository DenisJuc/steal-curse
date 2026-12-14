-- Friend bonus (Config.Friends): Luck x(1 + LuckPerFriend per Roblox friend in this server, up to
-- MaxFriends). Friendships are checked once per pair when someone joins (IsFriendsWith is a web
-- call) and the count is mirrored as FriendLuckPercent for the HUD chip. Players who came in one
-- Roblox Party (Player.PartyId, read on the server) count too (Config.Social.PartyCountsAsFriends),
-- even if they aren't Roblox friends yet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local DataService = require(script.Parent.DataService)
local MultiplierService = require(script.Parent.MultiplierService)

local FriendService = {}

-- Everyone counted for a player: Roblox friends and party members. `real` keeps the Roblox
-- friendships, so a party link can be dropped when the party breaks up.
local friends: { [Player]: { [Player]: boolean } } = {}
local real: { [Player]: { [Player]: boolean } } = {}

local function count(player: Player): number
	local n = 0
	for other in friends[player] or {} do
		if other.Parent then
			n += 1
		end
	end
	return math.min(n, Config.Friends.MaxFriends)
end

-- Luck per friend: the base plus the Kindred Spirits skill.
local function perFriend(player: Player): number
	local data = DataService.Get(player)
	local rank = if data then data.Skills.Kindred or 0 else 0
	return Config.Friends.LuckPerFriend + SkillConfig.kindredBonus(rank)
end

local fakeCount: { [Player]: number } = {}

local function friendCount(player: Player): number
	return math.min(fakeCount[player] or count(player), Config.Friends.MaxFriends)
end

local function refresh(player: Player)
	if not player.Parent then
		return
	end
	player:SetAttribute("FriendLuckPercent", math.floor(friendCount(player) * perFriend(player) * 100 + 0.5))
	MultiplierService.Refresh(player)
end

-- Kindred Spirits rank changed.
function FriendService.Refresh(player: Player)
	refresh(player)
end

local function link(a: Player, b: Player)
	friends[a] = friends[a] or {}
	friends[b] = friends[b] or {}
	friends[a][b] = true
	friends[b][a] = true
	refresh(a)
	refresh(b)
end

local function samePartyAs(player: Player, other: Player): boolean
	local ok, a = pcall(function()
		return player.PartyId
	end)
	local okOther, b = pcall(function()
		return other.PartyId
	end)
	return ok and okOther and type(a) == "string" and a ~= "" and a == b
end

-- Links `player` with everyone in this server from the same party, and drops party links to
-- players no longer in it (unless they're Roblox friends).
local function linkParty(player: Player)
	if not Config.Social.PartyCountsAsFriends then
		return
	end
	for other in table.clone(friends[player] or {}) do
		if not (real[player] and real[player][other]) and not samePartyAs(player, other) then
			friends[player][other] = nil
			if friends[other] then
				friends[other][player] = nil
			end
			refresh(other)
		end
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and samePartyAs(player, other) then
			link(player, other)
		end
	end
	refresh(player)
end

local function onJoin(player: Player)
	friends[player] = friends[player] or {}
	linkParty(player)
	-- A party can form after the join (the leader invites from inside the game).
	pcall(function()
		player:GetPropertyChangedSignal("PartyId"):Connect(function()
			linkParty(player)
		end)
	end)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			task.spawn(function()
				local ok, result = pcall(player.IsFriendsWith, player, other.UserId)
				if ok and result == true and player.Parent and other.Parent then
					real[player] = real[player] or {}
					real[other] = real[other] or {}
					real[player][other] = true
					real[other][player] = true
					link(player, other)
				end
			end)
		end
	end
	refresh(player)
end

-- Studio /friends command: pretend `n` friends are in the server.
function FriendService.SetFake(player: Player, n: number)
	fakeCount[player] = if n > 0 then n else nil
	refresh(player)
end

function FriendService.Init()
	MultiplierService.Register("Luck", "Friends", function(player)
		return 1 + friendCount(player) * perFriend(player)
	end)
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
	-- The Kindred Spirits rank comes with the save, which can load after the friends were linked.
	DataService.OnPlayerLoaded(refresh)
	Players.PlayerRemoving:Connect(function(player: Player)
		local mine = friends[player]
		friends[player] = nil
		for other in real[player] or {} do
			if real[other] then
				real[other][player] = nil
			end
		end
		real[player] = nil
		fakeCount[player] = nil
		for other in mine or {} do
			if friends[other] then
				friends[other][player] = nil
			end
			refresh(other)
		end
	end)
end

return FriendService
