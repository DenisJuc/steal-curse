-- Draw distance for the wild's own particles (2026-12-04, release review M5). Measured in Studio:
-- a fresh player standing at home had 133 live emitters and about 6,000 particles alive, and
-- 5,000 of those were petals from the 42 sakura trees out in the wild, most of them hundreds of
-- studs away behind the fog. Emitters under Map.Wild (petals, cursed shrine auras, any prop's
-- effect) now emit only within RANGE studs of the camera; past it their rate drops to 0, so the
-- particles already out fade away naturally instead of popping. Low effects also halve the rate.
-- Only this client changes. Enabled is left alone (CursedShrines switches shrine auras with it).

local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)

local ParticleLOD = {}

local RANGE = { Full = 160, Low = 100 }
-- Studs of slack before an emitter turns back on, so ones at the edge don't flicker.
local HYSTERESIS = 15
local LOW_RATE = 0.5
-- Emitters checked per frame (a full sweep every few frames, never one long frame).
local PER_STEP = 40
-- The emitter's own rate, kept while this module changes it.
local ORIGINAL = "LODRate"

local function position(emitter: ParticleEmitter): Vector3?
	local parent = emitter.Parent
	if parent and parent:IsA("BasePart") then
		return parent.Position
	elseif parent and parent:IsA("Attachment") then
		return parent.WorldPosition
	end
	return nil
end

function ParticleLOD.Start()
	task.spawn(function()
		local map = workspace:WaitForChild("Map")
		local wild = map:WaitForChild("Wild")

		local list: { ParticleEmitter } = {}
		local known: { [ParticleEmitter]: boolean } = {}
		local function track(item: Instance)
			if item:IsA("ParticleEmitter") and not known[item] then
				known[item] = true
				table.insert(list, item)
			end
		end
		for _, item in wild:GetDescendants() do
			track(item)
		end
		-- New props, and small props DecorLOD parks and brings back.
		wild.DescendantAdded:Connect(track)

		local cursor = 1
		RunService.Heartbeat:Connect(function()
			local camera = workspace.CurrentCamera
			if not camera or #list == 0 then
				return
			end
			local focus = camera.Focus.Position
			local low = Settings.LowEffects()
			local range = if low then RANGE.Low else RANGE.Full
			for _ = 1, math.min(PER_STEP, #list) do
				if cursor > #list then
					cursor = 1
				end
				local emitter = list[cursor]
				if emitter.Parent == nil and not emitter:IsDescendantOf(game) then
					-- Destroyed: drop it (parked props sit in ReplicatedStorage, still in the game).
					known[emitter] = nil
					list[cursor] = list[#list]
					list[#list] = nil
					continue
				end
				cursor += 1
				local at = position(emitter)
				if not at or not emitter:IsDescendantOf(workspace) then
					continue
				end
				local stored = emitter:GetAttribute(ORIGINAL)
				local own = if type(stored) == "number" then stored else emitter.Rate
				local offset = at - focus
				local distance = Vector2.new(offset.X, offset.Z).Magnitude
				local isOff = type(stored) == "number" and emitter.Rate == 0
				local far = if isOff then distance > range - HYSTERESIS else distance > range
				local want = if far then 0 elseif low then own * LOW_RATE else own
				if want == own then
					if type(stored) == "number" then
						emitter.Rate = own
						emitter:SetAttribute(ORIGINAL, nil)
					end
				elseif emitter.Rate ~= want then
					emitter:SetAttribute(ORIGINAL, own)
					emitter.Rate = want
				end
			end
		end)
	end)
end

return ParticleLOD
