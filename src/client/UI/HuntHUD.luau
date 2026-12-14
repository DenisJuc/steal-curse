-- Compact hunt HUD: Spirit Sight toggle, Pulse and Hold-to-Bind buttons (mouse/touch),
-- signal counter, hint line, bind progress meter and the Lightning Luck card (a normal capture's
-- finds roll on the hunt papers, HuntRolls).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Sounds = require(script.Parent.Parent.Sounds)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local HuntHUD = {}

local LIGHTNING_COLOR = Color3.fromRGB(255, 228, 120)

export type Callbacks = {
	OnToggleSight: () -> (),
	OnPulse: () -> (),
	OnHoldStart: () -> (),
	OnHoldEnd: () -> (),
}

export type Hud = {
	SetSightMode: (on: boolean) -> (),
	SetBindAvailable: (available: boolean) -> (),
	SetPulseCooldown: (remaining: number) -> (),
	SetProgress: (progress: number?) -> (),
	SetSignalInfo: (text: string) -> (),
	ShowHint: (text: string, seconds: number?) -> (),
	ShowLightning: (factor: number, seconds: number, onClosed: () -> ()) -> (),
}

local function keyHint(key: string): string
	if UserInputService.KeyboardEnabled then
		return ` [{key}]`
	end
	return ""
end

-- A juiced button in its own layout slot (hide the slot, not the button).
local function makeButton(
	parent: Instance,
	name: string,
	text: string,
	size: Vector2,
	kind: string,
	order: number
): (TextButton, Frame)
	local slot = UIKit.slot(parent, name .. "Slot", UDim2.fromOffset(size.X, size.Y), order)
	local button = UIKit.button({
		Name = name,
		Text = text,
		TextSize = 18,
		Parent = slot,
	})
	UIKit.fill(button)
	local corner = button:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0, 12)
	end
	UIKit.skinButton(button, kind)
	Icons.inline(button, name, 26)
	return button, slot
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function HuntHUD.Start(screen: ScreenGui, callbacks: Callbacks): Hud
	local colors = UIKit.Colors

	local buttons = UIKit.create("Frame", {
		Name = "HuntButtons",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -170),
		Size = UDim2.fromOffset(200, 200),
		BackgroundTransparency = 1,
		Parent = screen,
	}, {
		UIKit.create("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0, 8),
		}),
	})
	UIKit.scaler(buttons)
	UIKit.hideUnderMenus(screen, buttons)
	-- The potion and event timers (BuffTimers) stack up from the bottom right corner: the hunt
	-- buttons ride above the top one, so Spirit Sight never covers a timer (Dec 5: with three
	-- potions and an event running, Spirit Sight sat on the Luck x2 pill).
	-- On phones the timers sit at the top (BuffTimers) and the buttons turn into one row of icon
	-- squares with a caption, just above the jump button (Dec 5, Denis's phone screenshot: the tall
	-- stack reached the Shop/Gifts/Bounties row under the travel bar).
	local BASE_BOTTOM = 170
	local COMPACT_BOTTOM = 118
	local liftCheck = 0
	RunService.Heartbeat:Connect(function(dt)
		liftCheck += dt
		if liftCheck < 0.2 then
			return
		end
		liftCheck = 0
		local timers = screen:FindFirstChild("BuffTimers")
		local top = math.huge
		if timers and timers:IsA("GuiObject") and timers.Visible then
			for _, slot in timers:GetChildren() do
				if slot:IsA("GuiObject") and slot.Visible then
					top = math.min(top, slot.AbsolutePosition.Y)
				end
			end
		end
		local bottom = BASE_BOTTOM
		if UIKit.isCompact() then
			bottom = COMPACT_BOTTOM
		elseif top < math.huge then
			local fromBottom = screen.AbsoluteSize.Y - (top - screen.AbsolutePosition.Y)
			bottom = math.max(BASE_BOTTOM, math.ceil(fromBottom + 10))
		end
		-- Never on the jump button (Dec 14: on a tablet with no timers, Spirit Sight sat on it).
		bottom = math.max(bottom, UIKit.jumpClearance(screen))
		local position = UDim2.new(1, -16 + UIKit.rightReach(), 1, -bottom)
		-- On a touch tablet the tiles on the right reach down to the jump button, so the stack
		-- stands left of the Run button instead, its foot level with the jump button's.
		local jump = if UIKit.touchLayout() and not UIKit.isCompact() then UIKit.jumpRect(screen, true) else nil
		if jump then
			local left = jump.Min.X
			local run = screen:FindFirstChild("RunButton")
			-- Placed once (it may hide while the jump button does): its last spot keeps the stack still.
			if run and run:IsA("GuiObject") and run.Position.X.Offset > 0 then
				left = math.min(left, run.AbsolutePosition.X - screen.AbsolutePosition.X)
			end
			position = UDim2.fromOffset(left - 12, jump.Max.Y)
		end
		if buttons.Position ~= position then
			buttons.Position = position
		end
	end)

	local iconRoom = if Icons.has("Bind") then 30 else 0
	local bindButton, bindSlot =
		makeButton(buttons, "Bind", "Hold to Bind" .. keyHint("E"), Vector2.new(200 + iconRoom, 64), "Primary", 1)
	bindButton.TextSize = 20
	bindSlot.Visible = false
	local pulseButton, pulseSlot =
		makeButton(buttons, "Pulse", "Pulse" .. keyHint("Q"), Vector2.new(150 + iconRoom, 46), "Dark", 2)
	pulseSlot.Visible = false
	local sightButton =
		makeButton(buttons, "SpiritSight", "Spirit Sight" .. keyHint("F"), Vector2.new(170 + iconRoom, 50), "Dark", 3)

	local layout = buttons:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	local COMPACT_CAPTIONS = { ["Hold to Bind"] = "Bind", ["Spirit Sight"] = "Sight", ["Leave Sight"] = "Leave" }
	local compactMode = false
	local function shortText(text: string): string
		local plain = string.gsub(text, " %[%a%]$", "")
		return COMPACT_CAPTIONS[plain] or plain
	end
	local entries = {
		{ Button = bindButton, Slot = bindSlot, Full = Vector2.new(200 + iconRoom, 64), Square = 62 },
		{ Button = pulseButton, Slot = pulseSlot, Full = Vector2.new(150 + iconRoom, 46), Square = 54 },
		{ Button = sightButton, Slot = sightButton.Parent :: Frame, Full = Vector2.new(170 + iconRoom, 50), Square = 54 },
	}
	for _, entry in entries do
		local button = entry.Button
		local caption = UIKit.iconCaption(button, shortText(button.Text), 13)
		caption.Visible = false
		entry.Caption = caption
		button:GetPropertyChangedSignal("Text"):Connect(function()
			caption.Text = shortText(button.Text)
		end)
		button:GetPropertyChangedSignal("TextTransparency"):Connect(function()
			if compactMode and button.TextTransparency ~= 1 then
				button.TextTransparency = 1
			end
		end)
	end
	UIKit.watchCompact(function(compact: boolean)
		compactMode = compact
		layout.FillDirection = if compact then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		for _, entry in entries do
			local button = entry.Button
			local icon = button:FindFirstChild("InlineIcon") :: Frame?
			local padding = button:FindFirstChildOfClass("UIPadding")
			entry.Slot.Size = if compact
				then UDim2.fromOffset(entry.Square, entry.Square)
				else UDim2.fromOffset(entry.Full.X, entry.Full.Y)
			entry.Caption.Visible = compact
			button.TextTransparency = if compact then 1 else 0
			if icon and padding then
				local left = icon.Size.X.Offset + 14
				padding.PaddingLeft = UDim.new(0, if compact then 0 else left)
				icon.AnchorPoint = if compact then Vector2.new(0.5, 0.5) else Vector2.new(0, 0.5)
				icon.Position = if compact then UDim2.new(0.5, 0, 0.5, -4) else UDim2.new(0, 8 - left, 0.5, 0)
			end
		end
	end)

	sightButton.Activated:Connect(callbacks.OnToggleSight)
	pulseButton.Activated:Connect(function()
		if pulseButton:GetAttribute("Disabled") ~= true then
			callbacks.OnPulse()
		end
	end)

	local holdingBy: Enum.UserInputType? = nil
	bindButton.InputBegan:Connect(function(input)
		if isPress(input) and not holdingBy then
			holdingBy = input.UserInputType
			callbacks.OnHoldStart()
		end
	end)
	-- Releases are caught globally so sliding a finger off the button still counts as letting go.
	UserInputService.InputEnded:Connect(function(input)
		if holdingBy and input.UserInputType == holdingBy then
			holdingBy = nil
			callbacks.OnHoldEnd()
		end
	end)

	-- Bind bar and hint get their own ScreenGui: it stays up while the main UI is hidden for a seal.
	local statusScreen = Instance.new("ScreenGui")
	statusScreen.Name = "HuntStatusUI"
	statusScreen.ResetOnSpawn = false
	statusScreen.DisplayOrder = screen.DisplayOrder + 1
	statusScreen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	statusScreen.Parent = screen.Parent
	local bottom = UIKit.create("Frame", {
		Name = "HuntStatus",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -165),
		Size = UDim2.fromOffset(420, 70),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = statusScreen,
	})
	UIKit.scaler(bottom)
	-- Phones: lower, so the hint line stays under the timer pills and the event chip.
	UIKit.watchCompact(function(compact: boolean)
		bottom.Position = UDim2.new(0.5, 0, 1, if compact then -128 else -165)
	end)

	local track = UIKit.create("Frame", {
		Name = "BindTrack",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundColor3 = colors.Track,
		Visible = false,
		Parent = bottom,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.skinPanel(track, colors.Trim)
	track.BackgroundColor3 = colors.Track
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = track,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		-- Gold, like the intro's hold fill.
		UIKit.create("UIGradient", {
			Color = ColorSequence.new(colors.Gold:Lerp(Color3.new(1, 1, 1), 0.25), colors.Gold),
		}),
	})

	local hint = UIKit.label({
		Name = "Hint",
		-- Empty until a hint is shown (otherwise it reads "Label" when Spirit Sight opens without one).
		Text = "",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 26),
		Size = UDim2.new(1, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 17,
		TextStrokeTransparency = 0.5,
		Parent = bottom,
	})
	local hintIcon = Icons.image(hint, "Info", 22)
	if hintIcon then
		hintIcon.AnchorPoint = Vector2.new(1, 0.5)
		local function placeHintIcon()
			hintIcon.Visible = hint.Text ~= ""
			hintIcon.Position = UDim2.new(0.5, -hint.TextBounds.X / 2 - 6, 0.5, 0)
		end
		hint:GetPropertyChangedSignal("TextBounds"):Connect(placeHintIcon)
		hint:GetPropertyChangedSignal("Text"):Connect(placeHintIcon)
		placeHintIcon()
	end

	local signalInfo = UIKit.label({
		Name = "SignalInfo",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -240),
		Size = UDim2.fromOffset(460, 28),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 18,
		TextColor3 = Color3.fromRGB(215, 200, 240), -- pale violet (was cyan, off palette)
		TextStrokeTransparency = 0.4,
		Visible = false,
		Parent = screen,
	})
	UIKit.scaler(signalInfo)
	-- Steps aside while a seal's results are up (HuntRolls sets "SealMoment").
	local signalWanted = false
	local function refreshSignalInfo()
		signalInfo.Visible = signalWanted and screen:GetAttribute("SealMoment") ~= true
	end
	screen:GetAttributeChangedSignal("SealMoment"):Connect(refreshSignalInfo)

	-- Hunt Streak readout (top center while a streak is going): the multiplier and the time left
	-- before it ends.
	local streakBox = UIKit.create("Frame", {
		Name = "HuntStreak",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 64),
		Size = UDim2.fromOffset(240, 58),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = screen,
	})
	UIKit.scaler(streakBox)
	local streakLabel = UIKit.label({
		Name = "Value",
		Size = UDim2.new(1, 0, 0, 36),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 30,
		TextColor3 = colors.Gold,
		TextStrokeTransparency = 0.2,
		Parent = streakBox,
	})
	local streakIcon = Icons.image(streakLabel, "Streak", 34)
	if streakIcon then
		streakIcon.AnchorPoint = Vector2.new(1, 0.5)
		local function placeIcon()
			streakIcon.Position = UDim2.new(0.5, -streakLabel.TextBounds.X / 2 - 4, 0.5, -1)
		end
		streakLabel:GetPropertyChangedSignal("TextBounds"):Connect(placeIcon)
		placeIcon()
	end
	local streakTrack = UIKit.create("Frame", {
		Name = "Timer",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 40),
		Size = UDim2.new(0.8, 0, 0, 8),
		BackgroundColor3 = colors.Track,
		Parent = streakBox,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local streakFill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.Gold,
		Parent = streakTrack,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local player = Players.LocalPlayer
	local shownStreak = 1
	local function refreshStreak()
		local value = player:GetAttribute("HuntStreak")
		local active = type(value) == "number" and value > 1
		streakBox.Visible = active
		if not active then
			shownStreak = 1
			return
		end
		streakLabel.Text = `STREAK x{Format.multiplier(value)}`
		if value > shownStreak then
			Motion.punch(streakLabel, 1.6)
			Sounds.Play("StreakUp", nil, 0.9 + (value - 1) * 0.3)
		end
		shownStreak = value
	end
	player:GetAttributeChangedSignal("HuntStreak"):Connect(refreshStreak)
	refreshStreak()
	RunService.Heartbeat:Connect(function()
		if not streakBox.Visible then
			return
		end
		local endsAt = player:GetAttribute("HuntStreakEndsAt")
		local idle = player:GetAttribute("HuntStreakIdle")
		if type(endsAt) == "number" and type(idle) == "number" and idle > 0 then
			local left = math.clamp((endsAt - workspace:GetServerTimeNow()) / idle, 0, 1)
			streakFill.Size = UDim2.fromScale(left, 1)
			streakFill.BackgroundColor3 = if left < 0.25 then Color3.fromRGB(255, 110, 90) else colors.Gold
		else
			streakFill.BackgroundColor3 = colors.SubText
		end
	end)

	local hintToken = 0
	local sightOn = false

	-- Lightning Luck card (Dec 14, Denis: the old one was "too much text" and "a yellow circle"):
	-- a bolt on spinning rays, the luck in big type and a live countdown. Tap to close.
	-- The holder takes the screen scaler and the card its own "Juice" scale (one UIScale each).
	local boltHolder = UIKit.create("Frame", {
		Name = "LightningCard",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(460, 440),
		Visible = false,
		ZIndex = 20,
		Parent = screen,
	})
	UIKit.scaler(boltHolder)
	local bolt = UIKit.create("TextButton", {
		Name = "Card",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = boltHolder,
	}, { UIKit.create("UIScale", { Name = "Juice" }) })
	local CENTER = UDim2.fromOffset(230, 200)
	-- A dark disc so the bolt reads on any background, then the glow and the rays.
	UIKit.create("Frame", {
		Name = "Backing",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = CENTER,
		Size = UDim2.fromOffset(300, 300),
		BackgroundColor3 = UIKit.Ink,
		BackgroundTransparency = 0.25,
		ZIndex = 20,
		Parent = bolt,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.75, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
		UIKit.stroke(LIGHTNING_COLOR, 3, 0.2),
	})
	local boltBack = UIKit.rarityGlow(bolt, LIGHTNING_COLOR, 240)
	boltBack.Position = CENTER
	boltBack.ZIndex = 21
	local rays = UIKit.create("ImageLabel", {
		Name = "Rays",
		Image = UIKit.Images.Rays,
		ImageColor3 = LIGHTNING_COLOR,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = CENTER,
		Size = UDim2.fromOffset(440, 440),
		ZIndex = 21,
		Parent = bolt,
	})
	local raysSpin = TweenService:Create(
		rays,
		TweenInfo.new(8, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
		{ Rotation = 360 }
	)
	local boltIcon = Icons.image(bolt, "Lightning", 200)
	if boltIcon then
		boltIcon.AnchorPoint = Vector2.new(0.5, 0.5)
		boltIcon.Position = CENTER
		boltIcon.ZIndex = 22
		UIKit.create("UIScale", { Name = "Pulse", Parent = boltIcon })
	end
	local boltTitle = UIKit.inkLabel({
		Name = "Title",
		Text = "LIGHTNING LUCK!",
		TextSize = 44,
		TextColor3 = LIGHTNING_COLOR,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.new(1, 0, 0, 50),
		ZIndex = 23,
		Parent = bolt,
	})
	boltTitle.Rotation = -3
	local boltValue = UIKit.inkLabel({
		Name = "Luck",
		Text = "x2 LUCK",
		TextSize = 64,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 300),
		Size = UDim2.new(1, 0, 0, 70),
		ZIndex = 23,
		Parent = bolt,
	})
	local timerPill = UIKit.create("Frame", {
		Name = "Timer",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(230, 372),
		Size = UDim2.fromOffset(120, 40),
		BackgroundColor3 = UIKit.Ink,
		BackgroundTransparency = 0.15,
		ZIndex = 23,
		Parent = bolt,
	}, { UIKit.corner(20), UIKit.stroke(LIGHTNING_COLOR, 2.5) })
	local timerText = UIKit.inkLabel({
		Name = "Left",
		Text = "0:00",
		TextSize = 28,
		TextColor3 = LIGHTNING_COLOR,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 24,
		Parent = timerPill,
	})
	UIKit.inkLabel({
		Name = "Close",
		Text = "Tap to close",
		TextSize = 15,
		TextColor3 = colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 18),
		ZIndex = 23,
		Parent = bolt,
	})
	local boltToken = 0
	local boltEnds = 0
	local onBoltClosed: (() -> ())? = nil
	local function closeBolt()
		boltToken += 1
		boltHolder.Visible = false
		raysSpin:Pause()
		local callback = onBoltClosed
		onBoltClosed = nil
		if callback then
			callback()
		end
	end
	bolt.Activated:Connect(closeBolt)
	RunService.RenderStepped:Connect(function()
		if not boltHolder.Visible then
			return
		end
		local left = math.ceil(math.max(0, boltEnds - os.clock()))
		timerText.Text = string.format("%d:%02d", left // 60, left % 60)
		local pulse = boltIcon and boltIcon:FindFirstChild("Pulse") :: UIScale?
		if pulse then
			pulse.Scale = 1 + 0.06 * math.sin(os.clock() * 5)
		end
	end)

	local hud = {}

	local function showSlot(slot: Frame, button: GuiObject, visible: boolean)
		if visible and not slot.Visible then
			Motion.pop(button, 0, 0.4)
		end
		slot.Visible = visible
	end

	function hud.SetSightMode(on: boolean)
		if on ~= sightOn then
			Motion.punch(sightButton, 1.5)
		end
		sightOn = on
		UIKit.skinButton(sightButton, if on then "Primary" else "Dark")
		sightButton.Text = (if on then "Leave Sight" else "Spirit Sight") .. keyHint("F")
		showSlot(pulseSlot, pulseButton, on)
		bottom.Visible = on
		signalWanted = on
		refreshSignalInfo()
		if not on then
			bindSlot.Visible = false
		end
	end

	function hud.SetBindAvailable(available: boolean)
		showSlot(bindSlot, bindButton, sightOn and available)
	end

	local pulseReady = true
	function hud.SetPulseCooldown(remaining: number)
		local ready = remaining <= 0
		pulseButton.Text = if ready then "Pulse" .. keyHint("Q") else `Pulse ({math.ceil(remaining)})`
		if ready == pulseReady then
			return
		end
		pulseReady = ready
		Motion.setDisabled(pulseButton, not ready)
		pulseButton.TextTransparency = if ready then 0 else 0.45
		if ready and pulseSlot.Visible then
			Motion.shine(pulseButton, 0.5)
		end
	end

	local bindFull = false
	function hud.SetProgress(progress: number?)
		track.Visible = progress ~= nil
		local full = progress ~= nil and progress >= 1
		if progress then
			fill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
		end
		if full and not bindFull then
			Motion.flash(track, colors.Gold, 0.2)
		end
		bindFull = full
	end

	function hud.SetSignalInfo(text: string)
		signalInfo.Text = text
	end

	function hud.ShowHint(text: string, seconds: number?)
		hintToken += 1
		local token = hintToken
		hint.Text = text
		if seconds then
			task.delay(seconds, function()
				if hintToken == token then
					hint.Text = ""
				end
			end)
		end
	end

	-- A lightning-struck capture: nothing was rolled, the reward is Lightning Luck.
	function hud.ShowLightning(factor: number, seconds: number, onClosed: () -> ())
		-- A card still up from an earlier strike closes first, releasing its own callback.
		closeBolt()
		boltValue.Text = `x{Format.multiplier(factor)} LUCK`
		boltEnds = os.clock() + seconds
		onBoltClosed = onClosed
		boltToken += 1
		local token = boltToken
		boltHolder.Visible = true
		raysSpin:Play()
		Motion.pop(bolt, 0, 0.4)
		Motion.punch(boltValue, 1.4)
		task.delay(Config.Hunt.SummarySeconds, function()
			if boltToken == token and boltHolder.Visible then
				closeBolt()
			end
		end)
	end

	return hud :: Hud
end

return HuntHUD
