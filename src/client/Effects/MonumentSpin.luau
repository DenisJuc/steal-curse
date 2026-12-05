-- Turns the pieces the server tags "Spinner" (the Spirit Resonator monument's crystal, rings, halo,
-- orbiting ofuda and twin crystals; ResonatorMonument). Each carries SpinPivot (world point),
-- SpinAxis (world direction), SpinSpeed (radians per second) and optionally SpinBob (studs up and
-- down). Local CFrame changes only, near the camera; Low effects parks them.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)

local MonumentSpin = {}

local RANGE = 180
local BOB_SPEED = 1.3

-- One moving part: where it sits relative to its spinner's pivot, taken from where the server put
-- it when it first streams in (a spinner model can arrive before its parts).
type Group = { Pivot: Vector3, Axis: Vector3, Speed: number, Bob: number, Phase: number, Parts: { [BasePart]: CFrame } }

function MonumentSpin.Start()
	local groups: { [Instance]: Group } = {}

	local function addPart(group: Group, item: Instance)
		if item:IsA("BasePart") and not group.Parts[item] then
			group.Parts[item] = CFrame.new(group.Pivot):Inverse() * item.CFrame
		end
	end

	local function add(item: Instance)
		if groups[item] then
			return
		end
		local pivot = item:GetAttribute("SpinPivot")
		local axis = item:GetAttribute("SpinAxis")
		local speed = item:GetAttribute("SpinSpeed")
		if typeof(pivot) ~= "Vector3" or typeof(axis) ~= "Vector3" or type(speed) ~= "number" then
			return
		end
		local bob = item:GetAttribute("SpinBob")
		local group: Group = {
			Pivot = pivot,
			Axis = axis,
			Speed = speed,
			Bob = if type(bob) == "number" then bob else 0,
			Phase = math.random() * math.pi * 2,
			Parts = {},
		}
		groups[item] = group
		addPart(group, item)
		for _, part in item:GetDescendants() do
			addPart(group, part)
		end
		item.DescendantAdded:Connect(function(part)
			addPart(group, part)
		end)
		item.DescendantRemoving:Connect(function(part)
			if part:IsA("BasePart") then
				group.Parts[part] = nil
			end
		end)
	end

	CollectionService:GetInstanceAddedSignal("Spinner"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Spinner"):Connect(function(item)
		groups[item] = nil
	end)
	for _, item in CollectionService:GetTagged("Spinner") do
		add(item)
	end

	RunService.RenderStepped:Connect(function()
		if Settings.LowEffects() then
			return
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local focus = camera.CFrame.Position
		local now = os.clock()
		for item, group in groups do
			if not item.Parent then
				groups[item] = nil
				continue
			end
			if (group.Pivot - focus).Magnitude > RANGE or (group.Speed == 0 and group.Bob == 0) then
				continue
			end
			local bob = math.sin(now * BOB_SPEED + group.Phase) * group.Bob
			local frame = CFrame.new(group.Pivot + Vector3.new(0, bob, 0)) * CFrame.fromAxisAngle(group.Axis, now * group.Speed + group.Phase)
			for part, offset in group.Parts do
				part.CFrame = frame * offset
			end
		end
	end)
end

return MonumentSpin
