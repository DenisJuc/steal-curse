-- Event chip (Dec 5, Denis: something on screen should say an event's buffs apply). Since Dec 8
-- events count for everyone anywhere (tester note "make it so that events are active anywhere you
-- are not zone specific"), so the chip shows the whole time an event runs, wherever you stand
-- (ZoneEventService's ZoneEventEnds_<Id> workspace attributes). Several can run at once: the chip
-- shows the one that runs longest, and each other one gets a slim pill under it with its icon,
-- name and time left (Dec 14, Denis: "show when multiple events in the same time"). It sits just left of the Shop/Gifts/Bounties tiles, level with the Shop tile, so
-- it never hides a button. The event's icon glows in its colour, then the name, what it boosts
-- with an "ACTIVE" tag, and the time left. It pops in with a shine when an event starts and its
-- edge pulses while it runs; it slides away when the event ends.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Sounds = require(script.Parent.Parent.Sounds)
local Icons = require(script.Parent.Icons)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local EventZoneChip = {}

local CHECK_SECONDS = 0.25
local WIDTH, HEIGHT = 250, 52
local ICON = 34
local GAP = 12
local TILES = { "ShopButton", "GiftButton", "BountyButton" }
-- The slim pills for the other running events, under the chip.
local MINI_H = 30
local MINI_ICON = 22
local MINI_GAP = 5

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function clock(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", total // 60, total % 60)
end

local iconOf: { [string]: string } = {}
for _, entry in Config.Shop.Events do
	iconOf[entry.Event] = entry.Icon
end

function EventZoneChip.Start(screen: ScreenGui)
	local colors = UIKit.Colors

	-- The holder never moves; the chip inside slides and scales.
	local holder = UIKit.create("Frame", {
		Name = "EventZoneChip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -130, 0, 116),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = screen,
	})
	UIKit.scaler(holder)
	local chip = UIKit.create("Frame", {
		Name = "Chip",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		Parent = holder,
	}, { UIKit.corner(14) })
	local pop = UIKit.create("UIScale", { Scale = 1, Parent = chip })
	local gradient = UIKit.create("UIGradient", { Rotation = 0, Parent = chip })
	local stroke = UIKit.stroke(colors.Trim, 3, 0)
	stroke.Parent = chip

	-- Icon in a round badge with a soft glow behind it.
	local glow = UIKit.create("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 8 + ICON / 2, 0.5, 0),
		Size = UDim2.fromOffset(ICON + 14, ICON + 14),
		BackgroundTransparency = 0.7,
		Parent = chip,
	}, { UIKit.corner(999) })
	local badge = UIKit.create("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 8 + ICON / 2, 0.5, 0),
		Size = UDim2.fromOffset(ICON + 4, ICON + 4),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = chip,
	}, { UIKit.corner(999) })
	local badgeStroke = UIKit.stroke(colors.Trim, 2.5, 0)
	badgeStroke.Parent = badge
	local iconHolder = UIKit.create("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(ICON - 6, ICON - 6),
		BackgroundTransparency = 1,
		Parent = badge,
	})

	local textLeft = 8 + ICON + 12
	local title = UIKit.label({
		Name = "EventName",
		FontFace = UIKit.TitleFont,
		TextSize = 17,
		TextStrokeTransparency = 0.4,
		Position = UDim2.fromOffset(textLeft, 6),
		Size = UDim2.new(1, -textLeft - 54, 0, 20),
		Parent = chip,
	})
	local tag = UIKit.create("Frame", {
		Name = "ActiveTag",
		Position = UDim2.fromOffset(textLeft, 29),
		Size = UDim2.fromOffset(52, 16),
		Parent = chip,
	}, { UIKit.corner(6) })
	UIKit.label({
		Text = "ACTIVE",
		FontFace = UIKit.TitleFont,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(20, 14, 28),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = tag,
	})
	local effect = UIKit.label({
		Name = "Effect",
		TextScaled = true,
		TextColor3 = Color3.fromRGB(240, 232, 250),
		Position = UDim2.fromOffset(textLeft + 58, 29),
		Size = UDim2.new(1, -textLeft - 58 - 52, 0, 16),
		Parent = chip,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 9, Parent = effect })
	local timer = UIKit.label({
		Name = "TimeLeft",
		FontFace = UIKit.TitleFont,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(240, 232, 250),
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(48, 20),
		Parent = chip,
	})

	local shownId: string? = nil
	local inside = false
	local elapsed = 0

	type Mini = { Frame: Frame, Icon: Frame, Name: TextLabel, Timer: TextLabel, Stroke: UIStroke, Id: string? }
	local minis: { Mini } = {}
	local function mini(index: number): Mini
		local existing = minis[index]
		if existing then
			return existing
		end
		local frame = UIKit.create("Frame", {
			Name = `OtherEvent{index}`,
			Position = UDim2.fromOffset(14, HEIGHT + MINI_GAP + (index - 1) * (MINI_H + MINI_GAP)),
			Size = UDim2.new(1, -14, 0, MINI_H),
			BackgroundColor3 = UIKit.Bright.Body,
			Parent = chip,
		}, { UIKit.corner(10) })
		local miniStroke = UIKit.stroke(colors.Trim, 2, 0.1)
		miniStroke.Parent = frame
		local icon = UIKit.create("Frame", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 6, 0.5, 0),
			Size = UDim2.fromOffset(MINI_ICON, MINI_ICON),
			BackgroundTransparency = 1,
			Parent = frame,
		})
		local name = UIKit.label({
			Name = "EventName",
			FontFace = UIKit.TitleFont,
			TextSize = 14,
			TextStrokeTransparency = 0.4,
			Position = UDim2.fromOffset(6 + MINI_ICON + 6, 0),
			Size = UDim2.new(1, -(6 + MINI_ICON + 6) - 50, 1, 0),
			Parent = frame,
		})
		local miniTimer = UIKit.label({
			Name = "TimeLeft",
			FontFace = UIKit.TitleFont,
			TextSize = 14,
			TextColor3 = Color3.fromRGB(240, 232, 250),
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(44, 18),
			Parent = frame,
		})
		local entry: Mini = { Frame = frame, Icon = icon, Name = name, Timer = miniTimer, Stroke = miniStroke, Id = nil }
		minis[index] = entry
		return entry
	end

	local function paintMini(entry: Mini, event)
		local color = rgb(event.Color)
		entry.Id = event.Id
		entry.Name.Text = string.upper(event.Name)
		entry.Name.TextColor3 = color
		entry.Stroke.Color = color
		entry.Frame.BackgroundColor3 = UIKit.Bright.BodyLow:Lerp(color, 0.25)
		entry.Icon:ClearAllChildren()
		local key = iconOf[event.Id]
		local image = key and Icons.image(entry.Icon, key, MINI_ICON)
		if image then
			image.AnchorPoint = Vector2.new(0.5, 0.5)
			image.Position = UDim2.fromScale(0.5, 0.5)
		end
	end

	local function paint(event)
		local color = rgb(event.Color)
		title.Text = string.upper(event.Name)
		title.TextColor3 = color
		effect.Text = event.Effect
		glow.BackgroundColor3 = color
		tag.BackgroundColor3 = color
		-- A theme-dark chip tinted by the event (ink border, the title in the event colour).
		gradient.Color = ColorSequence.new(UIKit.Bright.Body:Lerp(color, 0.45), UIKit.Bright.BodyLow:Lerp(color, 0.2))
		iconHolder:ClearAllChildren()
		local key = iconOf[event.Id]
		local image = key and Icons.image(iconHolder, key, ICON - 6)
		if image then
			image.AnchorPoint = Vector2.new(0.5, 0.5)
			image.Position = UDim2.fromScale(0.5, 0.5)
		end
	end

	local function show(event)
		paint(event)
		holder.Visible = true
		chip.Position = UDim2.new(0.5, 40, 0.5, 0)
		pop.Scale = 0.6
		TweenService:Create(chip, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Position = UDim2.fromScale(0.5, 0.5) }):Play()
		Spring.target(pop, 4, 0.45, { Scale = 1 })
		glow.Size = UDim2.fromOffset(ICON + 40, ICON + 40)
		TweenService:Create(glow, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(ICON + 14, ICON + 14) }):Play()
		Sounds.Play("Shine")
	end

	local function hide()
		local tween = TweenService:Create(chip, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 40, 0.5, 0),
		})
		tween.Completed:Once(function()
			if not inside then
				holder.Visible = false
			end
		end)
		tween:Play()
	end

	-- Out of the way while a menu is open: wide windows (Codex) reach up under it and their red X
	-- covered half the chip (Dec 9 audit).
	UIKit.watchMenus(screen, function(open: boolean)
		chip.Visible = not open
	end)

	-- Desktop: left of the Shop tile, level with it. Phones: centred under the timer pills (the tile
	-- row and the timers fill the band under the travel bar).
	local function place()
		local origin = screen.AbsolutePosition
		if UIKit.isCompact() then
			local top = 62
			local timers = screen:FindFirstChild("BuffTimers")
			if timers then
				for _, slot in timers:GetChildren() do
					if slot:IsA("GuiObject") and slot.Visible then
						top = math.max(top, slot.AbsolutePosition.Y + slot.AbsoluteSize.Y - origin.Y + 6)
					end
				end
			end
			holder.AnchorPoint = Vector2.new(0.5, 0)
			holder.Position = UDim2.new(0.5, -24, 0, top)
			return
		end
		holder.AnchorPoint = Vector2.new(1, 0)
		local shop = screen:FindFirstChild("ShopButton")
		if not shop or not shop:IsA("GuiObject") then
			return
		end
		local y = shop.AbsolutePosition.Y
		local left = shop.AbsolutePosition.X
		for _, name in TILES do
			local tile = screen:FindFirstChild(name)
			if tile and tile:IsA("GuiObject") and tile.Visible and math.abs(tile.AbsolutePosition.Y - y) < 12 then
				left = math.min(left, tile.AbsolutePosition.X)
			end
		end
		holder.Position = UDim2.fromOffset(left - origin.X - GAP, y - origin.Y)
	end

	RunService.Heartbeat:Connect(function(dt)
		-- Edge and glow breathe while shown.
		if holder.Visible then
			local wave = 0.5 + 0.5 * math.sin(os.clock() * 3)
			stroke.Transparency = 0.05 + 0.35 * wave
			glow.BackgroundTransparency = 0.55 + 0.3 * wave
		end
		elapsed += dt
		if elapsed < CHECK_SECONDS then
			return
		end
		elapsed = 0
		local now = workspace:GetServerTimeNow()
		local running = {}
		for _, each in Config.ZoneEvents.Events do
			local eachEnds = workspace:GetAttribute(`ZoneEventEnds_{each.Id}`)
			if type(eachEnds) == "number" and eachEnds > now then
				table.insert(running, { Event = each, Ends = eachEnds })
			end
		end
		table.sort(running, function(a, b)
			return a.Ends > b.Ends
		end)
		local event = if running[1] then running[1].Event else nil
		local ends = if running[1] then running[1].Ends else nil
		-- The other running events, one slim pill each under the chip.
		for index = 1, math.max(#running - 1, #minis) do
			local other = running[index + 1]
			if other then
				local entry = mini(index)
				if entry.Id ~= other.Event.Id then
					paintMini(entry, other.Event)
				end
				entry.Timer.Text = clock(other.Ends - now)
				entry.Frame.Visible = true
			elseif minis[index] then
				minis[index].Frame.Visible = false
				minis[index].Id = nil
			end
		end
		if event and ends then
			place()
			timer.Text = clock(ends - now)
			if not inside or shownId ~= event.Id then
				inside, shownId = true, event.Id
				show(event)
			end
		elseif inside then
			inside, shownId = false, nil
			hide()
		end
	end)
end

return EventZoneChip
