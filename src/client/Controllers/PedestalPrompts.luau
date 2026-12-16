-- Hold E on your own pedestals (client-side prompts, so only the owner sees them). Dec 14 (Denis,
-- option A): a floated relic stays on its pedestal and keeps earning.
--   relic on it, nothing floating          -> "Float": it floats beside you, still earning here
--   the floating relic's own pedestal      -> "Stop floating"
--   same relic as a floating backpack copy -> "Stack" it here
--   relic on it, a relic floating          -> "Swap" (two pedestals swap, or the backpack copy
--                                             goes on and this one floats)
--   empty, the floating relic on a pedestal -> "Move" it here
--   empty, a backpack relic floating       -> "Place" (none when that relic is already shown:
--                                             it stacks there instead)
--   empty, nothing floating                -> no prompt
-- Reads the pedestal attributes PedestalVisuals mirrors and the FloatingRelic / FloatingSlot player
-- attributes; the server (PedestalService "Grab") decides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Format)

local ShrineAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShrineAction") :: RemoteEvent

local PedestalPrompts = {}

local HOLD_SECONDS = 0.5
local RANGE = 10
local FIND_SECONDS = 1

local function plotsFolder(): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("Plots")
end

function PedestalPrompts.Start()
	local player = Players.LocalPlayer
	local prompts: { [Model]: ProximityPrompt } = {}
	local plot: Model? = nil

	local function refresh(pedestal: Model, prompt: ProximityPrompt, slot: number)
		local relic = pedestal:GetAttribute("RelicName") or ""
		local floating = player:GetAttribute("FloatingRelic") or ""
		local floatSlot = player:GetAttribute("FloatingSlot") or 0
		local group = player:GetAttribute("FloatingGroup") or ""
		if pedestal:GetAttribute("Owned") ~= true or (relic == "" and floating == "") then
			prompt.Enabled = false
			return
		end
		-- A floating backpack copy of a relic already shown can only stack on that pedestal: no Place
		-- on an empty one and no Swap on another (the server refuses both; GPT rev22).
		if floatSlot == 0 and group ~= "" and pedestal:GetAttribute("RelicGroup") ~= group then
			for other in prompts do
				if other:GetAttribute("RelicGroup") == group then
					prompt.Enabled = false
					return
				end
			end
		end
		prompt.Enabled = true
		if floating ~= "" and floatSlot == slot then
			prompt.ActionText = "Stop floating"
			prompt.ObjectText = floating
		elseif floating ~= "" and floatSlot == 0 and group ~= "" and pedestal:GetAttribute("RelicGroup") == group then
			prompt.ActionText = "Stack"
			prompt.ObjectText = floating
		elseif relic ~= "" and floating ~= "" then
			prompt.ActionText = "Swap"
			prompt.ObjectText = `{relic} for {floating}`
		elseif relic ~= "" then
			prompt.ActionText = "Float"
			prompt.ObjectText = `{relic} (keeps earning +{Format.rate(pedestal:GetAttribute("IncomePerSec") or 0)})`
		else
			prompt.ActionText = if floatSlot ~= 0 then "Move here" else "Place"
			prompt.ObjectText = floating
		end
	end

	local slots: { [Model]: number } = {}
	local function refreshAll()
		for pedestal, prompt in prompts do
			refresh(pedestal, prompt, slots[pedestal] or 0)
		end
	end

	local function attach(pedestal: Instance)
		local slot = tonumber(string.match(pedestal.Name, "^Pedestal(%d+)$"))
		local top = pedestal:FindFirstChild("Top")
		if not slot or not pedestal:IsA("Model") or not top or not top:IsA("BasePart") or prompts[pedestal] then
			return
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GrabPrompt"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = HOLD_SECONDS
		prompt.MaxActivationDistance = RANGE
		prompt.RequiresLineOfSight = false
		prompt.Parent = top
		prompt.Triggered:Connect(function()
			ShrineAction:FireServer("Grab", slot)
		end)
		prompts[pedestal] = prompt
		slots[pedestal] = slot
		for _, name in { "Owned", "RelicName", "IncomePerSec" } do
			pedestal:GetAttributeChangedSignal(name):Connect(function()
				refresh(pedestal, prompt, slot)
			end)
		end
		-- Another pedestal's relic decides Place / Stack here too.
		pedestal:GetAttributeChangedSignal("RelicGroup"):Connect(refreshAll)
		refresh(pedestal, prompt, slot)
	end

	local function findPlot()
		local index = player:GetAttribute("PlotIndex")
		local folder = plotsFolder()
		local found = nil
		for _, candidate in if folder and index then folder:GetChildren() else {} do
			if candidate:IsA("Model") and candidate:GetAttribute("PlotIndex") == index then
				found = candidate
			end
		end
		if found == plot then
			return
		end
		for _, prompt in prompts do
			prompt:Destroy()
		end
		table.clear(prompts)
		table.clear(slots)
		plot = found
		local pedestals = found and found:FindFirstChild("Pedestals")
		for _, pedestal in if pedestals then pedestals:GetChildren() else {} do
			attach(pedestal)
		end
		-- Once all are known: an empty pedestal attached before the one showing its relic.
		refreshAll()
	end

	player:GetAttributeChangedSignal("FloatingRelic"):Connect(refreshAll)
	player:GetAttributeChangedSignal("FloatingSlot"):Connect(refreshAll)
	player:GetAttributeChangedSignal("FloatingGroup"):Connect(refreshAll)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(findPlot)
	task.spawn(function()
		while true do
			findPlot()
			task.wait(FIND_SECONDS)
		end
	end)
end

return PedestalPrompts
