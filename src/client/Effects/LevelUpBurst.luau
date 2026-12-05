-- Level-up burst (2026-12-04, Denis picked uses A + B): the purchased "Level Up" pop (ring flash,
-- star, light streaks; ReplicatedStorage.VFX.Bursts.LevelUp, all emitters Emit-only) recoloured
-- to the art-style palette and played on two moments:
--   A. a Showcase levels up or is unlocked onto the podium: a big gold pop on that podium. The
--      server bumps the podium's "Celebrate" attribute (ShowcaseService), so visitors see it too.
--   B. a player rebirths: a violet double pop around their character (their "Rebirths" attribute
--      went up), seen by everyone nearby.
-- Low effects: one pulse, fewer particles, smaller, no light flash. Far away (past RANGE studs
-- from the camera) nothing plays.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)

local LevelUpBurst = {}

-- Art style palette: gold = money and collection, pale violet = spirit.
LevelUpBurst.Gold = Color3.fromRGB(235, 193, 123)
LevelUpBurst.Violet = Color3.fromRGB(190, 150, 240)

local RANGE = 150
local LIFETIME = 2.5
local LOW_SCALE = 0.75
local LOW_COUNT = 0.5
-- The pack's emitters run at Brightness 12-15, which blows every colour out to white at night.
local MAX_BRIGHTNESS = 2.5

export type Options = {
	-- 1 = as authored (about a 1.5-stud pop).
	Scale: number?,
	Color: Color3?,
	-- Pops in a row, `Gap` seconds apart, each a little bigger.
	Pulses: number?,
	Gap: number?,
	-- Brightness of a short point-light flash (0 = none).
	Flash: number?,
	Sound: string?,
}

local function template(): Instance?
	local vfx = ReplicatedStorage:FindFirstChild("VFX")
	local bursts = vfx and vfx:FindFirstChild("Bursts")
	return bursts and bursts:FindFirstChild("LevelUp")
end

local function scaled(sequence: NumberSequence, s: number): NumberSequence
	local points = {}
	for _, point in sequence.Keypoints do
		table.insert(points, NumberSequenceKeypoint.new(point.Time, point.Value * s, point.Envelope * s))
	end
	return NumberSequence.new(points)
end

-- A slightly lighter start fading to the palette colour, so the pop still reads as light.
local function colored(color: Color3): ColorSequence
	return ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.1), color)
end

local function near(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude <= RANGE
end

-- Plays the burst once at `position`. Returns false when it was skipped (too far, no template).
function LevelUpBurst.Play(position: Vector3, options: Options?): boolean
	local source = template()
	if not source or not near(position) then
		return false
	end
	local opts = options or {}
	local low = Settings.LowEffects()
	local scale = (opts.Scale or 1) * (if low then LOW_SCALE else 1)
	local color = opts.Color or LevelUpBurst.Gold
	local pulses = if low then 1 else math.max(1, opts.Pulses or 1)

	local burst = source:Clone()
	burst.Name = "LevelUpBurst"
	local emitters: { { Emitter: ParticleEmitter, Count: number } } = {}
	for _, item in burst:GetDescendants() do
		if item:IsA("ParticleEmitter") then
			local countValue = item:FindFirstChild("EmitCount")
			local count = if countValue and countValue:IsA("NumberValue") then countValue.Value else 1
			item.Enabled = false
			item.Size = scaled(item.Size, scale)
			item.Speed = NumberRange.new(item.Speed.Min * scale, item.Speed.Max * scale)
			item.Acceleration *= scale
			item.Color = colored(color)
			item.Brightness = math.min(item.Brightness, MAX_BRIGHTNESS)
			table.insert(emitters, {
				Emitter = item,
				Count = if low then math.max(1, math.floor(count * LOW_COUNT)) else count,
			})
		elseif item:IsA("Attachment") then
			local offset = item.CFrame
			item.CFrame = offset - offset.Position + offset.Position * scale
		elseif item:IsA("NumberValue") or item:IsA("StringValue") then
			item:Destroy()
		end
	end
	local root: BasePart? = nil
	for _, part in burst:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Transparency = 1
			part.CFrame = CFrame.new(position)
			root = root or part
		end
	end
	burst.Parent = workspace

	if root and not low and (opts.Flash or 0) > 0 then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10 * scale
		light.Brightness = opts.Flash :: number
		light.Shadows = false
		light.Parent = root
		task.delay(0.35, function()
			light:Destroy()
		end)
	end
	if opts.Sound and root then
		Sounds.Play(opts.Sound, root)
	end

	task.spawn(function()
		for pulse = 1, pulses do
			for _, entry in emitters do
				entry.Emitter:Emit(entry.Count)
			end
			if pulse < pulses then
				task.wait(opts.Gap or 0.3)
				-- Each later pop a little bigger, so a double pop reads as rising.
				for _, entry in emitters do
					entry.Emitter.Size = scaled(entry.Emitter.Size, 1.3)
				end
			end
		end
	end)
	task.delay(LIFETIME, function()
		burst:Destroy()
	end)
	return true
end

-- A. Showcase level up / unlock: the server sets the podium's CelebrateAt (burst position) and bumps
-- its Celebrate counter after the new display is built.
local function watchPodium(podium: Instance)
	podium:GetAttributeChangedSignal("Celebrate"):Connect(function()
		local at = podium:GetAttribute("CelebrateAt")
		if typeof(at) == "Vector3" then
			LevelUpBurst.Play(at, {
				Scale = 4,
				Color = LevelUpBurst.Gold,
				Pulses = 2,
				Gap = 0.25,
				Flash = 3,
				Sound = "Shine",
			})
		end
	end)
end

-- B. Rebirth: a player's Rebirths went up (ignores the first value, set when their data loads).
local function watchPlayer(player: Player)
	local last = player:GetAttribute("Rebirths")
	player:GetAttributeChangedSignal("Rebirths"):Connect(function()
		local now = player:GetAttribute("Rebirths")
		local before = last
		last = now
		if type(before) ~= "number" or type(now) ~= "number" or now <= before then
			return
		end
		-- Your own rebirth: wait for the Rebirth menu (it covers your character) to close first.
		if player == Players.LocalPlayer then
			local gui = player:FindFirstChildOfClass("PlayerGui")
			local menu = gui and gui:FindFirstChild("RebirthMenu", true)
			local deadline = os.clock() + 3
			while menu and menu:IsA("GuiObject") and menu.Visible and os.clock() < deadline do
				task.wait(0.05)
			end
			task.wait(0.15)
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			LevelUpBurst.Play(root.Position, {
				Scale = 3.5,
				Color = LevelUpBurst.Violet,
				Pulses = 2,
				Gap = 0.35,
				Flash = 2,
				Sound = "Shine",
			})
		end
	end)
end

function LevelUpBurst.Start()
	task.spawn(function()
		local map = workspace:WaitForChild("Map")
		local plots = map:WaitForChild("Plots")
		local function plot(item: Instance)
			local podium = item:WaitForChild("ShowcasePodium", 30)
			if podium then
				watchPodium(podium)
			end
		end
		for _, item in plots:GetChildren() do
			task.spawn(plot, item)
		end
		plots.ChildAdded:Connect(plot)
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
end

return LevelUpBurst
