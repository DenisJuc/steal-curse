-- Backpack "Items" tab (Slice 12; redesigned Dec 5): one big card per potion, side by side, like the
-- Shop's cards: the potion large on a soft glow with its count in a badge, the effect in a few big
-- words, a bar for the time left while it's active and a big Use button. A strip at the bottom says
-- where potions come from (or what the last Use did). Counts and timers come from the Item_<id> /
-- BuffEnds_<id> attributes; using one is an ItemAction request the server validates.
-- Dec 9 bright restyle: pastel cards with an ink rim like the Shop's, the potion on a turning
-- sunburst, white ink-outlined titles and a chunky Use button.
-- Dec 30 (Denis: "kinda clunky and lifeless"): the cards are dealt in, the potions float and fizz, Use
-- pops the cork and drinks it in three gulps while the time bar pours up, and a running potion keeps
-- bubbling (CardMotion).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local CardMotion = require(script.Parent.CardMotion)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)
local Sounds = require(script.Parent.Parent.Sounds)
local Spring = require(script.Parent.Spring)

local ItemAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemAction") :: RemoteFunction

local ItemsTab = {}

local ICON_SIZE = 128
local STRIP_HEIGHT = 40
local TIME_BAR = 24
local DEAL_EVERY = 0.07
local BUBBLES = 6
-- The drink: when each gulp comes after the cork, and when the bottle is down again.
local GULPS = { 0.22, 0.36, 0.5 }
local DRUNK = 0.7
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

type Bubble = { Gui: Frame, Rim: UIStroke }
type Card = {
	Item: ItemConfig.Item,
	Frame: Frame,
	Count: TextLabel,
	Badge: Frame,
	Art: CardMotion.Art?,
	Glow: ImageLabel,
	Headline: TextLabel,
	Sparks: Frame,
	Bubbles: { Bubble },
	Track: Frame,
	Fill: Frame,
	Timer: TextLabel,
	Use: TextButton,
	UseLabel: TextLabel,
	-- The seconds the time bar shows: they run after the real ones, so more time pours in.
	Shown: number,
	-- How many bubbles rise (0 to 1) and how fast the sunburst turns on top of its usual speed.
	Fizz: number,
	Heat: number,
	Hover: boolean,
	Usable: boolean,
	Held: number,
	-- What the button says now, so it is painted only when that changes.
	Skin: string,
	-- Bumped by every drink: an older one's gulps stop.
	Drink: number,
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
	-- AbsoluteSize includes the menu's own UIScale: this frame never bounces, so it gives that scale.
	local probe = UIKit.create("Frame", {
		Name = "ScaleProbe",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 100),
		Parent = page,
	})
	-- The shortest phones (360 px tall) have no room for both: the cards take the strip's space, and
	-- a potion's own time bar says what Use did. There the strip only comes up for a few seconds, over
	-- the cards, to say what happened (a refused Use has no other sign).
	local speaking = false
	local function fitStrip()
		local scale = probe.AbsoluteSize.Y / 100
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
		if not CardMotion.calm() then
			Motion.pop(strip, 0, 0.3)
		end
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

	-- The time bar at the seconds it shows.
	local function paintTime(card: Card, left: number)
		if left > 0 or card.Track.Visible then
			card.Fill.Size = UDim2.fromScale(math.clamp(card.Shown / ItemConfig.MaxBuffSeconds, 0, 1), 1)
			local text = `Active  {ItemConfig.formatTime(card.Shown)}`
			if card.Timer.Text ~= text then
				card.Timer.Text = text
			end
		end
		-- It only shows while the potion is running.
		local running = left > 0
		if card.Track.Visible ~= running then
			card.Track.Visible = running
			if running and not CardMotion.calm() then
				Motion.pop(card.Track, 0, 0.6)
			end
		end
	end

	local function refreshCard(card: Card)
		local item = card.Item
		local count = countOf(item.Id)
		local left = leftOf(item.Id)
		local color = rgb(item.Color)
		card.Count.Text = `x{count}`
		card.Badge.Visible = true
		card.Badge.BackgroundColor3 = if count > 0 then bright.Red else bright.Gray
		if card.Art then
			card.Art.Image.ImageTransparency = if count > 0 or left > 0 then 0 else 0.45
		end
		if card.Held ~= count then
			local more = count > card.Held
			card.Held = count
			if not CardMotion.calm() then
				Motion.punch(card.Badge, if more then 6 else -4)
				if more and card.Art then
					CardMotion.hop(card.Art, 1.2)
				end
			end
		end
		card.Fill.BackgroundColor3 = color
		local full = left >= ItemConfig.MaxBuffSeconds - 1
		card.Usable = count > 0 and not full
		local skin = if full then "Maxed" elseif count == 0 then "None left" else "Use"
		if card.Skin ~= skin then
			card.Skin = skin
			card.UseLabel.Text = skin
			UIKit.skinChunky(card.Use, if card.Usable then "Green" else "Gray")
			Motion.setDisabled(card.Use, not card.Usable)
		end
	end

	-- The middle of the potion on its card's own spark layer.
	local function burstOf(card: Card, count: number, reach: number, size: number)
		CardMotion.burst(card.Sparks, Vector2.new(0, 0), count, reach, size, rgb(card.Item.Color):Lerp(white, 0.45))
	end

	-- Cork off, bottoms up, three gulps, down again. Returns a function that stops it (a refused Use).
	local function drink(card: Card): () -> ()
		card.Drink += 1
		local mine = card.Drink
		local art = card.Art
		Sounds.Play("Cork")
		if not art or CardMotion.calm() then
			return function() end
		end
		local holder = art.Holder
		local scale = Motion.scaleOf(holder)
		local function later(seconds: number, act: () -> ())
			task.delay(seconds, function()
				if card.Drink == mine then
					act()
				end
			end)
		end
		local function down()
			Spring.target(holder, 3, 0.36, { Rotation = 0 })
			if scale then
				Spring.target(scale, 3.2, 0.4, { Scale = 1 })
			end
		end
		CardMotion.hop(art, 1.3)
		Spring.target(holder, 3.2, 0.62, { Rotation = -112 })
		if scale then
			Spring.target(scale, 3.4, 0.55, { Scale = 1.2 })
		end
		for index, at in GULPS do
			later(at, function()
				Sounds.Play("Gulp", nil, 0.92 + index * 0.1)
				CardMotion.squash(art, 1, true)
				burstOf(card, 5, holder.Size.X.Offset * 0.6, 15)
				card.Heat = math.min(1, card.Heat + 0.35)
				card.Fizz = 1
			end)
		end
		later(DRUNK, function()
			down()
			card.Heat = 1
			CardMotion.squash(art, 1.3)
			CardMotion.ring(card.Sparks, Vector2.new(0, 0), holder.Size.X.Offset * 1.7, white, 8)
			burstOf(card, 16, holder.Size.X.Offset * 0.95, 26)
			Motion.punch(card.Headline, 6)
			Motion.punch(card.Frame, 0.7)
			Motion.shine(card.Frame, 0.6)
			Sounds.Play("Shine", nil, 1.1)
		end)
		return function()
			if card.Drink == mine then
				card.Drink += 1
				down()
			end
		end
	end

	for index, item in ItemConfig.Items do
		local color = rgb(item.Color)
		-- The grid places the slot; the card moves inside it (CardMotion.deal).
		local slot = UIKit.create("Frame", {
			Name = `{item.Id}Slot`,
			LayoutOrder = index,
			BackgroundTransparency = 1,
			Parent = grid,
		})
		local frame = UIKit.create("Frame", {
			Name = item.Id,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = white,
		}, {
			UIKit.corner(18),
			UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(white, 0.55), color) }),
		})
		UIKit.ink(frame, 4, true)
		frame.Parent = slot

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
		local function fitBody()
			local outer = probe.AbsoluteSize.Y / 100
			if outer <= 0 then
				return
			end
			local room = slot.AbsoluteSize.Y / outer - layout.Bottom - (if layout.Blurb then 16 else 4)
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
		-- Bubbles rise behind the bottle.
		local froth = UIKit.create("Frame", {
			Name = "Bubbles",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = glow.ZIndex + 1,
			Parent = body,
		})
		local bubbles: { Bubble } = {}
		for bubble = 1, BUBBLES do
			local rim = UIKit.create("UIStroke", { Name = "Rim", Color = white, Thickness = 2 })
			local gui = UIKit.create("Frame", {
				Name = `Bubble{bubble}`,
				BackgroundColor3 = color:Lerp(white, 0.15),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Visible = false,
				Parent = froth,
			}, {
				UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
				rim,
			})
			bubbles[bubble] = { Gui = gui, Rim = rim }
		end
		local art = CardMotion.art(body, `Potion{item.Effect}`, glow.ZIndex + 2)
		-- Its origin is the potion's middle.
		local sparks = UIKit.create("Frame", {
			Name = "Sparks",
			BackgroundTransparency = 1,
			ZIndex = glow.ZIndex + 5,
			Parent = body,
		})
		-- Count badge on the glow's top right.
		local badge = UIKit.create("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = bright.Red,
			ZIndex = glow.ZIndex + 3,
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
			AnchorPoint = Vector2.new(0.5, 0.5),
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
			for _, each in { froth, if art then art.Holder else froth } do
				each.Position = UDim2.new(0.5, 0, 0, layout.IconY)
				each.Size = UDim2.fromOffset(layout.Icon, layout.Icon)
			end
			sparks.Position = UDim2.new(0.5, 0, 0, layout.IconY)
			badge.Position = UDim2.new(0.5, layout.Icon / 2 + 6, 0, layout.BadgeY)
			title.Position = UDim2.fromOffset(0, y - 4)
			effect.Position = UDim2.new(0.5, 0, 0, y + 44)
			minutes.Position = UDim2.fromOffset(0, y + 58)
			blurb.Position = UDim2.fromOffset(16, y + 86)
			blurb.Visible = layout.Blurb
			task.defer(fitBody)
		end)

		-- Time left bar.
		local track = UIKit.create("Frame", {
			Name = "TimeBar",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 1, -66 - TIME_BAR / 2),
			Size = UDim2.new(1, -28, 0, TIME_BAR),
			BackgroundColor3 = Color3.fromRGB(60, 52, 80),
			Visible = false,
			Parent = frame,
		}, { UIKit.corner(12) })
		UIKit.ink(track, 2.5, true)
		slot:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBody)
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
			Art = art,
			Glow = glow,
			Headline = effect,
			Sparks = sparks,
			Bubbles = bubbles,
			Track = track,
			Fill = fill,
			Timer = timer,
			Use = useButton,
			UseLabel = useLabel,
			Shown = 0,
			Fizz = 0,
			Heat = 0,
			Hover = false,
			Usable = false,
			Held = 0,
			Skin = "",
			Drink = 0,
		}
		table.insert(cards, card)

		useButton.Activated:Connect(function()
			if busy or countOf(item.Id) <= 0 or useButton:GetAttribute("Disabled") then
				return
			end
			busy = true
			-- The bottle goes up with the tap; the server's answer lands while it is drunk.
			local putDown = drink(card)
			local ok, result = pcall(function()
				return ItemAction:InvokeServer("Use", item.Id)
			end)
			busy = false
			local worked = ok and type(result) == "table" and result.Ok == true
			if ok and type(result) == "table" and type(result.Message) == "string" then
				say(result.Message, if worked then color else colors.Red)
			end
			if not worked then
				putDown()
				Motion.deny(useButton)
			end
			refreshCard(card)
		end)
		frame.MouseEnter:Connect(function()
			card.Hover = true
		end)
		frame.MouseLeave:Connect(function()
			card.Hover = false
		end)

		player:GetAttributeChangedSignal(`Item_{item.Id}`):Connect(function()
			refreshCard(card)
		end)
		player:GetAttributeChangedSignal(`BuffEnds_{item.Id}`):Connect(function()
			refreshCard(card)
		end)
		refreshCard(card)
	end

	local pictures = {}
	for _, item in ItemConfig.Items do
		table.insert(pictures, `Potion{item.Effect}`)
	end
	CardMotion.preload(pictures)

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
	local elapsed, clock, wasShown = 0, 0, false
	-- Before the frame is drawn, so a page that just opened never shows its cards at rest first.
	RunService.RenderStepped:Connect(function(dt)
		local shown = onScreen()
		if shown and not wasShown then
			for index, card in cards do
				card.Shown = leftOf(card.Item.Id)
				card.Held = countOf(card.Item.Id)
				card.Heat = 0
				refreshCard(card)
				local wait = (index - 1) * DEAL_EVERY
				CardMotion.deal(card.Frame, wait, Vector2.new(0, 110))
				-- The bottle swings on as its card stops.
				if card.Art and not CardMotion.calm() then
					local holder = card.Art.Holder
					task.delay(wait + 0.16, function()
						Spring.impulse(holder, 2.4, 0.24, { Rotation = if index % 2 == 0 then -240 else 240 })
					end)
				end
			end
		end
		wasShown = shown
		if not shown then
			return
		end
		local before = clock
		clock += dt
		elapsed += dt
		local tick = elapsed >= 0.25
		if tick then
			elapsed = 0
		end
		local still = CardMotion.calm()
		local turn = 0
		for index, card in cards do
			if tick then
				refreshCard(card)
			end
			local left = leftOf(card.Item.Id)
			local away = left - card.Shown
			card.Shown = if still or math.abs(away) < 1.5 then left else card.Shown + away * (1 - math.exp(-dt * 5))
			paintTime(card, left)
			if still then
				if card.Fizz > 0 then
					card.Fizz = 0
					for _, bubble in card.Bubbles do
						bubble.Gui.Visible = false
					end
				end
				continue
			end
			card.Heat *= math.exp(-dt * 1.6)
			local fizz = if left > 0 then 1 elseif card.Held > 0 then 0.5 else 0
			card.Fizz += (fizz - card.Fizz) * math.min(1, dt * 2)
			card.Glow.Rotation = (card.Glow.Rotation + dt * ((if left > 0 then 34 else 14) + 260 * card.Heat)) % 360
			if card.Art then
				local lively = if card.Held <= 0 and left <= 0 then 0.35 elseif card.Hover then 1.7 else 1.1
				CardMotion.idle(card.Art, clock, index, lively, dt)
			end
			local bubbling = math.round(card.Fizz * BUBBLES)
			for number, each in card.Bubbles do
				local bubble = each.Gui
				if number > bubbling then
					bubble.Visible = false
					continue
				end
				local up = (clock * (0.32 + number * 0.045) + number * 0.37) % 1
				local size = (0.1 + (number % 3) * 0.045) * math.sin(math.pi * math.min(1, up * 1.4 + 0.1))
				bubble.Visible = size > 0
				local side = if number % 2 == 0 then 1 else -1
				bubble.Position = UDim2.fromScale(0.5 + side * (0.3 + number * 0.045) + 0.04 * math.sin(clock * 3 + number * 2), 1 - 1.25 * up)
				bubble.Size = UDim2.fromScale(size, size)
				bubble.BackgroundTransparency = 0.1 + 0.9 * up * up
				each.Rim.Transparency = 0.1 + 0.9 * up * up
			end
			if card.Usable then
				turn += 1
				if CardMotion.calls(before, clock, turn) and card.Heat < 0.1 then
					Motion.shine(card.Use, 0.6)
					if card.Art then
						CardMotion.hop(card.Art, 0.8)
					end
				end
			end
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
