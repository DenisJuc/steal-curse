-- The spirit lantern: in the dark wild every character carries a small cold glow (a PointLight
-- above the HumanoidRootPart), so you see a few studs around you and other players' lights in the
-- fog. Made on this client for every character; it fades in with Ambience.WildWeight. Casts no
-- shadows (Config.Ambience.Lantern.Shadows; on, the body under the light blotted out the ground).
-- Stays on with Low effects: it is how you see.
-- Its colour is the player's chosen lantern (the "Lantern" attribute, Config.Lanterns).
-- Dec 14 (Denis: "a small lantern at people's waist somewhere so that they actually see them change
-- on them not just the light around"): every character also carries a small paper lantern (chochin)
-- hanging from a short stick at the back of the right hip, its paper in the lantern's colour, in
-- town too. Client-made like the light: massless, no collisions or queries; it lags behind as you
-- walk and follows the body's local transparency (first person, intro, menus that hide you).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Ambience = require(script.Parent.Ambience)
local Settings = require(script.Parent.Parent.Settings)
local WardrobePreview = require(script.Parent.WardrobePreview)

local SpiritLantern = {}

local NAME = "SpiritLantern"
local OFFSET = Vector3.new(0, 1.6, 0)

type Hip = {
	Model: Model,
	Torso: BasePart,
	Size: Vector3, -- the torso's size it was built for (avatar scaling rebuilds it)
	Weld: Weld,
	Belt: CFrame,
	Paper: BasePart,
	Ribs: { BasePart },
	Parts: { BasePart },
	Swing: Vector2,
	Phase: number,
	Hidden: number,
}

type Lantern = { Attachment: Attachment, Light: PointLight, Wisps: ParticleEmitter?, Id: string?, Hip: Hip? }

local HIP = {
	Paper = Vector3.new(0.6, 0.74, 0.6),
	Stick = 0.36, -- out from the back of the belt
	Cord = 0.16,
	Cap = 0.07,
	SwayPerSpeed = 0.028, -- radians of lag per stud/s
	MaxSway = 0.65,
	Ease = 5,
	Range = 150, -- sways only near the camera
	Wood = Color3.fromRGB(46, 32, 28),
	Tassel = Color3.fromRGB(200, 45, 45),
}

local colors: { [string]: Color3 } = {}
for _, lantern in Config.Lanterns.List do
	colors[lantern.Id] = Color3.fromRGB(lantern.Color[1], lantern.Color[2], lantern.Color[3])
end

-- Colour of lantern `id` (the default lantern uses the ambience colour).
function SpiritLantern.Color(id: string?): Color3
	if id and id ~= Config.Lanterns.Default and colors[id] then
		return colors[id]
	end
	local values = Config.Ambience.Lantern.Color
	return Color3.fromRGB(values[1], values[2], values[3])
end

local function make(root: BasePart, mine: boolean): Lantern
	local attachment = Instance.new("Attachment")
	attachment.Name = NAME
	attachment.Position = OFFSET
	local light = Instance.new("PointLight")
	light.Range = Config.Ambience.Lantern.Range
	light.Brightness = 0
	light.Shadows = mine and Config.Ambience.Lantern.Shadows
	light.Parent = attachment
	local wisps: ParticleEmitter? = nil
	if mine then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.LightEmission = 1
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.22),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new(0.25)
		emitter.Lifetime = NumberRange.new(1.2, 2)
		emitter.Speed = NumberRange.new(0.3, 0.8)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, 0.6, 0)
		emitter.Rate = 0
		emitter.Parent = attachment
		wisps = emitter
	end
	attachment.Parent = root
	return { Attachment = attachment, Light = light, Wisps = wisps, Id = nil }
end

local function hipPart(model: Model, name: string, size: Vector3, color: Color3): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = false
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function weld(part0: BasePart, part1: BasePart, c0: CFrame): Weld
	local joint = Instance.new("Weld")
	joint.Part0 = part0
	joint.Part1 = part1
	joint.C0 = c0
	joint.Parent = part1
	return joint
end

local VERTICAL = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder's axis is X

local function ribColor(color: Color3): Color3
	return color:Lerp(Color3.new(0, 0, 0), 0.6)
end

-- The hip lantern for `torso` (LowerTorso on R15, Torso on R6), coloured `color`.
local function makeHip(character: Model, torso: BasePart, color: Color3): Hip
	local old = character:FindFirstChild("HipLantern")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "HipLantern"
	local size = torso.Size
	local beltY = if torso.Name == "Torso" then -size.Y / 2 + 0.2 else 0
	-- Out at the side of the hip, so a backpack or cape does not hide it from the camera.
	local beltX = size.X * 0.4
	-- The stick pokes out of the back of the belt; the lantern hangs from its end.
	local stick = hipPart(model, "Stick", Vector3.new(0.07, 0.07, HIP.Stick), HIP.Wood)
	weld(torso, stick, CFrame.new(beltX, beltY, size.Z / 2 + HIP.Stick / 2 - 0.05))
	local belt = CFrame.new(beltX, beltY, size.Z / 2 + HIP.Stick - 0.08)

	local pivot = hipPart(model, "Pivot", Vector3.new(0.05, 0.05, 0.05), HIP.Wood)
	pivot.Transparency = 1
	local joint = weld(torso, pivot, belt)

	local paperY = -(HIP.Cord + HIP.Cap + HIP.Paper.Y / 2)
	local cord = hipPart(model, "Cord", Vector3.new(0.035, HIP.Cord, 0.035), HIP.Wood)
	weld(pivot, cord, CFrame.new(0, -HIP.Cord / 2, 0))
	local capSize = Vector3.new(HIP.Cap, HIP.Paper.X * 0.62, HIP.Paper.X * 0.62)
	local top = hipPart(model, "Top", capSize, HIP.Wood)
	top.Shape = Enum.PartType.Cylinder
	weld(pivot, top, CFrame.new(0, -HIP.Cord - HIP.Cap / 2, 0) * VERTICAL)
	local bottom = hipPart(model, "Bottom", capSize, HIP.Wood)
	bottom.Shape = Enum.PartType.Cylinder
	weld(pivot, bottom, CFrame.new(0, paperY - HIP.Paper.Y / 2 - HIP.Cap / 2 + 0.02, 0) * VERTICAL)

	local paper = hipPart(model, "Paper", HIP.Paper, color)
	paper.Material = Enum.Material.Neon
	paper.Transparency = 0.08
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = paper
	weld(pivot, paper, CFrame.new(0, paperY, 0))

	-- Two dark bamboo ribs around the paper, just outside its curve.
	local ribs = {}
	local rx, ry = HIP.Paper.X / 2, HIP.Paper.Y / 2
	for _, k in { -0.5, 0.5 } do
		local y = ry * k
		local diameter = 2 * rx * math.sqrt(1 - k * k) + 0.04
		local rib = hipPart(model, "Rib", Vector3.new(0.025, diameter, diameter), ribColor(color))
		rib.Shape = Enum.PartType.Cylinder
		weld(pivot, rib, CFrame.new(0, paperY + y, 0) * VERTICAL)
		table.insert(ribs, rib)
	end

	local tassel = hipPart(model, "Tassel", Vector3.new(0.05, 0.16, 0.05), HIP.Tassel)
	weld(pivot, tassel, CFrame.new(0, paperY - HIP.Paper.Y / 2 - HIP.Cap - 0.08, 0))

	model.Parent = character
	local parts = {}
	for _, item in model:GetChildren() do
		if item:IsA("BasePart") and item ~= pivot then
			table.insert(parts, item)
		end
	end
	return {
		Model = model,
		Torso = torso,
		Size = size,
		Weld = joint,
		Belt = belt,
		Paper = paper,
		Ribs = ribs,
		Parts = parts,
		Swing = Vector2.zero,
		Phase = math.random() * 10,
		Hidden = 0,
	}
end

local function paintHip(hip: Hip, color: Color3)
	hip.Paper.Color = color
	for _, rib in hip.Ribs do
		rib.Color = ribColor(color)
	end
end

-- Lags the lantern behind the body's motion, with a slow idle sway.
local function swayHip(hip: Hip, root: BasePart, dt: number, now: number)
	local velocity = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
	local idle = 0.05 * math.sin(now * 1.7 + hip.Phase)
	local target = Vector2.new(
		math.clamp(velocity.Z * HIP.SwayPerSpeed, -HIP.MaxSway, HIP.MaxSway) + idle,
		math.clamp(-velocity.X * HIP.SwayPerSpeed, -HIP.MaxSway, HIP.MaxSway) + idle * 0.6
	)
	hip.Swing = hip.Swing:Lerp(target, math.min(1, dt * HIP.Ease))
	hip.Weld.C0 = hip.Belt * CFrame.Angles(hip.Swing.X, 0, hip.Swing.Y)
end

function SpiritLantern.Start()
	local lanterns: { [Player]: Lantern } = {}
	local world = Config.World
	local fadeStart = world.WildInner - Config.Ambience.TownFadeStuds

	Players.PlayerRemoving:Connect(function(player)
		lanterns[player] = nil
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local camera = workspace.CurrentCamera
		local focus = if camera then camera.CFrame.Position else Vector3.zero
		local flicker = 1 + 0.07 * math.noise(os.clock() * 2.3, 0.5)
		local me = Players.LocalPlayer
		local cfg = Config.Ambience.Lantern
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not (root and root:IsA("BasePart")) then
				continue
			end
			-- A shrine picker hiding your character for a clear view (ShrinePicker).
			local hiddenLocally = (character :: Model):GetAttribute("HiddenLocally") == true
			local lantern = lanterns[player]
			if not lantern or lantern.Attachment.Parent ~= root then
				lantern = make(root, player == me)
				lanterns[player] = lantern
			end
			local id = player:GetAttribute("Lantern")
			local chosen = WardrobePreview.Lantern(player, if type(id) == "string" then id else Config.Lanterns.Default)
			if lantern.Id ~= chosen then
				lantern.Id = chosen
				local color = SpiritLantern.Color(chosen)
				lantern.Light.Color = color
				if lantern.Wisps then
					lantern.Wisps.Color = ColorSequence.new(color)
				end
				if lantern.Hip then
					paintHip(lantern.Hip, color)
				end
			end
			local torso = (character :: Model):FindFirstChild("LowerTorso") or (character :: Model):FindFirstChild("Torso")
			if torso and torso:IsA("BasePart") then
				local hip = lantern.Hip
				if not hip or hip.Torso ~= torso or hip.Size ~= torso.Size or hip.Model.Parent ~= character then
					if hip then
						hip.Model:Destroy()
					end
					hip = makeHip(character :: Model, torso, SpiritLantern.Color(lantern.Id))
					lantern.Hip = hip
				end
				local h = hip :: Hip
				local hidden = if hiddenLocally then 1 else torso.LocalTransparencyModifier
				if h.Hidden ~= hidden then
					h.Hidden = hidden
					for _, part in h.Parts do
						part.LocalTransparencyModifier = h.Hidden
					end
				end
				if (root.Position - focus).Magnitude <= HIP.Range then
					swayHip(h, root, dt, now)
				end
			end
			local weight
			if player == me then
				-- The Wardrobe shows your lantern off, in town too.
				weight = if WardrobePreview.ShowLantern(player) then 1 else Ambience.WildWeight()
			else
				local position = root.Position
				local r = math.sqrt(position.X * position.X + position.Z * position.Z)
				local near = (position - focus).Magnitude <= Config.Ambience.LightRange
				weight = if near then math.clamp((r - fadeStart) / Config.Ambience.TownFadeStuds, 0, 1) else 0
			end
			if hiddenLocally then
				weight = 0
			end
			lantern.Light.Enabled = weight > 0.02
			lantern.Light.Brightness = cfg.Brightness * weight * flicker
			if lantern.Wisps then
				lantern.Wisps.Rate = if Settings.LowEffects() then 0 else 3 * weight
			end
		end
	end)
end

return SpiritLantern
