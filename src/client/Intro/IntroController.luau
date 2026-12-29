-- First-minute intro hunt, client side (Config.Intro, IntroLayout, IntroService). For a brand new
-- player, right after the loading screen:
--   1. Wake up: black screen, eyelids blink open on the forest canopy, the camera rises behind you
--      and a glowing fox spirit streaks past and vanishes down the trail.
--   2. The chase: Pulse (Q / the big button) sends a ring out and shows where the spirit hides for a
--      few seconds (glow, light pillar, a beam from you to it). Getting close makes it bolt to its
--      next hiding spot. Twice.
--   3. The catch: cornered at the ruined shrine, Hold to Bind (E / hold the button). Paper seals
--      swirl round the struggling fox, fold into one stamped seal, and it bursts to show the Fox
--      Mask with its name card. The server grants the relic and sends you home, the camera lands on
--      it on your pedestal, and the normal tutorial starts.
-- The main HUD is hidden throughout; Skip intro is always on screen. It skips only this intro: the
-- home tutorial and the later spirit hunt tutorial still play, each with its own Skip (Dec 8
-- review: skipping here used to turn every tip off, so players never learned to collect CE).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local IntroLayout = require(ReplicatedStorage.Shared.IntroLayout)
local Sounds = require(script.Parent.Parent.Sounds)
local Settings = require(script.Parent.Parent.Settings)
local ChainRig = require(script.Parent.Parent.Effects.ChainRig)
local HuntFX = require(script.Parent.Parent.Effects.HuntFX)
local Ambience = require(script.Parent.Parent.Effects.Ambience)
local Icons = require(script.Parent.Parent.UI.Icons)
local Motion = require(script.Parent.Parent.UI.Motion)
local UIKit = require(script.Parent.Parent.UI.UIKit)

local IntroController = {}

local player = Players.LocalPlayer
local CFG = Config.Intro
-- Pale violet, the one spirit glow in docs/ART_STYLE.md (it was cyan, which the style rules out).
local SPIRIT_COLOR = Color3.fromRGB(190, 150, 240)
local GOLD = Color3.fromRGB(255, 205, 120)
local SPIRIT_LIFT = 3.2

local function tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

local function part(parent: Instance, props: { [string]: any }): Part
	local item = Instance.new("Part")
	item.Anchored = true
	item.CanCollide = false
	item.CanQuery = false
	item.CanTouch = false
	item.CastShadow = false
	item.TopSurface = Enum.SurfaceType.Smooth
	item.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(item :: any)[key] = value
	end
	item.Parent = parent
	return item
end

local function controls(): any?
	local ok, module = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript) :: any
	end)
	return if ok and module then module:GetControls() else nil
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The glade is only for the intro. Once it is over (done, skipped, or an old save) it is taken off
-- this client, so it can't be seen floating past the map edge (Dec 9, Denis). The server keeps it
-- for players still in their intro; streaming is off, so it never comes back here.
local function removeGlade()
	local glade = workspace:FindFirstChild("IntroGlade", true)
	if glade then
		glade.Parent = nil
	end
end

local function hideGlade()
	removeGlade()
	-- In case the glade replicates after the intro ended (GPT 6.2 review): look again a little later.
	task.delay(5, removeGlade)
	task.delay(20, removeGlade)
end

function IntroController.Start(screen: ScreenGui)
	task.spawn(function()
		-- Wait for the loading screen and the server's verdict. The loading screen itself waits for
		-- the verdict (up to a minute), so giving up early here would strand a new player whose save
		-- loaded slowly with no intro and no first relic (Dec 11 review: this was 15 s).
		while player:GetAttribute("LoadingDone") ~= true do
			task.wait(0.2)
		end
		local waited = 0
		while player:GetAttribute("IntroPending") == nil and waited < 60 do
			waited += task.wait(0.2)
		end
		if player:GetAttribute("IntroPending") ~= true then
			hideGlade()
			return
		end
		IntroController.Run(screen)
	end)
end

function IntroController.Run(screen: ScreenGui)
	local IntroEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("IntroEvent") :: RemoteEvent
	local camera = workspace.CurrentCamera
	local control = controls()
	local connections: { RBXScriptConnection } = {}
	local ended = false

	screen.Enabled = false
	if control then
		control:Disable()
	end
	-- The deep-forest night is very dark: a light grade and a soft moonlit glow around the player
	-- for the intro only.
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "IntroGrade"
	grade.Brightness = 0.08
	grade.Contrast = 0.12
	grade.Saturation = 0.1
	grade.TintColor = Color3.fromRGB(225, 235, 255)
	grade.Parent = game:GetService("Lighting")
	local glow: PointLight? = nil
	local function addGlow()
		local here = rootPart()
		if here and not glow then
			local newGlow = Instance.new("PointLight")
			newGlow.Name = "IntroGlow"
			newGlow.Color = Color3.fromRGB(170, 190, 255)
			newGlow.Range = 26
			newGlow.Brightness = 1.4
			newGlow.Shadows = false
			newGlow.Parent = here
			glow = newGlow
		end
	end

	-- UI ---------------------------------------------------------------------------------------
	local gui = Instance.new("ScreenGui")
	gui.Name = "IntroUI"
	gui.IgnoreGuiInset = true
	-- Buttons and text keep the phone's safe area, but the black layers may draw past it (BLEED).
	gui.ClipToDeviceSafeArea = false
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 60
	gui.Parent = player:WaitForChild("PlayerGui")

	local function frame(props: { [string]: any }): Frame
		local item = Instance.new("Frame")
		item.BorderSizePixel = 0
		for key, value in props do
			(item :: any)[key] = value
		end
		item.Parent = gui
		return item
	end
	local function text(props: { [string]: any }): TextLabel
		local item = Instance.new("TextLabel")
		item.BackgroundTransparency = 1
		item.Font = Enum.Font.FredokaOne
		item.TextColor3 = Color3.new(1, 1, 1)
		item.TextStrokeTransparency = 0.4
		for key, value in props do
			(item :: any)[key] = value
		end
		item.Parent = gui
		return item
	end

	-- The full-screen layers reach BLEED px past every edge (Dec 12, Denis on a phone: the sky showed
	-- at the sides). The ScreenGui keeps Roblox's safe area, so on a phone with a notch or rounded
	-- corners its "full screen" stops short of the sides; with ClipToDeviceSafeArea off, a frame
	-- that overhangs covers that strip while the buttons and text stay inside the safe area.
	local BLEED = 240
	local function fullScreen(scaleY: number, offsetY: number): UDim2
		return UDim2.new(1, BLEED * 2, scaleY, offsetY)
	end
	local black = frame({
		Position = UDim2.fromOffset(-BLEED, -BLEED),
		Size = fullScreen(1, BLEED * 2),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 5,
	})
	local lidTop = frame({
		Position = UDim2.fromOffset(-BLEED, -BLEED),
		Size = fullScreen(0.5, BLEED),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 4,
	})
	local lidBottom = frame({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, -BLEED, 1, BLEED),
		Size = fullScreen(0.5, BLEED),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 4,
	})
	local flash = frame({
		Position = UDim2.fromOffset(-BLEED, -BLEED),
		Size = fullScreen(1, BLEED * 2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		ZIndex = 6,
	})
	local subtitle = text({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.86),
		Size = UDim2.new(0.8, 0, 0, 40),
		TextSize = 28,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 7,
		Text = "",
	})
	local objective = text({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.new(0.8, 0, 0, 30),
		TextSize = 22,
		TextColor3 = GOLD,
		TextTransparency = 1,
		ZIndex = 3,
		Text = "",
	})
	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(1, 0)
	-- Below Roblox's top bar: at y = 20 it sat inside that strip, where taps may not reach it.
	skip.Position = UDim2.new(1, -20, 0, math.max(GuiService:GetGuiInset().Y, 58) + 12)
	skip.Size = UDim2.fromOffset(170, 44)
	skip.BackgroundColor3 = Color3.fromRGB(40, 30, 58)
	skip.BackgroundTransparency = 0.2
	skip.Font = Enum.Font.FredokaOne
	skip.Text = "Skip intro"
	skip.TextSize = 20
	skip.TextColor3 = Color3.new(1, 1, 1)
	skip.ZIndex = 8
	skip.Parent = gui
	Instance.new("UICorner", skip).CornerRadius = UDim.new(0, 10)

	UIKit.skinButton(skip, "Dark")
	-- The action button looks like Spirit Sight's own Pulse / Bind buttons (HuntHUD): a rounded
	-- bar with the icon on the left and the key in the text, "Dark" for Pulse, "Primary" for Bind.
	local keyboard = UserInputService.KeyboardEnabled
	local function actionText(mode: string): string
		local key = if keyboard then (if mode == "Bind" then " [E]" else " [Q]") else ""
		return (if mode == "Bind" then "Hold to Bind" else "Pulse") .. key
	end
	local ACTION_SIZES = { Pulse = Vector2.new(180, 46), Bind = Vector2.new(230, 64) }
	local action = UIKit.button({
		Name = "IntroAction",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -170),
		Size = UDim2.fromOffset(ACTION_SIZES.Pulse.X, ACTION_SIZES.Pulse.Y),
		Text = "",
		Visible = false,
		ZIndex = 3,
		Parent = gui,
	})
	UIKit.scaler(action)
	local actionCorner = action:FindFirstChildOfClass("UICorner")
	if actionCorner then
		actionCorner.CornerRadius = UDim.new(0, 12)
	end
	UIKit.skinButton(action, "Dark")
	local actionIcon = Instance.new("ImageLabel")
	actionIcon.BackgroundTransparency = 1
	actionIcon.AnchorPoint = Vector2.new(0, 0.5)
	actionIcon.Position = UDim2.new(0, 10, 0.5, 0)
	actionIcon.Size = UDim2.fromOffset(28, 28)
	actionIcon.ZIndex = 4
	actionIcon.Parent = action
	local function iconFor(key: string)
		local made = Icons.image(gui, key, 64)
		if made then
			actionIcon.Image = made.Image
			made:Destroy()
		end
	end
	iconFor("Pulse")
	local actionLabel = Instance.new("TextLabel")
	actionLabel.BackgroundTransparency = 1
	actionLabel.Position = UDim2.fromOffset(44, 0)
	actionLabel.Size = UDim2.new(1, -50, 1, 0)
	actionLabel.Font = UIKit.Font
	actionLabel.TextSize = 18
	actionLabel.TextColor3 = UIKit.Colors.Text
	actionLabel.Text = actionText("Pulse")
	actionLabel.ZIndex = 4
	actionLabel.Parent = action
	-- Fills left to right while holding to bind.
	local holdFill = Instance.new("Frame")
	holdFill.Size = UDim2.fromScale(0, 1)
	holdFill.BackgroundColor3 = GOLD
	holdFill.BackgroundTransparency = 0.45
	holdFill.BorderSizePixel = 0
	holdFill.ZIndex = 2
	holdFill.Parent = action
	Instance.new("UICorner", holdFill).CornerRadius = UDim.new(0, 12)

	local function say(line: string, seconds: number?)
		subtitle.Text = line
		tween(subtitle, 0.35, { TextTransparency = 0, TextStrokeTransparency = 0.4 })
		local token = line
		task.delay(seconds or 3, function()
			if subtitle.Text == token then
				tween(subtitle, 0.5, { TextTransparency = 1, TextStrokeTransparency = 1 })
			end
		end)
	end
	local function goal(line: string)
		objective.Text = line
		tween(objective, 0.4, { TextTransparency = 0 })
	end

	-- Cinematic touches: letterbox bars and an impact frame.
	-- Letterbox bars overhang the sides and their outer edge the same way (BLEED above).
	-- The bleed part never moves: only the scale animates, so the bars grow into view from the first
	-- frame and the lids open exactly as far as before (Dec 12 review).
	local barTop = frame({ Position = UDim2.fromOffset(-BLEED, -BLEED), Size = fullScreen(0, BLEED), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 3 })
	local barBottom = frame({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, -BLEED, 1, BLEED),
		Size = fullScreen(0, BLEED),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 3,
	})
	local function bars(on: boolean)
		local h = if on then 0.11 else 0
		local size = fullScreen(h, BLEED)
		tween(barTop, 0.45, { Size = size }, Enum.EasingStyle.Quart)
		tween(barBottom, 0.45, { Size = size }, Enum.EasingStyle.Quart)
	end
	local function impactFrame()
		-- One black-and-white, high-contrast frame: the classic anime hit.
		local hit = Instance.new("ColorCorrectionEffect")
		hit.Saturation = -1
		hit.Contrast = 1
		hit.Brightness = 0.25
		hit.Parent = game:GetService("Lighting")
		task.delay(0.1, function()
			hit:Destroy()
		end)
	end

	-- World ------------------------------------------------------------------------------------
	local folder = Instance.new("Folder")
	folder.Name = "IntroFX"
	folder.Parent = workspace

	local spirit = part(folder, {
		Name = "IntroSpirit",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.8, 1.8, 1.8),
		Material = Enum.Material.Neon,
		Color = SPIRIT_COLOR,
	})
	local halo = part(folder, {
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4, 4, 4),
		Material = Enum.Material.Neon,
		Color = SPIRIT_COLOR,
		Transparency = 0.8,
	})
	local light = Instance.new("PointLight")
	light.Color = SPIRIT_COLOR
	light.Range = 20
	light.Brightness = 3
	light.Parent = spirit
	local spiritAttach = Instance.new("Attachment")
	spiritAttach.Parent = spirit
	local wisps = Instance.new("ParticleEmitter")
	wisps.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	wisps.Color = ColorSequence.new(SPIRIT_COLOR)
	wisps.LightEmission = 1
	wisps.Size = NumberSequence.new(0.6, 0)
	wisps.Lifetime = NumberRange.new(0.6, 1.2)
	wisps.Rate = 30
	wisps.Speed = NumberRange.new(1, 3)
	wisps.SpreadAngle = Vector2.new(180, 180)
	wisps.Parent = spiritAttach
	local trailA, trailB = Instance.new("Attachment"), Instance.new("Attachment")
	trailA.Position, trailB.Position = Vector3.new(0, 0.7, 0), Vector3.new(0, -0.7, 0)
	trailA.Parent, trailB.Parent = spirit, spirit
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = trailA, trailB
	trail.Color = ColorSequence.new(SPIRIT_COLOR)
	trail.LightEmission = 1
	trail.Lifetime = 0.6
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = spirit

	-- The fox itself (HuntModels.IntroFox, Tripo, Dec 4) rides the spirit when the import is there:
	-- the ball turns into an invisible anchor and the halo, light, wisps and trail stay on it. Without
	-- the import the glowing ball is the spirit, as before.
	local FOX_SIZE = 3.4
	local fox: Model? = nil
	local foxParts: { BasePart } = {}
	local foxCentre = CFrame.identity -- pivot sits at the feet; this centres the body on the spirit
	do
		local models = ReplicatedStorage:FindFirstChild("HuntModels")
		local template = models and models:FindFirstChild("IntroFox")
		if template and template:IsA("Model") then
			local clone = template:Clone()
			for _, item in clone:GetDescendants() do
				if item:IsA("BasePart") then
					item.Anchored = true
					item.CanCollide = false
					item.CanQuery = false
					item.CanTouch = false
					item.CastShadow = false
					item.Transparency = 1
					table.insert(foxParts, item)
				end
			end
			local _, size = clone:GetBoundingBox()
			clone:ScaleTo(clone:GetScale() * FOX_SIZE / math.max(size.X, size.Y, size.Z))
			local box = clone:GetBoundingBox()
			foxCentre = CFrame.new(-clone:GetPivot():PointToObjectSpace(box.Position))
			clone.Parent = folder
			fox = clone
		end
	end
	local function fadeFox(seconds: number)
		for _, item in foxParts do
			tween(item, seconds, { Transparency = 1 })
		end
	end

	local spiritPos = IntroLayout.world(Vector3.new(-14, SPIRIT_LIFT + 2, -10))
	local visible = 0
	local jitter = 0
	local struggle = 0 -- 0..1, the fox thrashing while it is bound
	local function setVisible(amount: number)
		visible = amount
		spirit.Transparency = if fox then 1 else 1 - amount
		for _, item in foxParts do
			item.Transparency = 1 - amount
		end
		-- With the fox inside it the halo is only a faint aura.
		halo.Transparency = 1 - amount * (if fox then 0.1 else 0.2)
		light.Enabled = amount > 0.05
		wisps.Enabled = amount > 0.05
		trail.Enabled = amount > 0.05
	end
	setVisible(0)
	local clock = 0
	-- The fox faces where it flies, and turns to watch the player while it hovers.
	local facing = Vector3.new(0, 0, -1)
	local lastPos = spiritPos
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt)
			clock += dt
			local bob = Vector3.new(0, math.sin(clock * 3) * 0.4, 0)
			local shake = if jitter > 0 then Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * jitter else Vector3.zero
			spirit.CFrame = CFrame.new(spiritPos + bob + shake)
			halo.CFrame = spirit.CFrame
			halo.Size = Vector3.one * (4 + math.sin(clock * 6) * 0.4)
			if fox then
				local step = (spiritPos - lastPos) * Vector3.new(1, 0, 1)
				lastPos = spiritPos
				local want: Vector3? = nil
				if step.Magnitude > 0.02 then
					want = step.Unit
				else
					local here = rootPart()
					local toPlayer = if here then (here.Position - spiritPos) * Vector3.new(1, 0, 1) else Vector3.zero
					if toPlayer.Magnitude > 0.1 then
						want = toPlayer.Unit
					end
				end
				if want then
					local blended = facing:Lerp(want, math.min(1, dt * 8))
					if blended.Magnitude > 0.01 then
						facing = blended.Unit
					end
				end
				-- Imports face -Z, which is what lookAt points at the target.
				local thrash = CFrame.Angles(math.sin(clock * 23) * 0.25 * struggle, 0, math.sin(clock * 17) * 0.35 * struggle)
				fox:PivotTo(CFrame.lookAt(spirit.Position, spirit.Position + facing) * thrash * foxCentre)
			end
		end)
	)

	local function flyTo(points: { Vector3 }, seconds: number)
		local done = false
		task.spawn(function()
			local each = seconds / #points
			for _, target in points do
				local from = spiritPos
				local t = 0
				while t < each do
					t += RunService.Heartbeat:Wait()
					local a = math.clamp(t / each, 0, 1)
					local eased = a * a * (3 - 2 * a)
					spiritPos = from:Lerp(target, eased) + Vector3.new(0, math.sin(a * math.pi) * 3, 0)
				end
				spiritPos = target
			end
			done = true
		end)
		return function()
			return done
		end
	end
	local function lifted(point: Vector3): Vector3
		return IntroLayout.world(point + Vector3.new(0, SPIRIT_LIFT, 0))
	end

	-- Your own hair and hat fill the first-person wake-up shot of the sky, so the character is
	-- hidden from you until the camera rises behind it.
	local function hideSelf(hidden: boolean)
		local character = player.Character
		if not character then
			return
		end
		for _, item in character:GetDescendants() do
			if item:IsA("BasePart") or item:IsA("Decal") then
				item.LocalTransparencyModifier = if hidden then 1 else 0
			end
		end
	end

	-- Cleanup ----------------------------------------------------------------------------------
	local function cleanup()
		for _, connection in connections do
			connection:Disconnect()
		end
		hideSelf(false)
		folder:Destroy()
		grade:Destroy()
		-- Chains left over from a bind interrupted by Skip.
		local chains = workspace:FindFirstChild("BindChains")
		if chains then
			chains:Destroy()
		end
		local character = player.Character
		local hand = character and character:FindFirstChild("BindHand", true)
		if hand then
			hand:Destroy()
		end
		if glow then
			glow:Destroy()
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		screen.Enabled = true
		if control then
			control:Enable()
		end
		tween(black, 1, { BackgroundTransparency = 1 })
		for _, item in gui:GetDescendants() do
			if item:IsA("TextLabel") or item:IsA("TextButton") then
				item.Visible = false
			end
		end
		task.delay(1.1, function()
			gui:Destroy()
		end)
	end
	local function waitHome()
		local start = os.clock()
		while os.clock() - start < 4 do
			local root = rootPart()
			if root and (root.Position - IntroLayout.Origin.Position).Magnitude > 600 then
				break
			end
			task.wait(0.1)
		end
	end
	-- After the catch: open on the new relic sitting on your pedestal at home, so you see where
	-- it went, then hand the camera back.
	local function showPedestal()
		local map = workspace:FindFirstChild("Map")
		local plots = map and map:FindFirstChild("Plots")
		if not plots then
			return
		end
		local display: BasePart? = nil
		local start = os.clock()
		while not display and os.clock() - start < 2.5 do
			for _, plot in plots:GetChildren() do
				local pedestals = plot:GetAttribute("OwnerUserId") == player.UserId and plot:FindFirstChild("Pedestals")
				local found = pedestals and pedestals:FindFirstChild("RelicDisplay", true)
				if found and found:IsA("BasePart") then
					display = found
				end
			end
			if not display then
				task.wait(0.1)
			end
		end
		if not display then
			return
		end
		local root = rootPart()
		local away = if root then (root.Position - display.Position) * Vector3.new(1, 0, 1) else Vector3.zero
		away = if away.Magnitude > 0.5 then away.Unit else Vector3.new(1, 0, 0)
		local target = display.Position
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 60
		camera.CFrame = CFrame.lookAt(target + away * 15 + Vector3.new(0, 6, 0), target)
		tween(black, 0.6, { BackgroundTransparency = 1 })
		tween(camera, 2.6, { CFrame = CFrame.lookAt(target + away * 11 + Vector3.new(0, 4, 0), target) }, Enum.EasingStyle.Sine)
		say("Your first relic, on your pedestal. It earns coins while you hunt.", 2.6)
		task.wait(2.7)
	end
	-- The normal camera keeps the last shot's direction, and the wake-up shot looks at the sky: a
	-- player who skipped the intro early came home staring straight up (Dec 29).
	local function levelCamera()
		local root = rootPart()
		if not root then
			return
		end
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(root.Position - look * 12 + Vector3.new(0, 6, 0), root.Position + Vector3.new(0, 1.5, 0))
	end

	local function endIntro(how: string)
		if ended then
			return
		end
		ended = true
		tween(black, 0.5, { BackgroundTransparency = 0 })
		task.wait(0.55)
		IntroEvent:FireServer(how)
		waitHome()
		task.wait(0.3)
		if how == "Finish" then
			showPedestal()
		else
			levelCamera()
		end
		cleanup()
		hideGlade()
	end
	-- "Skip intro": ends the intro the same way as sealing the spirit (the Fox Mask is still granted);
	-- the tips that follow are left on.
	skip.Activated:Connect(function()
		task.spawn(endIntro, "Skip")
	end)

	-- 1. Wake up --------------------------------------------------------------------------------
	IntroEvent:FireServer("Start")
	local start = os.clock()
	repeat
		task.wait(0.1)
		local root = rootPart()
	until (root and (root.Position - IntroLayout.Origin.Position).Magnitude < 60) or os.clock() - start > 6 or ended
	if ended then
		return
	end
	local root = rootPart() :: BasePart
	addGlow()
	local head = root.Position + Vector3.new(0, 1.6, 0)
	local forward = IntroLayout.Origin.LookVector
	hideSelf(true)
	-- Hair and accessories can finish loading mid-shot: keep them hidden until the rise.
	local hiding = RunService.RenderStepped:Connect(function()
		hideSelf(true)
	end)
	table.insert(connections, hiding)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(head, head + forward * 4 + Vector3.new(0, 10, 0))
	bars(true)
	black.BackgroundTransparency = 1
	Sounds.Play("DistantWhisper")
	-- Two heavy blinks, then the eyes stay open.
	local function lids(open: number, seconds: number)
		local lid = fullScreen(0.5 * (1 - open), BLEED)
		tween(lidTop, seconds, { Size = lid }, Enum.EasingStyle.Sine)
		tween(lidBottom, seconds, { Size = lid }, Enum.EasingStyle.Sine)
		task.wait(seconds)
	end
	lids(0.25, 0.9)
	lids(0, 0.5)
	task.wait(0.3)
	lids(0.6, 0.8)
	lids(0.1, 0.4)
	say("...where am I?", 2.6)
	lids(1, 1.1)
	if ended then
		return
	end
	-- Rise behind the player.
	hiding:Disconnect()
	hideSelf(false)
	local behind = CFrame.lookAt(root.Position - forward * 11 + Vector3.new(0, 6, 0), root.Position + forward * 10 + Vector3.new(0, 2, 0))
	tween(camera, 2.4, { CFrame = behind }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	task.wait(2.5)
	if ended then
		return
	end
	-- The spirit streaks past.
	setVisible(1)
	spiritPos = lifted(Vector3.new(-16, 1, -12))
	Sounds.Play("SignalWhisper", spirit)
	Sounds.Play("BranchSnap")
	local arrived = flyTo({ lifted(Vector3.new(4, 1, -18)), lifted(Vector3.new(-2, 0, -30)), lifted(IntroLayout.Spots[1].At) }, 2.2)
	local followUntil = os.clock() + 2.4
	while os.clock() < followUntil and not ended do
		local eye = root.Position - forward * 11 + Vector3.new(0, 6, 0)
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, spiritPos), 0.12)
		RunService.RenderStepped:Wait()
	end
	repeat
		task.wait()
	until arrived() or ended
	tween(halo, 0.6, { Transparency = 1 })
	tween(spirit, 0.6, { Transparency = 1 })
	fadeFox(0.6)
	task.wait(0.6)
	setVisible(0)
	if ended then
		return
	end
	bars(false)
	say("A cursed spirit! It's getting away...", 3)
	camera.CameraType = Enum.CameraType.Custom
	if control then
		control:Enable()
	end
	goal(if keyboard then "Track the spirit: press Q to Pulse" else "Track the spirit: tap Pulse")
	action.Visible = true

	-- 2. The chase -------------------------------------------------------------------------------
	local stage = 1
	local fleeing = false
	local lastPulse = -math.huge
	local revealUntil = 0
	local binding = false
	local holdStart: number? = nil
	local lastHint = 0
	local rig: any = nil
	local beats = 0
	local beam: Beam? = nil
	local pillar: Part? = nil

	local function pulse()
		if ended or fleeing or binding or os.clock() - lastPulse < CFG.PulseCooldown then
			return
		end
		lastPulse = os.clock()
		local here = rootPart()
		if not here then
			return
		end
		-- The Spirit Sight pulse look (shockwave, shake, fog lift, burst) without its world side
		-- effects: the real pulse also pings every spirit and landmark on the main map.
		Sounds.Play("Pulse")
		HuntFX.shockwave(here.Position - Vector3.new(0, 2.8, 0), SPIRIT_COLOR, 120, 1)
		HuntFX.shake(0.25, 0.35)
		Ambience.Reveal()
		if not Settings.LowEffects() then
			HuntFX.burst(here.Position, SPIRIT_COLOR, 25, 14)
		end
		revealUntil = os.clock() + CFG.RevealSeconds
		Sounds.Play("SignalPing", spirit)
		if not pillar then
			pillar = part(folder, {
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(80, 2.2, 2.2),
				Material = Enum.Material.Neon,
				Color = SPIRIT_COLOR,
				Transparency = 1,
			})
		end
		if not beam then
			local fromAttach = Instance.new("Attachment")
			fromAttach.Name = "IntroBeamFrom"
			fromAttach.Parent = here
			local newBeam = Instance.new("Beam")
			newBeam.Attachment0, newBeam.Attachment1 = fromAttach, spiritAttach
			newBeam.Color = ColorSequence.new(SPIRIT_COLOR)
			newBeam.LightEmission = 1
			newBeam.Width0, newBeam.Width1 = 0.4, 1.2
			newBeam.FaceCamera = true
			newBeam.Segments = 20
			newBeam.CurveSize0 = 6
			newBeam.Parent = folder
			beam = newBeam
		end
		if stage == 1 then
			goal("Follow the light to the spirit")
		end
	end

	local function flee()
		fleeing = true
		local nextSpot = IntroLayout.Spots[stage + 1]
		setVisible(1)
		Sounds.Play("SignalWhisper", spirit)
		Sounds.Play("BranchSnap")
		say(if stage == 1 then "It saw you! Pulse again to find it." else "It's tiring... after it!", 3)
		local points = {}
		for _, point in nextSpot.Path do
			table.insert(points, lifted(point))
		end
		table.insert(points, lifted(nextSpot.At))
		local done = flyTo(points, 2.6)
		task.spawn(function()
			repeat
				task.wait()
			until done() or ended
			stage += 1
			fleeing = false
			revealUntil = 0
			if stage == #IntroLayout.Spots then
				goal("It's cornered at the shrine!")
				Sounds.Play("DistantHowl")
			else
				goal(if keyboard then "Press Q to Pulse and find it" else "Tap Pulse to find it")
			end
		end)
	end

	-- 3. The catch -------------------------------------------------------------------------------
	-- Paper seals swirl round the fox while the chains pull, fold into one seal that takes the red
	-- stamp, then burst to show the relic it became (Config.Intro.FirstSeal) above its name card.
	local PAPER = Color3.fromRGB(240, 226, 196)
	local INK = Color3.fromRGB(46, 34, 52)
	local INK_RED = Color3.fromRGB(200, 40, 40)
	local function ofuda(size: Vector3, glyph: string, color: Color3): (Part, { TextLabel })
		local slip = part(folder, { Size = size, Material = Enum.Material.SmoothPlastic, Color = PAPER })
		local labels: { TextLabel } = {}
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local surface = Instance.new("SurfaceGui")
			surface.Face = face
			surface.LightInfluence = 0.4
			surface.CanvasSize = Vector2.new(100, 180)
			surface.Parent = slip
			-- The paper colour lives on the face too: the forest's blue light turns the bare part
			-- an icy white.
			local sheet = Instance.new("Frame")
			sheet.BorderSizePixel = 0
			sheet.Size = UDim2.fromScale(1, 1)
			sheet.BackgroundColor3 = PAPER
			sheet.Parent = surface
			-- Thin red border, like the loading screen's seals.
			local border = Instance.new("Frame")
			border.BackgroundTransparency = 1
			border.Position = UDim2.fromOffset(8, 8)
			border.Size = UDim2.new(1, -16, 1, -16)
			border.ZIndex = 2
			border.Parent = surface
			local stroke = Instance.new("UIStroke")
			stroke.Color = INK_RED
			stroke.Thickness = 4
			stroke.Transparency = 0.2
			stroke.Parent = border
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(0.5, 0.5)
			label.Size = UDim2.fromScale(0.9, 0.55)
			label.Font = Enum.Font.GothamBlack
			label.Text = glyph
			label.TextScaled = true
			label.TextColor3 = color
			label.ZIndex = 3
			label.Parent = surface
			table.insert(labels, label)
		end
		return slip, labels
	end
	local function relicCard(id: string): CanvasGroup
		local relic = RelicConfig.ById[id]
		local card = Instance.new("CanvasGroup")
		card.AnchorPoint = Vector2.new(0.5, 0)
		card.Position = UDim2.new(0.5, 0, 0.7, 12)
		card.Size = UDim2.fromOffset(300, 92)
		-- The bright card of the roll reveal (Dec 9 UI overhaul): white, ink border, outlined title.
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.BackgroundTransparency = 0
		card.GroupTransparency = 1
		card.ZIndex = 7
		card.Parent = gui
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)
		local edge = Instance.new("UIStroke")
		edge.Color = UIKit.Ink
		edge.Thickness = 3
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		edge.Parent = card
		local function line(words: string, y: number, height: number, color: Color3)
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromOffset(0, y)
			label.Size = UDim2.new(1, 0, 0, height)
			label.Font = Enum.Font.FredokaOne
			label.Text = words
			label.TextScaled = true
			label.TextColor3 = color
			label.ZIndex = 8
			label.Parent = card
		end
		line("SEALED", 8, 16, SPIRIT_COLOR)
		line(if relic then relic.Name else "First relic", 26, 38, GOLD)
		line(`{if relic then relic.Tier else "Relic"} · goes to your shrine`, 66, 16, UIKit.Colors.SubText)
		return card
	end

	local function catch()
		binding = true
		action.Visible = false
		objective.Visible = false
		bars(true)
		if control then
			control:Disable()
		end
		local here = rootPart()
		camera.CameraType = Enum.CameraType.Scriptable
		local center = spiritPos
		Sounds.Play("ChainRattle", spirit)
		-- The blue moonlight on the player bleaches paper and mask to white up close: dim it.
		if glow then
			tween(glow, 0.8, { Brightness = 0.3 })
		end
		-- Eight paper seals fly in from the clearing and circle the fox, closing in as it struggles.
		local slips: { { Part: Part, Angle: number, Height: number } } = {}
		for k = 1, 8 do
			local slip = ofuda(Vector3.new(0.7, 1.3, 0.04), "符", INK)
			local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
			top.Position, bottom.Position = Vector3.new(0, 0.6, 0), Vector3.new(0, -0.6, 0)
			top.Parent, bottom.Parent = slip, slip
			local streak = Instance.new("Trail")
			streak.Attachment0, streak.Attachment1 = top, bottom
			streak.Color = ColorSequence.new(SPIRIT_COLOR)
			streak.LightEmission = 1
			streak.Lifetime = 0.25
			streak.Transparency = NumberSequence.new(0.4, 1)
			streak.Parent = slip
			table.insert(slips, { Part = slip, Angle = k / 8 * math.pi * 2, Height = if k % 2 == 0 then 0.7 else -0.7 })
		end
		local function placeSlips(t: number)
			local radius = if t < 0.6 then 14 - 10.8 * math.sin(t / 0.6 * math.pi / 2) else 3.2 - (t - 0.6) / 2.2 * 1.2
			for i, entry in slips do
				local a = entry.Angle + t * 2.4
				local at = center + Vector3.new(math.cos(a) * radius, entry.Height * math.cos(t * 3 + i), math.sin(a) * radius)
				entry.Part.CFrame = CFrame.lookAt(at, center) * CFrame.Angles(0, 0, math.rad(12))
			end
		end
		placeSlips(0)
		-- The camera circles in close, starting off to the side so you don't block the shot.
		local angle0 = math.atan2((here and here.Position.Z or center.Z + 10) - center.Z, (here and here.Position.X or center.X) - center.X) + 0.9
		local t = 0
		task.delay(0.5, function()
			Sounds.Play("ChainTighten", spirit)
			Sounds.Play("BindRiser")
		end)
		while t < 2.8 do
			local dt = RunService.RenderStepped:Wait()
			t += dt
			placeSlips(t)
			jitter = 0.15 + t * 0.12
			struggle = math.min(1, t / 0.8)
			if rig then
				ChainRig.Update(rig, CFG.BindSeconds + t, 1, 1, 0.5 + 0.5 * math.abs(math.sin(t * 9)))
				if math.floor(t * 2.5) ~= math.floor((t - dt) * 2.5) then
					ChainRig.Snap(rig)
				end
			end
			local a = angle0 + t * 0.6
			local radius = 13 - t * 1.5
			local eye = center + Vector3.new(math.cos(a) * radius, 3 - t * 0.5, math.sin(a) * radius)
			local shake = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * (t * 0.06)
			camera.CFrame = CFrame.lookAt(eye, center + shake)
			camera.FieldOfView = 70 - t * 5
		end
		-- The seals rush in and the fox shrinks away into them.
		Sounds.Play("SealSuck")
		struggle = 0
		jitter = 0
		for _, entry in slips do
			tween(entry.Part, 0.3, { CFrame = CFrame.new(center) * entry.Part.CFrame.Rotation, Size = Vector3.new(0.3, 0.55, 0.04) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
		tween(spirit, 0.3, { Size = Vector3.one * 0.2 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(halo, 0.3, { Size = Vector3.one * 0.4 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local implodingFox = fox
		if implodingFox then
			task.spawn(function()
				local base = implodingFox:GetScale()
				local elapsed = 0
				while elapsed < 0.3 and implodingFox.Parent do
					elapsed += RunService.Heartbeat:Wait()
					local a = math.clamp(elapsed / 0.3, 0, 1)
					implodingFox:ScaleTo(base * math.max(0.05, 1 - a * a))
				end
			end)
		end
		-- Face-on shot for the rest: the seal and then the relic turn to this camera.
		local flat = (camera.CFrame.Position - center) * Vector3.new(1, 0, 1)
		flat = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, 1)
		local revealEye = center + flat * 7.5 + Vector3.new(0, 1, 0)
		tween(camera, 0.5, { CFrame = CFrame.lookAt(revealEye, center), FieldOfView = 55 }, Enum.EasingStyle.Quart)
		task.wait(0.3)
		for _, entry in slips do
			entry.Part:Destroy()
		end
		setVisible(0)
		halo.Transparency = 1
		if rig then
			rig.Restore()
			rig = nil
		end
		-- One big seal folds out of them and takes the red stamp.
		local seal, stamps = ofuda(Vector3.new(1.6, 2.9, 0.06), "封", INK_RED)
		seal.CFrame = CFrame.lookAt(center, center + flat)
		seal.Size = Vector3.new(0.3, 0.55, 0.06)
		for _, label in stamps do
			label.TextTransparency = 1
			label.Size = UDim2.fromScale(2, 1.2)
			label.Rotation = -20
		end
		tween(seal, 0.2, { Size = Vector3.new(1.6, 2.9, 0.06) }, Enum.EasingStyle.Back)
		impactFrame()
		Sounds.Play("Thunder")
		HuntFX.shake(0.5, 0.4)
		task.wait(0.3)
		for _, label in stamps do
			tween(label, 0.18, { TextTransparency = 0, Size = UDim2.fromScale(0.9, 0.55), Rotation = -6 }, Enum.EasingStyle.Back)
		end
		task.wait(0.15)
		Sounds.Play("Lock")
		HuntFX.shake(0.8, 0.3)
		task.wait(0.6)
		-- The seal bursts: the relic it became floats up in warm light, over its name card.
		Sounds.Play("Shine")
		flash.BackgroundTransparency = 0.4
		tween(flash, 0.8, { BackgroundTransparency = 1 })
		tween(seal, 0.25, { Size = Vector3.new(2.6, 4.6, 0.06), Transparency = 1 })
		for _, label in stamps do
			tween(label, 0.2, { TextTransparency = 1 })
		end
		for _, item in seal:GetDescendants() do
			if item:IsA("UIStroke") then
				tween(item, 0.2, { Transparency = 1 })
			elseif item:IsA("Frame") then
				tween(item, 0.2, { BackgroundTransparency = 1 })
			end
		end
		HuntFX.burst(center, GOLD, 24, 12)
		local glowPart = part(folder, { Size = Vector3.one * 0.2, Transparency = 1, CFrame = CFrame.new(center + flat * 2.5 + Vector3.new(0, 2, 0)) })
		local warm = Instance.new("PointLight")
		warm.Color = Color3.fromRGB(255, 215, 160)
		warm.Range = 9
		warm.Brightness = 1.4
		warm.Parent = glowPart
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new(GOLD)
		sparkle.LightEmission = 1
		sparkle.Size = NumberSequence.new(0.35, 0)
		sparkle.Lifetime = NumberRange.new(0.8, 1.4)
		sparkle.Rate = 14
		sparkle.Speed = NumberRange.new(0.5, 1.5)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Parent = glowPart
		local models = ReplicatedStorage:FindFirstChild("RelicModels")
		local template = models and models:FindFirstChild(Config.Intro.FirstSeal)
		local relic: Model? = nil
		local relicCentre = CFrame.identity
		local relicScale = 1
		if template and template:IsA("Model") then
			local clone = template:Clone()
			for _, item in clone:GetDescendants() do
				if item:IsA("BasePart") then
					item.Anchored = true
					item.CanCollide = false
					item.CanQuery = false
					item.CanTouch = false
					item.CastShadow = false
				end
			end
			local _, size = clone:GetBoundingBox()
			relicScale = clone:GetScale() * 2.5 / math.max(size.X, size.Y, size.Z)
			clone:ScaleTo(relicScale)
			local box = clone:GetBoundingBox()
			relicCentre = CFrame.new(-clone:GetPivot():PointToObjectSpace(box.Position))
			clone:ScaleTo(relicScale * 0.3)
			clone.Parent = folder
			relic = clone
		end
		local card = relicCard(Config.Intro.FirstSeal)
		tween(card, 0.35, { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.7) }, Enum.EasingStyle.Back)
		local shown = 0
		while shown < 2.8 and not ended do
			shown += RunService.RenderStepped:Wait()
			if relic then
				local grow = math.min(1, shown / 0.45)
				local eased = 1 + 2.7 * (grow - 1) ^ 3 + 1.7 * (grow - 1) ^ 2 -- back-out
				relic:ScaleTo(relicScale * math.max(0.3, 0.3 + 0.7 * eased))
				local at = center + Vector3.new(0, -0.4 + 0.7 * math.min(1, shown / 0.8) + math.sin(shown * 2) * 0.08, 0)
				relic:PivotTo(CFrame.lookAt(at, at + flat) * CFrame.Angles(0, math.sin(shown * 1.3) * 0.5, 0) * relicCentre)
			end
		end
		tween(card, 0.3, { GroupTransparency = 1 })
		task.delay(0.3, function()
			card:Destroy()
		end)
		endIntro("Finish")
	end

	-- Input and the per-frame chase logic.
	local function holding(): boolean
		return holdStart ~= nil
	end
	local function startHold()
		if binding or ended or holdStart then
			return
		end
		holdStart = os.clock()
		beats = 0
		local character = player.Character
		if character then
			-- The game's bind chains: they leave your hand, writhe, and snap taut on each beat.
			rig = ChainRig.Attach(character, spiritAttach, { Color = Color3.fromRGB(190, 150, 255), Count = 4, Low = Settings.LowEffects() })
		end
		Sounds.Play("ChainRattle", spirit)
		Sounds.Play("BindRiser")
	end
	local function stopHold(keepChains: boolean?)
		holdStart = nil
		holdFill.Size = UDim2.fromScale(0, 1)
		jitter = 0
		if rig and not keepChains then
			rig.Restore()
			rig = nil
			if not binding then
				Sounds.Play("Cancel")
			end
		end
	end
	local canBind = false
	action.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if canBind then
				startHold()
			else
				pulse()
			end
		end
	end)
	action.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			stopHold()
		end
	end)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if input.KeyCode == Enum.KeyCode.Q then
				pulse()
			elseif input.KeyCode == Enum.KeyCode.E and canBind then
				startHold()
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.E then
				stopHold()
			end
		end)
	)
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function()
			if ended or binding then
				return
			end
			-- The chase is played with the normal camera, whatever left it scripted.
			if camera.CameraType ~= Enum.CameraType.Custom then
				camera.CameraType = Enum.CameraType.Custom
			end
			local here = rootPart()
			if not here then
				return
			end
			local distance = (here.Position - spiritPos).Magnitude
			local final = stage == #IntroLayout.Spots
			-- Glow: always while fleeing or cornered, otherwise only after a pulse.
			local revealed = fleeing or os.clock() < revealUntil or holding()
			local target = if fleeing then 1 elseif revealed then 0.9 elseif final then 0.12 else 0
			setVisible(visible + (target - visible) * 0.15)
			if pillar then
				pillar.CFrame = CFrame.new(spiritPos + Vector3.new(0, 38, 0)) * CFrame.Angles(0, 0, math.rad(90))
				pillar.Transparency = if revealed and not fleeing and not holding() then 0.55 else 1
			end
			if beam then
				beam.Enabled = revealed and not fleeing and not holding() and distance > 10
			end
			-- It only notices you once you have pulsed: walking up blind does nothing but whisper.
			local pulsedNow = os.clock() < revealUntil
			if not final and not fleeing and distance < CFG.FleeDistance then
				if pulsedNow then
					flee()
				elseif os.clock() - lastHint > 5 then
					lastHint = os.clock()
					Sounds.Play("SignalWhisper", spirit)
					say(if keyboard then "Something is here... press Q to Pulse!" else "Something is here... tap Pulse!", 2.5)
				end
			end
			canBind = final and not fleeing and distance < CFG.BindDistance and (pulsedNow or holding())
			local mode = if canBind then "Bind" else "Pulse"
			if action:GetAttribute("Mode") ~= mode then
				action:SetAttribute("Mode", mode)
				iconFor(mode)
				actionLabel.Text = actionText(mode)
				actionLabel.TextSize = if canBind then 20 else 18
				local size = ACTION_SIZES[mode]
				action.Size = UDim2.fromOffset(size.X, size.Y)
				UIKit.skinButton(action, if canBind then "Primary" else "Dark")
				Motion.pop(action, 0, 0.8)
			end
			-- Cooldown: the icon dims until the next pulse is ready.
			actionIcon.ImageTransparency = if not canBind and os.clock() - lastPulse < CFG.PulseCooldown then 0.6 else 0
			if final and not fleeing then
				goal(if canBind
					then (if keyboard then "Hold E to bind the spirit!" else "Hold the button to bind it!")
					elseif distance < CFG.BindDistance then (if keyboard then "It's hiding! Press Q to Pulse, then hold E" else "It's hiding! Pulse, then hold to bind")
					else "It's cornered at the shrine! Get close.")
			end
			if holding() then
				if not canBind then
					stopHold()
				else
					local held = os.clock() - (holdStart :: number)
					local progress = held / CFG.BindSeconds
					holdFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
					local beatAt = ({ 0.35, 0.7 })[beats + 1]
					if beatAt and progress >= beatAt then
						beats += 1
						Sounds.Play("ChainTighten", spirit)
						if rig then
							ChainRig.Snap(rig)
						end
						HuntFX.shake(0.2, 0.25)
					end
					jitter = progress * 0.9
					if rig then
						ChainRig.Update(rig, held, math.clamp(progress, 0, 1), math.min(1, held / 0.2), math.abs(math.sin(held * 7)) * progress)
					end
					if progress >= 1 then
						stopHold(true)
						task.spawn(catch)
					end
				end
			end
		end)
	)
end

return IntroController
