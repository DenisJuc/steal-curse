-- Spirit Wardrobe dressing room (Dec 10, Denis: "when u open the wardrobe i want a cool animation
-- lookin to the player and opening a wardrobe"). Opening the Wardrobe menu raises a lacquered spirit
-- wardrobe behind your character: it rises out of the ground, the paper seal across its doors
-- bursts, the doors swing open and violet light spills out. Meanwhile the camera sweeps round to
-- face you and frames you in the free part of the screen left of the menu, swaying gently, so what
-- you try on (WardrobePreview) shows on your real character. Closing shuts the doors, sinks the
-- wardrobe and hands the camera back. Made only on this client; movement is paused while open.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)

local DressingRoom = {}

local player = Players.LocalPlayer

-- Wardrobe size (studs) and how far behind the character it stands.
local WIDTH, HEIGHT, DEPTH = 6.4, 8.6, 2.4
local BEHIND = 2.4
local DOOR_OPEN = math.rad(112)
-- Camera: distance in front of the character, eye height and the point it looks at (above the root).
local CAMERA_DISTANCE = 12.5
local EYE_HEIGHT = 1.6
local FOCUS_HEIGHT = 1.4
local SWAY = 0.16
local MIN_DISTANCE = 4
-- Dec 15 (Denis: "when we click on lanterns in wardrobe, move the camera so we can see lanterns"):
-- on the Lanterns tab the camera swings round behind your right side, low and close, onto the
-- lantern hanging at the back of your right hip (SpiritLantern); from the side your arm covers it.
-- The wardrobe's right door, open between that camera and you, fades out meanwhile.
local LANTERN_ANGLE = math.rad(58) -- 0 is straight behind, pi straight in front, + toward your right
local LANTERN_DISTANCE = 4.6
local LANTERN_EYE = -0.1
local LANTERN_FOCUS = -0.9 -- below the root, when the lantern itself is not found
local FOCUS_SPEED = 4.5

-- Open timeline (seconds): rise, seal burst, doors, camera.
local RISE = 0.38
local BURST_AT = 0.42
local DOORS_FROM, DOORS_TO = 0.5, 1.05
local CAMERA_SECONDS = 0.95
local CLOSE_SECONDS = 0.42

local LACQUER = Color3.fromRGB(58, 30, 44)
local ROOF = Color3.fromRGB(150, 34, 48)
local GOLD = Color3.fromRGB(255, 200, 100)
local PAPER = Color3.fromRGB(246, 236, 214)
local SPIRIT = Color3.fromRGB(170, 120, 255)

type Door = { Hinge: CFrame, Sign: number, Parts: { { Part: BasePart, Offset: CFrame } } }
type Rig = {
	Model: Model,
	Base: CFrame, -- floor centre, facing the way the character faces
	Parts: { { Part: BasePart, Offset: CFrame } },
	Doors: { Door },
	Seal: BasePart,
	Light: PointLight,
	Spill: ParticleEmitter,
	Clock: number,
	Closing: number?,
	Burst: boolean,
}

local rig: Rig? = nil
local cameraConnection: RBXScriptConnection? = nil
local state: { From: CFrame, Clock: number, Closing: number?, Back: CFrame?, CameraType: Enum.CameraType }? = nil
-- Share of the screen's width (0..1) the menu leaves free on the left; set by the Wardrobe panel.
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
-- Called when the room shuts by itself (the character is gone), so the menu can close too.
local onLost: (() -> ())? = nil
local freeShare: () -> number = function()
	return 0.5
end
-- What the camera frames: "Body" (you) or "Lantern" (your hip lantern); blend runs 0..1 toward it.
local focusTarget = "Body"
local focusBlend = 0

local function controls(): any?
	local ok, module = pcall(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		local playerModule = scripts and scripts:FindFirstChild("PlayerModule")
		return if playerModule then require(playerModule :: ModuleScript) :: any else nil
	end)
	return if ok and module then module:GetControls() else nil
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function back(t: number): number
	t = math.clamp(t, 0, 1)
	local c = 1.5
	return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2
end

local function part(model: Model, name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- The floor under the character (a ray down, ignoring characters), else the root's feet.
local function floorY(root: BasePart): number
	local params = RaycastParams.new()
	local ignore = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), params)
	if hit then
		return hit.Position.Y
	end
	local humanoid = (root.Parent :: Model):FindFirstChildOfClass("Humanoid")
	return root.Position.Y - root.Size.Y / 2 - (if humanoid then humanoid.HipHeight else 2)
end

-- Facing of the character, yaw only.
local function facing(root: BasePart): CFrame
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	return CFrame.lookAt(Vector3.zero, flat.Unit)
end

local function build(root: BasePart): Rig
	local model = Instance.new("Model")
	model.Name = "SpiritWardrobe"
	local parts: { { Part: BasePart, Offset: CFrame } } = {}
	local function add(p: BasePart, offset: CFrame)
		table.insert(parts, { Part = p, Offset = offset })
	end
	local frontZ = -DEPTH / 2
	-- Body: back, sides, plinth, roof (the front is the doors).
	add(part(model, "Back", Vector3.new(WIDTH, HEIGHT, 0.3), LACQUER, Enum.Material.Wood), CFrame.new(0, HEIGHT / 2, DEPTH / 2))
	local glow = part(model, "Glow", Vector3.new(WIDTH - 0.9, HEIGHT - 1.6, 0.08), SPIRIT, Enum.Material.Neon)
	glow.Transparency = 0.3
	add(glow, CFrame.new(0, HEIGHT / 2, DEPTH / 2 - 0.25))
	for _, side in { -1, 1 } do
		add(
			part(model, "Side", Vector3.new(0.35, HEIGHT, DEPTH), LACQUER, Enum.Material.Wood),
			CFrame.new(side * (WIDTH / 2 - 0.175), HEIGHT / 2, 0)
		)
		add(
			part(model, "Trim", Vector3.new(0.12, HEIGHT - 0.6, 0.12), GOLD, Enum.Material.Neon),
			CFrame.new(side * (WIDTH / 2 - 0.05), HEIGHT / 2, frontZ - 0.02)
		)
	end
	add(part(model, "Plinth", Vector3.new(WIDTH + 0.5, 0.5, DEPTH + 0.5), LACQUER, Enum.Material.Wood), CFrame.new(0, 0.25, 0))
	add(part(model, "Roof", Vector3.new(WIDTH + 1.2, 0.55, DEPTH + 1), ROOF, Enum.Material.SmoothPlastic), CFrame.new(0, HEIGHT + 0.27, 0))
	add(part(model, "RoofTop", Vector3.new(WIDTH + 0.4, 0.35, DEPTH + 0.4), LACQUER, Enum.Material.Wood), CFrame.new(0, HEIGHT + 0.72, 0))
	add(part(model, "RoofTrim", Vector3.new(WIDTH + 1.25, 0.1, 0.1), GOLD, Enum.Material.Neon), CFrame.new(0, HEIGHT + 0.02, frontZ - 0.5))
	add(part(model, "Shelf", Vector3.new(WIDTH - 0.7, 0.12, DEPTH - 0.4), LACQUER, Enum.Material.Wood), CFrame.new(0, HEIGHT - 1.3, 0.1))
	-- A hanging rail with three paper robes (ofuda-white shapes) inside.
	add(part(model, "Rail", Vector3.new(WIDTH - 0.8, 0.1, 0.1), GOLD, Enum.Material.Neon), CFrame.new(0, HEIGHT - 1.7, 0.2))
	for index, x in { -1.6, 0, 1.6 } do
		local robe = part(
			model,
			"Robe",
			Vector3.new(1.2, 3.6, 0.15),
			if index == 2 then Color3.fromRGB(230, 70, 90) else PAPER,
			Enum.Material.Fabric
		)
		add(robe, CFrame.new(x, HEIGHT - 3.6, 0.3) * CFrame.Angles(0, math.rad((index - 2) * 18), 0))
	end
	local light = Instance.new("PointLight")
	light.Color = SPIRIT
	light.Range = 11
	light.Brightness = 0
	light.Shadows = false
	light.Parent = glow
	local spill = Instance.new("ParticleEmitter")
	spill.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spill.LightEmission = 1
	spill.Color = ColorSequence.new(Color3.fromRGB(220, 190, 255), SPIRIT)
	spill.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	spill.Lifetime = NumberRange.new(1, 1.8)
	spill.Speed = NumberRange.new(2, 5)
	spill.SpreadAngle = Vector2.new(35, 35)
	-- The glow part faces into the wardrobe's front: Back face shoots toward the doors.
	spill.EmissionDirection = Enum.NormalId.Front
	spill.Acceleration = Vector3.new(0, 1.2, 0)
	spill.Rate = 0
	spill.Parent = glow

	-- Doors: wood frame, a paper panel with a lattice and a gold pull; each turns on its outer hinge.
	local doors: { Door } = {}
	local doorWidth = WIDTH / 2 - 0.35
	local doorHeight = HEIGHT - 0.9
	for _, sign in { -1, 1 } do
		-- sign -1: hinge on the left, the door runs right from it (and the other way round).
		local hingeX = sign * (WIDTH / 2 - 0.35)
		local hinge = CFrame.new(hingeX, 0.5 + doorHeight / 2, frontZ - 0.12)
		local run = -sign
		local doorParts = {}
		local function doorPart(p: BasePart, offset: CFrame)
			table.insert(doorParts, { Part = p, Offset = offset })
		end
		doorPart(
			part(model, "Door", Vector3.new(doorWidth, doorHeight, 0.2), LACQUER, Enum.Material.Wood),
			CFrame.new(run * doorWidth / 2, 0, 0)
		)
		doorPart(
			part(model, "DoorPaper", Vector3.new(doorWidth - 0.6, doorHeight - 0.8, 0.06), PAPER, Enum.Material.SmoothPlastic),
			CFrame.new(run * doorWidth / 2, 0, -0.12)
		)
		for row = 1, 3 do
			doorPart(
				part(model, "Lattice", Vector3.new(doorWidth - 0.6, 0.08, 0.08), LACQUER, Enum.Material.Wood),
				CFrame.new(run * doorWidth / 2, (row - 2) * (doorHeight - 0.8) / 4, -0.16)
			)
		end
		doorPart(
			part(model, "Lattice", Vector3.new(0.08, doorHeight - 0.8, 0.08), LACQUER, Enum.Material.Wood),
			CFrame.new(run * doorWidth / 2, 0, -0.16)
		)
		doorPart(
			part(model, "Pull", Vector3.new(0.14, 0.9, 0.14), GOLD, Enum.Material.Neon),
			CFrame.new(run * (doorWidth - 0.25), 0, -0.2)
		)
		table.insert(doors, { Hinge = hinge, Sign = sign, Parts = doorParts })
	end

	-- The seal across both doors: a paper strip with 霊 (spirit, Dec 10: 封 was overused) that
-- bursts as the doors open.
	local seal = part(model, "Seal", Vector3.new(1.3, 3.2, 0.05), PAPER, Enum.Material.SmoothPlastic)
	add(seal, CFrame.new(0, HEIGHT * 0.55, frontZ - 0.3))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(100, 240)
	gui.LightInfluence = 0.2
	gui.Parent = seal
	local stamp = Instance.new("TextLabel")
	stamp.BackgroundTransparency = 1
	stamp.Size = UDim2.fromScale(1, 1)
	stamp.Text = "霊"
	stamp.TextScaled = true
	stamp.Font = Enum.Font.GothamBlack
	stamp.TextColor3 = Color3.fromRGB(200, 40, 50)
	stamp.Parent = gui
	local border = Instance.new("UIStroke")
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Thickness = 6
	border.Color = Color3.fromRGB(200, 40, 50)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	border.Parent = frame
	frame.Parent = gui

	local floor = floorY(root)
	local turn = facing(root)
	local base = CFrame.new(root.Position.X, floor, root.Position.Z) * turn * CFrame.new(0, 0, BEHIND + DEPTH / 2)
	model.Parent = workspace
	return {
		Model = model,
		Base = base,
		Parts = parts,
		Doors = doors,
		Seal = seal,
		Light = light,
		Spill = spill,
		Clock = 0,
		Closing = nil,
		Burst = false,
	}
end

-- Places every part for the rig's clock: rise (or sink), seal, doors, light.
local function pose(current: Rig, dt: number, doorFade: number?)
	current.Clock += dt
	local t = current.Clock
	local lift, doors, light
	if current.Closing then
		local c = math.clamp((t - current.Closing) / CLOSE_SECONDS, 0, 1)
		doors = 1 - ease(math.min(c * 1.8, 1))
		lift = if c < 0.45 then 0 else -(HEIGHT + 1.5) * ease((c - 0.45) / 0.55)
		light = doors
	else
		lift = -(HEIGHT + 1.5) * (1 - back(t / RISE))
		doors = ease((t - DOORS_FROM) / (DOORS_TO - DOORS_FROM))
		light = doors
		if not current.Burst and t >= BURST_AT then
			current.Burst = true
			current.Spill:Emit(if Settings.LowEffects() then 10 else 40)
			current.Spill.Rate = if Settings.LowEffects() then 0 else 6
			Sounds.Play("Seal", current.Seal, 1.1)
			Sounds.Play("OfferingChime", current.Seal, 0.9)
		end
	end
	local base = current.Base * CFrame.new(0, lift, 0)
	for _, item in current.Parts do
		item.Part.CFrame = base * item.Offset
	end
	-- The seal puffs out and fades once burst.
	local sealGone = if current.Burst then math.clamp((t - BURST_AT) / 0.25, 0, 1) else 0
	if current.Closing then
		sealGone = 1
	end
	current.Seal.Transparency = sealGone
	local gui = current.Seal:FindFirstChildOfClass("SurfaceGui")
	if gui then
		gui.Enabled = sealGone < 0.95
	end
	current.Seal.CFrame = base * CFrame.new(0, HEIGHT * 0.55 + sealGone * 0.8, -DEPTH / 2 - 0.3 - sealGone * 1.2)
		* CFrame.Angles(0, 0, sealGone * 0.6)
	for _, door in current.Doors do
		-- The door on the left (hinge sign -1) swings toward the front by turning positive, the
		-- right one negative.
		local angle = -door.Sign * DOOR_OPEN * doors
		local hinge = base * door.Hinge * CFrame.Angles(0, angle, 0)
		-- The right door (on your right) fades while the camera looks at your hip lantern.
		local fade = if door.Sign > 0 then doorFade or 0 else 0
		for _, item in door.Parts do
			item.Part.CFrame = hinge * item.Offset
			item.Part.LocalTransparencyModifier = fade
		end
	end
	-- Soft: brighter washed the whole plaza pink.
	current.Light.Brightness = 1.2 * light
end

-- Where the camera wants to be: in front of the character, the character shifted into the free
-- part of the screen, swaying a little.
local function lanternPoint(root: BasePart): Vector3
	local character = root.Parent
	local hip = character and character:FindFirstChild("HipLantern")
	local paper = hip and hip:FindFirstChild("Paper")
	if paper and paper:IsA("BasePart") then
		return paper.Position
	end
	return root.Position + Vector3.new(0, LANTERN_FOCUS, 0)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function cameraGoal(root: BasePart, clock: number): CFrame
	local camera = workspace.CurrentCamera
	local turn = facing(root)
	local w = focusBlend * focusBlend * (3 - 2 * focusBlend)
	local sway = math.sin(clock * 0.35) * SWAY * (1 - 0.6 * w)
	local center = Vector3.new(root.Position.X, root.Position.Y, root.Position.Z)
	local angle = lerp(math.pi, LANTERN_ANGLE, w)
	local orbit = CFrame.new(center) * turn * CFrame.Angles(0, angle + sway, 0)
	local eye = (orbit * CFrame.new(0, lerp(EYE_HEIGHT, LANTERN_EYE, w), lerp(CAMERA_DISTANCE, LANTERN_DISTANCE, w))).Position
	local focus = (center + Vector3.new(0, FOCUS_HEIGHT, 0)):Lerp(lanternPoint(root), w)
	if w > 0 then
		-- Orbit round the lantern, not the root, so it stays in the middle of the free screen.
		eye += (focus - (center + Vector3.new(0, FOCUS_HEIGHT, 0))) * Vector3.new(1, 0, 1)
	end
	-- A wall in front of the player: stop the camera just before it so the player stays in view.
	local ignore: { Instance } = {}
	if player.Character then
		table.insert(ignore, player.Character)
	end
	if rig then
		table.insert(ignore, rig.Model)
	end
	wallParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(focus, eye - focus, wallParams)
	if hit then
		local away = eye - focus
		local reach = math.max(hit.Distance - 0.6, MIN_DISTANCE)
		eye = focus + away.Unit * reach
	end
	local view = CFrame.lookAt(eye, focus)
	-- Shift sideways so the character sits in the middle of the free share of the screen.
	local viewport = camera.ViewportSize
	local aspect = if viewport.Y > 0 then viewport.X / viewport.Y else 16 / 9
	local halfWidth = math.tan(math.rad(camera.FieldOfView) / 2) * aspect
	local share = math.clamp(freeShare(), 0.3, 1)
	local target = share / 2 -- where the character should sit, 0..1 across the screen
	local shift = (0.5 - target) * 2 * halfWidth * (eye - focus).Magnitude
	return view * CFrame.new(shift, 0, 0)
end

function DressingRoom.SetFreeShare(getter: () -> number)
	freeShare = getter
end

-- "Lantern" swings the camera onto your hip lantern (the Lanterns tab); "Body" frames you again.
function DressingRoom.SetFocus(target: string)
	focusTarget = if target == "Lantern" then "Lantern" else "Body"
end

function DressingRoom.IsOpen(): boolean
	return state ~= nil and state.Closing == nil
end

-- True while anything is still running, the closing animation included.
function DressingRoom.IsBusy(): boolean
	return state ~= nil
end

function DressingRoom.SetOnLost(callback: () -> ())
	onLost = callback
end

function DressingRoom.Open()
	local root = rootPart()
	local camera = workspace.CurrentCamera
	if not root or not camera then
		return
	end
	if state and not state.Closing then
		return
	end
	if rig then
		rig.Model:Destroy()
		rig = nil
	end
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	focusBlend = if focusTarget == "Lantern" then 0.35 else 0
	local previousType = if state then state.CameraType else camera.CameraType
	local current = build(root)
	rig = current
	state = {
		From = camera.CFrame,
		Clock = 0,
		Closing = nil,
		-- The way back: the camera's place relative to the character when the Wardrobe opened.
		Back = root.CFrame:ToObjectSpace(camera.CFrame),
		CameraType = if previousType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else previousType,
	}
	camera.CameraType = Enum.CameraType.Scriptable
	local control = controls()
	if control then
		control:Disable()
	end
	pose(current, 0)
	cameraConnection = RunService.RenderStepped:Connect(function(dt)
		local s = state
		local r = rig
		local nowRoot = rootPart()
		if not s or not nowRoot then
			local lost = s ~= nil and s.Closing == nil
			DressingRoom.Release()
			if lost and onLost then
				onLost()
			end
			return
		end
		if r and r.Model.Parent then
			pose(r, dt, math.clamp(focusBlend * 1.4, 0, 1))
		end
		s.Clock += dt
		local want = if focusTarget == "Lantern" and not s.Closing then 1 else 0
		focusBlend += (want - focusBlend) * (1 - math.exp(-dt * FOCUS_SPEED))
		if math.abs(want - focusBlend) < 1e-3 then
			focusBlend = want
		end
		local goal = cameraGoal(nowRoot, s.Clock)
		if s.Closing then
			local c = ease((s.Clock - s.Closing) / CLOSE_SECONDS)
			local home = nowRoot.CFrame * (s.Back or CFrame.new(0, 4, 12))
			camera.CFrame = goal:Lerp(home, c)
			if c >= 1 then
				DressingRoom.Release()
			end
		else
			local a = ease(s.Clock / CAMERA_SECONDS)
			camera.CFrame = s.From:Lerp(goal, a)
		end
	end)
end

-- Starts the closing animation (doors shut, wardrobe sinks, camera returns).
function DressingRoom.Close()
	local s = state
	if not s or s.Closing then
		return
	end
	s.Closing = s.Clock
	local r = rig
	if r then
		r.Closing = r.Clock
		r.Spill.Rate = 0
	end
end

-- Ends everything at once: camera back to the player, wardrobe gone, movement back on.
function DressingRoom.Release()
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	if rig then
		rig.Model:Destroy()
		rig = nil
	end
	local s = state
	state = nil
	if not s then
		-- Nothing was open: leave the camera and movement to whoever owns them now.
		return
	end
	local camera = workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = s.CameraType
	end
	local control = controls()
	if control then
		control:Enable()
	end
end

-- Other players' wardrobes (Dec 10: "make it so other people see it"). The server mirrors each
-- player's open Wardrobe as the InWardrobe attribute; here the same wardrobe rises behind them, doors
-- open, and it sinks again when they close it. Only the look: their camera and try-on stay theirs.
local others: { [Player]: Rig } = {}
local othersConnection: RBXScriptConnection? = nil
-- Wardrobes further away than this are not built (nobody would see them).
local OTHERS_RANGE = 220

local function dropOther(other: Player)
	local current = others[other]
	others[other] = nil
	if current then
		current.Model:Destroy()
	end
end

local function updateOther(other: Player, instant: boolean?)
	if other == player then
		return
	end
	local open = other:GetAttribute("InWardrobe") == true
	local current = others[other]
	if not open then
		if current and not current.Closing then
			current.Closing = current.Clock
			current.Spill.Rate = 0
		end
		return
	end
	if current and not current.Closing then
		return
	end
	dropOther(other)
	local character = other.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if not root or not camera or (root.Position - camera.CFrame.Position).Magnitude > OTHERS_RANGE then
		return
	end
	local built = build(root)
	built.Model.Name = `SpiritWardrobe_{other.UserId}`
	if instant then
		-- Already open when we arrived: show it standing, without the burst and its sound.
		built.Clock = DOORS_TO
		built.Burst = true
		built.Spill.Rate = if Settings.LowEffects() then 0 else 6
	end
	others[other] = built
end

-- Starts watching every other player's InWardrobe attribute (once, from the Wardrobe panel).
function DressingRoom.WatchOthers()
	if othersConnection then
		return
	end
	local function watch(other: Player)
		if other == player then
			return
		end
		other:GetAttributeChangedSignal("InWardrobe"):Connect(function()
			updateOther(other)
		end)
		other.CharacterRemoving:Connect(function()
			dropOther(other)
		end)
		updateOther(other, true)
	end
	for _, other in Players:GetPlayers() do
		watch(other)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(dropOther)
	local sweep = 0
	othersConnection = RunService.Heartbeat:Connect(function(dt)
		-- Once a second: build wardrobes we walked up to (or whose owner just streamed in) and drop
		-- ones we left far behind (rebuilt standing open if we come back).
		sweep += dt
		if sweep >= 1 then
			sweep = 0
			local camera = workspace.CurrentCamera
			for _, other in Players:GetPlayers() do
				local current = others[other]
				if other ~= player and other:GetAttribute("InWardrobe") == true and not current then
					updateOther(other, true)
				elseif current and camera and not current.Closing then
					local far = (current.Base.Position - camera.CFrame.Position).Magnitude > OTHERS_RANGE * 1.3
					if far then
						dropOther(other)
					end
				end
			end
		end
		for other, current in others do
			if not current.Model.Parent then
				others[other] = nil
			elseif current.Closing and current.Clock - current.Closing >= CLOSE_SECONDS then
				dropOther(other)
			else
				pose(current, dt)
			end
		end
	end)
end

return DressingRoom
