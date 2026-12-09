-- Rebirth spirits (Dec 9, Denis: "like the halos in sell lemons but something related to spirits,
-- according to how many rebirths you did that's how many you have"): little hitodama, spirit
-- flames with a short tail, circle over every reborn player's head. A small violet flame is one
-- Rebirth and a big gold flame is five, so R6 = one gold + one violet and R12 = two gold + two
-- violet (at most 4 of each, R24+). Built on this client for every character (client-only parts in
-- a workspace folder), moved every frame, hidden far from the camera; Low effects drops the tails.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)

local RebirthWisps = {}

local GOLD_EVERY = 5
local MAX_EACH = 4
-- Full-colour Neon at part transparency: whiter tints bloom into plain white dots (Studio check).
local SMALL = { Size = 0.26, Color = Color3.fromRGB(160, 110, 235) }
local BIG = { Size = 0.4, Color = Color3.fromRGB(255, 176, 40) }
-- Ring over the head: height above the head's centre, radius, turns per second.
local HEIGHT = 1.35
local RADIUS = 1.25
local SPIN = 0.16
local BOB = 0.12
local MAX_DISTANCE = 90

-- How many big (5) and small (1) spirits a Rebirth count shows.
function RebirthWisps.counts(rebirths: number): (number, number)
	local big = math.min(rebirths // GOLD_EVERY, MAX_EACH)
	local small = math.min(rebirths - big * GOLD_EVERY, MAX_EACH)
	return big, math.max(small, 0)
end

type Wisp = { Part: BasePart, Tail: ParticleEmitter }
type Entry = { Head: BasePart, Key: string, Wisps: { Wisp }, Phase: number, Low: boolean }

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
	tail.Lifetime = NumberRange.new(0.35, 0.55)
	tail.Rate = 24
	tail.Speed = NumberRange.new(0)
	tail.Acceleration = Vector3.new(0, 1.2, 0)
	tail.LockedToPart = false
	tail.Parent = part
	part.Parent = folder
	return { Part = part, Tail = tail }
end

function RebirthWisps.Start()
	local folder = Instance.new("Folder")
	folder.Name = "RebirthWisps"
	folder.Parent = workspace
	local shown: { [Player]: Entry } = {}

	local function clear(player: Player)
		local entry = shown[player]
		if entry then
			for _, item in entry.Wisps do
				item.Part:Destroy()
			end
			shown[player] = nil
		end
	end
	Players.PlayerRemoving:Connect(clear)

	-- Which players get spirits and how many (twice a second).
	local check = 1
	RunService.Heartbeat:Connect(function(dt)
		check += dt
		if check < 0.5 then
			return
		end
		check = 0
		local low = Settings.LowEffects()
		for _, player in Players:GetPlayers() do
			local rebirths = player:GetAttribute("Rebirths")
			local count = if type(rebirths) == "number" then rebirths else 0
			local character = player.Character
			local head = character and character:FindFirstChild("Head")
			if count <= 0 or not (head and head:IsA("BasePart")) then
				clear(player)
				continue
			end
			local big, small = RebirthWisps.counts(count)
			local key = `{big}|{small}|{low}`
			local entry = shown[player]
			if entry and entry.Head == head and entry.Key == key then
				continue
			end
			clear(player)
			local wisps = {}
			for _ = 1, big do
				table.insert(wisps, wisp(folder, BIG))
			end
			for _ = 1, small do
				table.insert(wisps, wisp(folder, SMALL))
			end
			shown[player] = {
				Head = head :: BasePart,
				Key = key,
				Wisps = wisps,
				Phase = math.random() * math.pi * 2,
				Low = low,
			}
		end
	end)

	-- Circle every ring around its head; far rings are hidden.
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local from = if camera then camera.CFrame.Position else Vector3.zero
		local now = os.clock()
		for _, entry in shown do
			local head = entry.Head
			if not head.Parent then
				continue
			end
			local center = head.Position + Vector3.new(0, HEIGHT, 0)
			local visible = (center - from).Magnitude <= MAX_DISTANCE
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
				-- Far rings are hidden and not moved (GPT 6.2 review: no per-frame work offscreen).
				if visible then
					local angle = entry.Phase + now * SPIN * math.pi * 2 + (index - 1) / n * math.pi * 2
					local bob = math.sin(now * 2.2 + index) * BOB
					item.Part.CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * RADIUS, bob, math.sin(angle) * RADIUS))
				end
			end
		end
	end)
end

return RebirthWisps
