-- Backpack "Slips" tab (Dec 30): the Fortune Slips you hold, one big card per kind like the potions
-- next door: the slip on a turning sunburst in its rarity's colour, its count in a badge, what it
-- promises in a few big words, and Use (SlipUse: the menu closes, the slip burns, its roll plays).
-- Kinds your Rebirths have already lifted past are not shown (Config.SlipFloors: you can't hold one);
-- a Mythic one only once you hold it. Counts come from the Item_<slip> attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local GiftRewards = require(ReplicatedStorage.Shared.GiftRewards)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local SlipUse = require(script.Parent.SlipUse)
local UIKit = require(script.Parent.UIKit)

local SlipsTab = {}

local STRIP_HEIGHT = 40
-- A page lower than this (before the menu's scale) goes without the strip.
local SHORT_PAGE = 300
local MAX_CARD = 340
-- What a card holds, at this size; the whole block is scaled to fit the card.
local BODY = Vector2.new(272, 352)
local ART = 168
local STRIP_TEXT = "From Daily Login, Playtime and Mystery gifts. Rebirths make your slips stronger."

type Card = {
	Slip: ItemConfig.Slip,
	Frame: Frame,
	Fit: UIScale,
	Badge: Frame,
	Count: TextLabel,
	Art: ImageLabel?,
	Rays: ImageLabel,
	Use: TextButton,
	UseLabel: TextLabel,
}

local TIER_IDS = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end

-- How many slips of every kind the player holds (the red badge on the Backpack).
function SlipsTab.Total(player: Player): number
	local total = 0
	for _, slip in ItemConfig.Slips do
		total += (player:GetAttribute(`Item_{slip.Id}`) :: any) or 0
	end
	return total
end

-- Calls `callback(total)` now and whenever a slip comes or goes.
function SlipsTab.Watch(player: Player, callback: (number) -> ())
	for _, slip in ItemConfig.Slips do
		player:GetAttributeChangedSignal(`Item_{slip.Id}`):Connect(function()
			callback(SlipsTab.Total(player))
		end)
	end
	callback(SlipsTab.Total(player))
end

function SlipsTab.Build(page: Frame): { Refresh: () -> () }
	local player = Players.LocalPlayer
	local bright = UIKit.Bright
	local white = Color3.new(1, 1, 1)
	local cards: { Card } = {}

	local row = UIKit.create("Frame", {
		Name = "Cards",
		Size = UDim2.new(1, 0, 1, -(STRIP_HEIGHT + 10)),
		BackgroundTransparency = 1,
		Parent = page,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 14),
		}),
	})
	local strip = UIKit.create("Frame", {
		Name = "Strip",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, -8, 0, STRIP_HEIGHT),
		BackgroundColor3 = bright.Inset,
		Parent = page,
	}, { UIKit.corner(STRIP_HEIGHT // 2) })
	UIKit.ink(strip, 3, true)
	local stripText = UIKit.label({
		Name = "Text",
		Text = STRIP_TEXT,
		TextColor3 = bright.TextSoft,
		TextSize = 17,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(14, 9),
		Size = UDim2.new(1, -28, 1, -18),
		Parent = strip,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 17, Parent = stripText })

	-- AbsoluteSize includes the menu's own UIScale; the strip's fixed height gives it.
	local function fit()
		local outer = strip.AbsoluteSize.Y / STRIP_HEIGHT
		if outer <= 0 then
			return
		end
		local short = page.AbsoluteSize.Y / outer < SHORT_PAGE
		strip.Visible = not short
		row.Size = UDim2.new(1, 0, 1, if short then 0 else -(STRIP_HEIGHT + 10))
		for _, card in cards do
			local size = card.Frame.AbsoluteSize / outer
			card.Fit.Scale = math.clamp(math.min(size.X / BODY.X, (size.Y - 8) / BODY.Y), 0.4, 1.35)
		end
	end

	local function refresh()
		local floor = GiftRewards.slipTier(TIER_IDS[1], player:GetAttribute("Rebirths") or 0, Config.SlipFloors, TIER_IDS)
		local floorIndex = RarityConfig.IndexById[floor] or 1
		local shown = 0
		for _, card in cards do
			local count = (player:GetAttribute(`Item_{card.Slip.Id}`) :: any) or 0
			local gifted = card.Slip.Tier ~= "Mythic" and (RarityConfig.IndexById[card.Slip.Tier] or 0) >= floorIndex
			card.Frame.Visible = count > 0 or gifted
			shown += if card.Frame.Visible then 1 else 0
			card.Count.Text = `x{count}`
			card.Badge.BackgroundColor3 = if count > 0 then bright.Red else bright.Gray
			if card.Art then
				card.Art.ImageTransparency = if count > 0 then 0 else 0.45
			end
			card.Rays.ImageTransparency = if count > 0 then 0.15 else 0.7
			card.UseLabel.Text = if count > 0 then "Use" else "None yet"
			UIKit.skinChunky(card.Use, if count > 0 then "Green" else "Gray")
			Motion.setDisabled(card.Use, count <= 0)
		end
		for _, card in cards do
			card.Frame.Size = UDim2.new(1 / math.max(shown, 1), -14, 1, -4)
		end
		task.defer(fit)
	end

	for index, slip in ItemConfig.Slips do
		local color = UIKit.tierColor(slip.Tier)
		local frame = UIKit.create("Frame", {
			Name = slip.Id,
			LayoutOrder = index,
			BackgroundColor3 = white,
			Parent = row,
		}, {
			UIKit.corner(18),
			UIKit.create("UISizeConstraint", { MaxSize = Vector2.new(MAX_CARD, 10000) }),
			UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(white, 0.3), color:Lerp(bright.BodyLow, 0.45)) }),
		})
		UIKit.ink(frame, 4, true)
		local bodyFit = UIKit.create("UIScale", { Name = "Fit" })
		local body = UIKit.create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(BODY.X, BODY.Y),
			Parent = frame,
		}, { bodyFit })
		local rays = UIKit.create("ImageLabel", {
			Name = "Rays",
			Image = UIKit.Images.Rays,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 96),
			Size = UDim2.fromOffset(ART + 90, ART + 90),
			Parent = body,
		})
		local art = Icons.image(body, slip.Icon, ART)
		if art then
			art.AnchorPoint = Vector2.new(0.5, 0.5)
			art.Position = UDim2.new(0.5, 0, 0, 96)
			art.ZIndex = 2
		end
		local badge = UIKit.create("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, ART / 2 + 4, 0, 30),
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 3,
			Parent = body,
		}, {
			UIKit.corner(17),
			UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 11) }),
		})
		UIKit.ink(badge, 2.5, true)
		local count = UIKit.inkLabel({
			Name = "Count",
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			ZIndex = 4,
			Parent = badge,
		}, 2.5)
		UIKit.inkLabel({
			Name = "Title",
			Text = slip.Name,
			TextSize = 32,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 188),
			Size = UDim2.new(1, 0, 0, 36),
			ZIndex = 2,
			Parent = body,
		}, 4)
		UIKit.inkLabel({
			Name = "Promise",
			Text = ItemConfig.slipPromise(slip),
			TextSize = 26,
			TextColor3 = Color3.fromRGB(255, 232, 64),
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 226),
			Size = UDim2.new(1, 0, 0, 30),
			ZIndex = 2,
			Parent = body,
		}, 3.5)
		UIKit.label({
			Name = "Line",
			Text = "One free roll, guaranteed",
			TextSize = 18,
			TextColor3 = bright.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 258),
			Size = UDim2.new(1, 0, 0, 22),
			ZIndex = 2,
			Parent = body,
		})
		local use, useLabel = UIKit.chunkyButton({
			Name = `Use_{slip.Id}`,
			Text = "Use",
			TextSize = 28,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -20, 0, 54),
			Corner = 16,
			Parent = body,
		}, "Green", function()
			if ((player:GetAttribute(`Item_{slip.Id}`) :: any) or 0) > 0 then
				SlipUse.Use(slip.Id)
			end
		end)
		table.insert(cards, {
			Slip = slip,
			Frame = frame,
			Fit = bodyFit,
			Badge = badge,
			Count = count,
			Art = if art and art:IsA("ImageLabel") then art else nil,
			Rays = rays,
			Use = use,
			UseLabel = useLabel,
		})
		frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	end
	page:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	SlipsTab.Watch(player, refresh)
	player:GetAttributeChangedSignal("Rebirths"):Connect(refresh)

	-- On screen = this page and every frame above it are visible.
	local function onScreen(): boolean
		local node: Instance? = page
		while node and node:IsA("GuiObject") do
			if not node.Visible then
				return false
			end
			node = node.Parent
		end
		return true
	end
	RunService.Heartbeat:Connect(function(dt)
		if not onScreen() then
			return
		end
		for _, card in cards do
			card.Rays.Rotation = (card.Rays.Rotation + dt * 14) % 360
		end
	end)

	return { Refresh = refresh }
end

return SlipsTab
