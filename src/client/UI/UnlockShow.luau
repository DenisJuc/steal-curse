-- The big moment after a purchase (Dec 30, Denis: "make animations for when they buy it and auto-close
-- shop for a smooth transition"): the menu closes, the world dims, and what you got slams down in the
-- middle of the screen on a turning sunburst, with a flash, a ring, stars and its name. One at a time.
--   UnlockShow.Play        a pass, potions, a server-wide buy or a Fortune Slip from a gift. It leaves by
--                          itself (a tap leaves sooner), potions fly into the Backpack; a show with
--                          Choices waits for one of its buttons.
--   UnlockShow.OpenChest   the Starter Pack: the shut chest lands, shakes, and bursts open. Returns at
--                          the burst's end, when RevealController puts the relic's card up.
--   UnlockShow.BurnSlip    a Fortune Slip being used: it lands, glows, and burns up in its rarity's
--                          colour. Returns at the burst, when its roll starts.
-- Finds and reward pops wait while a show is up (RevealController, RewardPop: IsPlaying).
-- Phones on Auto effects get the same show with fewer stars; Low effects gets it without motion.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local IconAssets = require(script.Parent.IconAssets)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)
local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)

local UnlockShow = {}

export type Picture = { Icon: string, Count: string? }
export type Choice = { Text: string, Kind: string, Run: (() -> ())? }
export type Show = {
	-- IconAssets.Color keys, side by side.
	Pictures: { Picture },
	Ribbon: string,
	Title: string,
	Text: string?,
	Color: Color3,
	-- Where the pictures fly at the end: into the Backpack button, else up and away.
	ToBackpack: boolean?,
	-- Waited for before it opens (Roblox's purchase window closing).
	Ready: (() -> boolean)?,
	Choices: { Choice }?,
}

-- Everything sits on a stage this big, scaled to the screen.
local STAGE = Vector2.new(940, 620)
local PICTURE_Y = 236
local SOLO, SHARED = 270, 178
local ZINDEX = 70
local VEIL = 0.22
local SECONDS = 2.6
-- A tap meant for the last button of the menu doesn't skip the show.
local TAP_GUARD = 0.55
-- Nor does one press its buttons, from this long after they come up.
local CHOICE_GUARD = 0.4
-- Nobody there: a show with buttons picks its last one (Keep) after this long.
local CHOICE_SECONDS = 25
local FALL = 0.24
-- Art that only a show uses, loaded this long after joining so it is there when it lands.
local PRELOAD = { "ChestShut", "ChestOpen", "SlipRare", "SlipEpic", "SlipLegendary", "SlipMythic" }
local PRELOAD_AFTER = 10
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 214, 92)
local RIBBON = Color3.fromRGB(255, 232, 64)

type Stage = {
	Veil: TextButton,
	Frame: Frame,
	Rays: ImageLabel,
	Glow: ImageLabel,
	-- Set by a tap (after the guard).
	Tapped: boolean,
	Spin: RBXScriptConnection,
	-- Per second.
	Turn: number,
}

local screen: ScreenGui? = nil
local function never(): boolean
	return false
end
-- A find's card, a slip's roll or a reward pop has the screen: shows wait for it.
local screenTaken: () -> boolean = never
-- A reward pop is flying: all the Starter Pack's chest waits for, since its own card waits for it.
local popUp: () -> boolean = never
type Job = { Run: () -> (), Wait: () -> boolean }
local queue: { Job } = {}
-- The buttons of the show on the screen, the last one (Keep) first in line for a controller.
local buttons: { GuiButton } = {}
local GAMEPADS: { [Enum.UserInputType]: boolean } = {
	[Enum.UserInputType.Gamepad1] = true,
	[Enum.UserInputType.Gamepad2] = true,
	[Enum.UserInputType.Gamepad3] = true,
	[Enum.UserInputType.Gamepad4] = true,
}
-- The loop that plays the queue is alive.
local busy = false
-- A job is playing right now.
local running = false

local function calm(): boolean
	return Settings.Get("Effects") == "Low"
end

local function tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local made = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	made:Play()
	return made
end

local function scaleOf(gui: GuiObject): UIScale
	return gui:FindFirstChildOfClass("UIScale") or UIKit.create("UIScale", { Name = "Juice", Parent = gui })
end

-- A picture somewhere on the screen: its middle and side in pixels, and its tilt.
export type Place = { At: Vector2, Side: number, Turn: number }

local function image(stage: Stage, key: string, size: number, x: number, y: number, z: number): ImageLabel
	return UIKit.create("ImageLabel", {
		Name = key,
		Image = IconAssets.Color[key] or "",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		ZIndex = z,
		Parent = stage.Frame,
	}, { UIKit.create("UIScale", { Name = "Juice" }) })
end

-- The dimmed screen with an empty stage, sunburst and glow in `color`.
local function open(color: Color3): Stage?
	local root = screen
	if not root then
		return nil
	end
	local veil = UIKit.create("TextButton", {
		Name = "UnlockShow",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		Active = true,
		BackgroundColor3 = UIKit.Bright.BodyLow:Lerp(Color3.new(0, 0, 0), 0.45),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = ZINDEX,
		-- A controller can't walk out of the show into the menus under it.
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
		Parent = root,
	})
	UIKit.coverWindow(veil)
	local frame = UIKit.create("Frame", {
		Name = "Stage",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(STAGE.X, STAGE.Y),
		Parent = veil,
	}, { UIKit.create("UIScale", { Name = "Fit" }) })
	local function fit()
		local fitScale = frame:FindFirstChild("Fit") :: UIScale?
		if fitScale then
			fitScale.Scale = math.clamp(math.min(veil.AbsoluteSize.X / (STAGE.X + 40), veil.AbsoluteSize.Y / (STAGE.Y + 20)), 0.3, 1.35)
		end
	end
	veil:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local rays = UIKit.create("ImageLabel", {
		Name = "Rays",
		Image = UIKit.Images.Rays,
		ImageColor3 = color:Lerp(WHITE, 0.35),
		ImageTransparency = 1,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(STAGE.X / 2, PICTURE_Y),
		Size = UDim2.fromOffset(760, 760),
		ZIndex = 1,
		Parent = frame,
	}, { UIKit.create("UIScale", { Name = "Juice", Scale = if calm() then 1 else 0.3 }) })
	local glow = UIKit.create("ImageLabel", {
		Name = "Glow",
		Image = UIKit.Images.Rays,
		ImageColor3 = color,
		ImageTransparency = 1,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(STAGE.X / 2, PICTURE_Y),
		Size = UDim2.fromOffset(520, 520),
		ZIndex = 1,
		Parent = frame,
	}, { UIKit.create("UIScale", { Name = "Juice" }) })
	local stage: Stage
	local turning = not calm()
	stage = {
		Veil = veil,
		Frame = frame,
		Rays = rays,
		Glow = glow,
		Tapped = false,
		Turn = 26,
		Spin = RunService.RenderStepped:Connect(function(dt)
			if turning then
				rays.Rotation = (rays.Rotation + dt * stage.Turn) % 360
				glow.Rotation = (glow.Rotation - dt * stage.Turn * 1.7) % 360
			end
		end),
	}
	veil.Destroying:Connect(function()
		stage.Spin:Disconnect()
	end)
	local openedAt = os.clock()
	local function tap()
		if os.clock() - openedAt > TAP_GUARD then
			stage.Tapped = true
		end
	end
	veil.Activated:Connect(tap)
	local pad = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Return then
			tap()
		end
	end)
	veil.Destroying:Connect(function()
		pad:Disconnect()
	end)
	tween(veil, 0.2, { BackgroundTransparency = VEIL })
	return stage
end

-- Waits, or less if the player taps. True = waited it all.
local function hold(stage: Stage, seconds: number): boolean
	local stopAt = os.clock() + seconds
	while os.clock() < stopAt do
		if stage.Tapped or not stage.Veil.Parent then
			return false
		end
		task.wait()
	end
	return true
end

local function showRays(stage: Stage)
	tween(stage.Rays, 0.3, { ImageTransparency = 0.35 })
	tween(stage.Glow, 0.3, { ImageTransparency = 0.45 })
	tween(scaleOf(stage.Rays), 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- A ring of light opening from (x, y).
local function ring(stage: Stage, x: number, y: number, color: Color3, reach: number, thickness: number)
	local circle = UIKit.create("Frame", {
		Name = "Ring",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(90, 90),
		ZIndex = 2,
		Parent = stage.Frame,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIStroke", { Color = color, Thickness = thickness }),
	})
	tween(circle, 0.5, { Size = UDim2.fromOffset(reach, reach) }, Enum.EasingStyle.Quint)
	local fade = tween(circle:FindFirstChildOfClass("UIStroke") :: UIStroke, 0.5, { Transparency = 1, Thickness = 1 })
	fade.Completed:Once(function()
		circle:Destroy()
	end)
end

-- Stars flying out from (x, y), falling a little on the way.
local function stars(stage: Stage, x: number, y: number, count: number, reach: number, colors: { Color3 })
	if Settings.LowEffects() then
		count = math.ceil(count * 0.5)
	end
	for index = 1, count do
		local angle = (index + math.random() * 0.8) / count * math.pi * 2
		local far = reach * (0.45 + math.random() * 0.65)
		local size = 22 + math.random() * 26
		local star = UIKit.create("ImageLabel", {
			Name = "Star",
			Image = UIKit.Images.Star,
			ImageColor3 = colors[(index - 1) % #colors + 1],
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(size, size),
			Rotation = math.random(0, 70),
			ZIndex = 6,
			Parent = stage.Frame,
		})
		local seconds = 0.6 + math.random() * 0.4
		tween(star, seconds, {
			Position = UDim2.fromOffset(x + math.cos(angle) * far, y + math.sin(angle) * far + 40),
			Rotation = star.Rotation + 220,
			Size = UDim2.fromOffset(size * 0.45, size * 0.45),
		}, Enum.EasingStyle.Quint)
		local fade = tween(star, seconds, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		fade.Completed:Once(function()
			star:Destroy()
		end)
	end
end

-- A soft flash over the whole screen (never more than about a third covered).
local function flash(stage: Stage, color: Color3, from: number)
	local light = UIKit.create("Frame", {
		Name = "Light",
		BackgroundColor3 = color,
		BackgroundTransparency = from,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 8,
		Parent = stage.Veil,
	})
	tween(light, 0.4, { BackgroundTransparency = 1 }).Completed:Once(function()
		light:Destroy()
	end)
end

-- `picture` comes down from above and hits its place.
local function slam(stage: Stage, picture: ImageLabel, color: Color3, big: boolean, pitch: number)
	local place = picture.Position
	local scale = scaleOf(picture)
	if calm() then
		picture.ImageTransparency = 1
		tween(picture, 0.25, { ImageTransparency = 0 })
		Sounds.Play("Upgrade", nil, pitch)
		return
	end
	picture.Position = place - UDim2.fromOffset(0, 330)
	picture.ImageTransparency = 0.4
	scale.Scale = 1.9
	tween(picture, FALL * 0.6, { ImageTransparency = 0 })
	tween(picture, FALL, { Position = place }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(scale, FALL, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Once(function()
		if not picture.Parent then
			return
		end
		Motion.punch(picture, if big then 5 else 6)
		Motion.shake(picture, 90)
		ring(stage, place.X.Offset, place.Y.Offset, color:Lerp(WHITE, 0.4), if big then 620 else 340, if big then 16 else 9)
		stars(stage, place.X.Offset, place.Y.Offset, if big then 22 else 9, if big then 360 else 170, { GOLD, WHITE, color:Lerp(WHITE, 0.25) })
		if big then
			flash(stage, color:Lerp(WHITE, 0.5), 0.7)
		end
		Sounds.Play("Upgrade", nil, pitch)
	end)
end

local function words(stage: Stage, show: Show)
	local ribbon = UIKit.inkLabel({
		Name = "Ribbon",
		Text = show.Ribbon,
		TextSize = 40,
		TextColor3 = RIBBON,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(STAGE.X / 2, 50),
		Size = UDim2.fromOffset(STAGE.X, 46),
		Rotation = -3,
		ZIndex = 7,
		Parent = stage.Frame,
	}, 5)
	local title = UIKit.inkLabel({
		Name = "Title",
		Text = show.Title,
		TextSize = 66,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(STAGE.X / 2, 436),
		Size = UDim2.fromOffset(STAGE.X - 60, 74),
		ZIndex = 7,
		Parent = stage.Frame,
	}, 6)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 66, Parent = title })
	local list = { ribbon, title }
	if show.Text then
		table.insert(list, UIKit.inkLabel({
			Name = "Text",
			Text = show.Text,
			TextSize = 30,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(STAGE.X / 2, 500),
			Size = UDim2.fromOffset(STAGE.X - 120, 44),
			ZIndex = 7,
			Parent = stage.Frame,
		}, 4))
	end
	if not calm() then
		for index, label in list do
			Motion.pop(label, (index - 1) * 0.08, 0)
		end
	end
end

-- The centre of the Backpack button in the ScreenGui, if it is on screen.
function UnlockShow.BackpackPoint(root: GuiBase2d): Vector2?
	local gui = if root:IsA("ScreenGui") then root else root:FindFirstAncestorOfClass("ScreenGui")
	local button = gui and gui:FindFirstChild("BackpackButton", true)
	if not button or not button:IsA("GuiObject") or button.AbsoluteSize.X <= 0 then
		return nil
	end
	local node: Instance? = button
	while node and node ~= gui do
		if node:IsA("GuiObject") and not node.Visible then
			return nil
		end
		node = node.Parent
	end
	return button.AbsolutePosition + button.AbsoluteSize / 2 - root.AbsolutePosition
end

-- The words, buttons, rays and dim fade; the pictures are left to the caller.
local function close(stage: Stage, seconds: number)
	for _, child in stage.Frame:GetChildren() do
		if child:IsA("TextLabel") then
			tween(child, seconds, { TextTransparency = 1 })
			local ink = child:FindFirstChildOfClass("UIStroke")
			if ink then
				tween(ink, seconds, { Transparency = 1 })
			end
		elseif child:IsA("TextButton") then
			child.Visible = false
		elseif child == stage.Rays or child == stage.Glow then
			tween(child, seconds, { ImageTransparency = 1 })
		end
	end
	tween(stage.Veil, seconds, { BackgroundTransparency = 1 })
	stage.Veil.Active = false
end

local function nextReady(): number?
	for index, job in queue do
		if not job.Wait() then
			return index
		end
	end
	return nil
end

-- Jobs play one at a time, in order, but one that has to wait (a slip's roll, Roblox's purchase window)
-- lets those behind it go first. `first`: ahead of the shows already in line.
local function run(job: () -> (), wait: (() -> boolean)?, first: boolean?)
	table.insert(queue, if first then 1 else #queue + 1, { Run = job, Wait = wait or function()
		return screenTaken()
	end })
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		while #queue > 0 do
			local index = nextReady()
			if not index then
				task.wait(0.1)
				continue
			end
			local nextJob = table.remove(queue, index) :: Job
			running = true
			local ok, problem = pcall(nextJob.Run)
			running = false
			if not ok then
				warn("[UnlockShow]", problem)
				-- Never leave the screen dimmed.
				for _, child in if screen then screen:GetChildren() else {} do
					if child.Name == "UnlockShow" then
						child:Destroy()
					end
				end
			end
		end
		busy = false
	end)
end

-- Runs `job` in turn and waits for `done` (called by the job; also when it fails).
local function runAndWait(job: (done: () -> ()) -> (), wait: (() -> boolean)?)
	-- The caller stands still for these two (a burned slip, the chest): ahead of any other show.
	local finished = false
	local function done()
		finished = true
	end
	run(function()
		local ok, problem = pcall(job, done)
		finished = true
		if not ok then
			error(problem, 0)
		end
	end, wait, true)
	while not finished do
		task.wait()
	end
end

-- A show is up or about to be. One that has to wait itself doesn't count, so whatever it waits for
-- (a slip's card) is never held up by it.
function UnlockShow.IsPlaying(): boolean
	return running or nextReady() ~= nil
end

-- A find's card, a slip's roll or a reward pop has the screen.
function UnlockShow.ScreenTaken(): boolean
	return screenTaken()
end

-- A reward pop is flying.
function UnlockShow.PopUp(): boolean
	return popUp()
end

-- A show is on the screen right now (its taps are not meant for what is under it).
function UnlockShow.IsUp(): boolean
	return screen ~= nil and screen:FindFirstChild("UnlockShow") ~= nil
end

-- The button a controller starts on: the last one, which spends nothing (nil: the show has none).
function UnlockShow.PadButton(): GuiButton?
	local button = buttons[#buttons]
	return if button and button.Parent then button else nil
end

local function play(show: Show)
	local stage = open(show.Color)
	if not stage then
		return
	end
	showRays(stage)
	local many = #show.Pictures
	local size = if many > 1 then SHARED else SOLO
	local gap = if many > 1 then size + 34 else 0
	local pictures: { ImageLabel } = {}
	for index, picture in show.Pictures do
		local x = STAGE.X / 2 + (index - (many + 1) / 2) * gap
		local label = image(stage, picture.Icon, size, x, PICTURE_Y, 4)
		table.insert(pictures, label)
		if picture.Count then
			UIKit.inkLabel({
				Name = "Count",
				Text = picture.Count,
				TextSize = 46,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, 6, 1, 8),
				Size = UDim2.fromOffset(120, 48),
				ZIndex = 5,
				Parent = label,
			}, 5)
		end
		slam(stage, label, show.Color, many == 1, 0.92 + index * 0.1)
		if many > 1 then
			hold(stage, 0.17)
		end
	end
	hold(stage, FALL)
	stage.Tapped = false
	words(stage, show)
	Sounds.Play("Shine", nil, 1.05)

	local picked: Choice? = nil
	local choices = show.Choices
	if choices then
		local guardUntil = os.clock() + CHOICE_GUARD
		table.clear(buttons)
		for index, choice in choices do
			local button = UIKit.chunkyButton({
				Name = `Choice{index}`,
				Text = choice.Text,
				TextSize = 34,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(STAGE.X / 2 + (index - (#choices + 1) / 2) * 300, 572),
				Size = UDim2.fromOffset(270, 74),
				Corner = 18,
				Parent = stage.Frame,
			}, choice.Kind, function()
				if os.clock() >= guardUntil then
					picked = picked or choice
				end
			end)
			button.ZIndex = 9
			table.insert(buttons, button)
			if not calm() then
				Motion.pop(button, 0.12 + index * 0.06, 0)
			end
		end
		if GAMEPADS[UserInputService:GetLastInputType()] then
			GuiService.SelectedObject = UnlockShow.PadButton()
		end
		local stopAt = os.clock() + CHOICE_SECONDS
		while not picked and os.clock() < stopAt and stage.Veil.Parent do
			task.wait()
		end
		picked = picked or choices[#choices]
		table.clear(buttons)
		GuiService.SelectedObject = nil
	else
		hold(stage, SECONDS)
	end

	-- The one that is about to be used goes straight on to its own show.
	local run2 = picked and picked.Run
	close(stage, if run2 then 0.12 else 0.3)
	if not run2 then
		local target = if show.ToBackpack then UnlockShow.BackpackPoint(stage.Veil) else nil
		for index, label in pictures do
			local goal = label.Position - UDim2.fromOffset(0, 120)
			if target then
				local fit = stage.Frame.AbsoluteSize.X / STAGE.X
				local at = (target + stage.Veil.AbsolutePosition - stage.Frame.AbsolutePosition) / math.max(fit, 0.01)
				goal = UDim2.fromOffset(at.X, at.Y)
			end
			local style, direction = Enum.EasingStyle.Quad, Enum.EasingDirection.In
			tween(label, 0.42, { Position = goal }, style, direction)
			tween(scaleOf(label), 0.42, { Scale = if target then 0.22 else 0.7 }, style, direction)
			if not target then
				tween(label, 0.42, { ImageTransparency = 1 })
			end
			local count = label:FindFirstChild("Count") :: TextLabel?
			if count then
				count.Visible = false
			end
			if index < #pictures then
				task.wait(0.07)
			end
		end
		task.wait(0.43)
		if target then
			Sounds.Play("Collect")
		end
	end
	stage.Veil:Destroy()
	if run2 then
		task.spawn(run2)
	end
end

-- Plays when the shows before it are done. A function is asked for the show when its turn comes (nil:
-- nothing to show any more).
function UnlockShow.Play(show: Show | (() -> Show?))
	local ready = if type(show) == "table" then show.Ready else nil
	run(function()
		local now: Show? = if type(show) == "function" then show() else show
		if now then
			play(now)
		end
	end, function()
		return screenTaken() or (ready ~= nil and not ready())
	end)
end

-- The Starter Pack's chest. Yields until it has burst open and the screen is clearing.
function UnlockShow.OpenChest(color: Color3)
	if calm() or not screen then
		return
	end
	runAndWait(function(done)
		local stage = open(color)
		if not stage then
			return
		end
		local x, y = STAGE.X / 2, 320
		stage.Rays.Position = UDim2.fromOffset(x, y)
		stage.Glow.Position = UDim2.fromOffset(x, y)
		stage.Rays.ImageTransparency = 0.8
		tween(scaleOf(stage.Rays), 0.4, { Scale = 0.8 })
		local chest = image(stage, "ChestShut", 380, x, y, 4)
		slam(stage, chest, color, true, 0.8)
		hold(stage, FALL + 0.3)
		stage.Tapped = false
		-- Three shakes, each harder and higher, with more light getting out.
		for step, turn in { 5, 8, 12 } do
			if stage.Tapped then
				break
			end
			Sounds.Play("ChainRattle", nil, 0.9 + step * 0.16)
			tween(stage.Glow, 0.2, { ImageTransparency = 0.75 - step * 0.17 })
			tween(scaleOf(stage.Glow), 0.2, { Scale = 0.7 + step * 0.22 })
			tween(scaleOf(chest), 0.1, { Scale = 1 + step * 0.045 })
			for swing = 1, 4 do
				tween(chest, 0.05, { Rotation = if swing == 4 then 0 elseif swing % 2 == 1 then turn else -turn })
				if not hold(stage, 0.055) then
					break
				end
			end
			hold(stage, 0.24 - step * 0.06)
		end
		-- The lid snaps open.
		chest.Rotation = 0
		chest.Image = IconAssets.Color.ChestOpen or chest.Image
		stage.Turn = 90
		flash(stage, Color3.fromRGB(255, 236, 170), 0.55)
		Sounds.Play("OfferingOpen")
		Sounds.PlayReveal("RevealLarge")
		tween(stage.Rays, 0.15, { ImageTransparency = 0.1 })
		tween(stage.Glow, 0.15, { ImageTransparency = 0.1 })
		tween(scaleOf(stage.Rays), 0.35, { Scale = 1.35 }, Enum.EasingStyle.Back)
		tween(scaleOf(stage.Glow), 0.35, { Scale = 1.7 }, Enum.EasingStyle.Back)
		scaleOf(chest).Scale = 1.32
		tween(scaleOf(chest), 0.45, { Scale = 1.08 }, Enum.EasingStyle.Back)
		ring(stage, x, y, Color3.fromRGB(255, 246, 200), 900, 22)
		task.delay(0.09, ring, stage, x, y, GOLD, 640, 14)
		stars(stage, x, y - 60, 34, 520, { GOLD, Color3.fromRGB(255, 172, 40), WHITE })
		stage.Tapped = false
		task.wait(0.35)
		hold(stage, 0.75)
		-- Into the chest: it rushes at you as the relic's card comes up behind it.
		tween(scaleOf(chest), 0.28, { Scale = 2.1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(chest, 0.28, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		close(stage, 0.28)
		done()
		task.wait(0.3)
		stage.Veil:Destroy()
	end, popUp)
end

-- A Fortune Slip burning up. Yields until the burst.
-- `from`: where the slip is on screen now (it takes off from there); without it, it rises from below.
function UnlockShow.BurnSlip(icon: string, color: Color3, from: Place?)
	if calm() or not screen then
		return
	end
	runAndWait(function(done)
		local stage = open(color)
		if not stage then
			return
		end
		local x, y = STAGE.X / 2, STAGE.Y / 2 - 20
		stage.Rays.Position = UDim2.fromOffset(x, y)
		stage.Glow.Position = UDim2.fromOffset(x, y)
		showRays(stage)
		local slip = image(stage, icon, 330, x, y, 4)
		local scale = scaleOf(slip)
		slip.Position = UDim2.fromOffset(x, y + 300)
		scale.Scale = 0.3
		local unit = stage.Frame.AbsoluteSize.X / STAGE.X
		if from and unit > 0 then
			local at = (from.At - stage.Frame.AbsolutePosition) / unit
			slip.Position = UDim2.fromOffset(at.X, at.Y)
			slip.Rotation = from.Turn
			scale.Scale = from.Side / unit / 330
		end
		Sounds.Play("Shine", nil, 0.9)
		tween(slip, 0.3, { Position = UDim2.fromOffset(x, y), Rotation = 0 }, Enum.EasingStyle.Back)
		tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		hold(stage, 0.42)
		-- It trembles faster and faster while the light behind it grows.
		tween(scaleOf(stage.Glow), 0.6, { Scale = 1.5 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(stage.Glow, 0.6, { ImageTransparency = 0.1 })
		tween(scale, 0.6, { Scale = 1.16 })
		stage.Turn = 70
		for step = 1, 9 do
			tween(slip, 0.05, { Rotation = (if step % 2 == 1 then 1 else -1) * (2 + step * 0.9) })
			Sounds.Play("ReelTick", nil, 1 + step * 0.07)
			if not hold(stage, 0.075 - step * 0.003) then
				break
			end
		end
		flash(stage, color:Lerp(WHITE, 0.45), 0.6)
		Sounds.Play("Seal", nil, 1.1)
		ring(stage, x, y, color:Lerp(WHITE, 0.4), 800, 18)
		stars(stage, x, y, 28, 460, { color:Lerp(WHITE, 0.25), GOLD, WHITE })
		tween(scale, 0.18, { Scale = 1.7 })
		tween(slip, 0.18, { ImageTransparency = 1 })
		close(stage, 0.22)
		done()
		task.wait(0.5)
		stage.Veil:Destroy()
	end)
end

-- isTaken: something else has the screen (a card, a slip's roll, a reward pop). isPopUp: a reward pop.
function UnlockShow.Start(gui: ScreenGui, isTaken: () -> boolean, isPopUp: () -> boolean)
	screen = gui
	screenTaken = isTaken
	popUp = isPopUp
	task.delay(PRELOAD_AFTER, function()
		local art = {}
		for _, key in PRELOAD do
			table.insert(art, UIKit.create("ImageLabel", { Image = IconAssets.Color[key] or "" }))
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, art)
		for _, label in art do
			label:Destroy()
		end
	end)
end

return UnlockShow
