-- World labels in the menu look (Dec 9 UI overhaul, decided with GPT 6.2): every outlined text on a
-- BillboardGui in the world (pedestal names and prices, NPC names, gate titles, player titles,
-- floating income numbers) swaps Roblox's thin, half-see-through TextStroke for the round ink
-- outline the menus use. Labels stay floating text; only relic modifiers keep their pills.
-- Client-side only, so it covers the server's billboards too. Text without an outline (dark ink on
-- a pill) and text with its own UIStroke are left alone.

local Workspace = game:GetService("Workspace")

local WorldInk = {}

local INK = Color3.fromRGB(24, 18, 38)
local NAME = "WorldInk"
-- Pixels of outline: one size, so the world reads the same at every distance.
local THICKNESS = 2

local done: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function onBillboard(label: Instance): boolean
	local node = label.Parent
	while node and node ~= Workspace do
		if node:IsA("BillboardGui") then
			return true
		end
		if node:IsA("LayerCollector") then
			return false
		end
		node = node.Parent
	end
	return false
end

local function ink(label: TextLabel | TextButton)
	if done[label] then
		return
	end
	-- Only text that asked for an outline, and has none of its own.
	if label.TextStrokeTransparency >= 1 then
		return
	end
	for _, child in label:GetChildren() do
		if child:IsA("UIStroke") and child.Name ~= NAME then
			return
		end
	end
	done[label] = true
	local stroke = Instance.new("UIStroke")
	stroke.Name = NAME
	stroke.Color = INK
	stroke.Thickness = THICKNESS
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Transparency = label.TextTransparency
	stroke.Parent = label
	label.TextStrokeTransparency = 1
	-- A UIStroke ignores TextTransparency, so fades (income pops, luck tags) take it along.
	local fadeWatch = label:GetPropertyChangedSignal("TextTransparency"):Connect(function()
		stroke.Transparency = label.TextTransparency
	end)
	-- The server (or a fade tween) may set the old outline again: keep only one.
	local strokeWatch = label:GetPropertyChangedSignal("TextStrokeTransparency"):Connect(function()
		if label.TextStrokeTransparency < 1 then
			label.TextStrokeTransparency = 1
		end
	end)
	-- A label whose own UIStroke arrives late (a builder that yields) keeps that one instead.
	local childWatch: RBXScriptConnection
	childWatch = label.ChildAdded:Connect(function(child)
		if child:IsA("UIStroke") and child ~= stroke then
			fadeWatch:Disconnect()
			strokeWatch:Disconnect()
			childWatch:Disconnect()
			stroke:Destroy()
		end
	end)
end

local function consider(object: Instance)
	if (object:IsA("TextLabel") or object:IsA("TextButton")) and onBillboard(object) then
		-- Deferred: builders set the outline right after creating the label.
		task.defer(function()
			if object.Parent then
				ink(object :: any)
			end
		end)
	end
end

function WorldInk.Start()
	for _, object in Workspace:GetDescendants() do
		consider(object)
	end
	Workspace.DescendantAdded:Connect(consider)
end

return WorldInk
