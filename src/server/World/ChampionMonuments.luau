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
local Format = require(ReplicatedStorage.Shared.Format)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicModels = require(ReplicatedStorage.Shared.RelicModels)
local HubBuilder = require(script.Parent.HubBuilder)

local ChampionMonuments = {}

export type RarestInfo = { UserId: number, Name: string, RelicId: string, OneIn: number }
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

type Plate = { Main: TextLabel, Sub: TextLabel }

local folder: Folder? = nil
local plates: { [string]: Plate } = {}
local relicPart: BasePart? = nil
local relicShown: string? = nil
local statue: Model? = nil
local statueUserId: number? = nil
local statueWanted: number? = nil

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

local function rad(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- The same hero pose for an R6 avatar (one-piece limbs, pivots at the torso's corners).
local function poseR6(model: Model, basis: CFrame, group: ({ string }) -> { BasePart })
	local torso = model:FindFirstChild("Torso")
	if not (torso and torso:IsA("BasePart")) then
		return
	end
	local function corner(x: number, y: number): Vector3
		return torso.CFrame:PointToWorldSpace(Vector3.new(torso.Size.X * x, torso.Size.Y * y, 0))
	end
	turn(group({ "Right Arm" }), corner(0.5, 0.25), rad(-12, 0, 160), basis)
	turn(group({ "Left Arm" }), corner(-0.5, 0.25), rad(10, 0, -30), basis)
	turn(group({ "Right Leg" }), corner(0.25, -0.5), rad(0, 0, 9), basis)
	turn(group({ "Left Leg" }), corner(-0.25, -0.5), rad(0, 0, -9), basis)
end

-- A hero pose: chest up, right fist raised to the sky, left hand on the hip, feet planted wide.
-- Moves the parts only (the joints are gone by now).
local function pose(model: Model, carriedBy: { [BasePart]: BasePart })
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local basis = root.CFrame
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
	if not model:FindFirstChild("UpperTorso") then
		poseR6(model, basis, group)
		return
	end
	local function at(partName: string, attachmentName: string): Vector3?
		local part = model:FindFirstChild(partName)
		local attachment = part and part:FindFirstChild(attachmentName)
		return if attachment and attachment:IsA("Attachment") then attachment.WorldPosition else nil
	end
	local function bend(names: { string }, partName: string, attachmentName: string, rotation: CFrame)
		local pivot = at(partName, attachmentName)
		if pivot then
			turn(group(names), pivot, rotation, basis)
		end
	end
	local rightArm = { "RightUpperArm", "RightLowerArm", "RightHand" }
	local leftArm = { "LeftUpperArm", "LeftLowerArm", "LeftHand" }
	local upper = { "UpperTorso", "Head" }
	for _, name in rightArm do
		table.insert(upper, name)
	end
	for _, name in leftArm do
		table.insert(upper, name)
	end
	-- Chest out, chin up.
	bend(upper, "UpperTorso", "WaistRigAttachment", rad(5, 0, 0))
	bend({ "Head" }, "Head", "NeckRigAttachment", rad(10, 0, 0))
	-- Right fist to the sky, a little forward, the elbow nearly straight.
	bend(rightArm, "RightUpperArm", "RightShoulderRigAttachment", rad(-12, 0, 160))
	bend({ "RightLowerArm", "RightHand" }, "RightLowerArm", "RightElbowRigAttachment", rad(0, 0, 14))
	-- Left elbow out, forearm back in to the hip.
	bend(leftArm, "LeftUpperArm", "LeftShoulderRigAttachment", rad(10, 0, -42))
	bend({ "LeftLowerArm", "LeftHand" }, "LeftLowerArm", "LeftElbowRigAttachment", rad(0, 0, 105))
	-- Feet planted wide, soles flat.
	bend({ "RightUpperLeg", "RightLowerLeg", "RightFoot" }, "RightUpperLeg", "RightHipRigAttachment", rad(0, 0, 10))
	bend({ "RightFoot" }, "RightFoot", "RightAnkleRigAttachment", rad(0, 0, -10))
	bend({ "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }, "LeftUpperLeg", "LeftHipRigAttachment", rad(0, 0, -10))
	bend({ "LeftFoot" }, "LeftFoot", "LeftAnkleRigAttachment", rad(0, 0, 10))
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
local function buildStatue(userId: number): Model?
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
	pose(avatar, carriedBy)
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
	local spot = Config.Hub.Monuments.Seals
	local inward = if spot[1] < 0 then -1 else 1
	local move = topOf("Seals") * CFrame.Angles(0, math.rad(STATUE_TURN * inward), 0) * feet:Inverse()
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
	plates.Rarest = buildPlate(built, "Rarest", "RAREST FIND")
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
	plate.Main.Text = relic.Name
	plate.Main.TextColor3 = color
	plate.Sub.Text = `{if tier then tier.Name else relic.Tier}  ·  1 in {Format.number(info.OneIn)}  ·  found by {info.Name}`
	if relicShown == relic.Id and relicPart then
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
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 16
	glow.Brightness = 1.2
	glow.Shadows = false
	glow.Parent = display
	display.Parent = folder
	relicPart = display
	relicShown = relic.Id
end

-- The player with the most Seals in the game (nil: nobody yet). Building the statue yields, so it
-- happens in its own thread; a newer champion arriving meanwhile wins.
function ChampionMonuments.SetSeals(info: SealsInfo?)
	local plate = plates.Seals
	if not plate then
		return
	end
	if not info then
		plate.Main.Text = "Unclaimed"
		plate.Sub.Text = "Seal curses to claim this plinth"
	else
		plate.Main.Text = info.Name
		plate.Sub.Text = `{Format.number(info.Seals)} Seals`
	end
	local userId = if info and info.UserId > 0 then info.UserId else nil
	if userId == statueWanted then
		return
	end
	statueWanted = userId
	if not userId then
		if statue then
			statue:Destroy()
			statue = nil
		end
		statueUserId = nil
		return
	end
	task.spawn(function()
		local built = buildStatue(userId)
		if statueWanted ~= userId then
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

-- For DebugCommands / tests: who the statue shows.
function ChampionMonuments.StatueUserId(): number?
	return statueUserId
end

return ChampionMonuments
