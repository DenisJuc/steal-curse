-- World labels at the screen edge (2026-12-04, release review S8). A BillboardGui whose top runs
-- off the top of the screen, or under the travel bar (top right), was cut in half ("Empty pedest…").
-- This hides such a label on this client until it is clear again, with a little slack so it does
-- not flicker. It hides by MaxDistance, which no code changes after building a label, so it never
-- fights the scripts that switch labels on and off with Enabled.
-- Left alone: labels meant to be seen from anywhere (MaxDistance of 1000 or more: zone beacons,
-- the town veil), and labels that are off already.

local LabelEdges = {}

-- Pixels of slack: hidden once the top passes the line, shown again only this far below it.
local SLACK = 14
-- Seconds between sweeps.
local STEP = 0.1
local FAR = 1000
local HIDDEN_DISTANCE = 0.001
-- Original MaxDistance of a label this module hid.
local ORIGINAL = "EdgeMaxDistance"

local function anchorPosition(gui: BillboardGui): Vector3?
	local adornee = gui.Adornee or gui.Parent
	if adornee and adornee:IsA("BasePart") then
		return adornee.Position
	elseif adornee and adornee:IsA("Attachment") then
		return adornee.WorldPosition
	end
	return nil
end

-- The label's top edge and horizontal span in screen pixels (gui inset space), or nil when it is
-- behind the camera.
local function screenTop(gui: BillboardGui, camera: Camera): (number?, number, number)
	local base = anchorPosition(gui)
	if not base then
		return nil, 0, 0
	end
	local world = base + camera.CFrame:VectorToWorldSpace(gui.StudsOffset) + gui.StudsOffsetWorldSpace
	local point, visible = camera:WorldToScreenPoint(world)
	if not visible or point.Z <= 0 then
		return nil, 0, 0
	end
	-- Scale sizes are studs: pixels per stud at this depth.
	local perStud = camera.ViewportSize.Y / (2 * point.Z * math.tan(math.rad(camera.FieldOfView) / 2))
	local size = gui.Size
	local width = size.X.Offset + size.X.Scale * perStud
	local height = size.Y.Offset + size.Y.Scale * perStud
	local centerX = point.X + gui.SizeOffset.X * width
	local centerY = point.Y - gui.SizeOffset.Y * height
	return centerY - height / 2, centerX - width / 2, centerX + width / 2
end

function LabelEdges.Start(screen: ScreenGui)
	local labels: { [BillboardGui]: true } = {}
	local function track(item: Instance)
		if item:IsA("BillboardGui") then
			labels[item] = true
		end
	end
	for _, item in workspace:GetDescendants() do
		track(item)
	end
	workspace.DescendantAdded:Connect(track)
	workspace.DescendantRemoving:Connect(function(item)
		if item:IsA("BillboardGui") then
			labels[item] = nil
			-- Parked by DecorLOD (and back later) or gone: put the real distance back.
			local original = item:GetAttribute(ORIGINAL)
			if type(original) == "number" then
				item.MaxDistance = original
				item:SetAttribute(ORIGINAL, nil)
			end
		end
	end)

	local function hide(gui: BillboardGui)
		if gui:GetAttribute(ORIGINAL) == nil then
			gui:SetAttribute(ORIGINAL, gui.MaxDistance)
			gui.MaxDistance = HIDDEN_DISTANCE
		end
	end
	local function show(gui: BillboardGui)
		local original = gui:GetAttribute(ORIGINAL)
		if type(original) == "number" then
			gui.MaxDistance = original
			gui:SetAttribute(ORIGINAL, nil)
		end
	end

	task.spawn(function()
		while true do
			task.wait(STEP)
			local camera = workspace.CurrentCamera
			if not camera then
				continue
			end
			-- The travel bar's bottom edge and span (it can be hidden, e.g. in the hunt tutorial).
			local bar = screen:FindFirstChild("TravelBar")
			local barOn = bar ~= nil and bar:IsA("GuiObject") and bar.Visible
			local barBottom, barLeft, barRight = 0, 0, 0
			if barOn then
				local guiBar = bar :: GuiObject
				barBottom = guiBar.AbsolutePosition.Y + guiBar.AbsoluteSize.Y
				barLeft = guiBar.AbsolutePosition.X
				barRight = barLeft + guiBar.AbsoluteSize.X
			end
			for gui in labels do
				local original = gui:GetAttribute(ORIGINAL)
				local range = if type(original) == "number" then original else gui.MaxDistance
				if not gui.Enabled or range >= FAR then
					show(gui)
					continue
				end
				local top, left, right = screenTop(gui, camera)
				if not top then
					continue
				end
				-- Screen points start below Roblox's top bar: 0 is its bottom edge.
				local line = 0
				if barOn and right > barLeft and left < barRight then
					line = barBottom
				end
				if top < line then
					hide(gui)
				elseif top > line + SLACK then
					show(gui)
				end
			end
		end
	end)
end

return LabelEdges
