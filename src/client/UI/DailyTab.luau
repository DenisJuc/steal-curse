-- Gifts menu, "Daily" tab (Dec 31, Denis: "small icons like that and crowded is kinda ugly ... maybe on
-- 7th day sunlit katana is rotating"): a stamp card.
--   Day 7    a tall gold card on the left with the Sunlit blade turning in 3D (tap it for a spin); once
--            the blade has been given, the day's Fortune Slip takes its place.
--   Days 1-6 one big picture each. Today's glows (tap it, or the green button); a claimed day gets a
--            red stamp slammed on it.
--   Tomorrow the next gift is wrapped in chains with a lock and a clock ticking down to it.
-- A claim shows what you got, big, in the middle; then tomorrow's gift comes to the front, the chains
-- snap on and it says to come back: day 2 is a Legendary Slip (Config.LoginCalendar), the reason to
-- return after the first evening.
-- A mystery gift's chances and everything day 7 holds are behind the small "i".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local CardMotion = require(script.Parent.CardMotion)
local GiftKit = require(script.Parent.GiftKit)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local RelicViewport = require(script.Parent.RelicViewport)
local RewardPop = require(script.Parent.RewardPop)
local SlipUse = require(script.Parent.SlipUse)
local Sounds = require(script.Parent.Parent.Sounds)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)
local UnlockShow = require(script.Parent.UnlockShow)

local ClaimLoginDay = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimLoginDay") :: RemoteFunction

local DailyTab = {}

local SHAPE: GiftKit.Shape = {
	Low = Vector2.new(900, 520),
	High = Vector2.new(960, 640),
	CompactLow = Vector2.new(740, 270),
	CompactHigh = Vector2.new(920, 340),
}
local COLUMNS = 3
-- The largest text on a small card (computer).
local TITLE_SIZE, NAME_SIZE = 28, 23
local CENTER = UDim2.fromScale(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 214, 92)
local SUN = Color3.fromRGB(255, 180, 60)
local DEAL_EVERY = 0.05
-- The blade: radians a second at rest, and after a tap (it slows down again).
local TURN, TAP_TURN = 0.75, 15
-- Leaning, so a straight blade shows its length without being tiny.
local LEAN = CFrame.Angles(0, 0, math.rad(-32))
-- The chain picture's height for its width.
local CHAIN_RATIO = 0.175
-- How long tomorrow's gift stays in front (a tap ends it).
local TEASE_SECONDS = 2.4
-- How long what a claim paid stays up.
local PRIZE_SECONDS = 1.5

type State = "Claimed" | "Today" | "Tomorrow" | "Later"
type Chains = { Holder: Frame, Left: ImageLabel, Right: ImageLabel, Lock: ImageLabel? }
type DayCard = {
	Day: number,
	Gift: any,
	Color: Color3,
	Slot: Frame,
	Frame: TextButton,
	Paint: UIGradient,
	Halo: Frame,
	Rays: ImageLabel,
	Art: CardMotion.Art?,
	Title: TextLabel,
	Name: TextLabel,
	Stamp: ImageLabel?,
	Chains: Chains?,
	Pill: GiftKit.Pill?,
	Note: GiftKit.Note?,
	Info: TextButton?,
	-- Where the picture is and how big (on the card).
	At: Vector2,
	Side: number,
	State: State?,
	Hover: boolean,
}

local player = game:GetService("Players").LocalPlayer
local calm = CardMotion.calm

local function tween(object: Instance, seconds: number, goals: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local made = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goals)
	made:Play()
	return made
end

function DailyTab.Build(page: Frame, host: GiftKit.Host): { Refresh: () -> (), Step: (number) -> (), Opened: () -> () }
	local bright = UIKit.Bright
	local lastDay = #Config.LoginCalendar
	local cards: { DayCard } = {}
	local compactNow = false
	local clock = 0
	-- Tomorrow's gift is in front of the others (its chains go on by hand).
	local teasing: number? = nil
	local placeAll: (number, number, boolean) -> ()

	local fitted = GiftKit.stage(page, SHAPE, function(width, height, compact)
		placeAll(width, height, compact)
	end)
	local stage = fitted.Frame
	local sparks = UIKit.create("Frame", { Name = "Sparks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = stage })

	-- The middle of a card's picture, on the stage.
	local function pictureAt(card: DayCard): Vector2
		local at = card.Slot.Position
		local size = card.Slot.Size
		return Vector2.new(at.X.Offset - size.X.Offset / 2, at.Y.Offset - size.Y.Offset / 2) + card.At
	end

	---------------------------------------------------------------------------------------------
	-- A card: what day 7 and the small ones have in common.
	---------------------------------------------------------------------------------------------
	local press: (DayCard) -> ()

	local function makeCard(day: number): DayCard
		local gift = Config.LoginCalendar[day] :: any
		local parts = GiftKit.parts(gift)
		local color = if day == lastDay then SUN else parts[1].Color
		local slot = UIKit.create("Frame", {
			Name = `Day{day}`,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 2,
			Parent = stage,
		})
		local frame = UIKit.create("TextButton", {
			Name = "Card",
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = CENTER,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = WHITE,
			Parent = slot,
		}, { UIKit.corner(18) })
		-- The glow round the card you can claim.
		local halo = UIKit.create("Frame", {
			Name = "Halo",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = CENTER,
			Size = UDim2.new(1, 6, 1, 6),
			ZIndex = 1,
			Visible = false,
			Parent = frame,
		}, { UIKit.corner(21), UIKit.create("UIStroke", { Name = "Glow", Color = GOLD, Thickness = 6 }) })
		local paint = UIKit.create("UIGradient", { Name = "Paint", Rotation = 90, Parent = frame })
		UIKit.ink(frame, 4, true)
		frame:SetAttribute("NoGlow", true)
		Motion.button(frame)
		local rays = UIKit.create("ImageLabel", {
			Name = "Rays",
			Image = UIKit.Images.Rays,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = day * 23,
			Parent = frame,
		})
		local art = CardMotion.art(frame, parts[1].Icon)
		if art then
			art.Image.ImageColor3 = parts[1].Tint or WHITE
		end
		local title = UIKit.inkLabel({ Name = "Title", Text = `DAY {day}`, TextScaled = true, ZIndex = 6, Parent = frame }, 3.5)
		local name = UIKit.inkLabel({
			Name = "Reward",
			Text = GiftKit.name(gift),
			TextScaled = true,
			TextWrapped = true,
			ZIndex = 6,
			Parent = frame,
		}, 3)
		local stamp = Icons.image(frame, "GiftStamp", 10)
		if stamp then
			stamp.AnchorPoint = Vector2.new(0.5, 0.5)
			stamp.Rotation = -12
			stamp.ZIndex = 7
			stamp.Visible = false
		end
		local card: DayCard = {
			Day = day,
			Gift = gift,
			Color = color,
			Slot = slot,
			Frame = frame,
			Paint = paint,
			Halo = halo,
			Rays = rays,
			Art = art,
			Title = title,
			Name = name,
			Stamp = stamp,
			At = Vector2.zero,
			Side = 100,
			Hover = false,
		}
		frame.Activated:Connect(function()
			press(card)
		end)
		frame.MouseEnter:Connect(function()
			card.Hover = true
		end)
		frame.MouseLeave:Connect(function()
			card.Hover = false
		end)
		cards[day] = card
		return card
	end

	local function makeChains(card: DayCard): Chains
		local holder = UIKit.create("Frame", {
			Name = "Chains",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			ZIndex = 5,
			Parent = card.Frame,
		})
		local function chain(name: string, turn: number): ImageLabel
			return UIKit.create("ImageLabel", {
				Name = name,
				Image = Icons.id("GiftChain") or "",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = CENTER,
				Rotation = turn,
				Size = UDim2.fromScale(1, CHAIN_RATIO),
				Parent = holder,
			})
		end
		local left, right = chain("Left", 27), chain("Right", -27)
		local lock = Icons.image(holder, "Lock", 10)
		if lock then
			lock.AnchorPoint = Vector2.new(0.5, 0.5)
			lock.Position = CENTER
			lock.Size = UDim2.fromScale(0.36, 0.36)
			lock.ZIndex = 2
		end
		return { Holder = holder, Left = left, Right = right, Lock = lock }
	end

	for day = 1, lastDay - 1 do
		local card = makeCard(day)
		card.Chains = makeChains(card)
		card.Pill = GiftKit.pill(card.Frame, "Clock", 34)
		card.Pill.Frame.Visible = false
		if card.Gift.Mystery then
			local note = GiftKit.note(fitted, card.Frame, 18)
			card.Note = note
			card.Info = GiftKit.infoButton(card.Frame, function()
				note.Open("Inside", GiftKit.rows(card.Gift), 2)
			end)
		end
	end

	---------------------------------------------------------------------------------------------
	-- Day 7.
	---------------------------------------------------------------------------------------------
	local hero = makeCard(lastDay)
	hero.Pill = GiftKit.pill(hero.Frame, "Clock", 38)
	hero.Note = GiftKit.note(fitted, hero.Frame, 18)
	hero.Paint.Rotation = 90
	hero.Rays.ZIndex = 1
	-- A second sunburst turning the other way: the light behind the blade shimmers.
	local backRays = hero.Rays:Clone()
	backRays.Name = "BackRays"
	backRays.Parent = hero.Frame
	local relic = Config.LoginRelic
	local mutation = relic and MutationConfig.ById[relic.Mutation]
	local relicEntry = relic and RelicConfig.ById[relic.Id]
	local under = UIKit.inkLabel({
		Name = "Under",
		Text = "",
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 6,
		Parent = hero.Frame,
	}, 2.5)
	local extras = UIKit.create("Frame", { Name = "Extras", BackgroundTransparency = 1, ZIndex = 6, Parent = hero.Frame }, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.03, 0),
		}),
	})
	hero.Info = GiftKit.infoButton(hero.Frame, function()
		local rows = GiftKit.rows(GiftKit.owed(hero.Gift))
		if relicEntry and mutation and player:GetAttribute("LoginRelicDone") ~= true then
			-- The blade itself has no icon: its star stands for it.
			table.insert(rows, 1, { Icon = "Favorite", Text = `{mutation.Name} {relicEntry.Name}`, Color = SUN:Lerp(WHITE, 0.4) })
		end
		(hero.Note :: GiftKit.Note).Open(`Day {lastDay}`, rows, 1)
	end)
	-- The blade, built the first time the menu opens.
	local render: ViewportFrame? = nil
	local blade: BasePart? = nil
	local bladeRest = CFrame.identity
	local angle, turnSpeed = 0, TURN
	-- Its picture is wider than the card: the blade is thin, the rest of it is see-through.
	local bladeSide = 100
	-- Claimed just now: its card keeps the blade, under the stamp.
	local bladeGiven = false
	local function relicDue(): boolean
		if bladeGiven and hero.State == "Claimed" then
			return true
		end
		return relicEntry ~= nil and player:GetAttribute("LoginRelicDone") ~= true
	end
	local function placeRender()
		if render then
			render.Position = UDim2.fromOffset(hero.At.X, hero.At.Y)
			render.Size = UDim2.fromOffset(bladeSide, bladeSide)
		end
	end
	local function showRelic()
		if render or not relic then
			return
		end
		local view = RelicViewport.new(relic.Id, {
			Name = "Blade",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Ambient = Color3.fromRGB(236, 214, 190),
			LightColor = Color3.fromRGB(255, 232, 176),
			ZIndex = 3,
		})
		view.Parent = hero.Frame
		RelicViewport.refit(view, 0.92)
		render = view
		blade = view:FindFirstChildWhichIsA("BasePart")
		if blade then
			bladeRest = LEAN * blade.CFrame
			blade.CFrame = bladeRest
		end
		placeRender()
	end

	-- What else day 7 holds, three pictures at most ("i" lists it all).
	local extrasKey = ""
	local function drawExtras()
		local due = relicDue()
		local owed = GiftKit.owed(hero.Gift)
		local key = `{due} {GiftKit.owedKey(hero.Gift)}`
		if key == extrasKey then
			return
		end
		extrasKey = key
		for _, child in extras:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local shown: { GiftKit.Part } = {}
		local potions: GiftKit.Part? = nil
		for index, part in GiftKit.parts(owed) do
			if index == 1 and not due then
				-- It is the big picture.
				continue
			elseif part.Count then
				if potions then
					potions.Count += part.Count
				else
					potions = table.clone(part)
					table.insert(shown, potions :: GiftKit.Part)
				end
			elseif #shown < 3 and (part.Icon ~= "CursedEnergy" or not owed.Title) then
				table.insert(shown, part)
			end
		end
		for order, part in shown do
			local box = UIKit.create("Frame", {
				Name = part.Icon,
				LayoutOrder = order,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				SizeConstraint = Enum.SizeConstraint.RelativeYY,
				ZIndex = 6,
				Parent = extras,
			})
			local art = CardMotion.art(box, part.Icon)
			if art then
				art.Holder.Size = UDim2.fromScale(1, 1)
				art.Image.ImageColor3 = part.Tint or WHITE
			end
			if part.Count and part.Count > 1 then
				local count = UIKit.inkLabel({
					Name = "Count",
					Text = `x{part.Count}`,
					TextScaled = true,
					TextXAlignment = Enum.TextXAlignment.Right,
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.fromScale(1.1, 1.06),
					Size = UDim2.fromScale(0.8, 0.44),
					ZIndex = 7,
					Parent = box,
				}, 2.5)
				count.Visible = true
			end
		end
	end

	---------------------------------------------------------------------------------------------
	-- The button under the days: claim, or what comes next and when.
	---------------------------------------------------------------------------------------------
	local claimToday: () -> ()
	local button = UIKit.chunkyButton({ Name = "ClaimDay", Text = "", Corner = 18, Parent = stage }, "Green", function()
		claimToday()
	end)
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.ZIndex = 3
	local buttonRow = UIKit.create("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = button }, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 10),
		}),
	})
	local buttonIcon = Icons.image(buttonRow, "Gift", 48)
	if buttonIcon then
		buttonIcon.LayoutOrder = 1
		buttonIcon.ZIndex = 4
	end
	local buttonText = UIKit.inkLabel({
		Name = "Words",
		Text = "",
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 4,
		Parent = buttonRow,
	}, 4)

	---------------------------------------------------------------------------------------------
	-- Where everything sits (stage units).
	---------------------------------------------------------------------------------------------
	local function text(label: TextLabel, x: number, y: number, width: number, height: number, largest: number, align: Enum.TextXAlignment)
		label.Position = UDim2.fromOffset(x, y)
		label.Size = UDim2.fromOffset(width, height)
		label.TextXAlignment = align
		fitted.Limit(label, largest)
	end

	local function placePicture(card: DayCard, at: Vector2, side: number)
		card.At, card.Side = at, side
		local position = UDim2.fromOffset(at.X, at.Y)
		if card.Art then
			card.Art.Holder.Position = position
			card.Art.Holder.Size = UDim2.fromOffset(side, side)
		end
		card.Rays.Position = position
		if card.Chains then
			card.Chains.Holder.Position = position + UDim2.fromOffset(0, side * 0.06)
			card.Chains.Holder.Size = UDim2.fromOffset(side * 1.32, side * 1.32)
		end
	end

	local function placeSmall(card: DayCard, width: number, height: number, compact: boolean)
		local pill = card.Pill :: GiftKit.Pill
		-- "TOMORROW" is long: it leaves the "i" its corner.
		local corner = if card.Info and card.State == "Tomorrow" then (if compact then 28 else 38) else 0
		if compact then
			local side = math.min(height - 38, width * 0.46)
			placePicture(card, Vector2.new(8 + side / 2, 28 + (height - 34) / 2), side)
			card.Rays.Size = UDim2.fromOffset(side * 1.5, side * 1.5)
			text(card.Title, 10, 4, width - 20 - corner, 24, 22, Enum.TextXAlignment.Left)
			text(card.Name, 14 + side, 34, width - side - 20, height - 50, 18, Enum.TextXAlignment.Center)
			pill.Frame.Position = UDim2.new(0.5, 0, 1, -5)
			if card.Stamp then
				card.Stamp.Position = CENTER
				card.Stamp.Size = UDim2.fromOffset(height * 0.88, height * 0.88)
			end
			return
		end
		local top, foot = 42, 42
		local side = math.min(height - top - foot - 4, width * 0.74)
		placePicture(card, Vector2.new(width / 2, top + (height - top - foot) / 2), side)
		card.Rays.Size = UDim2.fromOffset(width * 0.98, width * 0.98)
		text(card.Title, 8, 8, width - 16 - corner, 32, TITLE_SIZE, Enum.TextXAlignment.Center)
		-- Tomorrow's clock sits on the bottom edge: its name moves up a little.
		text(card.Name, 8, height - foot - (if card.State == "Tomorrow" then 13 else 0), width - 16, 30, NAME_SIZE, Enum.TextXAlignment.Center)
		pill.Frame.Position = UDim2.fromScale(0.5, 1)
		if card.Stamp then
			card.Stamp.Position = UDim2.fromOffset(width / 2, card.At.Y + 4)
			card.Stamp.Size = UDim2.fromOffset(side * 1.1, side * 1.1)
		end
	end

	local function placeHero(width: number, height: number, compact: boolean)
		local pill = hero.Pill :: GiftKit.Pill
		local top = if compact then 30 else 54
		local pillHeight = if compact then 28 else 40
		local extrasHeight = if compact then 42 else 66
		local wordsHeight = if compact then 44 else 72
		local foot = pillHeight + extrasHeight + wordsHeight + (if compact then 14 else 30)
		local room = height - top - foot
		placePicture(hero, Vector2.new(width / 2, top + room / 2), math.min(width * 0.98, room * 1.12))
		bladeSide = math.min(width * 1.36, room * 1.14)
		hero.Rays.Size = UDim2.fromOffset(width * 1.08, width * 1.08)
		backRays.Position, backRays.Size = hero.Rays.Position, UDim2.fromOffset(width * 0.86, width * 0.86)
		text(hero.Title, 40, if compact then 4 else 8, width - 80, if compact then 28 else 46, if compact then 28 else 46, Enum.TextXAlignment.Center)
		local wordsTop = height - foot
		text(hero.Name, 10, wordsTop, width - 20, wordsHeight * 0.6, if compact then 27 else 44, Enum.TextXAlignment.Center)
		text(under, 12, wordsTop + wordsHeight * 0.6, width - 24, wordsHeight * 0.36, if compact then 16 else 23, Enum.TextXAlignment.Center)
		extras.Position = UDim2.fromOffset(10, wordsTop + wordsHeight + (if compact then 2 else 8))
		extras.Size = UDim2.fromOffset(width - 20, extrasHeight)
		pill.Frame.Position = UDim2.new(0.5, 0, 1, -(pillHeight / 2 + (if compact then 5 else 10)))
		if hero.Stamp then
			hero.Stamp.Position = UDim2.fromOffset(hero.At.X, hero.At.Y)
			hero.Stamp.Size = UDim2.fromOffset(width * 0.7, width * 0.7)
		end
		placeRender()
	end

	placeAll = function(width: number, height: number, compact: boolean)
		compactNow = compact
		local gap = if compact then 9 else 14
		local buttonHeight = if compact then 48 else 74
		local heroWidth = math.round(width * (if compact then 0.31 else 0.345))
		hero.Slot.Size = UDim2.fromOffset(heroWidth, height)
		hero.Slot.Position = UDim2.fromOffset(heroWidth / 2, height / 2)
		placeHero(heroWidth, height, compact)
		local left = heroWidth + gap
		local room = width - left
		local rows = math.ceil((lastDay - 1) / COLUMNS)
		local cardWidth = (room - gap * (COLUMNS - 1)) / COLUMNS
		local cardHeight = (height - buttonHeight - gap * rows) / rows
		for day = 1, lastDay - 1 do
			local column, row = (day - 1) % COLUMNS, (day - 1) // COLUMNS
			local card = cards[day]
			card.Slot.Size = UDim2.fromOffset(cardWidth, cardHeight)
			card.Slot.Position = UDim2.fromOffset(left + column * (cardWidth + gap) + cardWidth / 2, row * (cardHeight + gap) + cardHeight / 2)
			placeSmall(card, cardWidth, cardHeight, compact)
		end
		button.Size = UDim2.fromOffset(room, buttonHeight)
		button.Position = UDim2.fromOffset(left + room / 2, height - buttonHeight / 2)
		buttonText.TextSize = if compact then 25 else 36
		if buttonIcon then
			local side = if compact then 34 else 52
			buttonIcon.Size = UDim2.fromOffset(side, side)
		end
		for _, card in cards do
			local pill = card.Pill
			if pill then
				local pillHeight = if card == hero then (if compact then 28 else 40) elseif compact then 26 else 36
				pill.Frame.Size = UDim2.fromOffset(0, pillHeight)
				pill.Text.TextSize = math.round(pillHeight * 0.64)
				if pill.Icon then
					pill.Icon.Size = UDim2.fromOffset(pillHeight * 0.76, pillHeight * 0.76)
				end
			end
			if card.Info then
				local side = if compact then 24 else 30
				card.Info.Size = UDim2.fromOffset(side, side)
			end
		end
	end

	---------------------------------------------------------------------------------------------
	-- What the cards say.
	---------------------------------------------------------------------------------------------
	local function fade(card: DayCard, amount: number)
		if card.Art then
			card.Art.Image.ImageTransparency = amount
		end
		if card == hero and render then
			render.ImageTransparency = amount
		end
	end

	-- The red stamp slams onto the day that was just claimed.
	local function slamStamp(card: DayCard)
		local stamp = card.Stamp
		if not stamp then
			return
		end
		stamp.Visible = true
		local scale = Motion.scaleOf(stamp)
		if calm() or not scale then
			return
		end
		Spring.stop(scale)
		scale.Scale = 2.7
		stamp.ImageTransparency = 1
		tween(stamp, 0.1, { ImageTransparency = 0 })
		tween(scale, 0.17, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.17, function()
			Sounds.Play("Seal", nil, 0.85)
			Sounds.Play("Lock", nil, 1.25)
			Motion.shake(card.Frame, 110)
			Motion.punch(card.Frame, -3.2)
			local at = pictureAt(card)
			CardMotion.ring(sparks, at, card.Side * 2, Color3.fromRGB(255, 90, 80), 9)
			CardMotion.burst(sparks, at, 14, card.Side * 1.1, 26, Color3.fromRGB(255, 84, 70))
		end)
	end

	local function showChains(card: DayCard, on: boolean)
		if card.Chains then
			card.Chains.Holder.Visible = on
		end
		if card ~= hero and card.Pill then
			card.Pill.Frame.Visible = on
		end
	end

	local function setState(card: DayCard, state: State)
		if card.State == state then
			return
		end
		local before = card.State
		card.State = state
		local claimed = state == "Claimed"
		if card == hero then
			hero.Paint.Color = if claimed
				then ColorSequence.new(bright.Inset, bright.BodyLow)
				else ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 206, 96)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(240, 128, 46)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(122, 42, 66)),
				})
			hero.Rays.ImageColor3 = Color3.fromRGB(255, 244, 190)
			backRays.ImageColor3 = Color3.fromRGB(255, 214, 110)
			hero.Rays.ImageTransparency = if claimed then 0.85 else 0.1
			backRays.ImageTransparency = if claimed then 1 else 0.35
		else
			GiftKit.paint(card.Paint, card.Color, if claimed then "Dark" elseif state == "Later" then "Quiet" else "Bright")
			card.Rays.ImageTransparency = if claimed then 0.9 elseif state == "Later" then 0.62 else 0.12
		end
		card.Halo.Visible = state == "Today"
		card.Title.Text = if state == "Today" and card ~= hero then "TODAY" elseif state == "Tomorrow" and card ~= hero then "TOMORROW" else `DAY {card.Day}`
		card.Title.TextColor3 = if state == "Today" then GOLD elseif claimed then bright.TextSoft else WHITE
		card.Name.TextTransparency = if claimed then 0.35 else 0
		fade(card, if claimed then 0.55 else 0)
		if card.Info then
			card.Info.Visible = not claimed
		end
		if claimed and card.Note then
			card.Note.Close()
		end
		if card ~= hero then
			-- Its clock hangs over the row (or the button) below.
			card.Slot.ZIndex = if state == "Tomorrow" then 4 else 2
			placeSmall(card, card.Slot.Size.X.Offset, card.Slot.Size.Y.Offset, compactNow)
		end
		-- Being teased, its chains go on by hand.
		showChains(card, state == "Tomorrow" and teasing ~= card.Day)
		if card.Stamp then
			if claimed and before == "Today" and host.OnScreen(page) then
				slamStamp(card)
			else
				card.Stamp.Visible = claimed
			end
		end
	end

	local slipFloor = GiftKit.slipFloor()
	local function refresh()
		local ready, left, upcoming = host.Login()
		-- Taken this week: everything before the next one (all seven right after day 7 is claimed).
		local taken = if not ready and upcoming == 1 and player:GetAttribute("LoginNext") ~= nil and player:GetAttribute("LoginReady") == false then lastDay else upcoming - 1
		local tomorrow = if ready then upcoming + 1 elseif taken == lastDay then 0 else upcoming
		-- A Rebirth lifted the slips.
		local floor = GiftKit.slipFloor()
		if floor ~= slipFloor then
			slipFloor = floor
			for _, card in cards do
				local part = GiftKit.parts(card.Gift)[1]
				if card.Art then
					card.Art.Image.Image = Icons.id(part.Icon) or card.Art.Image.Image
				end
				if card.Note then
					card.Note.Close()
				end
				if card ~= hero then
					card.Color = part.Color
					card.Name.Text = GiftKit.name(card.Gift)
					card.State = nil
				end
			end
		end
		for _, card in cards do
			setState(card, if card.Day <= taken then "Claimed" elseif card.Day == upcoming and ready then "Today" elseif card.Day == tomorrow then "Tomorrow" else "Later")
			if card.State == "Tomorrow" and card ~= hero and card.Pill then
				card.Pill.Text.Text = GiftKit.clock(left)
			end
		end
		-- Day 7: the blade until it has been given, then that day's slip.
		local due = relicDue()
		hero.Name.Text = if due and mutation then string.upper(mutation.Name) else GiftKit.name(hero.Gift)
		hero.Name.TextColor3 = if due then GOLD else WHITE
		under.Text = if due and relicEntry then relicEntry.Name else "guaranteed roll"
		if hero.Art then
			hero.Art.Holder.Visible = not due
		end
		if render then
			render.Visible = due
			render.ImageTransparency = if hero.State == "Claimed" then 0.5 else 0
		end
		drawExtras()
		local pill = hero.Pill :: GiftKit.Pill
		local days = lastDay - upcoming + (if ready then 0 else 1)
		pill.Frame.Visible = hero.State ~= "Claimed"
		pill.Text.Text = if hero.State == "Today" then "TODAY!" elseif days <= 1 then `TOMORROW  {GiftKit.clock(left)}` else `IN {days} DAYS`
		-- The button.
		if ready then
			buttonText.Text = `CLAIM DAY {upcoming}`
		else
			local nextGift = Config.LoginCalendar[upcoming] :: any
			buttonText.Text = `{if upcoming == lastDay and due then "Day 7" else GiftKit.name(nextGift)} in {GiftKit.clock(left)}`
		end
		if button:GetAttribute("Ready") ~= ready then
			button:SetAttribute("Ready", ready)
			UIKit.skinChunky(button, if ready then "Green" else "Secondary")
			if buttonIcon then
				buttonIcon.Image = Icons.id(if ready then "Gift" else "Clock") or buttonIcon.Image
			end
			Motion.setDisabled(button, not ready)
		end
	end

	---------------------------------------------------------------------------------------------
	-- After a claim: tomorrow's gift comes to the front and is locked up.
	---------------------------------------------------------------------------------------------
	local veil = UIKit.create("TextButton", {
		Name = "Veil",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(16, 10, 34),
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = CENTER,
		Size = UDim2.new(1, 24, 1, 16),
		ZIndex = 30,
		Visible = false,
		Parent = stage,
	}, { UIKit.corner(18) })
	local caption = UIKit.inkLabel({
		Name = "ComeBack",
		Text = "COME BACK TOMORROW!",
		TextColor3 = GOLD,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 45,
		Visible = false,
		Parent = stage,
	}, 5)
	-- What a claim paid: the picture on its sunburst, and its name.
	local prize = UIKit.create("Frame", {
		Name = "Prize",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 42,
		Visible = false,
		Parent = stage,
	})
	local prizeRays = UIKit.create("ImageLabel", {
		Name = "Rays",
		Image = UIKit.Images.Rays,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = CENTER,
		Size = UDim2.fromScale(1.9, 1.9),
		ZIndex = 41,
		Parent = prize,
	})
	local prizeName = UIKit.inkLabel({
		Name = "PrizeName",
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 46,
		Visible = false,
		Parent = stage,
	}, 4.5)
	local tapped = false
	veil.Activated:Connect(function()
		tapped = true
	end)

	-- Waits `seconds`; false when tapped away or the menu closed.
	local function hold(seconds: number): boolean
		local stopAt = os.clock() + seconds
		while os.clock() < stopAt do
			if tapped or not host.OnScreen(page) then
				return false
			end
			task.wait()
		end
		return true
	end

	local function darken()
		veil.Visible = true
		tween(veil, 0.25, { BackgroundTransparency = 0.22 })
	end

	local function lighten()
		caption.Visible = false
		tween(veil, 0.2, { BackgroundTransparency = 1 }).Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				veil.Visible = false
			end
		end)
	end

	-- What a claim paid, big in the middle, coming out of the card at `from`. The veil stays.
	local function showPrize(parts: { GiftKit.Part }, from: Vector2)
		tapped = false
		local size = fitted.Size()
		local side = math.min(size.Y * 0.52, size.X * 0.4)
		local home = UDim2.fromScale(0.5, 0.5)
		darken()
		caption.Text = "YOU GOT"
		caption.Size = UDim2.fromOffset(size.X * 0.5, size.Y * 0.12)
		caption.Position = UDim2.fromScale(0.5, 0.1)
		caption.Visible = true
		prizeName.Text = GiftKit.names(parts)
		prizeName.Size = UDim2.fromOffset(size.X * 0.8, size.Y * 0.13)
		prizeName.Position = UDim2.fromScale(0.5, 0.89)
		prizeName.Visible = true
		prize.Size = UDim2.fromOffset(side, side)
		prizeRays.ImageColor3 = parts[1].Color:Lerp(WHITE, 0.3)
		local arts = GiftKit.group(prize, parts, 43)
		prize.Visible = true
		sparks.ZIndex = 60
		local scale = Motion.scaleOf(prize)
		local shrink: Tween? = nil
		local moving = not calm() and scale ~= nil
		if moving and scale then
			prize.Position = UDim2.fromOffset(from.X, from.Y)
			scale.Scale = 0.3
			Spring.target(prize, 2.8, 0.7, { Position = home })
			Spring.target(scale, 2.8, 0.45, { Scale = 1 })
			tween(prizeRays, 8, { Rotation = prizeRays.Rotation + 220 }, Enum.EasingStyle.Linear)
			Motion.pop(caption, 0.05, 0.3)
			Motion.pop(prizeName, 0.14, 0.3)
			local middle = size / 2
			CardMotion.ring(sparks, middle, side * 1.8, WHITE, 12)
			CardMotion.burst(sparks, middle, 26, side * 1.05, 36, parts[1].Color:Lerp(WHITE, 0.4))
		else
			prize.Position = home
		end
		Sounds.Play("OfferingOpen")
		if hold(PRIZE_SECONDS) and moving and scale then
			Spring.stop(scale)
			shrink = tween(scale, 0.16, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			hold(0.16)
		end
		prize.Visible, prizeName.Visible, caption.Visible = false, false, false
		for _, art in arts do
			art.Holder:Destroy()
		end
		if shrink then
			shrink:Cancel()
		end
		if scale then
			Spring.stop(scale)
			scale.Scale = 1
		end
		sparks.ZIndex = 50
	end

	-- (Tapped away or closed, it stops where it is: `settle` puts the chains right.)
	local function lockUp(card: DayCard, at: Vector2, size: number)
		local chains = card.Chains
		if not chains then
			return
		end
		chains.Holder.Visible = true
		if chains.Lock then
			chains.Lock.Visible = false
		end
		for index, chain in { chains.Left, chains.Right } do
			local side = if index == 1 then -1 else 1
			chain.ImageTransparency = 1
			chain.Position = CENTER + UDim2.fromScale(side * 1.2, -0.6)
			chain.Visible = true
		end
		for index, chain in { chains.Left, chains.Right } do
			tween(chain, 0.05, { ImageTransparency = 0 })
			tween(chain, 0.15, { Position = CENTER }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			if not hold(0.15) then
				return
			end
			Sounds.Play("ChainRattle", nil, 1 + index * 0.12)
			Motion.shake(card.Frame, if index == 1 then 70 else -70)
			if card.Art then
				CardMotion.squash(card.Art, 0.8, true)
			end
			if not hold(0.08) then
				return
			end
		end
		if chains.Lock then
			local lockScale = Motion.scaleOf(chains.Lock)
			chains.Lock.Visible = true
			if lockScale then
				lockScale.Scale = 2.8
				tween(lockScale, 0.15, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
			if not hold(0.15) then
				return
			end
			Sounds.Play("Lock")
			Motion.punch(card.Frame, -2.6)
			CardMotion.ring(sparks, at, size * 1.9, card.Color:Lerp(WHITE, 0.4), 10)
			CardMotion.burst(sparks, at, 18, size, 30, card.Color:Lerp(WHITE, 0.45))
		end
	end

	-- Puts the chains where they rest, whatever a cut-off show left behind.
	local function settle(card: DayCard)
		local chains = card.Chains
		if chains then
			for _, chain in { chains.Left, chains.Right } do
				chain.Position, chain.ImageTransparency, chain.Visible = CENTER, 0, true
			end
			if chains.Lock then
				chains.Lock.Visible = true
			end
		end
		showChains(card, card.State == "Tomorrow")
	end

	local function tease(day: number)
		local card = cards[day]
		-- (Past midnight meanwhile, it isn't tomorrow's any more.)
		if not card or card.State ~= "Tomorrow" or teasing or calm() or not host.OnScreen(page) then
			lighten()
			return
		end
		if card.Note then
			card.Note.Close()
		end
		teasing = day
		tapped = false
		local small = card ~= hero
		if small then
			showChains(card, false)
		end
		local size = fitted.Size()
		local slotSize = Vector2.new(card.Slot.Size.X.Offset, card.Slot.Size.Y.Offset)
		local target = Vector2.new(size.X / 2, size.Y * 0.56)
		local grow = if small then math.min(size.Y * 0.74 / slotSize.Y, size.X * 0.5 / slotSize.X) else 1.03
		local home = Vector2.new(card.Slot.Position.X.Offset, card.Slot.Position.Y.Offset)
		local middle = if small then target else home
		darken()
		caption.Text = "COME BACK TOMORROW!"
		card.Slot.ZIndex = 40
		sparks.ZIndex = 60
		local scale = Motion.scaleOf(card.Frame)
		Sounds.Play("Shine", nil, 1.1)
		if small then
			Spring.target(card.Frame, 2.6, 0.66, { Position = CENTER + UDim2.fromOffset(target.X - home.X, target.Y - home.Y) })
		end
		if scale then
			Spring.target(scale, 2.6, 0.55, { Scale = grow })
		end
		if small and not compactNow then
			fitted.Limit(card.Title, TITLE_SIZE, grow)
			fitted.Limit(card.Name, NAME_SIZE, grow)
		end
		caption.Size = UDim2.fromOffset(size.X * (if small then 0.8 else 0.56), size.Y * 0.14)
		caption.Position = if small then UDim2.fromScale(0.5, 0.085) else UDim2.fromOffset((home.X + slotSize.X / 2 + size.X) / 2, size.Y * 0.45)
		caption.Visible = true
		Motion.pop(caption, 0.05, 0.3)
		-- Where the picture ends up, on the stage.
		local at = middle + (card.At - slotSize / 2) * grow
		if hold(0.36) then
			if small then
				lockUp(card, at, card.Side * grow)
			else
				Sounds.Play("ChainTighten")
				Motion.punch(card.Frame, 1.6)
				CardMotion.burst(sparks, at, 26, card.Side * 0.7, 34, GOLD)
				turnSpeed = TAP_TURN
			end
			settle(card)
			if small and card.Pill then
				Motion.pop(card.Pill.Frame, 0, 0.3)
			end
			hold(TEASE_SECONDS)
		end
		settle(card)
		lighten()
		Spring.target(card.Frame, 3.2, 0.7, { Position = CENTER })
		if scale then
			Spring.target(scale, 3.2, 0.62, { Scale = 1 })
		end
		if small and not compactNow then
			fitted.Limit(card.Title, TITLE_SIZE)
			fitted.Limit(card.Name, NAME_SIZE)
		end
		task.wait(0.22)
		card.Slot.ZIndex = if small and card.State == "Tomorrow" then 4 else 2
		sparks.ZIndex = 50
		teasing = nil
	end

	-- Waits until nothing else has had the screen for `quiet` seconds (day 7's blade, a slip's show);
	-- false when the menu closed.
	local function whenFree(quiet: number): boolean
		local since = os.clock()
		while host.OnScreen(page) do
			if RewardPop.IsUp() or UnlockShow.IsPlaying() or UnlockShow.ScreenTaken() then
				since = os.clock()
			elseif os.clock() - since >= quiet then
				return true
			end
			task.wait()
		end
		return false
	end

	-- What was paid, then the slip's own show, then tomorrow's gift.
	local function afterClaim(day: number, reward: any)
		local parts = GiftKit.paid(reward)
		local slips: { string } = if type(reward.Slips) == "table" then reward.Slips else {}
		if not cards[day].Gift.Mystery then
			-- Known before: the slip's show is enough.
			for _ = 1, #slips do
				table.remove(parts, if reward.Lantern then 2 else 1)
			end
		end
		-- The stamp comes down first.
		if not whenFree(0.45) then
			-- Closed already: the pop shows it over the game.
			RewardPop.Show(RewardPop.entries(reward), UIKit.Colors.Gold, true)
			return
		end
		if #parts > 0 then
			showPrize(parts, pictureAt(cards[day]))
		end
		for _, slip in slips do
			SlipUse.Offer(slip)
		end
		if #slips > 0 or day >= lastDay or calm() or not host.OnScreen(page) then
			lighten()
			if day >= lastDay or not whenFree(0.3) then
				return
			end
		end
		tease(day + 1)
	end

	claimToday = function()
		local ready, _, day = host.Login()
		local givesBlade = day == lastDay and relicDue()
		local reward = ready and host.Claim(ClaimLoginDay)
		if reward then
			bladeGiven = givesBlade
			refresh()
			task.spawn(afterClaim, day, reward)
		end
	end

	press = function(card: DayCard)
		if card == hero and card.State ~= "Today" then
			-- A flick: the blade whirls.
			if relicDue() and not calm() then
				turnSpeed = TAP_TURN
				Sounds.Play("PadWhoosh", nil, 1.3)
				CardMotion.burst(sparks, pictureAt(hero), 16, hero.Side * 0.6, 26, GOLD)
			end
			return
		end
		if card.State == "Today" then
			claimToday()
		elseif card.State == "Tomorrow" then
			Sounds.Play("ChainRattle", nil, 1.15)
			Motion.shake(card.Frame, 90)
			if card.Pill then
				Motion.punch(card.Pill.Frame, 3)
			end
		elseif card.State == "Later" and card.Art then
			CardMotion.hop(card.Art, 1)
		end
	end

	---------------------------------------------------------------------------------------------
	-- Motion.
	---------------------------------------------------------------------------------------------
	local nextTwinkle, nextShine = 0, 1.2
	local function step(dt: number)
		if calm() then
			return
		end
		local before = clock
		clock += dt
		local pulse = 0.5 + 0.5 * math.sin(clock * 5)
		for _, card in cards do
			local state = card.State
			local lively = if state == "Claimed" then 0 elseif state == "Today" then 1.5 elseif card.Hover then 1.4 else 0.7
			if card.Art then
				CardMotion.idle(card.Art, clock, card.Day, lively, dt)
			end
			if state == "Today" or state == "Tomorrow" then
				card.Rays.Rotation = (card.Rays.Rotation + dt * (if state == "Today" then 38 else 16)) % 360
			end
			if state == "Today" then
				local glow = card.Halo:FindFirstChild("Glow") :: UIStroke?
				if glow then
					glow.Transparency = 0.05 + 0.45 * pulse
					glow.Thickness = 5 + 4 * pulse
				end
				if CardMotion.calls(before, clock, 1) then
					if card.Art then
						CardMotion.hop(card.Art, 1.1)
					end
					Motion.shine(button, 0.7)
				end
			elseif state == "Tomorrow" and card.Chains and not teasing and CardMotion.calls(before, clock, 5) then
				-- Something in there wants out.
				if card.Art then
					CardMotion.hop(card.Art, 0.7)
				end
				Spring.impulse(card.Chains.Holder, 5, 0.22, { Rotation = 150 })
			end
		end
		-- Day 7: the blade turns, the light behind it too.
		if hero.State ~= "Claimed" then
			if hero.State ~= "Today" then
				hero.Rays.Rotation = (hero.Rays.Rotation + dt * 14) % 360
			end
			backRays.Rotation = (backRays.Rotation - dt * 22) % 360
			turnSpeed += (TURN - turnSpeed) * math.min(1, dt * 1.6)
			angle = (angle + dt * turnSpeed) % (math.pi * 2)
			if blade and render and render.Visible then
				blade.CFrame = CFrame.Angles(0, angle, 0) * bladeRest
				render.Position = UDim2.fromOffset(hero.At.X, hero.At.Y + math.sin(clock * 1.8) * bladeSide * 0.018)
			end
			nextTwinkle -= dt
			if nextTwinkle <= 0 and not (hero.Note :: GiftKit.Note).IsOpen() and not teasing then
				nextTwinkle = 0.16 + math.random() * 0.16
				local turn, far = math.random() * math.pi * 2, hero.Side * (0.16 + math.random() * 0.3)
				CardMotion.twinkle(sparks, pictureAt(hero) + Vector2.new(math.cos(turn), math.sin(turn)) * far, hero.Side * (0.07 + math.random() * 0.07), Color3.fromRGB(255, 240, 170))
			end
			nextShine -= dt
			if nextShine <= 0 then
				nextShine = 4.5
				Motion.shine(hero.Frame, 1)
			end
		end
	end

	local function opened()
		showRelic()
		refresh()
		-- Day 7 from the left, then the days in order.
		CardMotion.deal(hero.Frame, 0, Vector2.new(-90, 0))
		for day = 1, lastDay - 1 do
			CardMotion.deal(cards[day].Frame, 0.06 + day * DEAL_EVERY, Vector2.new(0, if compactNow then 70 else 110))
		end
		turnSpeed = if calm() then TURN else TAP_TURN * 0.7
	end

	fitted.Start()
	refresh()
	return { Refresh = refresh, Step = step, Opened = opened }
end

return DailyTab
