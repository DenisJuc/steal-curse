-- Relics on pedestals (the server's RelicDisplay parts) turn slowly and bob up and down, on this
-- client only. Their welded auras ride along; the pedestal lights sit on the stand, not the relic.
-- Only displays within RANGE of the camera move; Low effects keeps the bob but drops the turn.
-- Stacked copies (StackCopy parts, PedestalVisuals) circle their pedestal's main relic the same way:
-- slow orbit, own spin and bob; Low effects leaves them parked.

local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)

local PedestalFloat = {}

local RANGE = 140
local BOB_STUDS = 0.35
local BOB_SPEED = 1.6
-- Radians per second.
local TURN_SPEED = 0.6
-- Radians per second a stacked copy travels around the main relic.
local ORBIT_SPEED = 0.45

type Entry = { Base: CFrame, Phase: number, Center: Vector3?, Radius: number?, Orbit: number? }

function PedestalFloat.Start()
	local entries: { [BasePart]: Entry } = {}

	local function track(item: Instance)
		if not item:IsA("BasePart") or entries[item] then
			return
		end
		local part = item :: BasePart
		if part.Name == "RelicDisplay" then
			entries[part] = { Base = part.CFrame, Phase = math.random() * math.pi * 2 }
		elseif part.Name == "StackCopy" then
			local center = part:GetAttribute("OrbitCenter")
			local radius = part:GetAttribute("OrbitRadius")
			local orbit = part:GetAttribute("OrbitPhase")
			if typeof(center) ~= "Vector3" or type(radius) ~= "number" or type(orbit) ~= "number" then
				return
			end
			entries[part] = {
				Base = part.CFrame,
				Phase = math.random() * math.pi * 2,
				Center = center,
				Radius = radius,
				Orbit = orbit,
			}
		else
			return
		end
		part.AncestryChanged:Connect(function()
			if not part:IsDescendantOf(workspace) then
				entries[part] = nil
			end
		end)
	end

	workspace.DescendantAdded:Connect(track)
	for _, item in workspace:GetDescendants() do
		track(item)
	end

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local focus = camera.CFrame.Position
		local now = os.clock()
		local turn = not Settings.LowEffects()
		for part, entry in entries do
			local base = entry.Base
			if (base.Position - focus).Magnitude > RANGE then
				continue
			end
			local bob = math.sin(now * BOB_SPEED + entry.Phase) * BOB_STUDS
			local angle = if turn then now * TURN_SPEED + entry.Phase else 0
			local center, radius, orbit = entry.Center, entry.Radius, entry.Orbit
			if center and radius and orbit then
				if not turn then
					continue
				end
				local around = orbit + now * ORBIT_SPEED
				local at = center + Vector3.new(math.cos(around) * radius, bob * 0.6, math.sin(around) * radius)
				part.CFrame = CFrame.new(at) * CFrame.Angles(0, angle, 0) * base.Rotation
				continue
			end
			part.CFrame = CFrame.new(base.Position + Vector3.new(0, bob, 0)) * CFrame.Angles(0, angle, 0) * base.Rotation
		end
	end)
end

return PedestalFloat
