-- Rebirth spirits (Dec 9, Denis: "like the halos in sell lemons but something related to spirits,
-- according to how many rebirths you did that's how many you have"): little hitodama, spirit
-- flames with a short tail. A small violet flame is one Rebirth and a big gold flame is five, so
-- R6 = one gold + one violet and R12 = two gold + two violet (at most 4 of each, R24+).
-- Dec 10 (Denis: "around full body or something that makes it feel rewarding to actually
-- rebirth"): the flames weave up and down around the whole body instead of over the head, and
-- every reborn player wears a full-body aura from the VFX pack that grows grander at Rebirth 1, 3,
-- 6, 10, 16 and 25 (AURA_TIERS). The moment you rebirth, the aura and flames surge for a few
-- seconds. Built on this client for every character (client-only parts in a workspace folder),
-- moved every frame, dropped far from the camera; Low effects drops the tails and thins the aura.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)
local RelicAura = require(script.Parent.RelicAura)

local RebirthWisps = {}

local GOLD_EVERY = 5
local MAX_EACH = 4
-- Full-colour Neon at part transparency: whiter tints bloom into plain white dots (Studio check).
local SMALL = { Size = 0.3, Color = Color3.fromRGB(160, 110, 235) }
local BIG = { Size = 0.46, Color = Color3.fromRGB(255, 176, 40) }
-- The flames circle the body (radius, turns per second) and weave between the knees and above the
-- head (studs from the body's centre).
local RADIUS = 1.7
local SPIN = 0.22
local LOW_Y = -1.6
local HIGH_Y = 2.6
local WEAVE = 0.55
local MAX_DISTANCE = 90
-- Auras cost more: only near the camera (with a little slack so they don't flicker at the edge).
local AURA_DISTANCE = 70
local AURA_SLACK = 8
-- The pack's auras were authored around a 5-stud body.
local BODY_HEIGHT = 5
-- A calm aura (Denis: no glare). The pack's auras were made for relic pedestals: on a body they
-- swallowed the character in a fire tornado (Studio check, Dec 10). So on players they are smaller,
-- thinner, see-through and their glow is capped; the shapes and colours stay.
local AURA_SCALE = 0.78
local AURA_DENSITY = 0.45
local MAX_LIGHT_EMISSION = 0.6
local MAX_BRIGHTNESS = 1.3
local OPACITY = 0.55
-- Rebirth moment: a bigger, denser aura and faster, wider flames for a few seconds.
local SURGE_SECONDS = 3.5
local SURGE_BOOST = 1.2
local SURGE_DENSITY = 0.9

-- From this many Rebirths, this aura (ReplicatedStorage.VFX.Auras).
RebirthWisps.AuraTiers = {
	{ From = 1, Aura = "Aura_Rare", Name = "Spirit Aura" },
	{ From = 3, Aura = "Aura_Epic", Name = "Violet Aura" },
	{ From = 6, Aura = "Aura_Legendary", Name = "Golden Aura" },
	{ From = 10, Aura = "Aura_Mythic", Name = "Crimson Aura" },
	{ From = 16, Aura = "Aura_Celestial", Name = "Celestial Aura" },
	{ From = 25, Aura = "Aura_Cosmic", Name = "Cosmic Aura" },
}

-- How many big (5) and small (1) spirits a Rebirth count shows.
function RebirthWisps.counts(rebirths: number): (number, number)
	local big = math.min(rebirths // GOLD_EVERY, MAX_EACH)
	local small = math.min(rebirths - big * GOLD_EVERY, MAX_EACH)
	return big, math.max(small, 0)
end

-- The aura tier worn at this many Rebirths (nil before the first).
function RebirthWisps.auraTier(rebirths: number): { From: number, Aura: string, Name: string }?
	local found = nil
	for _, tier in RebirthWisps.AuraTiers do
		if rebirths >= tier.From then
			found = tier
		end
	end
	return found
end

type Wisp = { Part: BasePart, Tail: ParticleEmitter }
type Entry = {
	Root: BasePart,
	Humanoid: Humanoid?,
	Key: string,
	Wisps: { Wisp },
	Phase: number,
	Low: boolean,
	Rebirths: number,
	SurgeUntil: number,
	Anchor: BasePart?,
	Aura: RelicAura.Handle?,
	AuraKey: string,
}

local function wisp(folder: Instance, kind: { Size: number, Color: Color3 }): Wisp
	local part = Instance.new("Part")
	part.Name = "Spirit"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * kind.Size
	part.Material = Enum.Material.Neon
	part.Color = kind.Color
	part.Transparency = 0.35
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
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

-- Where the body's centre is: halfway up a 5-stud body standing on the ground under the root.
local function bodyCentre(entry: Entry): Vector3
	local root = entry.Root
	local hip = if entry.Humanoid then entry.Humanoid.HipHeight else 2
	local feet = root.Position.Y - root.Size.Y / 2 - hip
	return Vector3.new(root.Position.X, feet + BODY_HEIGHT / 2, root.Position.Z)
end

-- Keeps `opacity` of every point's opacity (1 = as authored).
local function fainter(sequence: NumberSequence, opacity: number): NumberSequence
	local points = {}
	for _, point in sequence.Keypoints do
		table.insert(points, NumberSequenceKeypoint.new(point.Time, 1 - (1 - point.Value) * opacity, point.Envelope * opacity))
	end
	return NumberSequence.new(points)
end

local function dropAura(entry: Entry)
	if entry.Aura then
		entry.Aura:Destroy()
		entry.Aura = nil
	end
	if entry.Anchor then
		entry.Anchor:Destroy()
		entry.Anchor = nil
	end
	entry.AuraKey = ""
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
			dropAura(entry)
			shown[player] = nil
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		clear(player)
		lastRebirths[player] = nil
		surgeUntil[player] = nil
	end)

	-- The aura this entry should wear now ("" = none: too far, or no Rebirth yet).
	local function auraKeyFor(entry: Entry, distance: number, now: number): string
		local tier = RebirthWisps.auraTier(entry.Rebirths)
		if not tier then
			return ""
		end
		local limit = if entry.AuraKey ~= "" then AURA_DISTANCE + AURA_SLACK else AURA_DISTANCE
		if distance > limit then
			return ""
		end
		local surge = now < entry.SurgeUntil
		return `{tier.Aura}|{entry.Low}|{surge}`
	end

	local function wearAura(entry: Entry, key: string, now: number)
		dropAura(entry)
		entry.AuraKey = ""
		if key == "" then
			return
		end
		local tier = RebirthWisps.auraTier(entry.Rebirths)
		local template = tier and RelicAura.template(tier.Aura)
		if not template then
			-- Not there (yet): tried again on the next pass.
			return
		end
		entry.AuraKey = key
		local anchor = Instance.new("Part")
		anchor.Name = "RebirthAura"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(2, BODY_HEIGHT, 1)
		anchor.CFrame = CFrame.new(bodyCentre(entry))
		anchor.Parent = folder
		local surge = now < entry.SurgeUntil
		entry.Anchor = anchor
		entry.Aura = RelicAura.attach(anchor, template, {
			Low = entry.Low,
			Scale = AURA_SCALE * (if surge then SURGE_BOOST else 1),
			Density = if surge then SURGE_DENSITY else AURA_DENSITY,
			Upright = true,
		})
		for _, item in anchor:GetDescendants() do
			if item:IsA("ParticleEmitter") or item:IsA("Beam") then
				item.LightEmission = math.min(item.LightEmission, MAX_LIGHT_EMISSION)
				item.Brightness = math.min(item.Brightness, MAX_BRIGHTNESS)
				item.Transparency = fainter(item.Transparency, OPACITY)
			elseif item:IsA("PointLight") or item:IsA("SpotLight") then
				item.Brightness = math.min(item.Brightness, 0.6)
			end
			if item:IsA("BasePart") then
				item.CanCollide = false
				item.CanQuery = false
				item.CanTouch = false
				item.CastShadow = false
				item.Massless = true
			end
		end
	end

	-- Which players get spirits and how many (twice a second), and which auras to wear.
	local check = 1
	RunService.Heartbeat:Connect(function(dt)
		check += dt
		if check < 0.5 then
			return
		end
		check = 0
		local low = Settings.LowEffects()
		local now = os.clock()
		local camera = workspace.CurrentCamera
		local from = if camera then camera.CFrame.Position else Vector3.zero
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
			if count <= 0 or not (root and root:IsA("BasePart")) then
				clear(player)
				continue
			end
			local big, small = RebirthWisps.counts(count)
			local key = `{big}|{small}|{low}`
			local entry = shown[player]
			if not (entry and entry.Root == root and entry.Key == key) then
				clear(player)
				local wisps = {}
				for _ = 1, big do
					table.insert(wisps, wisp(folder, BIG))
				end
				for _ = 1, small do
					table.insert(wisps, wisp(folder, SMALL))
				end
				entry = {
					Root = root :: BasePart,
					Humanoid = character:FindFirstChildOfClass("Humanoid"),
					Key = key,
					Wisps = wisps,
					Phase = math.random() * math.pi * 2,
					Low = low,
					Rebirths = count,
					SurgeUntil = 0,
					Anchor = nil,
					Aura = nil,
					AuraKey = "",
				}
				shown[player] = entry
			end
			local current = entry :: Entry
			current.Rebirths = count
			current.SurgeUntil = surgeUntil[player] or 0
			local want = auraKeyFor(current, (bodyCentre(current) - from).Magnitude, now)
			if want ~= current.AuraKey then
				wearAura(current, want, now)
			end
		end
	end)

	-- Weave every player's flames round their body and keep their aura on them; far ones hidden.
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local from = if camera then camera.CFrame.Position else Vector3.zero
		local now = os.clock()
		for _, entry in shown do
			local root = entry.Root
			if not root.Parent then
				continue
			end
			local centre = bodyCentre(entry)
			if entry.Anchor then
				-- Upright, turning with the character.
				local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
				entry.Anchor.CFrame = if look.Magnitude > 0.01
					then CFrame.lookAt(centre, centre + look.Unit)
					else CFrame.new(centre)
			end
			local visible = (centre - from).Magnitude <= MAX_DISTANCE
			local surging = now < entry.SurgeUntil
			local n = #entry.Wisps
			for index, item in entry.Wisps do
				local tail = visible and not entry.Low
				if item.Tail.Enabled ~= tail then
					item.Tail.Enabled = tail
				end
				local hidden = if visible then 0 else 1
				if item.Part.LocalTransparencyModifier ~= hidden then
					item.Part.LocalTransparencyModifier = hidden
				end
				-- Far flames are hidden and not moved (GPT 6.2 review: no per-frame work offscreen).
				if visible then
					local spin = if surging then SPIN * 3 else SPIN
					local radius = if surging then RADIUS * 1.35 else RADIUS
					local angle = entry.Phase + now * spin * math.pi * 2 + (index - 1) / n * math.pi * 2
					-- Each flame weaves between knees and crown, out of step with the others.
					local weave = 0.5 + 0.5 * math.sin(now * WEAVE * math.pi * 2 + (index - 1) / n * math.pi * 2 + entry.Phase)
					local y = LOW_Y + (HIGH_Y - LOW_Y) * weave
					item.Part.CFrame = CFrame.new(centre + Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius))
				end
			end
		end
	end)
end

return RebirthWisps
