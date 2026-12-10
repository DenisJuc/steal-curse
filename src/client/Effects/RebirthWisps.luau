-- Rebirth spirits (Dec 9, Denis: "like the halos in sell lemons but something related to spirits,
-- according to how many rebirths you did that's how many you have"): little hitodama, spirit
-- flames with a short tail. A small violet flame is one Rebirth and a big gold flame is five, so
-- R6 = one gold + one violet and R12 = two gold + two violet (at most 4 of each, R24+).
-- Dec 10, second pass (Denis: "i dont want to use auras on the player, i just want something cool
-- rotating around the character"): a spirit gyroscope. Glowing rings in the tier's colour circle
-- the chest, each tilted and slowly wobbling while it spins; every ring is four comet dashes chasing
-- each other. The flames ride the first ring like beads. More rings and richer colours at Rebirth
-- 1, 3, 6, 10, 16 and 25 (RingTiers). The moment you rebirth, the rings flare wide and spin fast
-- for a few seconds. Built on this client for every character (client-only parts in a workspace
-- folder), moved every frame, dropped far from the camera; Low effects drops the tails and the
-- extra rings.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)

local RebirthWisps = {}

local GOLD_EVERY = 5
local MAX_EACH = 4
-- Full-colour Neon at part transparency: whiter tints bloom into plain white dots (Studio check).
local SMALL = { Size = 0.3, Color = Color3.fromRGB(160, 110, 235) }
local BIG = { Size = 0.46, Color = Color3.fromRGB(255, 176, 40) }
local MAX_DISTANCE = 90
-- The flames' tails cost the most: only on players this near (GPT 6.2 review: crowded servers).
local TAIL_DISTANCE = 45
-- With no torso to go by: the chest of a 5-stud body standing on the ground under the root.
local BODY_HEIGHT = 5
local CHEST = 0.35
-- A quarter circle as a Bezier curve: control points this far along the tangents (times radius).
local ARC = 0.5523
-- Each ring: radius (studs), tilt (radians), how fast the tilt wobbles round and how fast the
-- ring spins (turns per second; negative turns the other way), its width and the wobble's start.
type RingSpec = { Radius: number, Tilt: number, Wobble: number, Spin: number, Width: number, Phase: number }
local RINGS: { RingSpec } = {
	{ Radius = 2.1, Tilt = 0.24, Wobble = 0.16, Spin = 0.55, Width = 0.16, Phase = 0 },
	{ Radius = 2.35, Tilt = 1.05, Wobble = -0.12, Spin = -0.45, Width = 0.12, Phase = math.pi / 2 },
	{ Radius = 2.6, Tilt = -0.7, Wobble = 0.2, Spin = 0.7, Width = 0.1, Phase = math.pi },
}
-- Rebirth moment: the rings flare out and spin fast, settling over a few seconds.
local SURGE_SECONDS = 3.5
local SURGE_WIDER = 0.45
local SURGE_FASTER = 3

-- From this many Rebirths: this many rings in this colour (the rarity colours, Rare to Cosmic).
export type RingTier = { From: number, Rings: number, Color: Color3, Name: string, Faster: number? }
RebirthWisps.RingTiers = {
	{ From = 1, Rings = 1, Color = Color3.fromRGB(80, 170, 255), Name = "Spirit Ring" },
	{ From = 3, Rings = 1, Color = Color3.fromRGB(175, 100, 255), Name = "Violet Ring" },
	{ From = 6, Rings = 2, Color = Color3.fromRGB(255, 190, 45), Name = "Golden Rings" },
	{ From = 10, Rings = 2, Color = Color3.fromRGB(255, 70, 95), Name = "Crimson Rings" },
	{ From = 16, Rings = 3, Color = Color3.fromRGB(90, 235, 255), Name = "Celestial Rings" },
	{ From = 25, Rings = 3, Color = Color3.fromRGB(255, 110, 220), Name = "Cosmic Rings", Faster = 1.35 },
} :: { RingTier }

-- How many big (5) and small (1) spirits a Rebirth count shows.
function RebirthWisps.counts(rebirths: number): (number, number)
	local big = math.min(rebirths // GOLD_EVERY, MAX_EACH)
	local small = math.min(rebirths - big * GOLD_EVERY, MAX_EACH)
	return big, math.max(small, 0)
end

-- The ring tier worn at this many Rebirths (nil before the first).
function RebirthWisps.ringTier(rebirths: number): RingTier?
	local found = nil
	for _, tier in RebirthWisps.RingTiers do
		if rebirths >= tier.From then
			found = tier
		end
	end
	return found
end

type Wisp = { Part: BasePart, Tail: ParticleEmitter }
type Ring = { Part: BasePart, Beams: { Beam }, Attachments: { Attachment }, Spec: RingSpec, Grow: number, Angle: number }
type Entry = {
	Root: BasePart,
	Torso: BasePart?,
	Humanoid: Humanoid?,
	Key: string,
	Wisps: { Wisp },
	Rings: { Ring },
	Phase: number,
	Faster: number,
	SurgeUntil: number,
	Visible: boolean,
	Tails: boolean,
	Low: boolean,
}

local function quietPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	return part
end

local function wisp(folder: Instance, kind: { Size: number, Color: Color3 }): Wisp
	local part = quietPart("Spirit")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * kind.Size
	part.Material = Enum.Material.Neon
	part.Color = kind.Color
	part.Transparency = 0.35
	-- The flame's tail: soft puffs left behind as it circles, drifting up like a flame.
	local tail = Instance.new("ParticleEmitter")
	tail.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	tail.Color = ColorSequence.new(kind.Color)
	tail.LightEmission = 0.4
	tail.LightInfluence = 0
	tail.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, kind.Size * 1.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	tail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	tail.Lifetime = NumberRange.new(0.45, 0.7)
	tail.Rate = 28
	tail.Speed = NumberRange.new(0)
	tail.Acceleration = Vector3.new(0, 1.2, 0)
	tail.LockedToPart = false
	tail.Parent = part
	part.Parent = folder
	return { Part = part, Tail = tail }
end

-- Puts a ring's four attachments on a circle of this radius, each pointing along the tangent (the
-- beams curve along their attachments' X axes).
local function placeRing(item: Ring, radius: number)
	for i, at in item.Attachments do
		local angle = (i - 1) * math.pi / 2
		local position = Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		at.CFrame = CFrame.fromMatrix(position, tangent, Vector3.yAxis)
	end
	for _, beam in item.Beams do
		beam.CurveSize0 = radius * ARC
		beam.CurveSize1 = radius * ARC
	end
end

-- A ring of four curved beams round an invisible part, in the part's XZ plane. Each quarter is
-- bright at its head and fades to its tail, so a spinning ring reads as four dashes chasing.
local function ring(folder: Instance, spec: RingSpec, color: Color3): Ring
	local part = quietPart("RebirthRing")
	part.Size = Vector3.one * 0.2
	part.Transparency = 1
	local attachments = {}
	for _ = 1, 4 do
		local at = Instance.new("Attachment")
		at.Parent = part
		table.insert(attachments, at)
	end
	local beams = {}
	for i = 1, 4 do
		local beam = Instance.new("Beam")
		beam.Attachment0 = attachments[i]
		beam.Attachment1 = attachments[i % 4 + 1]
		beam.Segments = 16
		beam.FaceCamera = true
		beam.Width0 = spec.Width
		beam.Width1 = spec.Width * 0.55
		beam.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.25), color)
		beam.LightEmission = 0.75
		beam.LightInfluence = 0
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.55, 0.5),
			NumberSequenceKeypoint.new(1, 0.9),
		})
		beam.Parent = part
		table.insert(beams, beam)
	end
	local item = { Part = part, Beams = beams, Attachments = attachments, Spec = spec, Grow = 1, Angle = spec.Phase }
	placeRing(item, spec.Radius)
	part.Parent = folder
	return item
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

function RebirthWisps.Start()
	local folder = Instance.new("Folder")
	folder.Name = "RebirthWisps"
	folder.Parent = workspace
	local shown: { [Player]: Entry } = {}
	-- Rebirths last seen per player: a rise is a rebirth that just happened (surge).
	local lastRebirths: { [Player]: number } = {}
	-- When each player's surge ends, kept apart from their effects so a respawn keeps it.
	local surgeUntil: { [Player]: number } = {}

	local function clear(player: Player)
		local entry = shown[player]
		if entry then
			for _, item in entry.Wisps do
				item.Part:Destroy()
			end
			for _, item in entry.Rings do
				item.Part:Destroy()
			end
			shown[player] = nil
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		clear(player)
		lastRebirths[player] = nil
		surgeUntil[player] = nil
	end)

	-- Which players get rings and spirits (twice a second).
	local check = 1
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
				-- A rebirth just happened (not the first value, set when their data loads).
				if before and count > before then
					surgeUntil[player] = now + SURGE_SECONDS
				end
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local tier = RebirthWisps.ringTier(count)
			if not tier or not (root and root:IsA("BasePart")) then
				clear(player)
				continue
			end
			local big, small = RebirthWisps.counts(count)
			local key = `{big}|{small}|{low}|{tier.From}`
			local entry = shown[player]
			if not (entry and entry.Root == root and entry.Key == key) then
				clear(player)
				local made: { Ring } = {}
				for i = 1, if low then 1 else tier.Rings do
					table.insert(made, ring(folder, RINGS[i], tier.Color))
				end
				local wisps = {}
				for _ = 1, big do
					table.insert(wisps, wisp(folder, BIG))
				end
				for _ = 1, small do
					table.insert(wisps, wisp(folder, SMALL))
				end
				for _, item in wisps do
					item.Tail.Enabled = not low
				end
				local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
				entry = {
					Root = root :: BasePart,
					Torso = if torso and torso:IsA("BasePart") then torso else nil,
					Humanoid = character:FindFirstChildOfClass("Humanoid"),
					Key = key,
					Wisps = wisps,
					Rings = made,
					Phase = math.random() * math.pi * 2,
					Faster = tier.Faster or 1,
					SurgeUntil = 0,
					Visible = true,
					Tails = not low,
					Low = low,
				}
				shown[player] = entry
			end
			local current = entry :: Entry
			current.SurgeUntil = surgeUntil[player] or 0
		end
	end)

	-- Turn every player's rings and carry the spirits on the first one; far ones hidden.
	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local from = if camera then camera.CFrame.Position else Vector3.zero
		local now = os.clock()
		for _, entry in shown do
			local root = entry.Root
			local centre = chest(entry)
			local distance = (centre - from).Magnitude
			-- A character being removed (respawn) hides at once; the next pass rebuilds or clears it.
			local visible = root:IsDescendantOf(workspace) and distance <= MAX_DISTANCE
			if visible ~= entry.Visible then
				entry.Visible = visible
				for _, item in entry.Rings do
					for _, beam in item.Beams do
						beam.Enabled = visible
					end
				end
				for _, item in entry.Wisps do
					item.Part.LocalTransparencyModifier = if visible then 0 else 1
				end
			end
			local tails = visible and not entry.Low and distance <= TAIL_DISTANCE
			if tails ~= entry.Tails then
				entry.Tails = tails
				for _, item in entry.Wisps do
					item.Tail.Enabled = tails
					if not tails then
						-- Disabling only stops new puffs: the old ones go too.
						item.Tail:Clear()
					end
				end
			end
			-- Far rings are hidden and not moved (no per-frame work offscreen).
			if not visible then
				continue
			end
			-- 1 at the rebirth, easing to 0 as the surge ends.
			local surge = math.clamp((entry.SurgeUntil - now) / SURGE_SECONDS, 0, 1)
			surge *= surge
			local grow = 1 + SURGE_WIDER * surge
			local speed = entry.Faster * (1 + SURGE_FASTER * surge)
			local first: CFrame? = nil
			for index, item in entry.Rings do
				local spec = item.Spec
				local wobble = entry.Phase + spec.Phase + now * spec.Wobble * math.pi * 2
				-- Spin builds up frame by frame, so a change of speed never jumps the ring.
				item.Angle = (item.Angle + dt * spec.Spin * speed * math.pi * 2) % (math.pi * 2)
				local spin = entry.Phase + item.Angle
				local frame = CFrame.new(centre)
					* CFrame.Angles(0, wobble, 0)
					* CFrame.Angles(spec.Tilt, 0, 0)
					* CFrame.Angles(0, spin, 0)
				item.Part.CFrame = frame
				if index == 1 then
					first = frame
				end
				-- A surge widens and thickens the ring (only touched while it changes).
				if math.abs(grow - item.Grow) > 0.004 or (surge == 0 and item.Grow ~= 1) then
					item.Grow = grow
					placeRing(item, spec.Radius * grow)
					for _, beam in item.Beams do
						beam.Width0 = spec.Width * (1 + surge)
					end
				end
			end
			-- The spirits ride the first ring, evenly spaced.
			if first then
				local radius = RINGS[1].Radius * grow
				local n = #entry.Wisps
				for index, item in entry.Wisps do
					local angle = (index - 1) / n * math.pi * 2 + math.pi / 4
					item.Part.CFrame = first * CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
				end
			end
		end
	end)
end

return RebirthWisps
