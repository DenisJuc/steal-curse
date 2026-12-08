-- Rare Finds chat tab (Dec 8, Denis: "a server chat, global chat and a chat only for rare things
-- people roll"). Normal chat is the server chat. This adds a "RareFinds" TextChannel shown as its
-- own tab: game lines only, from every server. Nobody can type in it (ShouldDeliverCallback drops
-- every player message), so no player text ever crosses servers.
-- A find qualifies by Config.RareFeed. Local finds go straight to this server's players; each
-- server also publishes on MessagingService (at most one line every PublishGap seconds), and the
-- other servers show it marked as from another server. Fails quietly where MessagingService is
-- unavailable (local Studio).

local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)

local Feed = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RareFeed") :: RemoteEvent

local RareFeedService = {}

local TOPIC = "RareFinds"
local CHANNEL = "RareFinds"
local MIN_INDEX = RarityConfig.IndexById[Config.RareFeed.MinTier] or math.huge
local HUGE_MIN_INDEX = RarityConfig.IndexById[Config.RareFeed.HugeMinTier] or math.huge

export type Find = { Id: string, Mutation: string?, Size: string? }

local channel: TextChannel? = nil
local lastPublish = -math.huge
local subscribed = false

-- How rare a find is for the feed (nil = not posted): tier first, then size, then mutation.
local function score(find: Find): number?
	local relic = RelicConfig.ById[find.Id]
	local index = relic and RarityConfig.IndexById[relic.Tier]
	if not index then
		return nil
	end
	local qualifies = index >= MIN_INDEX
		or find.Size == "Titanic"
		or (find.Size == "Huge" and index >= HUGE_MIN_INDEX)
	if not qualifies then
		return nil
	end
	local sizeBonus = if find.Size == "Titanic" then 0.6 elseif find.Size == "Huge" then 0.3 else 0
	return index + sizeBonus + (if find.Mutation then 0.1 else 0)
end

local function valid(payload: any): boolean
	return type(payload) == "table"
		and type(payload.Name) == "string"
		and #payload.Name <= 40
		and type(payload.Id) == "string"
		and RelicConfig.ById[payload.Id] ~= nil
		and (payload.Mutation == nil or type(payload.Mutation) == "string")
		and (payload.Size == nil or payload.Size == "Huge" or payload.Size == "Titanic")
end

-- The rarest qualifying find of a batch goes in the feed (one line per batch at most).
function RareFeedService.PostBatch(player: Player, finds: { Find })
	if not Config.RareFeed.Enabled then
		return
	end
	local best: Find? = nil
	local bestScore = -math.huge
	for _, find in finds do
		local value = score(find)
		if value and value > bestScore then
			best, bestScore = find, value
		end
	end
	if not best then
		return
	end
	local payload = {
		Name = player.DisplayName,
		Id = best.Id,
		Mutation = best.Mutation,
		Size = best.Size,
		Job = game.JobId,
	}
	Feed:FireAllClients(payload, true)
	local now = os.clock()
	if subscribed and now - lastPublish >= Config.RareFeed.PublishGap then
		lastPublish = now
		task.spawn(function()
			pcall(function()
				MessagingService:PublishAsync(TOPIC, payload)
			end)
		end)
	end
end

local function makeChannel()
	local folder = TextChatService:WaitForChild("TextChannels", 15)
	if not folder then
		return
	end
	local made = Instance.new("TextChannel")
	made.Name = CHANNEL
	-- Read-only: player messages are never delivered here.
	made.ShouldDeliverCallback = function()
		return false
	end
	made.Parent = folder
	channel = made
	local tabs = TextChatService:FindFirstChildOfClass("ChannelTabsConfiguration")
	if tabs then
		tabs.Enabled = true
	end
	local function join(player: Player)
		pcall(function()
			made:AddUserAsync(player.UserId)
		end)
	end
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
end

function RareFeedService.Init()
	if not Config.RareFeed.Enabled then
		return
	end
	task.spawn(makeChannel)
	task.spawn(function()
		local ok = pcall(function()
			MessagingService:SubscribeAsync(TOPIC, function(message)
				local payload = message.Data
				if not valid(payload) or payload.Job == game.JobId then
					return
				end
				Feed:FireAllClients({
					Name = payload.Name,
					Id = payload.Id,
					Mutation = payload.Mutation,
					Size = payload.Size,
				}, false)
			end)
		end)
		subscribed = ok
	end)
end

-- The channel instance (nil until made); for tests and debug.
function RareFeedService.Channel(): TextChannel?
	return channel
end

return RareFeedService
