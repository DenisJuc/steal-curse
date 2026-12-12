-- Living crests (Dec 11, Denis: "add effects so it's not just a boring crest ... like hovering
-- around"). On this client only, every claimed shrine's crest comes alive:
--   - the crest on the hall beam lifts off the beam and hovers, bobbing and swaying a little, with
--     a soft halo of its colour behind it;
--   - each crest has its own spirits circling it (Moon, moonlets; Flame, embers; Blossom, petals;
--     Fox, blue foxfire; Dragon, a serpent; Thunder, sparks and little bolts between them);
--   - the Showcase tablet (where the crest is picked) gets a smaller copy, so picking shows the
--     effect at once, and a new pick whirls the spirits wide and flares the halo;
--   - more Rebirths mean more spirits and more glow (the same tiers as the crest's metal); the
--     Radiant tier lights the hall.
-- Dec 12 (Denis: "the dragon one is the only one that i like ... make it cooler, and the other
-- ones don't have a satisfying effect that would incline me to pick them"): every crest also has
-- a SIGNATURE MOVE every 8-12 s (and at once on a pick or a Rebirth 1 ceremony):
--   Dragon:  a finned serpent with eyes, whiskers and a glowing trail chasing a pearl; the move is
--            a dive through the ring, breathing a puff of teal mist at the bottom of it.
--   Thunder: a small storm cloud over the crest that rumbles; the move is a double lightning
--            strike from the cloud onto the crest, with a flash and sparks.
--   Flame:   a flame bird bursts off the crest and flies up in a spiral, wings beating.
--   Moon:    a moonbeam shines down from the crest and the crescent waxes and wanes; the move is
--            a full moon with a ring of light pulsing out.
--   Blossom: a gust blows a stream of petals off the crest across the shrine.
--   Fox:     a flaming fox spirit leaps across in front of the crest while the foxfire loops in a
--            figure eight.
-- Only crests within RANGE of the camera move; Low effects halves the spirits and drops particle
-- emitters, trails and lights (the moves still play).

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
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
-- The hall crest's radius (PlotBuilder HALL_CREST_D / 2) and the tablet ring's (0.8 of its 4.4
-- width, halved; the ring sits 36% down the 6-stud face).
local HALL_RADIUS = 2.3
local TABLET_RADIUS = 1.76
local TABLET_RING_UP = (0.5 - 0.36) * 6
local WHITE = Color3.new(1, 1, 1)
local BALL = Enum.PartType.Ball
-- Studio only, for checking the moves: workspace attribute CrestFXSlow (a number) stretches every
-- move by that factor, and bumping CrestFXPlay plays every crest's move at once.
local IS_STUDIO = RunService:IsStudio()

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
	Scale: number,
	Low: boolean,
	Spirits: { Spirit },
	-- Blossom: falling petals; Dragon: the two horns on the head; Moon: the crescent's shadow.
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
	-- The style's own extra parts and state (see the STYLES table).
	Move: { [string]: any },
	-- Parts that only show during the signature move (hidden in between).
	MoveParts: { BasePart },
	MoveStart: number,
	MoveNext: number,
	MoveActive: boolean,
	-- One-shot cues of the move in progress already fired (breath, strikes).
	MoveStep: number,
}

-- One frame of one crest, handed to the style's update.
type Frame = { Center: CFrame, Radius: number, Scale: number, Now: number, Clock: number, T: number? }
type Style = {
	Duration: number,
	Gap: { number },
	Build: ((site: Site, folder: Folder, color: Color3) -> ())?,
	Start: ((site: Site, now: number) -> ())?,
	Stop: ((site: Site) -> ())?,
	-- Places the style's own parts this frame. Returns true when it placed the spirits itself.
	Update: ((site: Site, frame: Frame) -> boolean)?,
}

-- Reused every frame (one BulkMoveTo per crest, no fresh tables).
local batchParts: { BasePart } = {}
local batchFrames: { CFrame } = {}

local function put(part: BasePart, frame: CFrame)
	table.insert(batchParts, part)
	table.insert(batchFrames, frame)
end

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

-- A part shown only during the signature move (starts hidden).
local function moveBit(site: Site, name: string, size: Vector3, color: Color3, shape: Enum.PartType?): BasePart
	local part = bit(site.Folder, name, size, color, shape)
	part.Transparency = 1
	table.insert(site.MoveParts, part)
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

local function light(parent: BasePart, color: Color3, range: number, brightness: number): PointLight
	local made = Instance.new("PointLight")
	made.Color = color
	made.Range = range
	made.Brightness = brightness
	made.Shadows = false
	made.Parent = parent
	return made
end

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

local function emit(site: Site, key: string, count: number)
	local made = site.Move[key]
	if made and not site.Low then
		(made :: ParticleEmitter):Emit(count)
	end
end

-- Fades a move's parts in over the first `inn` and out over the last `out` of its progress t.
local function fade(t: number, inn: number, out: number): number
	if t < inn then
		return 1 - t / inn
	elseif t > 1 - out then
		return (t - (1 - out)) / out
	end
	return 0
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

-- Orbit point k: around the disc in its plane, tilted so one side passes in front and the other
-- behind (so it reads as round, not flat).
local function orbit(center: CFrame, angle: number, radius: number, tilt: number): CFrame
	return center * CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius * 0.92, -math.sin(angle + 0.6) * tilt)
end

-- ===================================================================================== Dragon

local function buildDragon(site: Site, folder: Folder, color: Color3)
	local scale, move = site.Scale, site.Move
	-- Close-set segments so the body reads as one serpent, not a string of beads (Dec 12 check).
	local segments = 12 + site.Level * 3
	if site.Low then
		segments = math.ceil(segments / 2) + 1
	end
	local pale = color:Lerp(WHITE, 0.45)
	move.Fins = {}
	move.Looks = {}
	for k = 1, segments do
		local along = (k - 1) / segments
		local size = (0.66 - along * 0.44) * scale
		local part = bit(folder, "Serpent", Vector3.one * size, color, BALL)
		part.Transparency = 0.05 + along * 0.4
		if k == 1 then
			-- The head: a bigger pearl of a head.
			part.Size = Vector3.one * size * 1.35
		elseif k % 3 == 0 and k < segments - 2 then
			-- A pale swept-back spine fin on every third segment (a wedge, sloping to the tail).
			local fin = Instance.new("WedgePart")
			fin.Name = "Fin"
			fin.Size = Vector3.new(0.05, size * 0.7, size * 0.9)
			fin.Color = pale
			fin.Material = Enum.Material.Neon
			fin.Anchored = true
			fin.CanCollide = false
			fin.CanQuery = false
			fin.CanTouch = false
			fin.CastShadow = false
			fin.Transparency = part.Transparency
			fin.Parent = folder
			table.insert(move.Fins, { Part = fin, Phase = k, Size = size })
		end
		table.insert(site.Spirits, { Part = part, Phase = k, Size = size })
	end
	local head = site.Spirits[1].Part
	move.Eyes, move.Whiskers = {}, {}
	for _, side in { -1, 1 } do
		local horn = bit(folder, "Horn", Vector3.new(0.07, 0.07, 0.55) * scale, Color3.fromRGB(235, 255, 245))
		table.insert(site.Falling, { Part = horn, Phase = side, Size = site.Spirits[1].Size })
		table.insert(move.Eyes, { Part = bit(folder, "Eye", Vector3.one * 0.17 * scale, Color3.fromRGB(255, 214, 60), BALL), Phase = side, Size = 0 })
		table.insert(move.Whiskers, { Part = bit(folder, "Whisker", Vector3.new(0.04, 0.04, 0.85) * scale, pale), Phase = side, Size = 0 })
	end
	-- The pearl it chases.
	local pearl = bit(folder, "Pearl", Vector3.one * 0.42 * scale, Color3.fromRGB(236, 255, 250), BALL)
	move.Pearl = pearl
	move.PearlSize = pearl.Size
	if not site.Low then
		emitter(pearl, {
			Texture = SPARKLE,
			Color = ColorSequence.new(Color3.fromRGB(220, 255, 245)),
			Size = seq(0.3 * scale, 0),
			Transparency = seq(0.2, 1),
			Lifetime = NumberRange.new(0.5, 0.9),
			Rate = 5,
			Speed = NumberRange.new(0.3, 0.8),
			SpreadAngle = Vector2.new(180, 180),
		})
		if site.Hall then
			move.PearlLight = light(pearl, pale, 7, 0.8)
		end
		-- A glowing streamer off the tip of the tail.
		local tip = site.Spirits[#site.Spirits].Part
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, 0.3 * scale, 0)
		top.Parent = tip
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, -0.3 * scale, 0)
		bottom.Parent = tip
		local trail = Instance.new("Trail")
		trail.Attachment0 = top
		trail.Attachment1 = bottom
		trail.Color = ColorSequence.new(color, pale)
		trail.Transparency = seq(0.2, 1)
		trail.Lifetime = 0.7
		trail.LightEmission = 1
		trail.FaceCamera = true
		trail.WidthScale = seq(1, 0)
		trail.Parent = tip
		-- The breath: teal mist out of the mouth (the head looks the way it swims).
		move.Breath = emitter(head, {
			Texture = SMOKE,
			Color = ColorSequence.new(pale, color),
			Size = seq(0.5 * scale, 2.4 * scale),
			Transparency = seq(0.25, 1),
			Lifetime = NumberRange.new(0.6, 0.95),
			Rate = 0,
			Speed = NumberRange.new(6 * scale, 10 * scale),
			SpreadAngle = Vector2.new(16, 16),
			EmissionDirection = Enum.NormalId.Front,
			Drag = 3,
		})
	end
end

local function updateDragon(site: Site, f: Frame): boolean
	local center, radius, scale, move = f.Center, f.Radius, f.Scale, site.Move
	local head = f.Clock * 0.9
	local looks = move.Looks
	table.clear(looks)
	local previous: Vector3? = nil
	-- The move: the head dives through the middle of the ring (and out in front of it), the body
	-- following a moment behind; it breathes at the bottom of the dive.
	local t = f.T
	-- The tail starts its dive at most 0.18 behind the head, so every segment is home by t = 1.
	local lag = 0.18 / math.max(1, #site.Spirits - 1)
	for k, spirit in site.Spirits do
		local a = head - (k - 1) * 0.13
		local r = radius + math.sin(a * 3) * 0.35 * scale
		local push = 0
		if t then
			local dive = math.sin(math.pi * math.clamp((t - (k - 1) * lag) / 0.8, 0, 1))
			r *= 1 - 0.85 * dive
			push = dive * 1.4 * scale
		end
		local at = orbit(center, a, r, 0.7 * scale).Position + center.UpVector * math.sin(a * 2) * 0.15 + center.LookVector * push
		local look = if previous
			then CFrame.lookAt(at, previous)
			else CFrame.lookAt(at, orbit(center, a + 0.2, r, 0.7 * scale).Position + center.LookVector * push)
		put(spirit.Part, look)
		looks[k] = look
		previous = at
	end
	local headLook = looks[1]
	local hs = site.Spirits[1].Part.Size.X / 2
	for _, horn in site.Falling do
		local h = horn.Size * 0.55
		put(horn.Part, headLook * CFrame.new(horn.Phase * h * 0.6, h * 0.7, h + 0.2 * scale) * CFrame.Angles(math.rad(25), horn.Phase * math.rad(18), 0))
	end
	for _, eye in move.Eyes do
		put(eye.Part, headLook * CFrame.new(eye.Phase * hs * 0.55, hs * 0.45, -hs * 0.6))
	end
	for _, whisker in move.Whiskers do
		local side = whisker.Phase
		put(
			whisker.Part,
			headLook
				* CFrame.new(side * hs * 0.55, -hs * 0.25, -hs * 0.3)
				* CFrame.Angles(math.sin(f.Now * 5 + side) * 0.25, side * 0.6, 0)
				* CFrame.new(0, 0, 0.42 * scale)
		)
	end
	for _, fin in move.Fins do
		local look = looks[fin.Phase]
		if look then
			-- The wedge's slope faces forward-up; turned round so the fin sweeps back.
			put(fin.Part, look * CFrame.new(0, fin.Size * 0.62, fin.Size * 0.15) * CFrame.Angles(0, math.pi, 0))
		end
	end
	-- The pearl, a little ahead of the head; it flares during the dive.
	local swell = if t then math.sin(math.pi * t) else 0
	local pa = head + 0.6
	local pr = radius * 0.8 * (1 - 0.9 * swell)
	local pearlAt = orbit(center, pa, pr, 0.7 * scale).Position
		+ center.UpVector * math.sin(f.Now * 2.4) * 0.2 * scale
		+ center.LookVector * swell * 1.6 * scale
	put(move.Pearl, CFrame.new(pearlAt) * CFrame.Angles(f.Now, f.Now * 0.7, 0))
	if t then
		move.Pearl.Size = move.PearlSize * (1 + 0.7 * swell)
		if move.PearlLight then
			move.PearlLight.Brightness = 0.8 + swell * 3
		end
		if t >= 0.42 and site.MoveStep < 1 then
			site.MoveStep = 1
			emit(site, "Breath", 30)
		end
	end
	return true
end

local function stopDragon(site: Site)
	local move = site.Move
	move.Pearl.Size = move.PearlSize
	if move.PearlLight then
		move.PearlLight.Brightness = 0.8
	end
end

-- ==================================================================================== Thunder

-- Puffs {x, y, size}: a wide, flat-bottomed storm cloud.
local CLOUD = {
	{ -1.9, -0.05, 1.1 },
	{ -1.05, 0, 1.45 },
	{ 0, 0.25, 1.8 },
	{ 1.05, 0.05, 1.5 },
	{ 1.9, -0.05, 1.1 },
	{ -0.5, 0.65, 1.25 },
	{ 0.6, 0.6, 1.3 },
}

local function buildThunder(site: Site, folder: Folder, color: Color3)
	local scale, move = site.Scale, site.Move
	move.Cloud = {}
	for index, puff in CLOUD do
		-- Storm grey, the top puffs a little lighter (lit from above).
		local tone = if puff[2] > 0.3 then Color3.fromRGB(104, 100, 122) else Color3.fromRGB(66, 62, 82)
		local part = bit(folder, "Cloud", Vector3.one * puff[3] * scale, tone, BALL)
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = 0.05
		table.insert(move.Cloud, { Part = part, Phase = index, Size = 0 })
		if index == 3 and not site.Low then
			move.Flash = light(part, Color3.fromRGB(205, 215, 255), 14 * scale, 0)
		end
	end
	move.Strike = {}
	for _ = 1, 7 do
		table.insert(move.Strike, moveBit(site, "Strike", Vector3.new(0.22, 0.22, 1) * scale, Color3.fromRGB(255, 252, 215)))
	end
	move.Kinks = {}
	move.NextFlicker = 0
	move.FlickerUntil = 0
	-- Sparks where the bolt lands (an invisible part moved to the crest's face).
	local impact = bit(folder, "Impact", Vector3.one * 0.2, color)
	impact.Transparency = 1
	move.Impact = impact
	if not site.Low then
		move.Sparks = emitter(impact, {
			Texture = SPARKLE,
			Color = ColorSequence.new(Color3.fromRGB(255, 250, 190), color),
			Size = seq(0.45 * scale, 0),
			Transparency = seq(0, 1),
			Lifetime = NumberRange.new(0.3, 0.6),
			Rate = 0,
			Speed = NumberRange.new(6 * scale, 11 * scale),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -12, 0),
		})
	end
end

local function newKinks(site: Site)
	local kinks = site.Move.Kinks
	table.clear(kinks)
	for _ = 1, #site.Move.Strike - 1 do
		table.insert(kinks, Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 1.1 * site.Scale)
	end
end

local function updateThunder(site: Site, f: Frame): boolean
	local center, radius, scale, move, now = f.Center, f.Radius, f.Scale, site.Move, f.Now
	-- The cloud sits above the crest and a little in front of it, drifting.
	local base = center.Position + center.UpVector * (radius + 0.6 * scale) + center.LookVector * 0.9 * scale
	for _, puff in move.Cloud do
		local spec = CLOUD[puff.Phase]
		put(
			puff.Part,
			CFrame.new(
				base
					+ center.RightVector * (spec[1] * scale + math.sin(now * 0.35 + puff.Phase) * 0.15 * scale)
					+ center.UpVector * (spec[2] * scale + math.sin(now * 0.8 + puff.Phase * 2) * 0.08 * scale)
			)
		)
	end
	put(move.Impact, CFrame.new(center.Position + center.LookVector * 0.35))
	local t = f.T
	local brightness = 0
	if t then
		-- Two strikes: at the start and a third of the way in.
		if site.MoveStep < 1 then
			site.MoveStep = 1
			newKinks(site)
			emit(site, "Sparks", 30)
			site.Surge = math.max(site.Surge, now + 0.6)
		elseif t >= 0.3 and site.MoveStep < 2 then
			site.MoveStep = 2
			newKinks(site)
			emit(site, "Sparks", 22)
			site.Surge = math.max(site.Surge, now + 0.5)
		end
		local visible = t < 0.16 or (t >= 0.3 and t < 0.44)
		local from = base - center.UpVector * 0.6 * scale
		local target = center.Position + center.LookVector * 0.35
		local previous = from
		local count = #move.Strike
		for k, bolt in move.Strike do
			local nextPoint = if k < count then from:Lerp(target, k / count) + move.Kinks[k] else target
			bolt.Size = Vector3.new(0.22 * scale, 0.22 * scale, math.max(0.05, (nextPoint - previous).Magnitude))
			bolt.Transparency = if visible then 0 else 1
			put(bolt, CFrame.lookAt((previous + nextPoint) / 2, nextPoint))
			previous = nextPoint
		end
		brightness = if visible then 7 else 0
	else
		-- Between strikes the cloud rumbles: a short glow inside now and then.
		if now >= move.NextFlicker then
			move.FlickerUntil = now + 0.07
			move.NextFlicker = now + 1.4 + math.random() * 3
		end
		brightness = if now < move.FlickerUntil then 1.6 else 0
	end
	if move.Flash then
		move.Flash.Brightness = brightness
	end
	return false
end

-- ====================================================================================== Flame

local function buildFlame(site: Site)
	local scale, move = site.Scale, site.Move
	-- Big enough to read from the courtyard (Dec 12 check: the first one was a speck).
	local b = scale * 1.9
	move.Body = moveBit(site, "BirdBody", Vector3.new(0.5, 0.42, 0.8) * b, Color3.fromRGB(255, 140, 40), BALL)
	move.Head = moveBit(site, "BirdHead", Vector3.one * 0.34 * b, Color3.fromRGB(255, 200, 70), BALL)
	-- Each wing: an inner and an outer feather plate, the outer swept back and beating harder.
	move.Wings = {}
	for _, side in { -1, 1 } do
		table.insert(move.Wings, { Part = moveBit(site, "Wing", Vector3.new(0.9 * b, 0.06, 0.62 * b), Color3.fromRGB(255, 96, 28)), Phase = side, Size = 1 })
		table.insert(move.Wings, { Part = moveBit(site, "WingTip", Vector3.new(0.85 * b, 0.05, 0.42 * b), Color3.fromRGB(255, 176, 48)), Phase = side, Size = 2 })
	end
	move.Tail = {}
	for index = 1, 3 do
		table.insert(move.Tail, { Part = moveBit(site, "Tail", Vector3.new(0.09 * b, 0.05, 1.2 * b), Color3.fromRGB(255, 186, 60)), Phase = index, Size = 0 })
	end
	move.B = b
	if not site.Low then
		move.Trail = emitter(move.Body, {
			Texture = FIRE,
			Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 70, 20)),
			Size = seq(1.4 * b, 0.2),
			Transparency = seq(0.05, 1),
			Lifetime = NumberRange.new(0.4, 0.7),
			Rate = 70,
			Speed = NumberRange.new(0.3, 1),
			Enabled = false,
		})
		if site.Hall then
			move.Glow = light(move.Body, Color3.fromRGB(255, 150, 60), 14, 0)
		end
	end
end

local function startFlame(site: Site)
	if site.Move.Trail then
		site.Move.Trail.Enabled = true
	end
	if site.Move.Glow then
		site.Move.Glow.Brightness = 2.5
	end
	emit(site, "Burst", 24)
end

local function stopFlame(site: Site)
	if site.Move.Trail then
		site.Move.Trail.Enabled = false
	end
	if site.Move.Glow then
		site.Move.Glow.Brightness = 0
	end
end

local function updateFlame(site: Site, f: Frame): boolean
	local t = f.T
	if not t then
		return false
	end
	local center, scale, move = f.Center, f.Scale, site.Move
	local b = move.B
	local look, up, right = center.LookVector, Vector3.yAxis, center.RightVector
	-- Up off the crest in a loose spiral, leaning out toward the viewer.
	local at = center.Position
		+ look * (0.5 + 2.2 * t) * scale
		+ up * (t * 8 + math.sin(t * math.pi) * 0.5) * scale
		+ right * math.sin(t * math.pi * 2) * 1.4 * scale
	local heading = up * 8 + look * 2.2 + right * math.cos(t * math.pi * 2) * 8.8
	-- Facing up its path with its back to the viewer's sky: wings spread sideways.
	local body = CFrame.lookAt(at, at + heading, look)
	local flap = math.sin(f.Now * 16) * 0.75
	local hide = fade(t, 0.08, 0.28)
	local alpha = 0.05 + 0.95 * hide
	put(move.Body, body)
	move.Body.Transparency = alpha
	put(move.Head, body * CFrame.new(0, 0.05 * b, -0.5 * b))
	move.Head.Transparency = alpha
	for _, wing in move.Wings do
		local side = wing.Phase
		local inner = body * CFrame.Angles(0, 0, side * flap) * CFrame.new(side * 0.5 * b, 0, 0)
		if wing.Size == 1 then
			put(wing.Part, inner)
		else
			-- The tip hinges off the inner plate's edge, swept back and bent further.
			put(wing.Part, inner * CFrame.new(side * 0.4 * b, 0, 0) * CFrame.Angles(0, side * 0.35, side * flap * 0.6) * CFrame.new(side * 0.38 * b, 0, 0.12 * b))
		end
		wing.Part.Transparency = alpha
	end
	for _, feather in move.Tail do
		put(feather.Part, body * CFrame.Angles(0.15, (feather.Phase - 2) * 0.32, 0) * CFrame.new(0, 0, 0.85 * b))
		feather.Part.Transparency = alpha
	end
	return false
end

-- ======================================================================================= Moon

local function buildMoon(site: Site, folder: Folder)
	local scale, move = site.Scale, site.Move
	-- The moonbeam: from the crest down to the ground in front of it.
	local top = bit(folder, "BeamTop", Vector3.one * 0.1, WHITE)
	top.Transparency = 1
	local bottom = bit(folder, "BeamBottom", Vector3.one * 0.1, WHITE)
	bottom.Transparency = 1
	local a0 = Instance.new("Attachment")
	a0.Parent = top
	local a1 = Instance.new("Attachment")
	a1.Parent = bottom
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(Color3.fromRGB(200, 218, 255))
	beam.LightEmission = 1
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = 1.4 * scale
	beam.Width1 = 4.5 * scale
	beam.Transparency = seq(0.72, 1)
	beam.Parent = top
	move.Beam = beam
	move.BeamTop = top
	move.BeamBottom = bottom
	move.Ring = moveBit(site, "MoonRing", Vector3.new(0.05, 1, 1) * scale, Color3.fromRGB(220, 232, 255), Enum.PartType.Cylinder)
	local moon = site.Spirits[1]
	move.MoonSize = if moon then moon.Part.Size else Vector3.one
end

local function startMoon(site: Site)
	site.Move.Beam.Transparency = seq(0.4, 1)
	emit(site, "Burst", 26)
end

local function stopMoon(site: Site)
	site.Move.Beam.Transparency = seq(0.72, 1)
	local moon = site.Spirits[1]
	if moon then
		moon.Part.Size = site.Move.MoonSize
	end
	for _, shadow in site.Falling do
		shadow.Part.Transparency = 0
	end
end

local function updateMoon(site: Site, f: Frame): boolean
	local center, scale, move = f.Center, f.Scale, site.Move
	put(move.BeamTop, center * CFrame.new(0, -0.2 * scale, -0.3))
	put(move.BeamBottom, CFrame.new(center.Position + center.LookVector * 3 * scale - Vector3.yAxis * 7 * scale))
	return false
end

-- After the orbs are placed: the crescent's shadow (waxing and waning; slid right off for the
-- full moon) and the ring of light.
local function moonAfterOrbs(site: Site, f: Frame, moonFrame: CFrame)
	local center, scale, move, t = f.Center, f.Scale, site.Move, f.T
	local phase = 0.3 + 0.22 * math.sin(f.Now * 0.25)
	local swell = if t then math.sin(math.pi * t) else 0
	phase += (1.8 - phase) * swell
	local moon = site.Spirits[1]
	if t and moon then
		moon.Part.Size = move.MoonSize * (1 + 0.45 * swell)
	end
	for _, shadow in site.Falling do
		put(shadow.Part, CFrame.new(moonFrame.Position + center.LookVector * 0.12 + (center.RightVector + center.UpVector * 0.4) * shadow.Size * phase))
		if t then
			shadow.Part.Transparency = math.clamp((phase - 1) / 0.6, 0, 1)
		end
	end
	if t then
		local d = (0.8 + 4.2 * t) * scale
		move.Ring.Size = Vector3.new(0.05, d, d)
		move.Ring.Transparency = 0.3 + 0.7 * t
		put(move.Ring, CFrame.lookAt(moonFrame.Position, moonFrame.Position + center.LookVector) * CFrame.Angles(0, math.rad(90), 0))
	end
end

-- ==================================================================================== Blossom

local function buildBlossom(site: Site)
	local move = site.Move
	move.Gust = {}
	-- Deep pinks: neon washes pale colours out to white (Dec 12 check).
	local deep = Color3.fromRGB(236, 86, 150)
	local soft = Color3.fromRGB(255, 132, 184)
	for index = 1, (if site.Low then 10 else 24) do
		local tint = if index % 2 == 0 then deep else soft
		table.insert(move.Gust, { Part = moveBit(site, "GustPetal", Vector3.new(0.7, 0.05, 0.46) * site.Scale, tint), Phase = index, Size = 0 })
	end
end

local function startBlossom(site: Site, now: number)
	site.Surge = math.max(site.Surge, now + SURGE_SECONDS)
end

local function updateBlossom(site: Site, f: Frame): boolean
	local t = f.T
	if not t then
		return false
	end
	local center, radius, scale, now = f.Center, f.Radius, f.Scale, f.Now
	-- Stagger fitted so the last petal has fully faded by t = 1.
	local lag = 0.28 / #site.Move.Gust
	for _, petal in site.Move.Gust do
		local i = petal.Phase
		local ti = math.clamp((t - i * lag) / 0.7, 0, 1)
		if ti <= 0 or ti >= 1 then
			petal.Part.Transparency = 1
			continue
		end
		local angle = i * 2.399
		local from = center.Position + center.RightVector * math.cos(angle) * radius + center.UpVector * math.sin(angle) * radius * 0.9
		local at = from
			+ center.LookVector * ti * 10 * scale
			+ center.RightVector * (math.sin(ti * math.pi * 1.5 + angle) * 2.5 + ti * 3) * scale
			+ Vector3.yAxis * (math.sin(ti * math.pi) * 1.5 - ti * ti * 7) * scale
		petal.Part.Transparency = 0.1 + math.max(0, (ti - 0.75) * 3.6)
		put(petal.Part, CFrame.new(at) * CFrame.Angles(now * 3 + angle, angle, now * 2 + i))
	end
	return false
end

-- ======================================================================================== Fox

local function buildFox(site: Site)
	local scale, move = site.Scale, site.Move
	-- Deep blues (neon washes pale ones to white) and big enough to read (Dec 12 check).
	local blue = Color3.fromRGB(40, 120, 255)
	local pale = Color3.fromRGB(110, 190, 255)
	local function piece(name: string, size: Vector3, color: Color3): BasePart
		return moveBit(site, name, size * scale * 1.8, color)
	end
	move.Body = piece("FoxBody", Vector3.new(0.5, 0.42, 1.25), blue)
	move.Head = piece("FoxHead", Vector3.new(0.44, 0.4, 0.48), blue)
	move.Snout = piece("FoxSnout", Vector3.new(0.22, 0.18, 0.3), pale)
	move.Ears = {}
	for _, side in { -1, 1 } do
		table.insert(move.Ears, { Part = piece("FoxEar", Vector3.new(0.1, 0.3, 0.16), pale), Phase = side, Size = 0 })
	end
	move.Tails = {}
	for index = 1, 3 do
		table.insert(move.Tails, { Part = piece("FoxTail", Vector3.new(0.2, 0.2, 1.15), if index == 2 then pale else blue), Phase = index, Size = 0 })
	end
	if not site.Low then
		move.Fire = emitter(move.Body, {
			Texture = FIRE,
			Color = ColorSequence.new(Color3.fromRGB(160, 225, 255), Color3.fromRGB(70, 110, 255)),
			Size = seq(2.4 * scale, 0.1),
			Transparency = seq(0.1, 1),
			Lifetime = NumberRange.new(0.35, 0.6),
			Rate = 60,
			Speed = NumberRange.new(0.2, 0.6),
			Enabled = false,
		})
	end
end

local function startFox(site: Site)
	if site.Move.Fire then
		site.Move.Fire.Enabled = true
	end
end

local function stopFox(site: Site)
	if site.Move.Fire then
		site.Move.Fire.Enabled = false
	end
end

local function updateFox(site: Site, f: Frame): boolean
	local t = f.T
	if not t then
		return false
	end
	local center, scale, move, now = f.Center, f.Scale, site.Move, f.Now
	local right = center.RightVector
	-- A leap across in front of the crest, left to right.
	local span = 13 * scale
	local rise = 3.4 * scale
	local k = 1.8 * scale
	local from = center.Position - right * span / 2 + center.LookVector * 3.5 * scale - Vector3.yAxis * scale
	local at = from + right * span * t + Vector3.yAxis * 4 * t * (1 - t) * rise
	local slope = 4 * (1 - 2 * t) * rise / span
	local body = CFrame.lookAt(at, at + (right + Vector3.yAxis * slope).Unit) * CFrame.Angles(math.sin(now * 12) * 0.08, 0, 0)
	local alpha = 0.2 + 0.8 * fade(t, 0.1, 0.15)
	local head = body * CFrame.new(0, 0.22 * k, -0.8 * k)
	put(move.Body, body)
	put(move.Head, head)
	put(move.Snout, head * CFrame.new(0, -0.06 * k, -0.36 * k))
	for _, ear in move.Ears do
		put(ear.Part, head * CFrame.new(ear.Phase * 0.14 * k, 0.3 * k, 0.06 * k) * CFrame.Angles(-0.25, 0, ear.Phase * 0.15))
		ear.Part.Transparency = alpha
	end
	for _, tail in move.Tails do
		put(
			tail.Part,
			body
				* CFrame.new(0, 0.15 * k, 0.6 * k)
				* CFrame.Angles(0.55 + math.sin(now * 6 + tail.Phase) * 0.15, (tail.Phase - 2) * 0.45, 0)
				* CFrame.new(0, 0, 0.55 * k)
		)
		tail.Part.Transparency = alpha
	end
	move.Body.Transparency = alpha
	move.Head.Transparency = alpha
	move.Snout.Transparency = alpha
	return false
end

-- Every style: how long its move lasts, the wait between moves (min, max seconds) and its hooks.
local STYLES: { [string]: Style } = {
	Dragon = { Duration = 3.2, Gap = { 8, 11 }, Build = buildDragon, Update = updateDragon, Stop = stopDragon },
	Thunder = { Duration = 1.1, Gap = { 6, 9 }, Build = buildThunder, Update = updateThunder },
	Flame = { Duration = 2.6, Gap = { 8, 11 }, Build = buildFlame, Start = startFlame, Stop = stopFlame, Update = updateFlame },
	Moon = { Duration = 3, Gap = { 9, 12 }, Build = buildMoon, Start = startMoon, Stop = stopMoon, Update = updateMoon },
	Blossom = { Duration = 3.4, Gap = { 8, 11 }, Build = buildBlossom, Start = startBlossom, Update = updateBlossom },
	Fox = { Duration = 2.2, Gap = { 8, 11 }, Build = buildFox, Start = startFox, Stop = stopFox, Update = updateFox },
}

local function clear(site: Site)
	site.Folder:ClearAllChildren()
	site.Spirits = {}
	site.Falling = {}
	site.Bolts = {}
	site.Halo = nil
	site.Move = {}
	site.MoveParts = {}
	site.MoveActive = false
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
	site.Low = low
	local scale = if site.Hall then 1 else 0.6
	site.Scale = scale
	local count = 2 + level
	if low then
		count = math.max(2, math.ceil(count / 2))
	end
	local folder = site.Folder
	local style = crest.Id
	-- The first move comes a few seconds after the crest appears.
	site.MoveNext = os.clock() + 2 + math.random() * 4

	if site.Hall then
		local radius = HALL_RADIUS
		local halo = bit(folder, "Halo", Vector3.new(0.08, radius * 2 + 0.9, radius * 2 + 0.9), color, Enum.PartType.Cylinder)
		halo.Transparency = 0.92 - level * 0.025
		site.Halo = halo
		if level >= 5 and not low then
			light(halo, color, 16, 1.4)
		end
		if not low then
			if style == "Flame" then
				site.Move.Burst = emitter(halo, {
					Texture = FIRE,
					Color = ColorSequence.new(Color3.fromRGB(255, 210, 120), Color3.fromRGB(255, 90, 40)),
					Size = seq(1.6, 0.2),
					Transparency = seq(0.15, 1),
					Lifetime = NumberRange.new(0.6, 1),
					Rate = 8 + level * 4,
					Speed = NumberRange.new(0.5, 1.2),
					SpreadAngle = Vector2.new(180, 180),
					Acceleration = Vector3.new(0, 5, 0),
				})
			elseif style == "Moon" or style == "Thunder" then
				site.Move.Burst = emitter(halo, {
					Texture = SPARKLE,
					Color = ColorSequence.new(if style == "Moon" then Color3.fromRGB(210, 225, 255) else color),
					Size = seq(0.25, 0),
					Transparency = seq(0.2, 1),
					Lifetime = NumberRange.new(1.2, 2.2),
					Rate = 3 + level * 2,
					Speed = NumberRange.new(0.6, 1.4),
					SpreadAngle = Vector2.new(180, 180),
					Acceleration = if style == "Moon" then Vector3.new(0, 0.4, 0) else Vector3.zero,
				})
			end
		end
	end

	if style ~= "Dragon" then
		for k = 1, count do
			local phase = (k - 1) / count * math.pi * 2
			local part: BasePart
			if style == "Blossom" then
				part = bit(folder, "Petal", Vector3.new(0.5, 0.06, 0.34) * scale, color)
				part.Transparency = 0.15
			elseif style == "Flame" then
				part = bit(folder, "Ember", Vector3.one * 0.28 * scale, Color3.fromRGB(255, 120, 40))
			elseif style == "Fox" then
				part = bit(folder, "Foxfire", Vector3.one * 0.3 * scale, Color3.fromRGB(110, 190, 255), BALL)
				if not low then
					emitter(part, {
						Texture = FIRE,
						Color = ColorSequence.new(Color3.fromRGB(150, 220, 255), Color3.fromRGB(70, 110, 255)),
						Size = seq(1.2 * scale, 0.1),
						Transparency = seq(0.1, 1),
						Lifetime = NumberRange.new(0.45, 0.8),
						Rate = 18,
						Speed = NumberRange.new(0.2, 0.6),
						Acceleration = Vector3.new(0, 3, 0),
					})
				end
			else
				-- Moon and Thunder: little orbs, every other one smaller. Moon's first is a crescent:
				-- a bigger bright moon with a night-dark ball over most of it (Falling holds the
				-- shadow).
				local crescent = style == "Moon" and k == 1
				local size = (if crescent then 0.8 elseif k % 2 == 0 then 0.26 else 0.38) * scale
				part = bit(folder, "Orb", Vector3.one * size, if style == "Moon" then Color3.fromRGB(220, 232, 255) else color, BALL)
				if crescent then
					-- Neon so it shows one flat night-sky colour, not a lit grey ball.
					local shadow = bit(folder, "MoonShadow", Vector3.one * size * 0.9, Color3.fromRGB(16, 14, 44), BALL)
					table.insert(site.Falling, { Part = shadow, Phase = 1, Size = size })
				end
			end
			table.insert(site.Spirits, { Part = part, Phase = phase, Size = part.Size.X })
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

	local spec = STYLES[style]
	if spec and spec.Build then
		spec.Build(site, folder, color)
	end
end

local function startMove(site: Site, now: number)
	local spec = site.Style and STYLES[site.Style]
	if not spec then
		return
	end
	site.MoveActive = true
	site.MoveStart = now
	site.MoveStep = 0
	if spec.Start then
		spec.Start(site, now)
	end
end

local function stopMove(site: Site, now: number)
	local spec = site.Style and STYLES[site.Style]
	site.MoveActive = false
	for _, part in site.MoveParts do
		part.Transparency = 1
	end
	if spec then
		if spec.Stop then
			spec.Stop(site)
		end
		site.MoveNext = now + spec.Gap[1] + math.random() * (spec.Gap[2] - spec.Gap[1])
	end
end

-- The signature move's progress this frame (0..1), or nil between moves.
local function moveProgress(site: Site, now: number): number?
	local spec = site.Style and STYLES[site.Style]
	if not spec then
		return nil
	end
	if not site.MoveActive and now >= site.MoveNext then
		startMove(site, now)
	end
	if not site.MoveActive then
		return nil
	end
	local stretch = if IS_STUDIO then workspace:GetAttribute("CrestFXSlow") else nil
	local t = (now - site.MoveStart) / (spec.Duration * (if type(stretch) == "number" and stretch > 0 then stretch else 1))
	if t >= 1 then
		stopMove(site, now)
		return nil
	end
	return t
end

local function update(site: Site, now: number)
	local surge = math.max(0, site.Surge - now) / SURGE_SECONDS
	local speed = 1 + math.min(surge, 1) * 4
	site.Clock += math.min(now - site.Last, 0.1) * speed
	site.Last = now
	local clock = site.Clock
	local center = baseCenter(site)
	table.clear(batchParts)
	table.clear(batchFrames)
	if site.Hall and not (site.Parked and not site.Style) then
		-- The crest itself hovers above the beam (set back down once when there is no crest).
		local lifted = if site.Style then 1 else 0
		site.Parked = lifted == 0
		local offset = CFrame.new(0, (HOVER_LIFT + math.sin(now * 1.3) * BOB) * lifted, 0)
			* CFrame.Angles(0, math.sin(now * 0.5) * 0.12 * lifted, 0)
		local pivot = site.Moving[1].Base
		local moved = pivot * offset
		for _, item in site.Moving do
			put(item.Part, moved * pivot:ToObjectSpace(item.Base))
		end
		center = moved
	end
	if not site.Style then
		if #batchParts > 0 then
			workspace:BulkMoveTo(batchParts, batchFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
		return
	end
	local scale = site.Scale
	local radius = (if site.Hall then HALL_RADIUS + 0.9 else TABLET_RADIUS + 0.5) * (1 + 0.6 * math.sin(math.pi * math.min(surge, 1)))
	local style = site.Style
	local t = moveProgress(site, now)
	local frame: Frame = { Center = center, Radius = radius, Scale = scale, Now = now, Clock = clock, T = t }

	local halo = site.Halo
	if halo then
		put(halo, center * CFrame.new(0, 0, 0.45) * CFrame.Angles(0, math.rad(90), 0))
		halo.Transparency = math.clamp(0.92 - site.Level * 0.025 + math.sin(now * 2) * 0.025 - math.min(surge, 1) * 0.4, 0, 1)
	end

	local spec = STYLES[style]
	local placedSpirits = if spec and spec.Update then spec.Update(site, frame) else false
	if not placedSpirits then
		local base = if style == "Thunder" then 0.9 elseif style == "Moon" then 0.35 else 0.55
		-- Fox's move: the foxfire loops in a figure eight while the fox leaps.
		local loop = if style == "Fox" and t then math.sin(math.pi * t) else 0
		local firstSpirit = #batchFrames + 1
		for _, spirit in site.Spirits do
			local a = spirit.Phase + clock * base
			local r = radius + math.sin(now * 1.7 + spirit.Phase * 3) * 0.2 * scale
			local where = orbit(center, a, r, 0.6 * scale) + center.UpVector * math.sin(now * 2.2 + spirit.Phase) * 0.18
			if loop > 0 then
				where = where:Lerp(center * CFrame.new(math.cos(a * 1.6) * radius * 1.25, math.sin(a * 3.2) * radius * 0.45, -0.3), loop)
			end
			if style == "Blossom" or style == "Flame" then
				where *= CFrame.Angles(now * 1.9 + spirit.Phase, now * 1.3, spirit.Phase)
			end
			if style == "Flame" then
				spirit.Part.Transparency = 0.15 + math.abs(math.sin(now * 9 + spirit.Phase * 5)) * 0.35
			end
			put(spirit.Part, where)
		end
		if style == "Moon" and batchFrames[firstSpirit] then
			moonAfterOrbs(site, frame, batchFrames[firstSpirit])
		end
	end

	-- Petals falling from the hall crest, swaying, then starting again.
	if style == "Blossom" then
		for _, petal in site.Falling do
			local cycle = 5.5
			local p = (now + petal.Phase) % cycle / cycle
			local side = math.sin(petal.Phase * 7) * (radius + 0.5)
			local at = center.Position
				+ center.RightVector * (side + math.sin(now * 1.6 + petal.Phase) * 0.6)
				- center.LookVector * (0.6 + p * 1.5)
				+ Vector3.new(0, -p * 7, 0)
			put(petal.Part, CFrame.new(at) * CFrame.Angles(now * 2 + petal.Phase, petal.Phase, now * 1.4))
			petal.Part.Transparency = if p > 0.8 then (p - 0.8) * 5 else 0.1
		end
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
			-- The orbs are the last #Spirits frames placed before the bolts.
			local count = #site.Spirits
			local first = #batchFrames - count
			local k0 = math.min(site.BoltTarget, count)
			local from = batchFrames[first + k0].Position
			local target = batchFrames[first + k0 % count + 1].Position
			local previous = from
			for k, bolt in site.Bolts do
				local nextPoint = if k < #site.Bolts then from:Lerp(target, k / #site.Bolts) + site.BoltKinks[k] else target
				bolt.Size = Vector3.new(0.14 * scale, 0.14 * scale, (nextPoint - previous).Magnitude)
				put(bolt, CFrame.lookAt((previous + nextPoint) / 2, nextPoint))
				previous = nextPoint
			end
		end
		for _, bolt in site.Bolts do
			bolt.Transparency = if visible then 0 else 1
		end
	end

	workspace:BulkMoveTo(batchParts, batchFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local sites: { Site } = {}

-- A crest's big moment (a Rebirth 1 ceremony): whirl, flare and its signature move, now.
function CrestFX.Celebrate(plot: Model)
	local now = os.clock()
	for _, site in sites do
		if site.Plot == plot and site.Style then
			site.Surge = now + SURGE_SECONDS * 1.5
			if site.MoveActive then
				stopMove(site, now)
			end
			startMove(site, now)
		end
	end
end

function CrestFX.Start()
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
			Color = WHITE,
			Scale = if hall then 1 else 0.6,
			Low = false,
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
			Move = {},
			MoveParts = {},
			MoveStart = 0,
			MoveNext = 0,
			MoveActive = false,
			MoveStep = 0,
		}
		table.insert(sites, site)
		build(site)
		plot:GetAttributeChangedSignal("CrestId"):Connect(function()
			local had = site.Style
			build(site)
			if had and site.Style and had ~= site.Style then
				-- A new pick shows off at once: whirl and its signature move.
				local now = os.clock()
				site.Surge = now + SURGE_SECONDS
				startMove(site, now)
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

	if IS_STUDIO then
		workspace:GetAttributeChangedSignal("CrestFXPlay"):Connect(function()
			local now = os.clock()
			for _, site in sites do
				if site.Style then
					if site.MoveActive then
						stopMove(site, now)
					end
					startMove(site, now)
				end
			end
		end)
	end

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
