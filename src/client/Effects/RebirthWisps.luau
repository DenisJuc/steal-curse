-- Rebirth companions (Dec 10, third pass). History: Dec 9 spirit flames circling the head; then a
-- tiered aura (Denis: "i dont want to use auras on the player, i just want something cool rotating
-- around the character"); then a gyroscope of thin rings ("better but still something is not
-- satisfying"). Now two looks to choose between ("do both spirit and lantern so i can choose
-- between", "dont limit yourself to surrounding yourself and orbiting around you"), picked per
-- player in Settings (ClientSettings "RebirthLook"):
--
--   Seals: ofuda paper slips. Standing still they fan out behind your back like paper wings,
--   breathing and fluttering; on the move they stream after you as a paper tail along the path you
--   took. A rebirth whirls them round you, then they snap back into the fan with a burst of ink.
--   Lanterns: little shrine lanterns with a glowing paper body. Standing still they hang about you
--   in a loose cluster at shoulder and head height; walking, they follow in single file like a
--   night procession, swinging as they go. A rebirth lifts them high and flares them bright.
--
-- Counting (same for both): a small prop is one Rebirth and a big one (folded bundle, big
-- lantern) is five, at most 4 of each (R24+). The tier colour (blue, violet, gold, crimson, cyan,
-- pink) comes from the Rebirth count; higher tiers glow more. Built on this client for every
-- character (client-only parts in a workspace folder); each prop is one anchored part with its
-- trim welded on, moved once a frame; hidden far from the camera; Low effects drops the sparkles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientSettings = require(ReplicatedStorage.Shared.ClientSettings)
local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)
local WardrobePreview = require(script.Parent.WardrobePreview)

local RebirthWisps = {}

local GOLD_EVERY = 5
local MAX_EACH = 4
local MAX_DISTANCE = 90
-- Sparkles cost the most: only on players this near.
local SPARKLE_DISTANCE = 45
-- With no torso to go by: the chest of a 5-stud body standing on the ground under the root.
local BODY_HEIGHT = 5
local CHEST = 0.35
-- Path samples kept per player (the trail follows the way they walked).
local PATH_STEP = 0.3
local PATH_MAX = 90
-- Walking speed (studs/s) at which the props have fully switched to following.
local FOLLOW_SPEED = 9
local SURGE_SECONDS = 2.6
local PAPER = Color3.fromRGB(242, 234, 214)
local INK = Color3.fromRGB(34, 28, 36)
local WOOD = Color3.fromRGB(58, 30, 34)
-- Dec 10 (Denis + GPT 6.2): 封 was everywhere; it stays on the loading screen, the intro seal, the
-- seal rank badge and banner and the base seals. Rebirth companions carry 魂 (soul).
local GLYPH = "魂"
local DEFAULT_LOOK = "Seals"

-- From this many Rebirths: this colour, and this much glow (0..1).
export type Tier = { From: number, Color: Color3, Glow: number, Name: string }
RebirthWisps.Tiers = {
	{ From = 1, Color = Color3.fromRGB(80, 170, 255), Glow = 0, Name = "Spirit" },
	{ From = 3, Color = Color3.fromRGB(175, 100, 255), Glow = 0.2, Name = "Violet" },
	{ From = 6, Color = Color3.fromRGB(255, 190, 45), Glow = 0.4, Name = "Golden" },
	{ From = 10, Color = Color3.fromRGB(255, 70, 95), Glow = 0.6, Name = "Crimson" },
	{ From = 16, Color = Color3.fromRGB(90, 235, 255), Glow = 0.8, Name = "Celestial" },
	{ From = 25, Color = Color3.fromRGB(255, 110, 220), Glow = 1, Name = "Cosmic" },
} :: { Tier }

-- How many big (5) and small (1) props a Rebirth count shows.
function RebirthWisps.counts(rebirths: number): (number, number)
	local big = math.min(rebirths // GOLD_EVERY, MAX_EACH)
	local small = math.min(rebirths - big * GOLD_EVERY, MAX_EACH)
	return big, math.max(small, 0)
end

-- The tier worn at this many Rebirths (nil before the first).
function RebirthWisps.tier(rebirths: number): Tier?
	local found = nil
	for _, tier in RebirthWisps.Tiers do
		if rebirths >= tier.From then
			found = tier
		end
	end
	return found
end

-- The look this player picked (their saved setting, mirrored to an attribute everyone sees),
-- if they have unlocked it.
function RebirthWisps.look(player: Player): string
	local value = ClientSettings.sanitize("RebirthLook", player:GetAttribute("Setting_RebirthLook"))
	local rebirths = player:GetAttribute("Rebirths")
	local count = if type(rebirths) == "number" then rebirths else 0
	if type(value) == "string" and ClientSettings.allowed("RebirthLook", value, count) then
		return value
	end
	return DEFAULT_LOOK
end

type Prop = {
	Root: BasePart,
	Parts: { BasePart },
	Guis: { SurfaceGui },
	Sparkle: ParticleEmitter?,
	Burst: ParticleEmitter?,
	Big: boolean,
	Order: number,
	Pos: Vector3?,
	Rot: CFrame,
	Vel: Vector3,
}
type Entry = {
	Root: BasePart,
	Torso: BasePart?,
	Humanoid: Humanoid?,
	Key: string,
	Look: string,
	Tier: Tier,
	Props: { Prop },
	Path: { Vector3 },
	Moving: number,
	SurgeUntil: number,
	Snapped: boolean,
	Visible: boolean,
	Sparkles: boolean,
	Low: boolean,
}

local function quietPart(name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	return part
end

-- Trim rides the prop's root part: welded at this offset, unanchored, moved with it for free.
local function attach(prop: Prop, part: BasePart, offset: CFrame)
	part.Anchored = false
	part.CFrame = prop.Root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = prop.Root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = prop.Root
	table.insert(prop.Parts, part)
end

local function newProp(root: BasePart, big: boolean, order: number): Prop
	return {
		Root = root,
		Parts = { root },
		Guis = {},
		Sparkle = nil,
		Burst = nil,
		Big = big,
		Order = order,
		Pos = nil,
		Rot = CFrame.identity,
		Vel = Vector3.zero,
	}
end

local function sparkles(part: BasePart, color: Color3, rate: number, size: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.6
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.6, 1.1)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(0.3, 0.8)
	emitter.SpreadAngle = Vector2.new(40, 40)
	emitter.Acceleration = Vector3.new(0, 1.4, 0)
	emitter.Parent = part
	return emitter
end

-- A paper face: thin tier-coloured border, the stamp disc and the glyph. On both sides of a slip.
local function paperFace(prop: Prop, part: BasePart, face: Enum.NormalId, tier: Tier, big: boolean)
	local surface = Instance.new("SurfaceGui")
	surface.Name = "Face"
	surface.Face = face
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(100, 160)
	-- Lit like paper by a lantern, not by the night (it read violet-grey in the dark hub).
	surface.LightInfluence = 0.4 - tier.Glow * 0.35
	surface.Brightness = 1.1 + tier.Glow * 1.2
	local sheet = Instance.new("Frame")
	sheet.BorderSizePixel = 0
	sheet.Size = UDim2.fromScale(1, 1)
	sheet.BackgroundColor3 = PAPER
	sheet.Parent = surface
	local border = Instance.new("Frame")
	border.BackgroundTransparency = 1
	border.Position = UDim2.fromOffset(8, 8)
	border.Size = UDim2.new(1, -16, 1, -16)
	border.Parent = surface
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = if big then 7 else 5
	stroke.Color = tier.Color
	stroke.Parent = border
	local stamp = Instance.new("Frame")
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Position = UDim2.fromScale(0.5, 0.55)
	stamp.Size = UDim2.fromOffset(70, 70)
	stamp.BackgroundColor3 = tier.Color
	stamp.Parent = surface
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = stamp
	local glyph = Instance.new("TextLabel")
	glyph.BackgroundTransparency = 1
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromScale(0.8, 0.8)
	glyph.Font = Enum.Font.GothamBlack
	glyph.Text = GLYPH
	glyph.TextScaled = true
	glyph.TextColor3 = PAPER
	glyph.Parent = stamp
	local band = Instance.new("Frame")
	band.BorderSizePixel = 0
	band.Position = UDim2.fromOffset(8, 8)
	band.Size = UDim2.new(1, -16, 0, 14)
	band.BackgroundColor3 = INK
	band.Parent = surface
	surface.Parent = part
	table.insert(prop.Guis, surface)
end

-- A slip (one Rebirth) or a bound bundle of five (thicker, wrapped in a glowing cord).
local function seal(folder: Instance, tier: Tier, big: boolean, order: number, low: boolean): Prop
	local size = if big then Vector3.new(0.98, 1.55, 0.24) else Vector3.new(0.78, 1.24, 0.05)
	local root = quietPart("Seal", size, PAPER)
	local prop = newProp(root, big, order)
	paperFace(prop, root, Enum.NormalId.Front, tier, big)
	paperFace(prop, root, Enum.NormalId.Back, tier, big)
	if big then
		local cord = quietPart("Cord", Vector3.new(size.X + 0.06, 0.12, size.Z + 0.06), tier.Color, Enum.Material.Neon)
		attach(prop, cord, CFrame.new(0, -0.45, 0))
	end
	-- From the gold tier a glowing edge shows round the paper.
	if tier.Glow >= 0.4 then
		local edge = quietPart(
			"Edge",
			Vector3.new(size.X + 0.12, size.Y + 0.12, size.Z * 0.5),
			tier.Color,
			Enum.Material.Neon
		)
		edge.Transparency = 0.25
		attach(prop, edge, CFrame.identity)
	end
	-- Ink flecks for the rebirth snap.
	local burst = sparkles(root, tier.Color:Lerp(INK, 0.35), 0, 0.28)
	burst.Enabled = false
	burst.Speed = NumberRange.new(4, 7)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Acceleration = Vector3.new(0, -4, 0)
	burst.Lifetime = NumberRange.new(0.35, 0.6)
	prop.Burst = burst
	if not low and tier.Glow >= 0.6 then
		prop.Sparkle = sparkles(root, tier.Color, 3, 0.18)
	end
	root.Parent = folder
	return prop
end

-- A chochin lantern: glowing paper body in the tier tint, dark ribs, wooden caps, a hook; big ones
-- are larger with a glowing tassel.
local function lantern(folder: Instance, tier: Tier, big: boolean, order: number, low: boolean): Prop
	local scale = if big then 1.75 else 1.3
	local glow = PAPER:Lerp(tier.Color, 0.72 + tier.Glow * 0.15)
	local root = quietPart("Lantern", Vector3.new(0.62, 0.78, 0.62) * scale, glow, Enum.Material.Neon)
	root.Transparency = 0.08
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = root
	local prop = newProp(root, big, order)
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	for _, y in { -0.16, 0.16 } do
		local rib = quietPart("Rib", Vector3.new(0.04, 0.6, 0.6) * scale, INK)
		rib.Shape = Enum.PartType.Cylinder
		attach(prop, rib, CFrame.new(0, y * scale, 0) * upright)
	end
	for _, y in { -0.42, 0.42 } do
		local cap = quietPart("Cap", Vector3.new(0.1, 0.36, 0.36) * scale, WOOD)
		cap.Shape = Enum.PartType.Cylinder
		attach(prop, cap, CFrame.new(0, y * scale, 0) * upright)
	end
	local hook = quietPart("Hook", Vector3.new(0.05, 0.22, 0.05) * scale, WOOD)
	attach(prop, hook, CFrame.new(0, 0.56 * scale, 0))
	if big then
		local tassel = quietPart("Tassel", Vector3.new(0.08, 0.34, 0.08) * scale, tier.Color, Enum.Material.Neon)
		attach(prop, tassel, CFrame.new(0, -0.64 * scale, 0))
	end
	if not low then
		prop.Sparkle = sparkles(root, tier.Color:Lerp(Color3.new(1, 1, 1), 0.3), 2 + tier.Glow * 4, 0.14 * scale)
	end
	root.Parent = folder
	return prop
end

-- Where the chest is: the torso (R15 UpperTorso, R6 Torso), else worked out from the root.
local function chest(entry: Entry): Vector3
	local torso = entry.Torso
	if torso and torso.Parent then
		return torso.Position
	end
	local root = entry.Root
	local hip = if entry.Humanoid then entry.Humanoid.HipHeight else 2
	local feet = root.Position.Y - root.Size.Y / 2 - hip
	return Vector3.new(root.Position.X, feet + BODY_HEIGHT / 2 + CHEST, root.Position.Z)
end

-- The point `distance` studs back along the path the player walked (straight out behind them once
-- the path runs out), and the way the path heads there.
local function alongPath(entry: Entry, from: Vector3, behind: Vector3, distance: number): (Vector3, Vector3)
	local path = entry.Path
	local prev = from
	local left = distance
	for i = #path, 1, -1 do
		local point = path[i]
		local step = point - prev
		local length = step.Magnitude
		if length > 1e-3 then
			if length >= left then
				return prev + step * (left / length), -step / length
			end
			left -= length
			prev = point
		end
	end
	return prev + behind * left, -behind
end

local function smooth(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

-- Where each prop wants to be this frame (position and facing), for both looks.
local function targetOf(entry: Entry, prop: Prop, n: number, basis: CFrame, now: number): (Vector3, CFrame)
	local i = prop.Order
	local k = i - 1
	local t = if n == 1 then 0 else k / (n - 1) * 2 - 1
	local moving = entry.Moving
	local centre = basis.Position
	if entry.Look == "Lanterns" then
		-- Standing: a loose cluster about the shoulders, each drifting and bobbing on its own.
		local angle = t * math.min(2.1, 0.55 * (n - 1)) + 0.25 * math.sin(now * 0.35 + i * 1.9)
		local radius = 2.6 + 0.25 * math.sin(now * 0.5 + i)
		local height = (if prop.Big then 1.9 else 0.9 + (k % 2) * 0.6) + 0.22 * math.sin(now * 1.15 + i * 1.7)
		local idle = basis * Vector3.new(math.sin(angle) * radius, height, math.cos(angle) * radius)
		local spin = CFrame.Angles(0, now * 0.4 + i, 0)
		if moving < 1e-3 then
			return idle, spin
		end
		-- Walking: single file behind, at head height, bobbing like hung lanterns.
		local point = alongPath(entry, centre, basis.ZVector, 2.1 + k * 1.55)
		local follow = point + Vector3.new(0, 1.5 + 0.2 * math.sin(now * 2.2 + i * 1.3), 0)
		return idle:Lerp(follow, moving), spin
	end
	-- Seals. Standing: a fan behind the back like paper wings, breathing and fluttering.
	local spread = math.min(1.5, 0.45 * (n - 1))
	local angle = t * spread
	local radius = (2 + 0.08 * n) * (1 + 0.04 * math.sin(now * 1.6))
	local offset = Vector3.new(math.sin(angle) * radius, 0.7 + (math.cos(angle) - 0.6) * radius * 0.8, 1.25)
	local idle = basis * offset
	local flutter = CFrame.Angles(0.16 * math.sin(now * 1.7 + i * 1.3), 0, 0.1 * math.sin(now * 2.3 + i))
	local idleRot = basis.Rotation * CFrame.Angles(0, 0, -angle) * flutter
	local position, rotation = idle, idleRot
	if moving >= 1e-3 then
		-- Moving: a paper tail streaming along the way you came, waving.
		local point, heading = alongPath(entry, centre, basis.ZVector, 1.4 + k * 1.05)
		local side = heading:Cross(Vector3.yAxis)
		if side.Magnitude > 1e-3 then
			side = side.Unit
		end
		local wave = side * 0.3 * math.sin(now * 3.1 + i * 0.9)
		local follow = point + wave + Vector3.new(0, 0.9 + 0.25 * math.sin(now * 2.6 + i * 1.1), 0)
		local followRot = CFrame.lookAt(Vector3.zero, -heading)
			* CFrame.Angles(-0.4 + 0.2 * math.sin(now * 3.4 + i), 0, 0.45 * math.sin(now * 4 + i))
		position = idle:Lerp(follow, moving)
		rotation = idleRot:Lerp(followRot, moving)
	end
	-- Rebirth: a whirl round you, easing back into place.
	local surge = math.clamp((entry.SurgeUntil - now) / SURGE_SECONDS, 0, 1)
	local whirl = math.clamp((surge - 0.25) / 0.3, 0, 1)
	if whirl > 0 then
		local spinAngle = k / n * math.pi * 2 + now * 7
		local around = Vector3.new(math.cos(spinAngle) * 2.8, 0.3 * math.sin(now * 5 + i), math.sin(spinAngle) * 2.8)
		local face = CFrame.lookAt(Vector3.zero, Vector3.new(math.cos(spinAngle), 0, math.sin(spinAngle)))
		whirl = whirl * whirl * (3 - 2 * whirl)
		position = position:Lerp(centre + around, whirl)
		rotation = rotation:Lerp(face, whirl)
	end
	return position, rotation
end

function RebirthWisps.Start()
	local folder = Instance.new("Folder")
	folder.Name = "RebirthWisps"
	folder.Parent = workspace
	local shown: { [Player]: Entry } = {}
	-- Rebirths last seen per player: a rise is a rebirth that just happened (surge).
	local lastRebirths: { [Player]: number } = {}
	-- When each player's surge ends, kept apart from their props so a respawn keeps it.
	local surgeUntil: { [Player]: number } = {}

	local function clear(player: Player)
		local entry = shown[player]
		if entry then
			for _, prop in entry.Props do
				prop.Root:Destroy()
			end
			shown[player] = nil
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		clear(player)
		lastRebirths[player] = nil
		surgeUntil[player] = nil
	end)

	-- Which players get props, of which look (twice a second).
	local check = 1
	-- A look tried on in the Wardrobe shows at once, with its rebirth flourish.
	WardrobePreview.Changed:Connect(function(kind: string)
		check = 1
		if kind == "Look" then
			surgeUntil[Players.LocalPlayer] = os.clock() + SURGE_SECONDS
		end
	end)
	RunService.Heartbeat:Connect(function(dt)
		check += dt
		if check < 0.5 then
			return
		end
		check = 0
		local low = Settings.LowEffects()
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local rebirths = player:GetAttribute("Rebirths")
			local count = if type(rebirths) == "number" then rebirths else 0
			-- Not loaded yet: no baseline, so their real count arriving is not a rebirth.
			local before = lastRebirths[player]
			if type(rebirths) == "number" then
				lastRebirths[player] = count
				if before and count > before then
					surgeUntil[player] = now + SURGE_SECONDS
				end
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local shownCount = WardrobePreview.Rebirths(player, count)
			local tier = RebirthWisps.tier(shownCount)
			if not tier or not (root and root:IsA("BasePart")) then
				clear(player)
				continue
			end
			local look = WardrobePreview.Look(player, RebirthWisps.look(player))
			local big, small = RebirthWisps.counts(shownCount)
			local key = `{look}|{big}|{small}|{low}|{tier.From}`
			local entry = shown[player]
			if not (entry and entry.Root == root and entry.Key == key) then
				local path = if entry and entry.Root == root then entry.Path else {}
				clear(player)
				local build = if look == "Lanterns" then lantern else seal
				local props: { Prop } = {}
				-- Big ones in the middle of the fan / at the front of the line.
				for _ = 1, big do
					table.insert(props, build(folder, tier, true, #props + 1, low))
				end
				for _ = 1, small do
					table.insert(props, build(folder, tier, false, #props + 1, low))
				end
				local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
				entry = {
					Root = root :: BasePart,
					Torso = if torso and torso:IsA("BasePart") then torso else nil,
					Humanoid = character:FindFirstChildOfClass("Humanoid"),
					Key = key,
					Look = look,
					Tier = tier,
					Props = props,
					Path = path,
					Moving = 0,
					SurgeUntil = 0,
					Snapped = true,
					Visible = true,
					Sparkles = not low,
					Low = low,
				}
				shown[player] = entry
			end
			local current = entry :: Entry
			-- Rig parts that arrived after the props were built.
			if not (current.Torso and current.Torso.Parent) then
				local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
				current.Torso = if torso and torso:IsA("BasePart") then torso else nil
			end
			if not current.Humanoid then
				current.Humanoid = character:FindFirstChildOfClass("Humanoid")
			end
			local surge = surgeUntil[player] or 0
			if surge ~= current.SurgeUntil then
				current.SurgeUntil = surge
				-- Only a rebirth still playing arms the snap (a rebuild must not replay an old one).
				current.Snapped = surge <= now
				-- The lanterns' chime as they rise (the seals sound when they snap back).
				if current.Look == "Lanterns" and surge > now and current.Props[1] then
					Sounds.Play("OfferingChime", current.Props[1].Root, 1.1)
				end
			end
		end
	end)

	-- Move every prop toward where it wants to be, with a little lag so it feels carried.
	RunService.RenderStepped:Connect(function(frameDt)
		local camera = workspace.CurrentCamera
		local from = if camera then camera.CFrame.Position else Vector3.zero
		local now = os.clock()
		local dt = math.min(frameDt, 0.1)
		for _, entry in shown do
			local root = entry.Root
			local centre = chest(entry)
			local distance = (centre - from).Magnitude
			-- A character being removed (respawn) hides at once; the next pass rebuilds or clears it.
			-- A shrine picker hiding your character for a clear view hides its props too.
			local owner = root.Parent
			local visible = root:IsDescendantOf(workspace)
				and distance <= MAX_DISTANCE
				and not (owner and owner:GetAttribute("HiddenLocally") == true)
			if visible ~= entry.Visible then
				entry.Visible = visible
				for _, prop in entry.Props do
					-- Coming back into view: start from where they belong, not where they froze.
					prop.Pos = nil
					prop.Vel = Vector3.zero
					for _, part in prop.Parts do
						part.LocalTransparencyModifier = if visible then 0 else 1
					end
					for _, gui in prop.Guis do
						gui.Enabled = visible
					end
				end
			end
			local sparkle = visible and not entry.Low and distance <= SPARKLE_DISTANCE
			if sparkle ~= entry.Sparkles then
				entry.Sparkles = sparkle
				for _, prop in entry.Props do
					local emitter = prop.Sparkle
					if emitter then
						emitter.Enabled = sparkle
						if not sparkle then
							emitter:Clear()
						end
					end
				end
			end
			-- The path walked (kept even while hidden, so the line is right when they come back).
			local path = entry.Path
			local last = path[#path]
			if not last or (centre - last).Magnitude > 12 then
				-- A teleport: a fresh path, and the props start where they belong.
				table.clear(path)
				table.insert(path, centre)
				for _, prop in entry.Props do
					prop.Pos = nil
					prop.Vel = Vector3.zero
				end
			elseif (centre - last).Magnitude >= PATH_STEP then
				table.insert(path, centre)
				if #path > PATH_MAX then
					table.remove(path, 1)
				end
			end
			if not visible then
				continue
			end
			local velocity = root.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			local wantMoving = math.clamp((speed - 1.5) / FOLLOW_SPEED, 0, 1)
			local rate = if wantMoving > entry.Moving then 5 else 2.5
			entry.Moving += (wantMoving - entry.Moving) * smooth(rate, dt)
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 1e-3 then
				flat = -Vector3.zAxis
			end
			local basis = CFrame.lookAt(centre, centre + flat.Unit)
			local surge = math.clamp((entry.SurgeUntil - now) / SURGE_SECONDS, 0, 1)
			local lanterns = entry.Look == "Lanterns"
			local n = #entry.Props
			-- Seals: the moment the whirl gives way, they snap back with ink and a stamp.
			local snap = not entry.Snapped and not lanterns and surge < 0.3
			if snap and now - entry.SurgeUntil > 0.5 then
				-- Missed while out of view: dropped quietly.
				entry.Snapped = true
				snap = false
			end
			if snap then
				entry.Snapped = true
				if entry.Props[1] then
					Sounds.Play("Seal", entry.Props[1].Root, 1.15)
				end
			end
			local tint = PAPER:Lerp(entry.Tier.Color, 0.72 + entry.Tier.Glow * 0.15)
			for _, prop in entry.Props do
				local target, rotation = targetOf(entry, prop, n, basis, now)
				if lanterns and surge > 0 then
					-- Rebirth: the lanterns rise and flare, then drift back down.
					target += Vector3.new(0, 3.2 * math.sin(surge * math.pi * 0.5), 0)
				end
				local pos = prop.Pos
				if not pos or (target - pos).Magnitude > 30 then
					pos = target
				end
				local old = pos :: Vector3
				local follow = if lanterns
					then math.max(2.4, 5 - (prop.Order - 1) * 0.35)
					else math.max(4, 9 - (prop.Order - 1) * 0.6)
				local new = old:Lerp(target, smooth(follow, dt))
				prop.Vel = prop.Vel:Lerp((new - old) / math.max(dt, 1e-3), smooth(8, dt))
				prop.Pos = new
				-- Lanterns hang: they swing back against the way they move.
				if lanterns then
					local swing = prop.Vel:Cross(Vector3.yAxis)
					if swing.Magnitude > 0.05 then
						local angle = math.clamp(prop.Vel.Magnitude * 0.06, 0, 0.55)
						rotation = CFrame.fromAxisAngle(swing.Unit, -angle) * rotation
					end
					-- Flaring bright while they rise.
					prop.Root.Color = tint:Lerp(Color3.new(1, 1, 1), 0.55 * surge)
				end
				prop.Rot = prop.Rot:Lerp(rotation, smooth(10, dt))
				prop.Root.CFrame = CFrame.new(new) * prop.Rot
				if snap and prop.Burst then
					prop.Burst:Emit(if entry.Low then 3 else 6)
				end
			end
		end
	end)
end

return RebirthWisps
