-- Lightning Luck look (LightningLuck attribute, set by LightningService), so others can see who is
-- charged. Dec 8 (Denis: "lightning luck not very pretty"): a small storm cloud rides over the
-- player's head and throws short gold bolts down past them; a few sparks stay on the body. No toast
-- when it ends (the HUD buff timer shows it).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)

local LightningAura = {}

local COLOR = Color3.fromRGB(255, 228, 120)
-- Lit top, darker underside. The first dark grey (78, 68, 102) vanished against the night sky.
local CLOUD_TOP = Color3.fromRGB(140, 120, 180)
local CLOUD_BASE = Color3.fromRGB(88, 74, 122)
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local NAME = "LightningAura"
local CHECK_EVERY = 0.3
-- Cloud centre above the root part: soft smoke puffs (particles, not parts, so it reads as a cloud and
-- never blocks your own camera).
local CLOUD_HEIGHT = 4.2
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
-- Bolts: seconds between strikes, segments per bolt, how long one shows, and how near you to draw.
local STRIKE_GAP = { 0.7, 1.4 }
local BOLT_SEGMENTS = 5
local BOLT_SECONDS = 0.14
local DRAW_RANGE = 110

local nextStrike: { [Player]: number } = {}

local function build(root: BasePart)
	local model = Instance.new("Model")
	model.Name = NAME
	local core = Instance.new("Part")
	core.Name = "CloudCore"
	core.Size = Vector3.new(2.8, 0.5, 2.8)
	core.Transparency = 1
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CastShadow = false
	core.Massless = true
	core.CFrame = root.CFrame * CFrame.new(0, CLOUD_HEIGHT, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = core
	weld.Parent = core
	core.Parent = model
	local low = Settings.LowEffects()
	local cloud = Instance.new("ParticleEmitter")
	cloud.Name = "Cloud"
	cloud.Texture = SMOKE
	cloud.Color = ColorSequence.new(CLOUD_TOP, CLOUD_BASE)
	cloud.LightEmission = 0.15
	cloud.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(0.5, 1.8),
		NumberSequenceKeypoint.new(1, 1.5),
	})
	cloud.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.25),
		NumberSequenceKeypoint.new(0.75, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	cloud.Lifetime = NumberRange.new(1.4, 2)
	cloud.Speed = NumberRange.new(0.1, 0.4)
	cloud.SpreadAngle = Vector2.new(180, 20)
	cloud.Rotation = NumberRange.new(0, 360)
	cloud.RotSpeed = NumberRange.new(-20, 20)
	cloud.LockedToPart = true
	cloud.Rate = if low then 10 else 24
	cloud.Parent = core
	-- Gold flicker inside the cloud, as if lit from within.
	local light = Instance.new("PointLight")
	light.Color = COLOR
	light.Range = 9
	light.Brightness = 1.1
	light.Parent = core
	local glints = Instance.new("ParticleEmitter")
	glints.Texture = SPARK
	glints.Color = ColorSequence.new(COLOR)
	glints.LightEmission = 1
	glints.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	glints.Lifetime = NumberRange.new(0.2, 0.4)
	glints.Speed = NumberRange.new(1, 3)
	glints.SpreadAngle = Vector2.new(180, 180)
	glints.Rate = if low then 3 else 8
	glints.Parent = core
	local holder = Instance.new("Attachment")
	holder.Name = "Sparks"
	holder.Position = Vector3.new(0, 0.5, 0)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARK
	sparks.Color = ColorSequence.new(COLOR)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.2, 0.4)
	sparks.Speed = NumberRange.new(4, 8)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = if low then 3 else 10
	sparks.Parent = holder
	holder.Parent = root
	model.Parent = root.Parent
end

-- One jagged gold bolt from under the cloud down past the player, gone in BOLT_SECONDS.
local function strike(root: BasePart)
	local top = root.Position + Vector3.new(math.random() - 0.5, CLOUD_HEIGHT - 0.4, math.random() - 0.5)
	local angle = math.random() * math.pi * 2
	local bottom = root.Position + Vector3.new(math.cos(angle) * 1.6, -2.6, math.sin(angle) * 1.6)
	local folder = Instance.new("Folder")
	folder.Name = "LightningBolt"
	local previous = top
	for index = 1, BOLT_SEGMENTS do
		local t = index / BOLT_SEGMENTS
		local point = top:Lerp(bottom, t)
		if index < BOLT_SEGMENTS then
			point += Vector3.new((math.random() - 0.5) * 1.1, 0, (math.random() - 0.5) * 1.1)
		end
		local length = (point - previous).Magnitude
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = COLOR
		part.Size = Vector3.new(0.14, 0.14, length)
		part.CFrame = CFrame.lookAt((previous + point) / 2, point)
		part.Parent = folder
		previous = point
	end
	folder.Parent = workspace
	task.delay(BOLT_SECONDS, function()
		folder:Destroy()
	end)
end

local function update(player: Player, now: number, camera: Vector3?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local want = type(player:GetAttribute("LightningLuck")) == "number"
	local existing = character:FindFirstChild(NAME)
	if want and not existing then
		build(root)
	elseif existing and not want then
		existing:Destroy()
		local sparks = root:FindFirstChild("Sparks")
		if sparks then
			sparks:Destroy()
		end
	end
	if want and not Settings.LowEffects() and camera and (root.Position - camera).Magnitude < DRAW_RANGE then
		if now >= (nextStrike[player] or 0) then
			nextStrike[player] = now + STRIKE_GAP[1] + math.random() * (STRIKE_GAP[2] - STRIKE_GAP[1])
			strike(root)
		end
	end
end

function LightningAura.Start()
	Players.PlayerRemoving:Connect(function(player)
		nextStrike[player] = nil
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < CHECK_EVERY / 3 then
			return
		end
		elapsed = 0
		local camera = workspace.CurrentCamera
		local at = if camera then camera.CFrame.Position else nil
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			update(player, now, at)
		end
	end)
end

return LightningAura
