-- Living crests (Dec 11, Denis: "add effects so it's not just a boring crest ... like hovering
-- around"). On this client only, every claimed shrine's crest comes alive:
--   - the crest on the hall beam lifts off the beam and hovers, bobbing and swaying a little, with
--     a soft halo of its colour behind it;
--   - each crest has its own spirits circling it: Moon, pale moonlets and drifting motes; Flame,
--     embers and licks of fire; Blossom, tumbling petals and a few falling ones; Fox, blue
--     foxfire (kitsunebi); Dragon, a small serpent weaving round the disc; Thunder, sparks and
--     little bolts jumping from the rim;
--   - the Showcase tablet (where the crest is picked) gets a smaller copy, so picking shows the
--     effect at once, and a new pick whirls the spirits wide and flares the halo;
--   - more Rebirths mean more spirits and more glow (the same tiers as the crest's metal); the
--     Radiant tier lights the hall.
-- Only crests within RANGE of the camera move; Low effects halves the spirits and drops the
-- particle emitters.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BaseDecor = require(ReplicatedStorage.Shared.BaseDecor)
local Settings = require(script.Parent.Parent.Settings)

local CrestFX = {}

local RANGE = 150
local HOVER_LIFT = 0.8
local BOB = 0.22
local SURGE_SECONDS = 1.4
local LEVEL = { Wood = 1, Bronze = 2, Silver = 3, Gold = 4, Radiant = 5 }
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
-- The hall crest's radius (PlotBuilder HALL_CREST_D / 2) and the tablet ring's (0.8 of its 4.4
-- width, halved; the ring sits 36% down the 6-stud face).
local HALL_RADIUS = 2.3
local TABLET_RADIUS = 1.76
local TABLET_RING_UP = (0.5 - 0.36) * 6

type Spirit = { Part: BasePart, Phase: number, Size: number }
type Site = {
	Plot: Model,
	Hall: boolean,
	Anchor: BasePart,
	-- Hall only: the parts that hover, with where the server put them.
	Moving: { { Part: BasePart, Base: CFrame } },
	Folder: Folder,
	Style: string?,
	Level: number,
	Color: Color3,
	Spirits: { Spirit },
	-- Blossom: falling petals; Dragon: the two horns on the head.
	Falling: { Spirit },
	Bolts: { BasePart },
	Halo: BasePart?,
	NextBolt: number,
	BoltUntil: number,
	Surge: number,
	-- The spirits' own clock: runs faster during a surge, so a pick never snaps or reverses them.
	Clock: number,
	Last: number,
	-- The flash in progress: which orb it starts from, and the fork's kinks.
	BoltTarget: number,
	BoltKinks: { Vector3 },
	-- Hall: the crest is back on the beam (nothing to move until a crest is set again).
	Parked: boolean,
	Shown: boolean,
}

-- Reused every frame (one BulkMoveTo per crest, no fresh tables).
local batchParts: { BasePart } = {}
local batchFrames: { CFrame } = {}

local folderRoot: Folder? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function root(): Folder
	if not folderRoot or not folderRoot.Parent then
		local made = Instance.new("Folder")
		made.Name = "CrestFX"
		made.Parent = workspace
		folderRoot = made
	end
	return folderRoot :: Folder
end

local function bit(parent: Instance, name: string, size: Vector3, color: Color3, shape: Enum.PartType?): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function emitter(parent: BasePart, props: { [string]: any }): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.LightEmission = 1
	made.LockedToPart = false
	for key, value in props do
		(made :: any)[key] = value
	end
	made.Parent = parent
	return made
end

-- Where the crest faces: LookVector toward the viewer, UpVector up.
local function baseCenter(site: Site): CFrame
	local anchor = site.Anchor
	if site.Hall then
		-- Where the server put the plate (this client moves the plate itself).
		return site.Moving[1].Base
	end
	-- The tablet's emblem is on its Left face (-X).
	local normal = -anchor.CFrame.RightVector
	local up = anchor.CFrame.UpVector
	local at = anchor.Position + normal * (anchor.Size.X / 2 + 0.25) + up * TABLET_RING_UP
	return CFrame.lookAt(at, at + normal, up)
end

local function clear(site: Site)
	site.Folder:ClearAllChildren()
	site.Spirits = {}
	site.Falling = {}
	site.Bolts = {}
	site.Halo = nil
end

local function build(site: Site)
	clear(site)
	local id = site.Plot:GetAttribute("CrestId")
	local crest = if type(id) == "string" then BaseDecor.crestById(id) else nil
	site.Style = if crest then crest.Id else nil
	if not crest then
		return
	end
	local tier = site.Plot:GetAttribute("CrestTier")
	local level = LEVEL[if type(tier) == "string" then tier else "Wood"] or 1
	site.Level = level
	local color = rgb(crest.Accent)
	site.Color = color
	local low = Settings.LowEffects()
	local scale = if site.Hall then 1 else 0.6
	local count = 2 + level
	if low then
		count = math.max(2, math.ceil(count / 2))
	end
	local folder = site.Folder
	local style = crest.Id

	if site.Hall then
		local radius = HALL_RADIUS
		local halo = bit(folder, "Halo", Vector3.new(0.08, radius * 2 + 0.9, radius * 2 + 0.9), color, Enum.PartType.Cylinder)
		halo.Transparency = 0.92 - level * 0.025
		site.Halo = halo
		if level >= 5 then
			local light = Instance.new("PointLight")
			light.Color = color
			light.Range = 16
			light.Brightness = 1.4
			light.Shadows = false
			light.Parent = halo
		end
		if not low then
			if style == "Flame" then
				emitter(halo, {
					Texture = FIRE,
					Color = ColorSequence.new(Color3.fromRGB(255, 210, 120), Color3.fromRGB(255, 90, 40)),
					Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0.2) }),
					Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) }),
					Lifetime = NumberRange.new(0.6, 1),
					Rate = 8 + level * 4,
					Speed = NumberRange.new(0.5, 1.2),
					SpreadAngle = Vector2.new(180, 180),
					Acceleration = Vector3.new(0, 5, 0),
				})
			elseif style == "Moon" or style == "Thunder" then
				emitter(halo, {
					Texture = SPARKLE,
					Color = ColorSequence.new(if style == "Moon" then Color3.fromRGB(210, 225, 255) else color),
					Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) }),
					Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
					Lifetime = NumberRange.new(1.2, 2.2),
					Rate = 3 + level * 2,
					Speed = NumberRange.new(0.6, 1.4),
					SpreadAngle = Vector2.new(180, 180),
					Acceleration = if style == "Moon" then Vector3.new(0, 0.4, 0) else Vector3.zero,
				})
			end
		end
	end

	local spirits = site.Spirits
	local horns = site.Falling
	if style == "Dragon" then
		local segments = 6 + level * 2
		if low then
			segments = math.ceil(segments / 2) + 1
		end
		for k = 1, segments do
			local fade = (k - 1) / segments
			local size = (0.62 - fade * 0.42) * scale
			local part = bit(folder, "Serpent", Vector3.new(size, size, size), color, Enum.PartType.Ball)
			part.Transparency = 0.05 + fade * 0.45
			if k == 1 then
				-- The head: a bigger pearl with two little horns swept back.
				part.Size = Vector3.one * size * 1.35
				for _, side in { -1, 1 } do
					local horn = bit(folder, "Horn", Vector3.new(0.07, 0.07, 0.5) * scale, Color3.fromRGB(235, 255, 245))
					table.insert(horns, { Part = horn, Phase = side, Size = size })
				end
			end
			table.insert(spirits, { Part = part, Phase = k, Size = size })
		end
	else
		for k = 1, count do
			local phase = (k - 1) / count * math.pi * 2
			local part: BasePart
			if style == "Blossom" then
				part = bit(folder, "Petal", Vector3.new(0.5, 0.06, 0.34) * scale, color)
				part.Transparency = 0.15
			elseif style == "Flame" then
				part = bit(folder, "Ember", Vector3.one * 0.28 * scale, Color3.fromRGB(255, 120, 40))
			elseif style == "Fox" then
				part = bit(folder, "Foxfire", Vector3.one * 0.3 * scale, Color3.fromRGB(110, 190, 255), Enum.PartType.Ball)
				if not low then
					emitter(part, {
						Texture = FIRE,
						Color = ColorSequence.new(Color3.fromRGB(150, 220, 255), Color3.fromRGB(70, 110, 255)),
						Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2 * scale), NumberSequenceKeypoint.new(1, 0.1) }),
						Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
						Lifetime = NumberRange.new(0.45, 0.8),
						Rate = 18,
						Speed = NumberRange.new(0.2, 0.6),
						Acceleration = Vector3.new(0, 3, 0),
					})
				end
			else
				-- Moon and Thunder: little orbs, every other one smaller. Moon's first is a crescent: a
				-- bigger bright moon with a night-dark ball over most of it (Falling holds the shadow).
				local crescent = style == "Moon" and k == 1
				local size = (if crescent then 0.8 elseif k % 2 == 0 then 0.26 else 0.38) * scale
				part = bit(folder, "Orb", Vector3.one * size, if style == "Moon" then Color3.fromRGB(220, 232, 255) else color, Enum.PartType.Ball)
				if crescent then
					-- Neon so it shows one flat night-sky colour, not a lit grey ball.
					local shadow = bit(folder, "MoonShadow", Vector3.one * size * 0.9, Color3.fromRGB(16, 14, 44), Enum.PartType.Ball)
					table.insert(site.Falling, { Part = shadow, Phase = 1, Size = size })
				end
			end
			table.insert(spirits, { Part = part, Phase = phase, Size = part.Size.X })
		end
	end

	if style == "Blossom" and site.Hall then
		for k = 1, (if low then 2 else 2 + level) do
			local part = bit(folder, "FallingPetal", Vector3.new(0.42, 0.05, 0.3), color)
			table.insert(site.Falling, { Part = part, Phase = k * 1.7, Size = 0 })
		end
	elseif style == "Thunder" then
		for _ = 1, 4 do
			local part = bit(folder, "Bolt", Vector3.new(0.14, 0.14, 1) * scale, Color3.fromRGB(255, 245, 170))
			part.Transparency = 1
			table.insert(site.Bolts, part)
		end
	end
end

-- Orbit point k: around the disc in its plane, tilted so one side passes in front and the other
-- behind (so it reads as round, not flat).
local function orbit(center: CFrame, angle: number, radius: number, tilt: number): CFrame
	return center * CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius * 0.92, -math.sin(angle + 0.6) * tilt)
end

local function update(site: Site, now: number)
	local surge = math.max(0, site.Surge - now) / SURGE_SECONDS
	local speed = 1 + surge * 4
	site.Clock += math.min(now - site.Last, 0.1) * speed
	site.Last = now
	local clock = site.Clock
	local center = baseCenter(site)
	local parts, frames = batchParts, batchFrames
	table.clear(parts)
	table.clear(frames)
	if site.Hall and not (site.Parked and not site.Style) then
		-- The crest itself hovers above the beam (set back down once when there is no crest).
		local lifted = if site.Style then 1 else 0
		site.Parked = lifted == 0
		local offset = CFrame.new(0, (HOVER_LIFT + math.sin(now * 1.3) * BOB) * lifted, 0)
			* CFrame.Angles(0, math.sin(now * 0.5) * 0.12 * lifted, 0)
		local pivot = site.Moving[1].Base
		local moved = pivot * offset
		for _, item in site.Moving do
			table.insert(parts, item.Part)
			table.insert(frames, moved * pivot:ToObjectSpace(item.Base))
		end
		center = moved
	end
	if not site.Style then
		if #parts > 0 then
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
		return
	end
	local scale = if site.Hall then 1 else 0.6
	local radius = (if site.Hall then HALL_RADIUS + 0.9 else TABLET_RADIUS + 0.5) * (1 + 0.6 * math.sin(math.pi * surge))
	local style = site.Style

	local halo = site.Halo
	if halo then
		table.insert(parts, halo)
		table.insert(frames, center * CFrame.new(0, 0, 0.45) * CFrame.Angles(0, math.rad(90), 0))
		halo.Transparency = math.clamp(0.92 - site.Level * 0.025 + math.sin(now * 2) * 0.025 - surge * 0.4, 0, 1)
	end

	if style == "Dragon" then
		local head = clock * 0.9
		local previous: Vector3? = nil
		for k, spirit in site.Spirits do
			local a = head - (k - 1) * 0.23
			local r = radius + math.sin(a * 3) * 0.35 * scale
			local at = orbit(center, a, r, 0.7 * scale).Position + center.UpVector * math.sin(a * 2) * 0.15
			local look = if previous then CFrame.lookAt(at, previous) else CFrame.lookAt(at, orbit(center, a + 0.2, r, 0.7 * scale).Position)
			table.insert(parts, spirit.Part)
			table.insert(frames, look)
			if k == 1 then
				-- Horns ride on the head, sweeping back along the body (Falling holds them).
				for _, horn in site.Falling do
					local h = horn.Size * 0.55
					table.insert(parts, horn.Part)
					table.insert(frames, look * CFrame.new(horn.Phase * h * 0.6, h * 0.7, h + 0.2 * scale) * CFrame.Angles(math.rad(25), horn.Phase * math.rad(18), 0))
				end
			end
			previous = at
		end
	else
		local base = if style == "Thunder" then 0.9 elseif style == "Moon" then 0.35 else 0.55
		for _, spirit in site.Spirits do
			local a = spirit.Phase + clock * base
			local r = radius + math.sin(now * 1.7 + spirit.Phase * 3) * 0.2 * scale
			local frame = orbit(center, a, r, 0.6 * scale) + center.UpVector * math.sin(now * 2.2 + spirit.Phase) * 0.18
			if style == "Blossom" or style == "Flame" then
				frame *= CFrame.Angles(now * 1.9 + spirit.Phase, now * 1.3, spirit.Phase)
			end
			if style == "Flame" then
				spirit.Part.Transparency = 0.15 + math.abs(math.sin(now * 9 + spirit.Phase * 5)) * 0.35
			end
			table.insert(parts, spirit.Part)
			table.insert(frames, frame)
		end
		if style == "Moon" then
			-- The crescent's shadow, a little in front of the moon and to one side.
			local moonIndex = #frames - #site.Spirits + 1
			for _, shadow in site.Falling do
				local moon = frames[moonIndex]
				table.insert(parts, shadow.Part)
				table.insert(frames, CFrame.new(moon.Position + center.LookVector * 0.12 + (center.RightVector + center.UpVector * 0.4) * shadow.Size * 0.3))
			end
		end
	end

	-- Petals falling from the hall crest, swaying, then starting again.
	for _, petal in (if style == "Blossom" then site.Falling else {}) do
		local cycle = 5.5
		local t = (now + petal.Phase) % cycle / cycle
		local side = math.sin(petal.Phase * 7) * (radius + 0.5)
		local at = center.Position
			+ center.RightVector * (side + math.sin(now * 1.6 + petal.Phase) * 0.6)
			- center.LookVector * (0.6 + t * 1.5)
			+ Vector3.new(0, -t * 7, 0)
		table.insert(parts, petal.Part)
		table.insert(frames, CFrame.new(at) * CFrame.Angles(now * 2 + petal.Phase, petal.Phase, now * 1.4))
		petal.Part.Transparency = if t > 0.8 then (t - 0.8) * 5 else 0.1
	end

	-- Thunder: every so often a forked bolt jumps from one orb to the next round the crest. The flash
	-- follows the orbs (this frame's positions).
	if style == "Thunder" and #site.Bolts > 0 and #site.Spirits > 0 then
		if now >= site.NextBolt then
			site.NextBolt = now + (1.3 - site.Level * 0.15) * (0.5 + math.random() * 0.8) / speed
			site.BoltUntil = now + 0.2
			site.BoltTarget = math.random(1, #site.Spirits)
			table.clear(site.BoltKinks)
			for _ = 1, #site.Bolts - 1 do
				table.insert(site.BoltKinks, Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.6 * scale)
			end
		end
		local visible = now < site.BoltUntil
		if visible then
			local count = #site.Spirits
			local first = #frames - count
			local k0 = math.min(site.BoltTarget, count)
			local from = frames[first + k0].Position
			local target = frames[first + k0 % count + 1].Position
			local previous = from
			for k, bolt in site.Bolts do
				local nextPoint = if k < #site.Bolts then from:Lerp(target, k / #site.Bolts) + site.BoltKinks[k] else target
				bolt.Size = Vector3.new(0.14 * scale, 0.14 * scale, (nextPoint - previous).Magnitude)
				table.insert(parts, bolt)
				table.insert(frames, CFrame.lookAt((previous + nextPoint) / 2, nextPoint))
				previous = nextPoint
			end
		end
		for _, bolt in site.Bolts do
			bolt.Transparency = if visible then 0 else 1
		end
	end

	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function CrestFX.Start()
	local sites: { Site } = {}

	local function addSite(plot: Model, hall: boolean, anchor: BasePart, moving: { { Part: BasePart, Base: CFrame } })
		local folder = Instance.new("Folder")
		folder.Name = plot.Name .. (if hall then "Hall" else "Tablet")
		folder.Parent = root()
		local site: Site = {
			Plot = plot,
			Hall = hall,
			Anchor = anchor,
			Moving = moving,
			Folder = folder,
			Style = nil,
			Level = 1,
			Color = Color3.new(1, 1, 1),
			Spirits = {},
			Falling = {},
			Bolts = {},
			Halo = nil,
			NextBolt = 0,
			BoltUntil = 0,
			Surge = 0,
			Clock = 0,
			Last = os.clock(),
			BoltTarget = 1,
			BoltKinks = {},
			Parked = false,
			Shown = true,
		}
		table.insert(sites, site)
		build(site)
		plot:GetAttributeChangedSignal("CrestId"):Connect(function()
			local had = site.Style
			build(site)
			if had and site.Style and had ~= site.Style then
				site.Surge = os.clock() + SURGE_SECONDS
			end
		end)
		plot:GetAttributeChangedSignal("CrestTier"):Connect(function()
			build(site)
		end)
	end

	local seen: { [Model]: boolean } = {}
	local function track(plot: Model)
		if seen[plot] then
			return
		end
		local hall = plot:FindFirstChild("HallCrest", true)
		local podium = plot:FindFirstChild("ShowcasePodium", true)
		local plate = hall and hall:FindFirstChild("CrestPlate")
		local tablet = podium and podium:FindFirstChild("Crest")
		if not (plate and plate:IsA("BasePart") and tablet and tablet:IsA("BasePart")) then
			return
		end
		seen[plot] = true
		-- The plate first: it is the hover pivot (and the crest's centre).
		local moving = { { Part = plate :: BasePart, Base = (plate :: BasePart).CFrame } }
		for _, name in { "CrestRim", "CrestFace" } do
			local part = (hall :: Instance):FindFirstChild(name)
			if part and part:IsA("BasePart") then
				table.insert(moving, { Part = part, Base = part.CFrame })
			end
		end
		addSite(plot, true, plate :: BasePart, moving)
		addSite(plot, false, tablet :: BasePart, {})
	end

	local function scan(item: Instance)
		if item:IsA("Model") and item:GetAttribute("PlotIndex") ~= nil then
			-- The plot's parts arrive over a few frames on join: keep trying for a while.
			task.spawn(function()
				for _ = 1, 30 do
					task.wait(1)
					track(item)
					if seen[item] then
						return
					end
				end
			end)
		end
	end
	for _, item in workspace:GetDescendants() do
		scan(item)
	end
	workspace.DescendantAdded:Connect(scan)

	local firstWatch = true
	Settings.Watch("Effects", function()
		if firstWatch then
			firstWatch = false
			return
		end
		for _, site in sites do
			build(site)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local focus = camera.CFrame.Position
		local now = os.clock()
		for _, site in sites do
			if not site.Anchor:IsDescendantOf(workspace) then
				if site.Shown then
					site.Shown = false
					site.Folder.Parent = nil
				end
				continue
			end
			local near = (site.Anchor.Position - focus).Magnitude <= RANGE
			if near ~= site.Shown then
				site.Shown = near
				site.Folder.Parent = if near then root() else nil
			end
			if near then
				update(site, now)
			end
		end
	end)
end

return CrestFX
