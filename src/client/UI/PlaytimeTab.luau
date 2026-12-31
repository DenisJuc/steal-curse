-- Gifts menu, "Playtime" tab (Dec 31, with DailyTab): one gift big at a time, and the road to the last.
--   The card   the next gift (or the oldest one that is ready) as one large picture on a turning
--              sunburst, its name, and a bar that fills to it with the time left; ready, a CLAIM button.
--              A gift with several parts stands in a group, its best part in front.
--   The road   all of today's gifts on one line that fills as you play (AFK counts). Ready ones jump,
--              claimed ones carry the red stamp. Tap one to look at it.
-- A claim flies the picture to its stop on the road and goes on to the next ready gift by itself, so a
-- pile of them is tap, tap, tap. A Mystery Gift bursts open first and shows what was inside.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local CardMotion = require(script.Parent.CardMotion)
local GiftKit = require(script.Parent.GiftKit)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local RewardPop = require(script.Parent.RewardPop)
local SlipUse = require(script.Parent.SlipUse)
local Sounds = require(script.Parent.Parent.Sounds)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local ClaimPlaytimeGift = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimPlaytimeGift") :: RemoteFunction

local PlaytimeTab = {}

local SHAPE: GiftKit.Shape = {
	Low = Vector2.new(900, 520),
	High = Vector2.new(960, 640),
	CompactLow = Vector2.new(740, 270),
	CompactHigh = Vector2.new(920, 340),
}
local CENTER = UDim2.fromScale(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 214, 92)
-- Every gift of the day is claimed: the gift box waits for tomorrow.
local DONE = 0
-- A claim: how long what was inside a Mystery Gift stays up, and the flight to the road.
local REVEAL, FLIGHT = 1.5, 0.3

type Stop = {
	Index: number,
	Gift: any,
	Key: string,
	Button: TextButton,
	Paint: UIGradient,
	Ring: UIStroke,
	Art: CardMotion.Art?,
	Stamp: ImageLabel?,
	Label: TextLabel,
	State: string,
	Side: number,
}

local calm = CardMotion.calm

-- Secs(index): until that gift is ready (nil: not known yet). Claimed(index).
export type Clock = { Secs: (number) -> number?, Claimed: (number) -> boolean }

function PlaytimeTab.Build(page: Frame, host: GiftKit.Host, times: Clock): { Refresh: () -> (), Step: (number) -> (), Opened: () -> () }
	local bright = UIKit.Bright
	local gifts: { any } = Config.PlaytimeGifts :: any
	local stops: { Stop } = {}
	local clock = 0
	local placeAll: (number, number, boolean) -> ()
	-- The gift on the card, and the one the player asked to see.
	local shown, wanted = -1, nil :: number?
	local compactNow = false
	-- A claim is being shown: the card is its own until it lands on the road.
	local busy = false
	-- Middle of the card's picture on the stage, and its size.
	local at, side = Vector2.zero, 200

	local fitted = GiftKit.stage(page, SHAPE, function(width, height, compact)
		placeAll(width, height, compact)
	end)
	local stage = fitted.Frame
	local sparks = UIKit.create("Frame", { Name = "Sparks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = stage })

	local function stateOf(index: number): string
		if times.Claimed(index) then
			return "Claimed"
		end
		local left = times.Secs(index)
		return if left and left <= 0 then "Ready" else "Waiting"
	end

	---------------------------------------------------------------------------------------------
	-- The big card.
	---------------------------------------------------------------------------------------------
	local slot = UIKit.create("Frame", { Name = "Next", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2, Parent = stage })
	local paint = UIKit.create("UIGradient", { Name = "Paint", Rotation = 12 })
	local card = UIKit.create("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = CENTER,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		Parent = slot,
	}, { UIKit.corner(20), paint })
	UIKit.ink(card, 4, true)
	local rays = UIKit.create("ImageLabel", {
		Name = "Rays",
		Image = UIKit.Images.Rays,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = card,
	})
	local picture = UIKit.create("Frame", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 3, Parent = card })
	local arts: { CardMotion.Art } = {}
	local step = UIKit.inkLabel({ Name = "Step", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = card }, 3)
	local name = UIKit.inkLabel({ Name = "Reward", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = card }, 4.5)
	-- The bar to the next gift, with the time left on it.
	local track = UIKit.create("Frame", { Name = "Bar", BackgroundColor3 = bright.Track, ZIndex = 4, Parent = card }, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.ink(track, 3.5, true)
	local fill = UIKit.create("Frame", { Name = "Fill", BackgroundColor3 = WHITE, Size = UDim2.fromScale(0, 1), ZIndex = 4, Parent = track }, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 226, 110), Color3.fromRGB(246, 150, 40)) }),
	})
	local timeText = UIKit.inkLabel({ Name = "Time", TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = track }, 4)
	local claimShown: () -> ()
	local claim, claimLabel = UIKit.chunkyButton({ Name = "Claim", Text = "CLAIM", Corner = 18, Parent = card }, "Green", function()
		claimShown()
	end)
	claim.ZIndex = 5
	claim.Visible = false
	local note = GiftKit.note(fitted, card, 20)
	local info = GiftKit.infoButton(card, function()
		local gift = gifts[shown]
		if gift and not busy then
			local rows = GiftKit.rows(GiftKit.owed(gift))
			note.Open("Inside", rows, if #rows == 4 then 2 else 3)
		end
	end)

	-- The gift's parts as one group, its first in front.
	local function drawPicture(parts: { GiftKit.Part })
		for _, art in arts do
			art.Holder:Destroy()
		end
		arts = GiftKit.group(picture, parts, 3)
		GiftKit.paint(paint, parts[1].Color, "Bright")
	end

	-- What the card shows by itself: the oldest ready gift, else the next one coming, else nothing left.
	local function automatic(): number
		local waiting = nil
		for index in gifts do
			local state = stateOf(index)
			if state == "Ready" then
				return index
			elseif state == "Waiting" and not waiting then
				waiting = index
			end
		end
		return waiting or DONE
	end

	local drawnKey = ""
	local function show(index: number, moving: boolean)
		local gift = gifts[index]
		local key = `{index} {if gift then GiftKit.owedKey(gift) else ""}`
		if key == drawnKey then
			return
		end
		local forward = index == DONE or index > shown
		drawnKey = key
		shown = index
		note.Close()
		drawPicture(if gift then GiftKit.parts(GiftKit.owed(gift)) else { { Icon = "Gift", Name = "", Color = bright.Purple } })
		step.Text = if not gift then "THAT'S ALL FOR TODAY" elseif gift.Minutes <= 0 then "FREE GIFT" else `{gift.Minutes} MINUTE GIFT`
		name.Text = if gift then GiftKit.name(GiftKit.owed(gift)) else "New gifts tomorrow"
		info.Visible = gift ~= nil and (gift.Mystery ~= nil or #GiftKit.parts(GiftKit.owed(gift)) > 1)
		if moving and not calm() then
			-- The new picture swings in from the side it comes from.
			local way = if forward then 1 else -1
			local scale = Motion.scaleOf(picture)
			local home = UDim2.fromOffset(at.X, at.Y)
			picture.Position = home + UDim2.fromOffset(way * side * 0.9, 0)
			picture.Rotation = way * 24
			Spring.target(picture, 3, 0.58, { Position = home, Rotation = 0 })
			if scale then
				scale.Scale = 0.5
				Spring.target(scale, 3, 0.5, { Scale = 1 })
			end
			Motion.pop(name, 0.05, 0.6)
		end
	end

	---------------------------------------------------------------------------------------------
	-- The road.
	---------------------------------------------------------------------------------------------
	local road = UIKit.create("Frame", { Name = "Road", BackgroundColor3 = WHITE, AnchorPoint = Vector2.new(0.5, 1), ZIndex = 2, Parent = stage }, {
		UIKit.corner(20),
		UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(bright.Inset, bright.BodyLow) }),
	})
	UIKit.ink(road, 4, true)
	local line = UIKit.create("Frame", { Name = "Line", BackgroundColor3 = bright.Track, AnchorPoint = Vector2.new(0, 0.5), Parent = road }, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.ink(line, 3, true)
	local lineFill = UIKit.create("Frame", { Name = "Fill", BackgroundColor3 = WHITE, Size = UDim2.fromScale(0, 1), Parent = line }, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 226, 110), Color3.fromRGB(246, 150, 40)) }),
	})

	local refresh: () -> ()

	-- The middle of a stop on the stage.
	local function stopAt(stop: Stop): Vector2
		local corner = Vector2.new(road.Position.X.Offset - road.Size.X.Offset / 2, road.Position.Y.Offset - road.Size.Y.Offset)
		return corner + Vector2.new(stop.Button.Position.X.Offset, stop.Button.Position.Y.Offset)
	end

	for index, gift in gifts do
		local button = UIKit.create("TextButton", {
			Name = `Gift{index}`,
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = WHITE,
			ZIndex = 3,
			Parent = road,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local stopPaint = UIKit.create("UIGradient", { Name = "Paint", Rotation = 90, Parent = button })
		local ring = UIKit.ink(button, 3.5, true)
		button:SetAttribute("NoGlow", true)
		Motion.button(button)
		local label = UIKit.inkLabel({
			Name = "Minutes",
			Text = if gift.Minutes <= 0 then "Free" else `{gift.Minutes} min`,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 4,
			Parent = road,
		}, 3)
		local stamp = Icons.image(button, "GiftStamp", 10)
		if stamp then
			stamp.AnchorPoint = Vector2.new(0.5, 0.5)
			stamp.Position = CENTER
			stamp.Size = UDim2.fromScale(0.98, 0.98)
			stamp.Rotation = -12
			stamp.ZIndex = 6
			stamp.Visible = false
		end
		local stop: Stop = {
			Index = index,
			Gift = gift,
			Key = "",
			Button = button,
			Paint = stopPaint,
			Ring = ring,
			Stamp = stamp,
			Label = label,
			State = "",
			Side = 80,
		}
		stops[index] = stop
		button.Activated:Connect(function()
			if busy then
				return
			end
			wanted = index
			show(index, true)
			refresh()
		end)
	end

	-- The picture on a stop: its gift's best part, as it pays now.
	local function drawStop(stop: Stop)
		local key = GiftKit.owedKey(stop.Gift)
		if key == stop.Key then
			return
		end
		stop.Key = key
		if stop.Art then
			stop.Art.Holder:Destroy()
		end
		local part = GiftKit.parts(GiftKit.owed(stop.Gift))[1]
		local art = CardMotion.art(stop.Button, part.Icon, 4)
		if art then
			art.Holder.Size = UDim2.fromScale(0.74, 0.74)
			art.Image.ImageColor3 = part.Tint or WHITE
		end
		stop.Art = art
		stop.State = ""
	end

	local function paintStop(stop: Stop, state: string)
		if stop.State == state then
			return
		end
		local before = stop.State
		stop.State = state
		local color = GiftKit.parts(GiftKit.owed(stop.Gift))[1].Color
		GiftKit.paint(stop.Paint, color, if state == "Ready" then "Bright" elseif state == "Claimed" then "Dark" else "Quiet")
		if stop.Art then
			stop.Art.Image.ImageTransparency = if state == "Claimed" then 0.55 else 0
		end
		stop.Label.TextColor3 = if state == "Ready" then GOLD elseif state == "Claimed" then bright.TextSoft else WHITE
		if stop.Stamp then
			stop.Stamp.Visible = state == "Claimed"
			local scale = Motion.scaleOf(stop.Stamp)
			if state == "Claimed" and before == "Ready" and scale and not calm() and host.OnScreen(page) then
				scale.Scale = 2.6
				TweenService:Create(scale, TweenInfo.new(0.17, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 }):Play()
				task.delay(0.17, function()
					Sounds.Play("Seal", nil, 0.85)
					Motion.punch(stop.Button, -4)
					CardMotion.ring(sparks, stopAt(stop), stop.Side * 1.9, Color3.fromRGB(255, 90, 80), 6)
				end)
			end
		end
	end

	-- How far along the road today's play time is (0..1): even steps between the stops.
	local function travelled(): number
		local played: number? = nil
		for index, gift in gifts do
			local left = times.Secs(index)
			if left then
				played = gift.Minutes * 60 - left
				break
			end
		end
		if not played then
			return 0
		end
		for index = 2, #gifts do
			local from, to = gifts[index - 1].Minutes * 60, gifts[index].Minutes * 60
			if played < to then
				return (index - 2 + math.clamp((played - from) / math.max(1, to - from), 0, 1)) / (#gifts - 1)
			end
		end
		return 1
	end

	---------------------------------------------------------------------------------------------
	-- Where everything sits (stage units).
	---------------------------------------------------------------------------------------------
	placeAll = function(width: number, height: number, compact: boolean)
		compactNow = compact
		local gap = if compact then 9 else 16
		local roadHeight = if compact then 98 else 178
		local cardHeight = height - roadHeight - gap
		Spring.stop(picture)
		picture.Rotation = 0
		slot.Size = UDim2.fromOffset(width, cardHeight)
		slot.Position = UDim2.fromOffset(width / 2, cardHeight / 2)
		side = cardHeight * (if compact then 0.84 else 0.8)
		local pictureRoom = math.min(width * 0.44, side * 1.7)
		at = Vector2.new((if compact then 6 else 14) + pictureRoom / 2, cardHeight / 2)
		picture.Position = UDim2.fromOffset(at.X, at.Y)
		picture.Size = UDim2.fromOffset(side, side)
		rays.Position = picture.Position
		rays.Size = UDim2.fromOffset(cardHeight * 1.02, cardHeight * 1.02)
		local left = at.X + pictureRoom / 2 + (if compact then 6 else 18)
		local room = width - left - (if compact then 18 else 34)
		local stepSize, nameSize, barHeight = if compact then 20 else 28, if compact then 36 else 58, if compact then 58 else 88
		local block = stepSize * 1.2 + nameSize * 1.15 + (if compact then 10 else 24) + barHeight
		local y = (cardHeight - block) / 2
		step.Position, step.Size, step.TextSize = UDim2.fromOffset(left, y), UDim2.fromOffset(room, stepSize * 1.2), stepSize
		y += stepSize * 1.2
		name.Position, name.Size = UDim2.fromOffset(left, y), UDim2.fromOffset(room, nameSize * 1.15)
		fitted.Limit(name, nameSize)
		y += nameSize * 1.15 + (if compact then 10 else 24)
		local barThick = barHeight * 0.72
		track.Position, track.Size = UDim2.fromOffset(left, y + (barHeight - barThick) / 2), UDim2.fromOffset(room, barThick)
		timeText.TextSize = if compact then 26 else 40
		claim.AnchorPoint = Vector2.new(0.5, 0.5)
		claim.Position, claim.Size = UDim2.fromOffset(left + room / 2, y + barHeight / 2), UDim2.fromOffset(room, barHeight)
		claimLabel.TextSize = if compact then 34 else 50
		local infoSide = if compact then 26 else 34
		info.Size = UDim2.fromOffset(infoSide, infoSide)
		info.Position = UDim2.new(1, -12, 0, 12)

		road.Size = UDim2.fromOffset(width, roadHeight)
		road.Position = UDim2.fromOffset(width / 2, height)
		local each = width / #gifts
		local disc = math.min(each * 0.8, if compact then 62 else 98)
		local lineY = if compact then 41 else 74
		for index, stop in stops do
			-- The last one is the biggest.
			local big = if index == #stops then 1.13 else 1
			stop.Side = disc * big
			stop.Button.Size = UDim2.fromOffset(disc * big, disc * big)
			stop.Button.Position = UDim2.fromOffset((index - 0.5) * each, lineY)
			stop.Label.Position = UDim2.fromOffset((index - 0.5) * each, roadHeight - (if compact then 15 else 27))
			stop.Label.Size = UDim2.fromOffset(each, if compact then 20 else 30)
			stop.Label.TextSize = if compact then 17 else 25
		end
		local thick = if compact then 12 else 20
		line.Position = UDim2.fromOffset(each / 2, lineY)
		line.Size = UDim2.fromOffset(width - each, thick)
	end

	---------------------------------------------------------------------------------------------
	-- What it says.
	---------------------------------------------------------------------------------------------
	refresh = function()
		if busy then
			return
		end
		for _, stop in stops do
			drawStop(stop)
			paintStop(stop, stateOf(stop.Index))
		end
		lineFill.Size = UDim2.fromScale(travelled(), 1)
		local index = wanted or automatic()
		show(index, host.OnScreen(page) and shown >= 0)
		for _, stop in stops do
			stop.Ring.Color = if stop.Index == shown then WHITE else UIKit.Ink
			stop.Ring.Thickness = if stop.Index == shown then 5 else 3.5
		end
		local gift = gifts[shown]
		local state = if gift then stateOf(shown) else "Done"
		claim.Visible = state == "Ready"
		track.Visible = state ~= "Ready"
		if state == "Waiting" then
			local left = times.Secs(shown)
			-- From the gift before it to this one.
			local from = if shown > 1 then gifts[shown - 1].Minutes * 60 else 0
			local span = math.max(1, gift.Minutes * 60 - from)
			timeText.Text = if left then GiftKit.timer(left) else "..."
			fill.Size = UDim2.fromScale(if left then math.clamp(1 - left / span, 0.06, 1) else 0.06, 1)
		elseif state == "Claimed" then
			timeText.Text = "Claimed"
			fill.Size = UDim2.fromScale(1, 1)
		elseif state == "Done" then
			local now = workspace:GetServerTimeNow()
			local left = GiftKit.DAY - now % GiftKit.DAY
			timeText.Text = GiftKit.clock(left)
			fill.Size = UDim2.fromScale(math.clamp(1 - left / GiftKit.DAY, 0.06, 1), 1)
		end
	end

	-- What was inside a Mystery Gift, in its place on the card.
	local function reveal(reward: any)
		local parts = GiftKit.paid(reward)
		if #parts == 0 then
			return
		end
		drawPicture(parts)
		step.Text = "YOU GOT"
		name.Text = GiftKit.names(parts)
		claim.Visible, track.Visible, info.Visible = false, false, false
		-- The next gift is drawn afresh.
		drawnKey = ""
		if not calm() then
			CardMotion.ring(sparks, at, side * 1.9, WHITE, 14)
			CardMotion.burst(sparks, at, 26, side * 1.1, 38, parts[1].Color:Lerp(WHITE, 0.4))
			local scale = Motion.scaleOf(picture)
			if scale then
				scale.Scale = 0.3
				Spring.target(scale, 3.2, 0.42, { Scale = 1 })
			end
			Motion.pop(name, 0.05, 0.4)
		end
		Sounds.Play("OfferingOpen")
		local over = os.clock() + REVEAL
		while os.clock() < over and host.OnScreen(page) do
			task.wait()
		end
	end

	-- The claimed picture flies down to its stop, where the stamp comes down on it.
	local function flyTo(stop: Stop)
		local ghost = picture:Clone()
		ghost.ZIndex = 20
		ghost.Parent = sparks
		picture.Visible = false
		local info_ = TweenInfo.new(FLIGHT, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local goal = stopAt(stop)
		TweenService:Create(ghost, info_, { Position = UDim2.fromOffset(goal.X, goal.Y), Rotation = 30 }):Play()
		local scale = ghost:FindFirstChildOfClass("UIScale") or UIKit.create("UIScale", { Parent = ghost })
		TweenService:Create(scale, info_, { Scale = stop.Side * 0.74 / side }):Play()
		task.wait(FLIGHT)
		ghost:Destroy()
		picture.Visible = true
	end

	claimShown = function()
		local index = shown
		local stop = stops[index]
		if busy or not stop or stateOf(index) ~= "Ready" then
			return
		end
		busy = true
		note.Close()
		local reward = host.Claim(ClaimPlaytimeGift, index)
		local popped = false
		if reward then
			if not calm() and host.OnScreen(page) then
				CardMotion.ring(sparks, at, side * 1.5, WHITE, 10)
				CardMotion.burst(sparks, at, 20, side * 0.9, 34, GOLD)
				if arts[1] then
					CardMotion.hop(arts[1], 2)
				end
				task.wait(0.2)
			end
			if not host.OnScreen(page) then
				-- Closed meanwhile: the pop shows it over the game, with the slip's own show.
				popped = true
				RewardPop.Show(RewardPop.entries(reward), GOLD, true)
			elseif stop.Gift.Mystery then
				reveal(reward)
			end
			if not calm() and host.OnScreen(page) then
				flyTo(stop)
			end
			wanted = nil
		end
		busy = false
		refresh()
		if reward and not popped and type(reward.Slips) == "table" then
			for _, slip in reward.Slips do
				SlipUse.Offer(slip)
			end
		end
	end

	---------------------------------------------------------------------------------------------
	-- Motion.
	---------------------------------------------------------------------------------------------
	local nextTwinkle = 0
	local function step_(dt: number)
		if calm() then
			return
		end
		local before = clock
		clock += dt
		local ready = claim.Visible
		rays.Rotation = (rays.Rotation + dt * (if ready then 40 else 16)) % 360
		for index, art in arts do
			CardMotion.idle(art, clock, index, if ready then 1.3 else 0.8, dt)
		end
		if ready and CardMotion.calls(before, clock, 1) then
			Motion.shine(claim, 0.7)
			if arts[1] then
				CardMotion.hop(arts[1], 0.9)
			end
		end
		nextTwinkle -= dt
		if nextTwinkle <= 0 and not note.IsOpen() then
			nextTwinkle = (if ready then 0.14 else 0.4) * (0.7 + math.random() * 0.6)
			local turn, far = math.random() * math.pi * 2, side * (0.34 + math.random() * 0.26)
			CardMotion.twinkle(sparks, at + Vector2.new(math.cos(turn), math.sin(turn)) * far, side * (0.09 + math.random() * 0.07), Color3.fromRGB(255, 246, 200))
		end
		local turn = 0
		for _, stop in stops do
			if stop.Art then
				CardMotion.idle(stop.Art, clock, stop.Index, if stop.State == "Ready" then 1.3 elseif stop.State == "Waiting" then 0.5 else 0, dt)
			end
			if stop.State == "Ready" then
				turn += 1
				if CardMotion.calls(before, clock, turn + 1) then
					Motion.punch(stop.Button, 3)
					if stop.Art then
						CardMotion.hop(stop.Art, 1)
					end
				end
			end
		end
	end

	local function opened()
		wanted = nil
		refresh()
		CardMotion.deal(card, 0, Vector2.new(0, if compactNow then -50 else -80))
		if calm() then
			return
		end
		for index, stop in stops do
			Motion.pop(stop.Button, 0.08 + index * 0.045, 0.2)
		end
	end

	fitted.Start()
	refresh()
	return { Refresh = refresh, Step = step_, Opened = opened }
end

return PlaytimeTab
