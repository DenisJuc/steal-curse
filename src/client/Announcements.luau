-- Server-wide messages for very rare finds (GDD 3.1, 12.2): one colored system line in chat, and
-- for everyone but the finder (who gets their own reveal) a top banner with name, relic and odds.
-- The server decides what is announced (Config.Announce); this only formats it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RevealController = require(script.Parent.Controllers.RevealController)
local Banner = require(script.Parent.UI.Banner)
local Odds = require(script.Parent.UI.Odds)
local RewardPop = require(script.Parent.UI.RewardPop)
local UIKit = require(script.Parent.UI.UIKit)
local Sounds = require(script.Parent.Sounds)

local Announce = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Announce") :: RemoteEvent
local RareFeed = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RareFeed") :: RemoteEvent
local ServerLuckBought = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ServerLuckBought") :: RemoteEvent
local EventSummoned = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EventSummoned") :: RemoteEvent
local PurchaseThanks = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PurchaseThanks") :: RemoteEvent

-- How long a bought Starter Pack's potions wait for its relic's card to come up.
local STARTER_CARD_SECONDS = 6

local Announcements = {}

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- What a pass or product just gave you (ShopService PurchaseThanks; Dec 14 tester: nothing said a
-- bought pass or a pass code had worked). Passes: a banner with the pass's icon and what it does;
-- the Starter Pack: its relic's card, then the rest of it as icons.
-- Potions: their chips fly into the Backpack. Server Luck and events have their own announcements.
local function thanks(kind: unknown, name: unknown)
	if type(name) ~= "string" then
		return
	end
	local shop = Config.Shop
	if kind == "Pass" then
		if name == shop.Starter.Name then
			local starter = shop.Starter
			-- Its relic's card says EXCLUSIVE and STARTER PACK: that is the announcement. The rest flies
			-- in once that card is closed (RewardPop waits while one is up).
			task.spawn(function()
				local stopAt = os.clock() + STARTER_CARD_SECONDS
				while not RevealController.IsShowingLarge() and os.clock() < stopAt do
					task.wait(0.1)
				end
				RewardPop.Show(RewardPop.entries({ Potions = starter.Potions, Lantern = starter.Lantern, Title = starter.RewardTitle }), UIKit.Colors.Gold, false)
			end)
			return
		end
		for _, entry in shop.Passes do
			if entry.Name == name then
				Banner.Show("PASS UNLOCKED", `{entry.Title}: {entry.Text}`, rgb(entry.Color), 2, entry.Icon)
				return
			end
		end
	elseif kind == "Product" then
		local potions = if name == "LuckPotion" then { LuckPotion = 1 } elseif name == "PotionBundle" then shop.PotionBundle else nil
		if potions then
			RewardPop.Show(RewardPop.entries({ Potions = potions }), UIKit.Colors.Gold, false)
		end
	end
end

local function escape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

-- Rare Finds chat tab (RareFeedService): one line per rare find, from this server or another one.
-- Falls back to the normal chat if the tab's channel isn't there.
local function rareLine(payload: any, here: boolean)
	if type(payload) ~= "table" or type(payload.Id) ~= "string" or type(payload.Name) ~= "string" then
		return
	end
	local relic = RelicConfig.ById[payload.Id]
	if not relic then
		return
	end
	local mutation = if type(payload.Mutation) == "string" then payload.Mutation else nil
	local size = if payload.Size == "Huge" or payload.Size == "Titanic" then payload.Size else nil
	local tier = RarityConfig.Get(relic.Tier)
	local color = if mutation then UIKit.mutationColor(mutation) else UIKit.tierColor(relic.Tier)
	local text = `{escape(payload.Name)} found {escape(Odds.displayName(relic.Id, mutation, size))}`
		.. ` ({if tier then tier.Name else relic.Tier}, {Format.odds(Odds.baseItem(relic.Id))})`
	local where = if here then "" else ` <font color="#A89CB8">\u{00B7} another server</font>`
	local channels = TextChatService:FindFirstChild("TextChannels")
	local target = channels and (channels:FindFirstChild("RareFinds") or channels:FindFirstChild("RBXGeneral"))
	if target and target:IsA("TextChannel") then
		target:DisplaySystemMessage(`<font color="#{color:ToHex()}"><b>\u{2726} {text}</b></font>{where}`)
	end
end

function Announcements.Start()
	PurchaseThanks.OnClientEvent:Connect(thanks)
	RareFeed.OnClientEvent:Connect(function(payload: unknown, here: unknown)
		rareLine(payload, here == true)
	end)
	-- A bought event: one chat line (the event's own banner and beam come from ZoneBeacon).
	EventSummoned.OnClientEvent:Connect(function(name: unknown, eventId: unknown, renewed: unknown)
		if type(name) ~= "string" or type(eventId) ~= "string" then
			return
		end
		local minutes = math.floor(Config.ZoneEvents.Duration / 60)
		local suffix = if renewed == true then ` {minutes} more minutes added.` else ""
		local channels = TextChatService:FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral")
		if general and general:IsA("TextChannel") then
			general:DisplaySystemMessage(`<font color="#FFC24A"><b>{escape(name)} summoned an event for everyone!{suffix}</b></font>`)
		end
	end)
	ServerLuckBought.OnClientEvent:Connect(function(name: unknown, seconds: unknown)
		if type(name) ~= "string" or type(seconds) ~= "number" then
			return
		end
		Banner.Show("SERVER LUCK!", `{name} boosted everyone's luck x2 for {Format.duration(seconds)}`, UIKit.Colors.Gold, 2, "PotionLuck")
	end)
	Announce.OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" or type(payload.Id) ~= "string" or type(payload.Name) ~= "string" then
			return
		end
		local relic = RelicConfig.ById[payload.Id]
		if not relic then
			return
		end
		local mutation = if type(payload.Mutation) == "string" then payload.Mutation else nil
		local tier = RarityConfig.Get(relic.Tier)
		local color = if mutation then UIKit.mutationColor(mutation) else UIKit.tierColor(relic.Tier)
		-- The chat line is the Rare Finds tab's now (RareFeed below); this keeps the banner.
		if payload.UserId ~= Players.LocalPlayer.UserId then
			local size = if type(payload.Size) == "string" then payload.Size else nil
			Banner.Show(
				`{string.upper(if tier then tier.Name else relic.Tier)} FIND!`,
				`{payload.Name} sealed {Odds.displayName(relic.Id, mutation, size)}  ·  {Format.odds(Odds.baseItem(relic.Id))}`,
				color,
				2,
				"Diamond"
			)
			-- A Cosmic find is heard by the whole server.
			if relic.Tier == "Cosmic" then
				Sounds.Play("RevealLarge")
			end
		end
	end)
end

return Announcements
