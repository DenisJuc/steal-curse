-- Champion monuments in the Shrine Court (Dec 11, Denis: "on the left gravel patch there's a huge
-- pedestal with a huge rarest find and what it is ... on the right side the playermodel of the
-- person who has most seals over all servers ... an epic pose and something"). HubBuilder builds
-- the two plinths (Config.Hub.Monuments); this puts on top of them:
--   Rarest  the rarest relic ever found in the game, huge and floating. It is a RelicDisplay part,
--           so the clients' PedestalAuras and PedestalFloat give it its aura, turn and bob.
--   Seals   a statue of the top Seals player: their own avatar, three times life size, posed by
--           turning its limbs about their rig points and anchoring every part (no joints, no
--           animation), with spirit flames and a gold light rising from its feet.
-- Each has a stone plate on the plinth front. LeaderboardService feeds both from its global boards
-- (in Studio, from the players in this server). Server only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BestFind = require(ReplicatedStorage.Shared.BestFind)
local BuildUtil = require(script.Parent.BuildUtil)
local Format = require(ReplicatedStorage.Shared.Format)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicModels = require(ReplicatedStorage.Shared.RelicModels)
local HubBuilder = require(script.Parent.HubBuilder)

local ChampionMonuments = {}

export type RarestInfo = {
	UserId: number,
	Name: string,
	RelicId: string,
	Size: string?,
	Mutation: string?,
	OneIn: number,
}
export type SealsInfo = { UserId: number, Name: string, Seals: number }

local GOLD = Color3.fromRGB(255, 205, 90)
local PAPER = Color3.fromRGB(232, 224, 244)
local DIM = Color3.fromRGB(176, 166, 196)
-- The relic's size (RelicModels scale; a pedestal shows relics at 1.7), fitted down so its longest
-- side is at most RELIC_MAX studs, and the gap between its lowest point and the plinth top.
local RELIC_SCALE = 6.5
local RELIC_MAX = 14
local RELIC_GAP = 2.5
-- Its aura grows with its size; this keeps the burst from hiding the relic (GPT 6.2).
local RELIC_AURA = 0.55
-- Avatar scale and its turn toward the court's middle (degrees).
local STATUE_SCALE = 3
local STATUE_TURN = 14
-- The sealed-curse orb held between the hands in the Seal pose (sizes in avatar studs, before
-- the statue scale): a bright core inside a swirling shell, just in front of the palms.
local ORB_CORE = 0.48
local ORB_SHELL = 0.86
local ORB_FORWARD = 0.5
local ORB_RISE = 0.05
local ORB_CORE_COLOR = Color3.fromRGB(205, 160, 255)
local ORB_SHELL_COLOR = Color3.fromRGB(130, 70, 255)
local ORB_GLOW = Color3.fromRGB(176, 120, 255)

type Plate = { Main: TextLabel, Sub: TextLabel }

local folder: Folder? = nil
local plates: { [string]: Plate } = {}
local relicPart: BasePart? = nil
local relicShown: string? = nil
local statue: Model? = nil
local statueUserId: number? = nil
local statueWanted: number? = nil
-- Bumped by every statue build request; a build that finishes under an older number is stale.
local statueBuild = 0
-- The pose statues are built in (Config.Hub.StatuePose; /statuepose changes it in Studio).
local currentPose: string = Config.Hub.StatuePose or "Hero"
local lastSeals: SealsInfo? = nil

-- Top of a plinth, hub-rotated, in world space.
local function topOf(key: string): CFrame
	local spot = Config.Hub.Monuments[key]
	return HubBuilder.CFrame() * CFrame.new(spot[1], HubBuilder.MonumentTop, spot[2])
end

local function label(parent: Instance, y: number, height: number, font: Enum.Font, color: Color3): TextLabel
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromScale(0.05, y)
	text.Size = UDim2.fromScale(0.9, height)
	text.FontFace = Font.fromEnum(font)
	text.TextScaled = true
	text.TextColor3 = color
	text.Text = ""
	text.Parent = parent
	return text
end

-- A dark stone plate on the drum's front (hub -Z, toward the street): title, main line, sub line.
local function buildPlate(parent: Instance, key: string, title: string): Plate
	local spot = Config.Hub.Monuments[key]
	local drumMiddle = HubBuilder.MonumentTop - 0.4 - 1.5
	local plate = Instance.new("Part")
	plate.Name = "MonumentPlate"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.Material = Enum.Material.Basalt
	plate.Color = Color3.fromRGB(26, 22, 36)
	plate.Size = Vector3.new(10, 2.6, 0.3)
	plate.CFrame = HubBuilder.CFrame()
		* CFrame.new(spot[1], drumMiddle, spot[2] - HubBuilder.MonumentDrumHalf - 0.15)
	plate.Parent = parent
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = plate
	label(gui, 0.06, 0.24, Enum.Font.Fantasy, GOLD).Text = title
	return {
		Main = label(gui, 0.33, 0.36, Enum.Font.GothamBold, PAPER),
		Sub = label(gui, 0.72, 0.2, Enum.Font.GothamMedium, DIM),
	}
end

-- Flames and a gold light rising off a plinth top (the statue's "something").
local function buildFlames(parent: Instance, top: CFrame)
	local base = Instance.new("Part")
	base.Name = "ChampionFlames"
	base.Anchored = true
	base.CanCollide = false
	base.CanQuery = false
	base.CanTouch = false
	base.Transparency = 1
	base.Size = Vector3.new(9, 0.2, 9)
	base.CFrame = top * CFrame.new(0, 0.1, 0)
	base.Parent = parent
	local flames = Instance.new("ParticleEmitter")
	flames.Texture = "rbxasset://textures/particles/fire_main.dds"
	flames.Color = ColorSequence.new(Color3.fromRGB(226, 200, 255), Color3.fromRGB(140, 96, 255))
	flames.LightEmission = 1
	flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(1, 0) })
	flames.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	flames.Lifetime = NumberRange.new(0.9, 1.5)
	flames.Speed = NumberRange.new(1.5, 3.5)
	flames.EmissionDirection = Enum.NormalId.Top
	flames.Rate = 24
	flames.Parent = base
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(GOLD)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	motes.Lifetime = NumberRange.new(2.5, 4)
	motes.Speed = NumberRange.new(3, 6)
	motes.SpreadAngle = Vector2.new(12, 12)
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Rate = 5
	motes.Parent = base
	local up = Instance.new("SpotLight")
	up.Face = Enum.NormalId.Top
	up.Angle = 70
	up.Range = 26
	up.Brightness = 3
	up.Color = Color3.fromRGB(255, 196, 120)
	up.Shadows = false
	up.Parent = base
	-- A warm key light in front of the statue's chest, so its face and clothes read at night.
	local key = Instance.new("Attachment")
	key.Name = "StatueKey"
	key.Position = Vector3.new(0, 9, -6)
	key.Parent = base
	local keyLight = Instance.new("PointLight")
	keyLight.Color = Color3.fromRGB(255, 214, 170)
	keyLight.Range = 16
	keyLight.Brightness = 1.6
	keyLight.Shadows = false
	keyLight.Parent = key
end

-- Statue pose -----------------------------------------------------------------------------------

-- Turns `parts` about the world point `pivot` by `rotation`, given in the statue's own axes
-- (`basis`: X right, Y up, -Z the way it faces).
local function turn(parts: { BasePart }, pivot: Vector3, rotation: CFrame, basis: CFrame)
	local frame = CFrame.new(pivot) * basis.Rotation
	local move = frame * rotation * frame:Inverse()
	for _, part in parts do
		part.CFrame = move * part.CFrame
	end
end

-- R15 joints a pose can bend: the parts each moves, and the part + rig attachment it turns about.
type Joint = { Parts: { string }, Pivot: { string } }
local JOINTS: { [string]: Joint } = {
	Waist = {
		Parts = { "UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand" },
		Pivot = { "UpperTorso", "WaistRigAttachment" },
	},
	Neck = { Parts = { "Head" }, Pivot = { "Head", "NeckRigAttachment" } },
	RightShoulder = { Parts = { "RightUpperArm", "RightLowerArm", "RightHand" }, Pivot = { "RightUpperArm", "RightShoulderRigAttachment" } },
	RightElbow = { Parts = { "RightLowerArm", "RightHand" }, Pivot = { "RightLowerArm", "RightElbowRigAttachment" } },
	LeftShoulder = { Parts = { "LeftUpperArm", "LeftLowerArm", "LeftHand" }, Pivot = { "LeftUpperArm", "LeftShoulderRigAttachment" } },
	LeftElbow = { Parts = { "LeftLowerArm", "LeftHand" }, Pivot = { "LeftLowerArm", "LeftElbowRigAttachment" } },
	RightHip = { Parts = { "RightUpperLeg", "RightLowerLeg", "RightFoot" }, Pivot = { "RightUpperLeg", "RightHipRigAttachment" } },
	RightKnee = { Parts = { "RightLowerLeg", "RightFoot" }, Pivot = { "RightLowerLeg", "RightKneeRigAttachment" } },
	RightAnkle = { Parts = { "RightFoot" }, Pivot = { "RightFoot", "RightAnkleRigAttachment" } },
	LeftHip = { Parts = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }, Pivot = { "LeftUpperLeg", "LeftHipRigAttachment" } },
	LeftKnee = { Parts = { "LeftLowerLeg", "LeftFoot" }, Pivot = { "LeftLowerLeg", "LeftKneeRigAttachment" } },
	LeftAnkle = { Parts = { "LeftFoot" }, Pivot = { "LeftFoot", "LeftAnkleRigAttachment" } },
}
-- R6 stand-ins: one-piece limbs turning about the torso's corners ({x, y} in torso sizes).
-- Elbows, knees, ankles and the waist have no R6 joint and are skipped.
local R6_JOINTS: { [string]: { Part: string, Corner: { number } } } = {
	Neck = { Part = "Head", Corner = { 0, 0.5 } },
	RightShoulder = { Part = "Right Arm", Corner = { 0.5, 0.25 } },
	LeftShoulder = { Part = "Left Arm", Corner = { -0.5, 0.25 } },
	RightHip = { Part = "Right Leg", Corner = { 0.25, -0.5 } },
	LeftHip = { Part = "Left Leg", Corner = { -0.25, -0.5 } },
}

-- Statue poses (Config.Hub.StatuePose): bends applied in order, { joint, x, y, z } in degrees in
-- the statue's own axes (X right, Y up, -Z the way it faces; each bend turns Z, then Y, then X).
-- For a limb hanging down: +X swings it forward, +Z swings a right limb out to the side (a left
-- limb uses -Z), Y twists. The same joint may bend twice (e.g. forearm forward, then across).
type Bend = { any }
ChampionMonuments.Poses = {
	-- Chest up, right fist to the sky, left hand on the hip, feet wide (the first pose, Dec 11).
	Hero = {
		{ "Waist", 5, 0, 0 },
		{ "Neck", 10, 0, 0 },
		{ "RightShoulder", -12, 0, 160 },
		{ "RightElbow", 0, 0, 14 },
		{ "LeftShoulder", 10, 0, -42 },
		{ "LeftElbow", 0, 0, 105 },
		{ "RightHip", 0, 0, 10 },
		{ "RightAnkle", 0, 0, -10 },
		{ "LeftHip", 0, 0, -10 },
		{ "LeftAnkle", 0, 0, 10 },
	},
	-- Both hands brought together before the face, forearms up: a shrine sealer's hand sign.
	Seal = {
		{ "Neck", -6, 0, 0 },
		{ "RightShoulder", 50, 0, -38 },
		{ "RightElbow", 70, 0, 0 },
		{ "LeftShoulder", 50, 0, 38 },
		{ "LeftElbow", 70, 0, 0 },
		{ "RightHip", 0, 0, 8 },
		{ "RightAnkle", 0, 0, -8 },
		{ "LeftHip", 0, 0, -8 },
		{ "LeftAnkle", 0, 0, 8 },
	},
	-- Right arm thrust straight at the street, left hand on the hip, shoulder leading.
	Challenge = {
		{ "Waist", 0, 12, 0 },
		{ "Neck", 3, -10, 0 },
		{ "RightShoulder", 88, 0, -4 },
		{ "LeftShoulder", 10, 0, -42 },
		{ "LeftElbow", 0, 0, 105 },
		{ "RightHip", 0, 0, 9 },
		{ "RightAnkle", 0, 0, -9 },
		{ "LeftHip", 0, 0, -9 },
		{ "LeftAnkle", 0, 0, 9 },
	},
	-- Arms folded across the chest, chin up.
	Crossed = {
		{ "Neck", 8, 0, 0 },
		{ "RightShoulder", 22, 0, 10 },
		{ "RightElbow", 88, 0, 0 },
		{ "RightElbow", 0, 78, 0 },
		{ "LeftShoulder", 18, 0, -10 },
		{ "LeftElbow", 84, 0, 0 },
		{ "LeftElbow", 0, -78, 0 },
		{ "RightHip", 0, 0, 7 },
		{ "RightAnkle", 0, 0, -7 },
		{ "LeftHip", 0, 0, -7 },
		{ "LeftAnkle", 0, 0, 7 },
	},
	-- Relaxed: right hand behind the head, weight on one leg, head turned to the side.
	Cool = {
		{ "Waist", -4, 10, 0 },
		{ "Neck", 4, -18, 0 },
		{ "RightShoulder", -8, 0, 165 },
		{ "RightElbow", 0, 0, 120 },
		{ "LeftShoulder", 0, 0, -6 },
		{ "RightHip", 0, 0, 7 },
		{ "RightAnkle", 0, 0, -7 },
		{ "LeftHip", 6, 0, -3 },
		{ "LeftKnee", -10, 0, 0 },
		{ "LeftAnkle", 4, 0, 3 },
	},
} :: { [string]: { Bend } }

local function rad(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- Poses the statue: moves the parts only (the joints are gone by now).
local function pose(model: Model, carriedBy: { [BasePart]: BasePart }, poseName: string)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local r6Bends = if model:FindFirstChild("UpperTorso") then nil else ChampionMonuments.PosesR6[poseName]
	local bends = r6Bends or ChampionMonuments.Poses[poseName] or ChampionMonuments.Poses.Hero
	if not root then
		return
	end
	local basis = root.CFrame
	-- Named body parts plus the accessories hanging on them.
	local function group(names: { string }): { BasePart }
		local set = {}
		for _, name in names do
			local part = model:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				set[part] = true
			end
		end
		local list = {}
		for part in set do
			table.insert(list, part)
		end
		for handle, body in carriedBy do
			if set[body] then
				table.insert(list, handle)
			end
		end
		return list
	end
	local r15 = model:FindFirstChild("UpperTorso") ~= nil
	local torso = model:FindFirstChild("Torso")
	for _, bend in bends do
		local rotation = rad(bend[2], bend[3], bend[4])
		if r15 then
			local joint = JOINTS[bend[1]]
			local part = joint and model:FindFirstChild(joint.Pivot[1])
			local attachment = part and part:FindFirstChild(joint.Pivot[2])
			if joint and attachment and attachment:IsA("Attachment") then
				turn(group(joint.Parts), attachment.WorldPosition, rotation, basis)
			end
		elseif torso and torso:IsA("BasePart") then
			local joint = R6_JOINTS[bend[1]]
			if joint then
				local corner = torso.CFrame:PointToWorldSpace(
					Vector3.new(torso.Size.X * joint.Corner[1], torso.Size.Y * joint.Corner[2], 0)
				)
				turn(group({ joint.Part }), corner, rotation, basis)
			end
		end
	end
end

-- Lays the avatar's parts out from its joints, from the root outward. A model straight from
-- CreateHumanoidModelFromUserId is unparented, so nothing has solved its joints yet. Reads
-- AnimationConstraint attachments (the R15 joint since the Avatar Joint Upgrade) or Motor6D C0/C1.
local function assemble(avatar: Model, root: BasePart)
	local links: { [BasePart]: { { Child: BasePart, Place: () -> CFrame } } } = {}
	local function link(parent: BasePart?, child: BasePart?, place: () -> CFrame)
		if parent and child then
			links[parent] = links[parent] or {}
			table.insert(links[parent], { Child = child, Place = place })
		end
	end
	for _, item in avatar:GetDescendants() do
		if item:IsA("AnimationConstraint") then
			local a0, a1 = item.Attachment0, item.Attachment1
			if a0 and a1 then
				local p0, p1 = a0.Parent, a1.Parent
				if p0 and p0:IsA("BasePart") and p1 and p1:IsA("BasePart") then
					link(p0, p1, function()
						return a0.WorldCFrame * a1.CFrame:Inverse()
					end)
				end
			end
		elseif item:IsA("Motor6D") then
			local motor = item
			link(motor.Part0, motor.Part1, function()
				return (motor.Part0 :: BasePart).CFrame * motor.C0 * motor.C1:Inverse()
			end)
		end
	end
	local queue, seen = { root }, { [root] = true }
	while #queue > 0 do
		local part = table.remove(queue, 1) :: BasePart
		for _, edge in links[part] or {} do
			if not seen[edge.Child] then
				seen[edge.Child] = true
				edge.Child.CFrame = edge.Place()
				table.insert(queue, edge.Child)
			end
		end
	end
	-- Accessories onto the parts they are welded to (Part0 * C0 = Part1 * C1).
	for _, item in avatar:GetDescendants() do
		if item:IsA("Weld") and item.Part0 and item.Part1 then
			local a, b = item.Part0 :: BasePart, item.Part1 :: BasePart
			if a.Parent and a.Parent:IsA("Accessory") then
				a.CFrame = b.CFrame * item.C1 * item.C0:Inverse()
			elseif b.Parent and b.Parent:IsA("Accessory") then
				b.CFrame = a.CFrame * item.C0 * item.C1:Inverse()
			end
		end
	end
end

-- The player's avatar as a still statue on the Seals plinth, or nil if Roblox can't build it.
-- Where a posed hand is: the R15 hand part, or the far end of an R6 arm.
local function handPoint(model: Model, side: string): Vector3?
	local hand = model:FindFirstChild(side .. "Hand")
	if hand and hand:IsA("BasePart") then
		return hand.Position
	end
	local arm = model:FindFirstChild(side .. " Arm")
	if arm and arm:IsA("BasePart") then
		return arm.CFrame:PointToWorldSpace(Vector3.new(0, -arm.Size.Y * 0.4, 0))
	end
	return nil
end

-- A glowing sealed-curse orb held between the hands (the Seal pose), with violet motes.
local function addSealOrb(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart")
	local right, left = handPoint(model, "Right"), handPoint(model, "Left")
	if not (root and root:IsA("BasePart") and right and left) then
		return
	end
	local at = root.CFrame.Rotation
		+ (right + left) / 2
		+ root.CFrame.LookVector * ORB_FORWARD * STATUE_SCALE
		+ Vector3.new(0, ORB_RISE * STATUE_SCALE, 0)
	local orb = Instance.new("Model")
	orb.Name = "SealOrb"
	local function ball(name: string, diameter: number, color: Color3, material: Enum.Material): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * diameter * STATUE_SCALE
		part.CFrame = at
		part.Color = color
		part.Material = material
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = orb
		return part
	end
	local core = ball("Core", ORB_CORE, ORB_CORE_COLOR, Enum.Material.Neon)
	ball("Shell", ORB_SHELL, ORB_SHELL_COLOR, Enum.Material.ForceField)
	local light = Instance.new("PointLight")
	light.Color = ORB_GLOW
	light.Range = 10
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = core
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(Color3.fromRGB(190, 140, 255), Color3.fromRGB(255, 220, 160))
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new(0.1, 1)
	motes.Lifetime = NumberRange.new(0.8, 1.4)
	motes.Rate = 14
	motes.Speed = NumberRange.new(1, 2.2)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Parent = core
	orb.Parent = model
end

local function buildStatue(userId: number, poseName: string, at: CFrame): Model?
	local ok, model = pcall(Players.CreateHumanoidModelFromUserId, Players, userId)
	if not ok or not model then
		warn(`[ChampionMonuments] statue for {userId} failed: {model}`)
		return nil
	end
	local avatar = model :: Model
	avatar.Name = "ChampionStatue"
	avatar:ScaleTo(STATUE_SCALE)
	local rootPart = avatar:FindFirstChild("HumanoidRootPart")
	if rootPart and rootPart:IsA("BasePart") then
		rootPart.CFrame = CFrame.new()
		assemble(avatar, rootPart)
	end
	-- Which body part each accessory hangs on, read before the welds go.
	local carriedBy: { [BasePart]: BasePart } = {}
	for _, item in avatar:GetDescendants() do
		if item:IsA("Weld") or item:IsA("WeldConstraint") then
			local a, b = item.Part0, item.Part1
			if a and b then
				if a.Parent and a.Parent:IsA("Accessory") then
					carriedBy[a] = b
				elseif b.Parent and b.Parent:IsA("Accessory") then
					carriedBy[b] = a
				end
			end
		end
	end
	-- A statue: no joints, no scripts, nothing that simulates.
	for _, item in avatar:GetDescendants() do
		if item:IsA("JointInstance") or item:IsA("Constraint") or item:IsA("WeldConstraint") or item:IsA("BaseScript") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
		end
	end
	local humanoid = avatar:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.EvaluateStateMachine = false
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			animator:Destroy()
		end
	end
	pose(avatar, carriedBy, poseName)
	if poseName == "Seal" then
		addSealOrb(avatar)
	end
	-- Stand it on the plinth: the lowest point of the posed body on the plinth top.
	local root = avatar:FindFirstChild("HumanoidRootPart") :: BasePart?
	local bottom = math.huge
	for _, item in avatar:GetDescendants() do
		if item:IsA("BasePart") and item.Transparency < 1 and not (item.Parent and item.Parent:IsA("Accessory")) then
			-- The lowest corner of the part's box.
			local low = item.Position.Y
				- math.abs(item.CFrame.RightVector.Y) * item.Size.X / 2
				- math.abs(item.CFrame.UpVector.Y) * item.Size.Y / 2
				- math.abs(item.CFrame.LookVector.Y) * item.Size.Z / 2
			bottom = math.min(bottom, low)
		end
	end
	if not root or bottom == math.huge then
		avatar:Destroy()
		return nil
	end
	-- Moved part by part (an avatar's pivot follows its PrimaryPart, not a WorldPivot we set).
	local feet = CFrame.new(root.Position.X, bottom, root.Position.Z) * root.CFrame.Rotation
	local move = at * feet:Inverse()
	for _, item in avatar:GetDescendants() do
		if item:IsA("BasePart") then
			item.CFrame = move * item.CFrame
		end
	end
	return avatar
end

-- API -------------------------------------------------------------------------------------------

function ChampionMonuments.Init()
	local built = Instance.new("Folder")
	built.Name = "ChampionMonuments"
	plates.Rarest = buildPlate(built, "Rarest", "BEST FIND")
	plates.Seals = buildPlate(built, "Seals", "MOST SEALS")
	buildFlames(built, topOf("Seals"))
	built.Parent = workspace
	folder = built
	ChampionMonuments.SetRarest(nil)
	ChampionMonuments.SetSeals(nil)
end

-- The rarest relic in the game and who found it (nil: nobody yet).
function ChampionMonuments.SetRarest(info: RarestInfo?)
	local plate = plates.Rarest
	local relic = if info then RelicConfig.ById[info.RelicId] else nil
	if not plate then
		return
	end
	if not info or not relic then
		plate.Main.Text = "Unclaimed"
		plate.Main.TextColor3 = PAPER
		plate.Sub.Text = "Find a rare relic to claim this plinth"
		if relicPart then
			relicPart:Destroy()
			relicPart = nil
		end
		relicShown = nil
		return
	end
	local tier = RarityConfig.Get(relic.Tier)
	local color = if tier then Color3.fromHex(tier.Color) else PAPER
	local mutation = if info.Mutation then MutationConfig.ById[info.Mutation] else nil
	plate.Main.Text = BestFind.title(relic.Name, info.Size, if mutation then mutation.Name else nil)
	plate.Main.TextColor3 = if mutation then Color3.fromHex(mutation.Color) else color
	plate.Sub.Text = `{if tier then tier.Name else relic.Tier}  ·  1 in {Format.number(info.OneIn)}  ·  found by {info.Name}`
	local shownKey = `{relic.Id}|{info.Size or ""}|{info.Mutation or ""}`
	if relicShown == shownKey and relicPart then
		return
	end
	if relicPart then
		relicPart:Destroy()
		relicPart = nil
	end
	local part = RelicModels.build(relic.Id, CFrame.new(), RELIC_SCALE)
	if not part then
		return
	end
	local scale = RELIC_SCALE
	local longest = math.max(part.Size.X, part.Size.Y, part.Size.Z)
	if longest > RELIC_MAX then
		part:Destroy()
		scale = RELIC_SCALE * RELIC_MAX / longest
		part = RelicModels.build(relic.Id, CFrame.new(), scale)
		if not part then
			return
		end
	end
	local display = part :: BasePart
	-- Its lowest corner RELIC_GAP over the plinth.
	local low = math.abs(display.CFrame.RightVector.Y) * display.Size.X / 2
		+ math.abs(display.CFrame.UpVector.Y) * display.Size.Y / 2
		+ math.abs(display.CFrame.LookVector.Y) * display.Size.Z / 2
	display.CFrame = topOf("Rarest") * CFrame.new(0, low + RELIC_GAP, 0) * display.CFrame.Rotation
	display.Name = "RelicDisplay"
	-- Read by the client's PedestalAuras: the relic's own aura at a normal size.
	display:SetAttribute("RelicId", relic.Id)
	display:SetAttribute("DisplayScale", scale)
	display:SetAttribute("AuraBoost", RELIC_AURA)
	display:SetAttribute("Size", SizeConfig.normalize(info.Size))
	display:SetAttribute("Mutation", info.Mutation) -- exclusive variants wear their own aura
	if mutation then
		-- Rolling mutations: sparkles and a light in the mutation's colour, like a pedestal.
		local mutationColor = Color3.fromHex(mutation.Color)
		BuildUtil.sparkles(display, mutationColor, 14)
		BuildUtil.light(display, mutationColor, 18, 2)
	end
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 16
	glow.Brightness = 1.2
	glow.Shadows = false
	glow.Parent = display
	display.Parent = folder
	relicPart = display
	relicShown = shownKey
end

-- The player with the most Seals in the game (nil: nobody yet). Building the statue yields, so it
-- happens in its own thread; a newer champion arriving meanwhile wins.
function ChampionMonuments.SetSeals(info: SealsInfo?)
	local plate = plates.Seals
	if not plate then
		return
	end
	lastSeals = info
	if not info then
		plate.Main.Text = "Unclaimed"
		plate.Sub.Text = "Seal curses to claim this plinth"
	else
		plate.Main.Text = info.Name
		plate.Sub.Text = `{Format.number(info.Seals)} Seals`
	end
	local userId = if info and info.UserId > 0 then info.UserId else nil
	if not userId then
		-- Always clear, even when a failed build left statueWanted nil over an old statue.
		statueBuild += 1
		statueWanted = nil
		if statue then
			statue:Destroy()
			statue = nil
		end
		statueUserId = nil
		return
	end
	if userId == statueWanted then
		return
	end
	statueWanted = userId
	statueBuild += 1
	local build = statueBuild
	task.spawn(function()
		local spot = Config.Hub.Monuments.Seals
		local inward = if spot[1] < 0 then -1 else 1
		local at = topOf("Seals") * CFrame.Angles(0, math.rad(STATUE_TURN * inward), 0)
		local built = buildStatue(userId, currentPose, at)
		if build ~= statueBuild then
			-- A newer champion or pose was asked for while this one built.
			if built then
				built:Destroy()
			end
			return
		end
		if not built then
			-- Try again on the next board read.
			statueWanted = nil
			return
		end
		if statue then
			statue:Destroy()
		end
		statue = built
		statueUserId = userId
		built.Parent = folder
	end)
end

-- Rebuilds the statue in another pose (Studio: /statuepose). Returns false for an unknown pose.
function ChampionMonuments.SetPose(poseName: string): boolean
	if not ChampionMonuments.Poses[poseName] then
		return false
	end
	currentPose = poseName
	statueWanted = nil
	ChampionMonuments.SetSeals(lastSeals)
	return true
end

function ChampionMonuments.CurrentPose(): string
	return currentPose
end

-- R6 avatars have one-piece arms, so poses that fold forearms get a straight-arm version here.
ChampionMonuments.PosesR6 = {
	-- Both arms reach forward and meet in front of the chest.
	Seal = {
		{ "Neck", -6, 0, 0 },
		{ "RightShoulder", 88, 0, -14 },
		{ "LeftShoulder", 88, 0, 14 },
		{ "RightHip", 0, 0, 8 },
		{ "LeftHip", 0, 0, -8 },
	},
} :: { [string]: { Bend } }

-- Pose names in a fixed order, for cycling.
ChampionMonuments.PoseOrder = { "Hero", "Seal", "Challenge", "Crossed", "Cool" }

-- A loose statue of `userId` in `poseName`, standing at `at` (Studio pose previews), or nil.
function ChampionMonuments.PreviewStatue(userId: number, poseName: string, at: CFrame): Model?
	return buildStatue(userId, poseName, at)
end

-- For DebugCommands / tests: who the statue shows.
function ChampionMonuments.StatueUserId(): number?
	return statueUserId
end

return ChampionMonuments
