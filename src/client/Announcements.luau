-- Server-wide messages for very rare finds (GDD 3.1, 12.2): one colored system line in chat, and
-- for everyone but the finder (who gets their own reveal) a top banner with name, relic and odds.
-- The server decides what is announced (Config.Announce); this only formats it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RevealController = require(script.Parent.Controllers.RevealController)
local Banner = require(script.Parent.UI.Banner)
local Odds = require(script.Parent.UI.Odds)
local PurchaseWindow = require(script.Parent.UI.PurchaseWindow)
local RewardPop = require(script.Parent.UI.RewardPop)
local UIKit = require(script.Parent.UI.UIKit)
local UnlockShow = require(script.Parent.UI.UnlockShow)
local Sounds = require(script.Parent.Sounds)

local Announce = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Announce") :: RemoteEvent
local RareFeed = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RareFeed") :: RemoteEvent
local ServerLuckBought = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ServerLuckBought") :: RemoteEvent
local EventSummoned = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EventSummoned") :: RemoteEvent
local PurchaseThanks = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PurchaseThanks") :: RemoteEvent

-- How long the rest of a Starter Pack waits for its relic's card (a pack handed out on joining shows
-- after the intro).
local PACK_SECONDS = 180
-- A banner about somebody else that waited longer than this (a menu was open) is old news.
local NEWS_SECONDS = 60

local Announcements = {}

local closeMenus: () -> () = function() end

-- A purchase's show waits for Roblox's own window to be gone.
local function windowClosed(): boolean
	return not PurchaseWindow.IsOpen()
end

local function rgb(values: { number }?): Color3
	return if values then Color3.fromRGB(values[1], values[2], values[3]) else UIKit.Colors.Gold
end

-- The show for a product: its potions, or what it does for the whole server.
local function productShow(name: string): UnlockShow.Show?
	local shop = Config.Shop
	local potions = if name == "LuckPotion" then { LuckPotion = 1 } elseif name == "PotionBundle" then shop.PotionBundle else nil
	if potions then
		local pictures = {}
		for _, item in ItemConfig.Items do
			local count = (potions :: { [string]: number })[item.Id]
			if count then
				table.insert(pictures, { Icon = `Potion{item.Effect}`, Count = `x{count}` })
			end
		end
		return {
			Pictures = pictures,
			Ribbon = "YOU GOT",
			Title = if name == "PotionBundle" then "Potion Bundle" else "Luck Potion",
			Text = "In your Backpack, use them whenever you want",
			Color = UIKit.Colors.Gold,
			ToBackpack = true,
		}
	end
	local serverLuck = shop.ServerLuck
	if name == serverLuck.Name then
		return {
			Pictures = { { Icon = serverLuck.Icon } },
			Ribbon = "FOR EVERYONE!",
			Title = serverLuck.Title,
			Text = serverLuck.Text,
			Color = rgb(serverLuck.Color),
		}
	end
	for _, entry in shop.Events do
		if entry.Name == name then
			local zone = nil
			for _, each in Config.ZoneEvents.Events do
				if each.Id == entry.Event then
					zone = each
				end
			end
			return {
				Pictures = { { Icon = entry.Icon } },
				Ribbon = "FOR EVERYONE!",
				Title = if zone then zone.Name else entry.Event,
				Text = if zone then `{zone.Effect} for the whole server` else nil,
				Color = rgb(if zone then zone.Color else nil),
			}
		end
	end
	return nil
end

-- What a purchase just gave you (ShopService PurchaseThanks; Dec 14 tester: nothing said a bought pass
-- had worked). Dec 30 (Denis: "animations for when they buy it and auto-close shop for a smooth
-- transition"): the menus close and the thing itself slams onto the screen (UnlockShow). The Starter
-- Pack opens its chest and its relic's card by itself (RevealController); the rest of it flies in after.
-- `new`: the parts of a Starter Pack given just now ({ Relic, Lantern, Potions, Title }); without a relic
-- there is no card to wait for.
local function thanks(kind: unknown, name: unknown, new: any)
	if type(name) ~= "string" then
		return
	end
	local shop = Config.Shop
	if kind == "Starter" then
		local starter = shop.Starter
		closeMenus()
		local parts = if type(new) == "table" then new else {}
		task.spawn(function()
			local stopAt = os.clock() + PACK_SECONDS
			while parts.Relic and not RevealController.PackShown() and os.clock() < stopAt do
				task.wait(0.2)
			end
			local entries = RewardPop.entries({
				Potions = if parts.Potions then starter.Potions else nil,
				Lantern = if parts.Lantern then starter.Lantern else nil,
				Title = if parts.Title then starter.RewardTitle else nil,
			})
			-- The lantern with the picture it has on the shop's card.
			for _, entry in entries do
				for _, content in if entry.Icon == "Lantern" then starter.Contents else {} do
					if content.Text == entry.Label then
						entry.Icon = content.Icon
					end
				end
			end
			-- It waits for the card itself to close.
			RewardPop.Show(entries, UIKit.Colors.Gold, false)
		end)
	elseif kind == "Pass" then
		for _, entry in shop.Passes do
			if entry.Name == name then
				closeMenus()
				UnlockShow.Play({
					Pictures = { { Icon = entry.Icon } },
					Ribbon = "UNLOCKED!",
					Title = entry.Title,
					Text = entry.Text,
					Color = rgb(entry.Color),
					Ready = windowClosed,
				})
				return
			end
		end
	elseif kind == "Product" then
		local show = productShow(name)
		if show then
			show.Ready = windowClosed
			closeMenus()
			UnlockShow.Play(show)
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

function Announcements.Start(callbacks: { CloseMenus: () -> () })
	closeMenus = callbacks.CloseMenus
	PurchaseThanks.OnClientEvent:Connect(thanks)
	-- Bought: the shop is gone by the time Roblox's window is.
	PurchaseWindow.Start(closeMenus)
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
	ServerLuckBought.OnClientEvent:Connect(function(name: unknown, seconds: unknown, buyerId: unknown)
		-- The buyer gets the big show instead (thanks).
		if type(name) ~= "string" or type(seconds) ~= "number" or buyerId == Players.LocalPlayer.UserId then
			return
		end
		Banner.Show("SERVER LUCK!", `{name} boosted everyone's luck x2 for {Format.duration(seconds)}`, UIKit.Colors.Gold, 2, "PotionLuck", { KeepSeconds = NEWS_SECONDS })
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
				"Diamond",
				{ KeepSeconds = NEWS_SECONDS }
			)
			-- A Cosmic find is heard by the whole server.
			if relic.Tier == "Cosmic" then
				Sounds.Play("RevealLarge")
			end
		end
	end)
end

return Announcements
