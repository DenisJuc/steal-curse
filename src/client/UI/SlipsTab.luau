-- Backpack "Slips" tab (Dec 30): the Fortune Slips you hold, one big card per kind like the potions
-- next door: the slip on a turning sunburst in its rarity's colour, its count in a badge, what it
-- promises in a few big words, and Use (SlipUse: the menu closes, the slip burns, its roll plays).
-- Kinds your Rebirths have already lifted past are not shown (Config.SlipFloors: you can't hold one).
-- The one no gift names by itself (Mythic) says from which Rebirth gifts give it. Counts come from the
-- Item_<slip> attributes. Moves like the potions (CardMotion): dealt in, floating, and the rarer the
-- slip the more it twinkles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local GiftRewards = require(ReplicatedStorage.Shared.GiftRewards)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local CardMotion = require(script.Parent.CardMotion)
local Motion = require(script.Parent.Motion)
local SlipUse = require(script.Parent.SlipUse)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)
local UnlockShow = require(script.Parent.UnlockShow)

local SlipsTab = {}

local STRIP_HEIGHT = 40
-- A page lower than this (before the menu's scale) goes without the strip.
local SHORT_PAGE = 300
local MAX_CARD = 340
-- What a card holds, at this size; the whole block is scaled to fit the card, and on a tall narrow one
-- (four kinds) it grows up to MAX_BODY high with a bigger slip.
local BODY = Vector2.new(272, 352)
local MAX_BODY = 560
local ART = 168
local ART_Y = 96
local WORDS_Y = 188
local DEAL_EVERY = 0.07
-- Seconds the slip has to leap before the menu closes and it burns.
local LEAP = 0.2
-- A used slip's picture is off its card this long (the menu closes meanwhile).
local AWAY = 0.7
local STRIP_TEXT = "From gifts, spirit hunts, offering boxes and Bounties. The more you Rebirth, the stronger the ones you find."

type Card = {
	Slip: ItemConfig.Slip,
	-- The list places the slot; the card moves inside it (CardMotion.deal).
	Slot: Frame,
	Frame: Frame,
	Body: Frame,
	Words: Frame,
	-- The slip's middle and size on the body.
	At: Vector2,
	Side: number,
	Fit: UIScale,
	Badge: Frame,
	Count: TextLabel,
	Art: CardMotion.Art?,
	Rays: ImageLabel,
	Use: TextButton,
	UseLabel: TextLabel,
	Held: number,
	Hover: boolean,
	-- Seconds until the next twinkle, and between two of them.
	NextTwinkle: number,
	TwinkleEvery: number,
}

local TIER_IDS = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end

-- The Rebirth from which gifts give a tier's slips, for tiers above the best slip a gift names.
local FROM_REBIRTH: { [string]: number } = {}
do
	local best = 0
	for _, gifts in { Config.LoginCalendar, Config.PlaytimeGifts, Config.MysteryGifts.Gift } :: { { any } } do
		for _, gift in gifts do
			best = math.max(best, if gift.Slip then RarityConfig.IndexById[gift.Slip] or 0 else 0)
		end
	end
	for _, floor in Config.SlipFloors do
		if (RarityConfig.IndexById[floor.Tier] or 0) > best then
			FROM_REBIRTH[floor.Tier] = floor.Rebirths
		end
	end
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
			local size = card.Slot.AbsoluteSize / outer
			local scale = math.clamp(math.min(size.X / BODY.X, (size.Y - 8) / BODY.Y), 0.4, 1.35)
			card.Fit.Scale = scale
			local tall = math.clamp((size.Y - 24) / scale, BODY.Y, MAX_BODY)
			local extra = tall - BODY.Y
			card.Body.Size = UDim2.fromOffset(BODY.X, tall)
			card.Side = ART + extra * 0.45
			card.At = Vector2.new(BODY.X / 2, ART_Y + extra * 0.4)
			card.Rays.Position = UDim2.fromOffset(card.At.X, card.At.Y)
			card.Rays.Size = UDim2.fromOffset(card.Side + 90, card.Side + 90)
			if card.Art then
				card.Art.Holder.Position = card.Rays.Position
				card.Art.Holder.Size = UDim2.fromOffset(card.Side, card.Side)
			end
			card.Badge.Position = UDim2.fromOffset(math.min(card.At.X + card.Side / 2 + 4, BODY.X - 34), card.At.Y - card.Side * 0.4)
			card.Words.Position = UDim2.fromOffset(0, WORDS_Y + extra * 0.7)
		end
	end

	local function refresh()
		local rebirths = (player:GetAttribute("Rebirths") :: any) or 0
		local floor = GiftRewards.slipTier(TIER_IDS[1], rebirths, Config.SlipFloors, TIER_IDS)
		local floorIndex = RarityConfig.IndexById[floor] or 1
		local shown = 0
		for _, card in cards do
			local count = (player:GetAttribute(`Item_{card.Slip.Id}`) :: any) or 0
			local from = FROM_REBIRTH[card.Slip.Tier] or 0
			card.Slot.Visible = count > 0 or (RarityConfig.IndexById[card.Slip.Tier] or 0) >= floorIndex
			shown += if card.Slot.Visible then 1 else 0
			if card.Held ~= count then
				if not CardMotion.calm() then
					Motion.punch(card.Badge, if count > card.Held then 6 else -4)
				end
				card.Held = count
			end
			card.Count.Text = `x{count}`
			card.Badge.BackgroundColor3 = if count > 0 then bright.Red else bright.Gray
			if card.Art then
				card.Art.Image.ImageTransparency = if count > 0 then 0 else 0.45
			end
			card.Rays.ImageTransparency = if count > 0 then 0.15 else 0.7
			card.UseLabel.Text = if count > 0 then "Use" elseif rebirths < from then `Rebirth {from}` else "None yet"
			UIKit.skinChunky(card.Use, if count > 0 then "Green" else "Gray")
			Motion.setDisabled(card.Use, count <= 0)
		end
		for _, card in cards do
			card.Slot.Size = UDim2.new(1 / math.max(shown, 1), -14, 1, -4)
		end
		task.defer(fit)
	end

	-- A slip is on its way out: another tap waits.
	local leaping = false
	for index, slip in ItemConfig.Slips do
		local color = UIKit.tierColor(slip.Tier)
		local slot = UIKit.create("Frame", {
			Name = `{slip.Id}Slot`,
			LayoutOrder = index,
			BackgroundTransparency = 1,
			Parent = row,
		}, { UIKit.create("UISizeConstraint", { MaxSize = Vector2.new(MAX_CARD, 10000) }) })
		local frame = UIKit.create("Frame", {
			Name = slip.Id,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = white,
			Parent = slot,
		}, {
			UIKit.corner(18),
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
			Parent = body,
		})
		local art = CardMotion.art(body, slip.Icon)
		local badge = UIKit.create("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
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
		local words = UIKit.create("Frame", {
			Name = "Words",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 92),
			ZIndex = 2,
			Parent = body,
		})
		UIKit.inkLabel({
			Name = "Title",
			Text = slip.Name,
			TextSize = 32,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 36),
			Parent = words,
		}, 4)
		UIKit.inkLabel({
			Name = "Promise",
			Text = ItemConfig.slipPromise(slip),
			TextSize = 26,
			TextColor3 = Color3.fromRGB(255, 232, 64),
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 38),
			Size = UDim2.new(1, 0, 0, 30),
			Parent = words,
		}, 3.5)
		UIKit.label({
			Name = "Line",
			Text = "One free roll, guaranteed",
			TextSize = 18,
			TextColor3 = bright.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 70),
			Size = UDim2.new(1, 0, 0, 22),
			Parent = words,
		})
		local card: Card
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
			if leaping or ((player:GetAttribute(`Item_{slip.Id}`) :: any) or 0) <= 0 then
				return
			end
			local from: UnlockShow.Place? = nil
			if art and not CardMotion.calm() then
				leaping = true
				CardMotion.hop(art, 2.4)
				CardMotion.ring(body, card.At, card.Side * 1.7, white, 8)
				CardMotion.burst(body, card.At, 14, card.Side * 0.9, 26, color:Lerp(white, 0.4))
				task.wait(LEAP)
				leaping = false
				if frame.AbsoluteSize.X > 0 and onScreen() then
					local picture = art.Image
					from = {
						At = picture.AbsolutePosition + picture.AbsoluteSize / 2,
						Side = picture.AbsoluteSize.X,
						Turn = picture.AbsoluteRotation,
					}
					-- It is off the card until the menu has closed.
					art.Holder.Visible = false
					task.delay(AWAY, function()
						art.Holder.Visible = true
					end)
				end
			end
			SlipUse.Use(slip.Id, from)
		end)
		card = {
			Slip = slip,
			Slot = slot,
			Frame = frame,
			Body = body,
			Words = words,
			At = Vector2.new(BODY.X / 2, ART_Y),
			Side = ART,
			Fit = bodyFit,
			Badge = badge,
			Count = count,
			Art = art,
			Rays = rays,
			Use = use,
			UseLabel = useLabel,
			Held = 0,
			Hover = false,
			NextTwinkle = index * 0.2,
			TwinkleEvery = 1.5 / index,
		}
		table.insert(cards, card)
		frame.MouseEnter:Connect(function()
			card.Hover = true
		end)
		frame.MouseLeave:Connect(function()
			card.Hover = false
		end)
		slot:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	end
	page:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	SlipsTab.Watch(player, refresh)
	player:GetAttributeChangedSignal("Rebirths"):Connect(refresh)

	local pictures = {}
	for _, slip in ItemConfig.Slips do
		table.insert(pictures, slip.Icon)
	end
	CardMotion.preload(pictures)

	local clock, wasShown = 0, false
	-- Before the frame is drawn, so a page that just opened never shows its cards at rest first.
	RunService.RenderStepped:Connect(function(dt)
		local shown = onScreen()
		if shown and not wasShown then
			local turn = 0
			for index, card in cards do
				if card.Slot.Visible then
					local wait = turn * DEAL_EVERY
					turn += 1
					CardMotion.deal(card.Frame, wait, Vector2.new(0, 110))
					if card.Art and not CardMotion.calm() then
						local holder = card.Art.Holder
						task.delay(wait + 0.16, function()
							Spring.impulse(holder, 2.4, 0.24, { Rotation = if index % 2 == 0 then -200 else 200 })
						end)
					end
				end
			end
		end
		wasShown = shown
		if not shown or CardMotion.calm() then
			return
		end
		local before = clock
		clock += dt
		local turn = 0
		for index, card in cards do
			if not card.Slot.Visible then
				continue
			end
			local held = card.Held > 0
			card.Rays.Rotation = (card.Rays.Rotation + dt * (if held then 12 + 8 * index else 10)) % 360
			if card.Art then
				CardMotion.idle(card.Art, clock, index, if not held then 0.35 elseif card.Hover then 1.7 else 1.1, dt)
			end
			if held then
				turn += 1
				card.NextTwinkle -= dt
				if card.NextTwinkle <= 0 and card.Frame.Visible then
					card.NextTwinkle = card.TwinkleEvery * (0.7 + math.random() * 0.6)
					local angle, far = math.random() * math.pi * 2, card.Side * (0.36 + math.random() * 0.24)
					CardMotion.twinkle(card.Body, card.At + Vector2.new(math.cos(angle), math.sin(angle)) * far, 22 + math.random(0, 14), UIKit.tierColor(card.Slip.Tier):Lerp(white, 0.65))
				end
				if CardMotion.calls(before, clock, turn) then
					Motion.shine(card.Use, 0.6)
					if card.Art then
						CardMotion.hop(card.Art, 0.8)
					end
				end
			end
		end
	end)

	return { Refresh = refresh }
end

return SlipsTab
