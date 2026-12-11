-- Spirit speed pads (Dec 10, Denis: "make them speedy pads"): the glowing rings down the middle of
-- Shrine Street (WildBuilder, tagged "SpiritPad" on each pad's Core). Run through one and you get
-- a short burst of speed (SprintController reads SpiritPads.multiplier()), the ring sends a
-- shockwave out across the cobbles, its three wisps dart to you, a violet trail streams behind
-- you and the camera kicks out a little. Everything here is local: you see your own boosts.
-- Tuning: Config.Plots.Street.Pads.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local CameraFov = require(script.Parent.CameraFov)
local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)

local SpiritPads = {}

local PADS = Config.Plots.Street.Pads
local TRAIL_COLOR = Color3.fromRGB(190, 160, 255)
local ORBIT_RANGE = 160 -- wisps only turn on pads this close to the camera
local SPIN_RANGE = 90 -- the seal's inner ring only turns this close (each turn redraws the GUI)
local LOW_RANGE = 60 -- with Low effects, tails and motes only run this close
local WISP_REST = 0.2 -- the wisps' resting transparency
local ORBIT_RADIUS = 1.7
local WISP_HEIGHT = 2.6
local SPIN = 30 -- degrees/s the inner ring turns at rest
local SPIN_BURST = 540 -- extra degrees/s right after you run through, easing off
local POOL_REST = 0.8 -- the seal's inner pool at rest
local FADE_OUT = 0.4 -- the boost eases off over its last seconds
local MAX_STEP_SPEED = 150 -- studs/s between frames; faster is a teleport, not a run
local BAND = 7 -- how far above or below a pad still counts as on it
local PAD_COOLDOWN = 0.8

type Pad = {
	Core: BasePart,
	Wisps: { BasePart },
	Disc: BasePart?,
	Motes: BasePart?,
	Angle: number,
	SpinUntil: number,
	Hidden: boolean,
	Ready: number,
	Inside: boolean,
	Emitting: boolean,
	Gen: number, -- bumped per trigger so an older trigger's delayed restore stands down
	Tweens: { Tween },
	Watch: RBXScriptConnection?,
}

local pads: { [BasePart]: Pad } = {}
local boostUntil = 0
local kicked: Camera? = nil -- the camera we kicked, while the kick is ours to undo
local trailRoot: BasePart? = nil

local function ease(seconds: number): TweenInfo
	return TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

local function track(core: Instance)
	if not core:IsA("BasePart") or pads[core] then
		return
	end
	local model = core.Parent
	if not model then
		return
	end
	local pad: Pad = {
		Core = core,
		Wisps = {},
		Disc = nil,
		Motes = nil,
		Angle = 0,
		SpinUntil = 0,
		Hidden = false,
		Ready = 0,
		Inside = false,
		Emitting = false,
		Gen = 0,
		Tweens = {},
		Watch = nil,
	}
	local function add(part: Instance)
		if not part:IsA("BasePart") then
			return
		end
		if part.Name == "Wisp" then
			table.insert(pad.Wisps, part)
			for _, emitter in part:GetChildren() do
				if emitter:IsA("ParticleEmitter") then
					emitter.Enabled = pad.Emitting and not pad.Hidden
				end
			end
		elseif part.Name == "Disc" then
			pad.Disc = part
		elseif part.Name == "Motes" then
			pad.Motes = part
			local emitter = part:FindFirstChildOfClass("ParticleEmitter")
			if emitter then
				emitter.Enabled = pad.Emitting
			end
		end
	end
	for _, part in model:GetChildren() do
		add(part)
	end
	-- A pad streaming back in can tag its Core before the wisps and rings arrive.
	pad.Watch = model.ChildAdded:Connect(add)
	pads[core] = pad
end

-- The boost factor right now (1 when none): SprintController multiplies your speed by it.
function SpiritPads.multiplier(): number
	local left = boostUntil - os.clock()
	if left <= 0 then
		return 1
	end
	local weight = math.clamp(left / FADE_OUT, 0, 1)
	return 1 + (PADS.Boost - 1) * weight
end

local function play(pad: Pad, part: Instance, seconds: number, goal: { [string]: any })
	local tween = TweenService:Create(part, ease(seconds), goal)
	table.insert(pad.Tweens, tween)
	tween:Play()
end

local function setEmitting(pad: Pad, on: boolean)
	if pad.Emitting == on then
		return
	end
	pad.Emitting = on
	for _, wisp in pad.Wisps do
		for _, emitter in wisp:GetChildren() do
			if emitter:IsA("ParticleEmitter") then
				emitter.Enabled = on
			end
		end
	end
	local motes = pad.Motes and pad.Motes:FindFirstChildOfClass("ParticleEmitter")
	if motes then
		motes.Enabled = on
	end
end

-- The pad's seal (a SurfaceGui on its Disc), once it has streamed in.
local function sealOf(pad: Pad): SurfaceGui?
	local disc = pad.Disc
	local seal = disc and disc.Parent and disc:FindFirstChild("Seal")
	return if seal and seal:IsA("SurfaceGui") then seal else nil
end

local function trailOn(root: BasePart): Trail
	local trail = root:FindFirstChild("PadTrail")
	if trail and trail:IsA("Trail") then
		return trail
	end
	local top = Instance.new("Attachment")
	top.Name = "PadTrailTop"
	top.Position = Vector3.new(0, 0.2, 0)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = "PadTrailBottom"
	bottom.Position = Vector3.new(0, -1, 0)
	bottom.Parent = root
	local made = Instance.new("Trail")
	made.Name = "PadTrail"
	made.Attachment0 = top
	made.Attachment1 = bottom
	made.Color = ColorSequence.new(TRAIL_COLOR, Color3.fromRGB(120, 110, 255))
	made.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	-- Tapers to a point so it reads as a speed streak, not a sheet of light.
	made.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	made.LightEmission = 1
	made.Lifetime = 0.28
	made.FaceCamera = true
	made.Enabled = false
	made.Parent = root
	return made
end

-- A ring of light races out across the cobbles, the rim flares and the pool flashes bright;
-- the inner ring whirls (the spin loop reads SpinUntil).
local function shockwave(pad: Pad, gen: number)
	pad.SpinUntil = os.clock() + 0.9
	local seal = sealOf(pad)
	if not seal then
		return
	end
	local wave = seal:FindFirstChild("Wave")
	local rim = seal:FindFirstChild("Rim")
	local pool = seal:FindFirstChild("Pool")
	local waveStroke = wave and wave:FindFirstChildOfClass("UIStroke")
	local rimStroke = rim and rim:FindFirstChildOfClass("UIStroke")
	if wave and wave:IsA("Frame") and waveStroke and rim and rim:IsA("Frame") then
		local rest = rim.Size
		wave.Size = rest
		wave.Visible = true
		waveStroke.Transparency = 0
		waveStroke.Thickness = 7
		play(pad, wave, 0.5, { Size = UDim2.fromScale(0.97, 0.97) })
		play(pad, waveStroke, 0.5, { Transparency = 1, Thickness = 2 })
	end
	if rimStroke then
		rimStroke.Thickness = 7
		play(pad, rimStroke, 0.6, { Thickness = 3 })
	end
	if pool and pool:IsA("Frame") then
		pool.BackgroundTransparency = 0.45
		play(pad, pool, 0.7, { BackgroundTransparency = POOL_REST })
	end
	task.delay(0.55, function()
		if pad.Gen == gen and wave and wave:IsA("Frame") then
			wave.Visible = false
		end
	end)
end

local DART_SECONDS = 0.25

-- The wisps fly into you: each frame they close on where you are now, not where you were.
local function dartsTo(pad: Pad, root: BasePart)
	local darts = {}
	for index, wisp in pad.Wisps do
		local dart = wisp:Clone()
		dart.Name = "WispDart"
		dart.Transparency = 0
		for _, emitter in dart:GetChildren() do
			if emitter:IsA("ParticleEmitter") then
				emitter.Enabled = true
			end
		end
		dart.Parent = workspace
		local offset = Vector3.new(math.cos(index * 2.1), 0.4 * index - 0.6, math.sin(index * 2.1))
		table.insert(darts, { Part = dart, From = wisp.Position, Offset = offset })
	end
	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / DART_SECONDS, 0, 1)
		local alpha = 1 - (1 - t) * (1 - t)
		for _, dart in darts do
			dart.Part.Position = dart.From:Lerp(root.Position + dart.Offset, alpha)
			dart.Part.Size = Vector3.one * (0.5 - 0.3 * alpha)
		end
		if t >= 1 or not root.Parent then
			connection:Disconnect()
			for _, dart in darts do
				dart.Part:Destroy()
			end
		end
	end)
end

local function wispsToYou(pad: Pad, root: BasePart, gen: number)
	dartsTo(pad, root)
	pad.Hidden = true
	setEmitting(pad, false)
	for _, wisp in pad.Wisps do
		wisp.Transparency = 1
	end
	task.delay(1.4, function()
		if pad.Gen ~= gen then
			return
		end
		for _, wisp in pad.Wisps do
			play(pad, wisp, 0.5, { Transparency = WISP_REST })
		end
		-- The orbit loop turns the tails back on if the pad is near you.
		pad.Hidden = false
	end)
end

-- The kick is measured from the shared resting FOV (CameraFov), never from the live value, so
-- kicks during the ease-back cannot creep upward. It only applies while the camera is between
-- rest and rest + kick, the range only we use; a reveal zoom or bind close-in leaves that range,
-- and then we leave the camera to them.
local function ours(camera: Camera): boolean
	local rest = CameraFov.Rest()
	return camera.CameraType == Enum.CameraType.Custom
		and camera.FieldOfView >= rest - 0.5
		and camera.FieldOfView <= rest + PADS.FovKick + 0.5
end

local function kickCamera()
	local camera = workspace.CurrentCamera
	if kicked or not camera or not ours(camera) then
		return
	end
	kicked = camera
	TweenService:Create(camera, ease(0.14), { FieldOfView = CameraFov.Rest() + PADS.FovKick }):Play()
end

local function settleCamera()
	local camera = kicked
	kicked = nil
	if camera and camera == workspace.CurrentCamera and ours(camera) then
		TweenService:Create(camera, ease(0.45), { FieldOfView = CameraFov.Rest() }):Play()
	end
end

local function trailOff()
	if trailRoot then
		local trail = trailRoot:FindFirstChild("PadTrail")
		if trail and trail:IsA("Trail") then
			trail.Enabled = false
		end
		trailRoot = nil
	end
end

-- Ends any boost at once (death, a seat, a hunt bind, a respawn).
local function cancelBoost()
	boostUntil = 0
	settleCamera()
	trailOff()
end

local function trigger(pad: Pad, root: BasePart)
	local now = os.clock()
	pad.Ready = now + PAD_COOLDOWN
	pad.Gen += 1
	for _, tween in pad.Tweens do
		tween:Cancel()
	end
	table.clear(pad.Tweens)
	boostUntil = now + PADS.Seconds
	kickCamera()
	shockwave(pad, pad.Gen)
	wispsToYou(pad, root, pad.Gen)
	if trailRoot ~= root then
		trailOff()
	end
	trailRoot = root
	trailOn(root).Enabled = true
	local wind = root:FindFirstChild("LaneWind")
	if wind and wind:IsA("ParticleEmitter") then
		wind:Emit(24)
	end
	if (Config.Sounds :: any).PadWhoosh then
		Sounds.Play("PadWhoosh")
	end
end

-- Are you standing on the pad?
local function on(pad: Pad, at: Vector3): boolean
	local center = pad.Core.Position
	return math.abs(at.Y - center.Y) <= BAND
		and Vector3.new(at.X - center.X, 0, at.Z - center.Z).Magnitude <= PADS.Radius + 0.4
end

-- Did the step from `from` to `to` pass through the pad's ring?
local function through(pad: Pad, from: Vector3, to: Vector3): boolean
	local center = pad.Core.Position
	if math.abs(to.Y - center.Y) > BAND or math.abs(from.Y - center.Y) > BAND then
		return false
	end
	local a = Vector3.new(from.X - center.X, 0, from.Z - center.Z)
	local b = Vector3.new(to.X - center.X, 0, to.Z - center.Z)
	local step = b - a
	local length = step.Magnitude
	local t = if length > 1e-6 then math.clamp(-a:Dot(step) / (length * length), 0, 1) else 0
	return (a + step * t).Magnitude <= PADS.Radius + 0.4
end

function SpiritPads.Start()
	for _, core in CollectionService:GetTagged("SpiritPad") do
		track(core)
	end
	CollectionService:GetInstanceAddedSignal("SpiritPad"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("SpiritPad"):Connect(function(core)
		local pad = if core:IsA("BasePart") then pads[core] else nil
		if pad then
			-- Streamed out: stand down its animations and any delayed restore.
			if pad.Watch then
				pad.Watch:Disconnect()
			end
			pad.Gen += 1
			for _, tween in pad.Tweens do
				tween:Cancel()
			end
			table.clear(pad.Tweens)
			pads[core] = nil
		end
	end)

	-- Wisps turn slowly and bob over the pads near you.
	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local now = os.clock()
		local emitRange = if Settings.LowEffects() then LOW_RANGE else ORBIT_RANGE
		for core, pad in pads do
			local distance = (core.Position - eye).Magnitude
			setEmitting(pad, distance <= emitRange and not pad.Hidden)
			if distance > ORBIT_RANGE then
				continue
			end
			-- The seal's inner ring turns slowly, and whirls for a moment after you run through.
			local burst = math.clamp((pad.SpinUntil - now) / 0.9, 0, 1)
			pad.Angle = (pad.Angle + dt * (SPIN + SPIN_BURST * burst * burst)) % 360
			local seal = if distance <= SPIN_RANGE then sealOf(pad) else nil
			local inner = seal and seal:FindFirstChild("Inner")
			if inner and inner:IsA("GuiObject") then
				inner.Rotation = pad.Angle
			end
			if pad.Hidden then
				continue
			end
			local center = core.Position - Vector3.new(0, 0.5, 0)
			for index, wisp in pad.Wisps do
				local angle = now * 1.9 + index / #pad.Wisps * math.pi * 2
				local bob = math.sin(now * 2 + index * 1.7) * 0.25
				wisp.CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * ORBIT_RADIUS, WISP_HEIGHT + bob, math.sin(angle) * ORBIT_RADIUS))
			end
		end
	end)

	local lastRoot: BasePart? = nil
	local lastAt: Vector3? = nil
	local function settle(at: Vector3?)
		lastAt = at
		for _, pad in pads do
			pad.Inside = at ~= nil and on(pad, at)
		end
	end
	RunService.Heartbeat:Connect(function(dt)
		local character = Players.LocalPlayer.Character
		local found = character and character:FindFirstChild("HumanoidRootPart")
		local root: BasePart? = if found and found:IsA("BasePart") then found else nil
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local now = os.clock()
		if now >= boostUntil and (kicked or trailRoot) then
			settleCamera()
			trailOff()
		end
		if root ~= lastRoot then
			-- No character, or a new one (respawn): drop the old boost and start fresh.
			lastRoot = root
			cancelBoost()
			settle(if root then root.Position else nil)
			return
		end
		if not root then
			return
		end
		-- Only a character that is free to run can take a pad: not dead, seated, bound by a hunt
		-- (WalkSpeed 0) or anchored for a cutscene. Becoming ineligible ends a boost at once.
		local free = humanoid ~= nil
			and humanoid.Health > 0
			and not humanoid.Sit
			and humanoid.WalkSpeed > 0
			and not root.Anchored
		if not free then
			if boostUntil > now then
				cancelBoost()
			end
			settle(root.Position)
			return
		end
		local position = root.Position
		local from = lastAt or position
		if (position - from).Magnitude > MAX_STEP_SPEED * math.clamp(dt, 1 / 60, 0.1) then
			-- A teleport (or a long hitch): note where you landed without firing anything.
			settle(position)
			return
		end
		lastAt = position
		-- Only on the way in: standing in a ring does not keep firing it.
		for _, pad in pads do
			if not pad.Inside and now >= pad.Ready and through(pad, from, position) then
				trigger(pad, root)
			end
			pad.Inside = on(pad, position)
		end
	end)
end

return SpiritPads
