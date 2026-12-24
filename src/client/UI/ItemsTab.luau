-- Backpack "Items" tab (Slice 12; redesigned Dec 5): one big card per potion, side by side, like the
-- Shop's cards: the potion large on a soft glow with its count in a badge, the effect in a few big
-- words, a bar for the time left while it's active and a big Use button. A strip at the bottom says
-- where potions come from (or what the last Use did). Counts and timers come from the Item_<id> /
-- BuffEnds_<id> attributes; using one is an ItemAction request the server validates.
-- Dec 9 bright restyle: pastel cards with an ink rim like the Shop's, the potion on a turning
-- sunburst, white ink-outlined titles and a chunky Use button.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)
local Sounds = require(script.Parent.Parent.Sounds)

local ItemAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemAction") :: RemoteFunction

local ItemsTab = {}

local ICON_SIZE = 128
local STRIP_HEIGHT = 40
local TIME_BAR = 24
-- A page lower than this (before the menu's scale) goes without the strip.
local SHORT_PAGE = 260
-- The icon block: potion, title, headline, minutes and blurb. Bottom = the time bar and Use button
-- under it. Phones (Dec 24, Denis's iPhone: the count badge was under the header and the time bar on
-- the text): a smaller potion and no blurb (the headline says it), so it fits the shorter card.
type Layout = { Icon: number, IconY: number, Rays: number, BadgeY: number, TextY: number, Body: number, Bottom: number, Blurb: boolean }
local WIDE: Layout = {
	Icon = ICON_SIZE,
	IconY = 14 + (ICON_SIZE + 26) / 2,
	Rays = 110,
	BadgeY = 26,
	TextY = ICON_SIZE + 52,
	Body = ICON_SIZE + 52 + 126,
	Bottom = 80,
	Blurb = true,
}
local PHONE: Layout = {
	Icon = 84,
	IconY = 46,
	Rays = 50,
	BadgeY = 20,
	TextY = 94,
	Body = 172,
	Bottom = 92,
	Blurb = false,
}
local IDLE_TEXT = "Potions drop from spirit hunts, Gifts, Bounties and Codex rewards."

type Card = {
	Item: ItemConfig.Item,
	Frame: Frame,
	Count: TextLabel,
	Badge: Frame,
	Icon: GuiObject?,
	Fill: Frame,
	Timer: TextLabel,
	Use: TextButton,
	UseLabel: TextLabel,
}

local function rgb(values: { number }): Color3
	return Color3.fromRGB(values[1], values[2], values[3])
end

-- What the effect means in play (the headline already gives the number and the time).
local BLURBS = {
	Luck = "Better odds of rare relics on every roll.",
	Haste = "Rolls come faster: 1 extra for every 3.",
	Fortune = "Your pedestals earn more Cursed Energy.",
}

-- The effect in a few big words (the full sentence sits under it).
local function headline(item: ItemConfig.Item): string
	if item.Effect == "Luck" then
		return `x{item.Value} Luck`
	elseif item.Effect == "Haste" then
		return `+{math.round((1 / item.Value - 1) * 100)}% rolls`
	end
	return `+{math.round(item.Value * 100)}% CE`
end

function ItemsTab.Build(page: Frame): { Refresh: () -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	local bright = UIKit.Bright
	local white = Color3.new(1, 1, 1)
	local spinners: { GuiObject } = {}

	local grid = UIKit.create("Frame", {
		Name = "Cards",
		Size = UDim2.new(1, 0, 1, -(STRIP_HEIGHT + 10)),
		BackgroundTransparency = 1,
		Parent = page,
	}, {
		UIKit.create("UIGridLayout", {
			-- Cards fill the page down to the strip (the full sentence fills the middle).
			CellSize = UDim2.new(1 / #ItemConfig.Items, -12, 1, -2),
			CellPadding = UDim2.fromOffset(14, 14),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	-- Bottom strip: where potions come from, or the result of the last Use for a few seconds.
	local strip = UIKit.create("Frame", {
		Name = "Strip",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, -8, 0, STRIP_HEIGHT),
		BackgroundColor3 = bright.Inset,
		Parent = page,
	}, {
		UIKit.corner(STRIP_HEIGHT // 2),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 16) }),
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	UIKit.ink(strip, 3, true)
	-- The shortest phones (360 px tall) have no room for both: the cards take the strip's space, and
	-- a potion's own time bar says what Use did. There the strip only comes up for a few seconds, over
	-- the cards, to say what happened (a refused Use has no other sign).
	local speaking = false
	local function fitStrip()
		local scale = strip.AbsoluteSize.Y / STRIP_HEIGHT
		if scale <= 0 then
			return
		end
		local short = page.AbsoluteSize.Y / scale < SHORT_PAGE
		strip.Visible = not short or speaking
		strip.ZIndex = if short then 5 else 1
		strip.Position = UDim2.fromScale(0.5, if short then 0.6 else 1)
		grid.Size = UDim2.new(1, 0, 1, if short then 0 else -(STRIP_HEIGHT + 10))
	end
	page:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitStrip)
	task.defer(fitStrip)
	local stripIcon = Icons.image(strip, "Info", 24)
	if stripIcon then
		stripIcon.LayoutOrder = 1
	end
	local status = UIKit.label({
		Name = "Status",
		Text = IDLE_TEXT,
		TextColor3 = bright.TextSoft,
		TextSize = 16,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 24),
		LayoutOrder = 2,
		Parent = strip,
	})
	local statusTicket = 0
	local function say(text: string, color: Color3)
		statusTicket += 1
		local ticket = statusTicket
		status.Text = text
		status.TextColor3 = color
		speaking = true
		fitStrip()
		Motion.pop(strip, 0, 0.3)
		task.delay(5, function()
			if statusTicket == ticket then
				status.Text = IDLE_TEXT
				status.TextColor3 = bright.TextSoft
				speaking = false
				fitStrip()
			end
		end)
	end

	local cards: { Card } = {}
	local busy = false

	local function countOf(id: string): number
		local count = player:GetAttribute(`Item_{id}`)
		return if type(count) == "number" then count else 0
	end

	local function leftOf(id: string): number
		local ends = player:GetAttribute(`BuffEnds_{id}`)
		return if type(ends) == "number" then math.max(0, ends - workspace:GetServerTimeNow()) else 0
	end

	local function refreshCard(card: Card)
		local item = card.Item
		local count = countOf(item.Id)
		local left = leftOf(item.Id)
		local color = rgb(item.Color)
		card.Count.Text = `x{count}`
		card.Badge.Visible = true
		card.Badge.BackgroundColor3 = if count > 0 then bright.Red else bright.Gray
		if card.Icon and card.Icon:IsA("ImageLabel") then
			(card.Icon :: ImageLabel).ImageTransparency = if count > 0 or left > 0 then 0 else 0.45
		end
		-- Time left as a bar out of the one-hour cap, with the clock on it.
		card.Fill.Size = UDim2.fromScale(math.clamp(left / ItemConfig.MaxBuffSeconds, 0, 1), 1)
		card.Fill.BackgroundColor3 = color
		-- The time bar only shows while the potion is running.
		local bar = card.Fill.Parent :: GuiObject
		bar.Visible = left > 0
		card.Timer.Text = `Active  {ItemConfig.formatTime(left)}`
		local full = left >= ItemConfig.MaxBuffSeconds - 1
		local usable = count > 0 and not full
		card.UseLabel.Text = if full then "Maxed" elseif count == 0 then "None left" else "Use"
		UIKit.skinChunky(card.Use, if usable then "Green" else "Gray")
		Motion.setDisabled(card.Use, not usable)
	end

	for index, item in ItemConfig.Items do
		local color = rgb(item.Color)
		local frame = UIKit.create("Frame", {
			Name = item.Id,
			LayoutOrder = index,
			BackgroundColor3 = white,
		}, {
			UIKit.corner(18),
			UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(white, 0.55), color) }),
		})
		UIKit.ink(frame, 4, true)
		frame.Parent = grid

		-- Icon and text sit in one block centred in the space above the bar and button, so a card
		-- has no empty middle on tall screens (Dec 5 review).
		local layout = WIDE
		local body = UIKit.create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = frame,
		})
		-- Grow the block with the card (up to 1.35x) so tall screens get a bigger potion, not a gap.
		local bodyScale = UIKit.create("UIScale", { Parent = body })
		local track: Frame
		local function fitBody()
			-- AbsoluteSize includes the menu's own UIScale; the time bar (a fixed height, outside the
			-- body) gives it, so the measure never depends on the size set here before.
			local outer = track.AbsoluteSize.Y / TIME_BAR
			if outer <= 0 then
				return
			end
			local room = frame.AbsoluteSize.Y / outer - layout.Bottom - (if layout.Blurb then 16 else 4)
			local scale = math.clamp(room / layout.Body, if layout.Blurb then 0.75 else 0.6, 1.35)
			bodyScale.Scale = scale
			body.Size = UDim2.new(1 / scale, 0, 0, layout.Body)
		end
		-- The potion, big, on a slowly turning sunburst.
		local glow = UIKit.create("ImageLabel", {
			Name = "Glow",
			Image = UIKit.Images.Rays,
			ImageTransparency = 0.15,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = body,
		})
		table.insert(spinners, glow)
		local icon: GuiObject? = Icons.image(body, `Potion{item.Effect}`, ICON_SIZE)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.ZIndex = glow.ZIndex + 1
		end
		-- Count badge on the glow's top right.
		local badge = UIKit.create("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = bright.Red,
			ZIndex = glow.ZIndex + 2,
			Parent = body,
		}, {
			UIKit.corner(15),
			UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
		})
		UIKit.ink(badge, 2.5, true)
		local count = UIKit.inkLabel({
			Name = "Count",
			TextSize = 19,
			TextXAlignment = Enum.TextXAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			ZIndex = glow.ZIndex + 3,
			Parent = badge,
		}, 2.5)

		local title = UIKit.inkLabel({
			Name = "Title",
			Text = item.Name,
			TextSize = 26,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 30),
			Parent = body,
		}, 3.5)
		local effect = UIKit.inkLabel({
			Name = "Headline",
			Text = headline(item),
			TextSize = 30,
			TextColor3 = Color3.fromRGB(255, 232, 64),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 32),
			Parent = body,
		}, 3.5)
		local minutes = UIKit.label({
			Name = "Minutes",
			Text = `for {math.round(item.DurationSeconds / 60)} minutes`,
			FontFace = UIKit.TitleFont,
			TextSize = 16,
			TextColor3 = bright.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 18),
			Parent = body,
		})

		local blurb = UIKit.label({
			Name = "Description",
			Text = BLURBS[item.Effect] or item.Description,
			TextSize = 16,
			TextWrapped = true,
			TextColor3 = bright.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -32, 0, 40),
			Parent = body,
		})
		UIKit.watchCompact(function(compact: boolean)
			layout = if compact then PHONE else WIDE
			local y = layout.TextY
			body.Position = UDim2.new(0.5, 0, 0.5, -layout.Bottom / 2)
			body.Size = UDim2.new(1, 0, 0, layout.Body)
			bodyScale.Scale = 1
			glow.Position = UDim2.new(0.5, 0, 0, layout.IconY)
			glow.Size = UDim2.fromOffset(layout.Icon + layout.Rays, layout.Icon + layout.Rays)
			if icon then
				icon.Position = UDim2.new(0.5, 0, 0, layout.IconY)
				icon.Size = UDim2.fromOffset(layout.Icon, layout.Icon)
			end
			badge.Position = UDim2.new(0.5, layout.Icon / 2 + 6, 0, layout.BadgeY)
			title.Position = UDim2.fromOffset(0, y - 4)
			effect.Position = UDim2.fromOffset(0, y + 28)
			minutes.Position = UDim2.fromOffset(0, y + 58)
			blurb.Position = UDim2.fromOffset(16, y + 86)
			blurb.Visible = layout.Blurb
			task.defer(fitBody)
		end)

		-- Time left bar.
		track = UIKit.create("Frame", {
			Name = "TimeBar",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -66),
			Size = UDim2.new(1, -28, 0, TIME_BAR),
			BackgroundColor3 = Color3.fromRGB(60, 52, 80),
			Parent = frame,
		}, { UIKit.corner(12) })
		UIKit.ink(track, 2.5, true)
		frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBody)
		local fill = UIKit.create("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = color,
			Parent = track,
		}, { UIKit.corner(12) })
		local timer = UIKit.inkLabel({
			Name = "Timer",
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = fill.ZIndex + 1,
			Parent = track,
		}, 2)

		local useButton, useLabel = UIKit.chunkyButton({
			-- Unique per potion: the tutorial points at one of them.
			Name = `Use_{item.Id}`,
			Text = "Use",
			TextSize = 24,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -12),
			Size = UDim2.new(1, -28, 0, 48),
			Parent = frame,
		}, "Green")
		local card: Card = {
			Item = item,
			Frame = frame,
			Count = count,
			Badge = badge,
			Icon = icon,
			Fill = fill,
			Timer = timer,
			Use = useButton,
			UseLabel = useLabel,
		}
		table.insert(cards, card)

		useButton.Activated:Connect(function()
			if busy or countOf(item.Id) <= 0 or useButton:GetAttribute("Disabled") then
				return
			end
			busy = true
			local ok, result = pcall(function()
				return ItemAction:InvokeServer("Use", item.Id)
			end)
			busy = false
			if ok and type(result) == "table" and type(result.Message) == "string" then
				say(result.Message, if result.Ok then color else colors.Red)
				if result.Ok then
					Motion.flash(frame, color, 0.5)
					Motion.punch(useButton, 2.5)
					if icon then
						Motion.punch(icon, 3)
					end
					Sounds.Play("Shine", nil, 1.1)
				else
					Motion.deny(useButton)
				end
			end
			refreshCard(card)
		end)

		player:GetAttributeChangedSignal(`Item_{item.Id}`):Connect(function()
			refreshCard(card)
		end)
		player:GetAttributeChangedSignal(`BuffEnds_{item.Id}`):Connect(function()
			refreshCard(card)
		end)
		refreshCard(card)
	end

	-- On screen = this page and every frame above it are visible (closing the Backpack on this tab
	-- leaves the page itself Visible).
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
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		local shown = onScreen()
		if shown then
			for _, spinner in spinners do
				spinner.Rotation = (spinner.Rotation + dt * 14) % 360
			end
		end
		elapsed += dt
		if elapsed < 0.25 or not shown then
			return
		end
		elapsed = 0
		for _, card in cards do
			refreshCard(card)
		end
	end)

	return {
		Refresh = function()
			for _, card in cards do
				refreshCard(card)
			end
		end,
	}
end

return ItemsTab
