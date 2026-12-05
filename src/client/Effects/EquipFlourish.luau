-- Equip Best feedback without a toast (Dec 5, Denis: "instead of the toast of equipped best ... we
-- need something prettier"). The server's Notify sends kind "EquipBest" with "<slot,slot,...>|<gain>"
-- or kind "EquipBestNone". Then:
--   * in the world, every pedestal that changed gets a pillar of gold light that shoots up and
--     fades, a ring of light spreading over its dais and a burst of sparks, one pedestal after the
--     next, so you can see which ones took a better relic;
--   * on screen, every Equip Best button that is showing (the Backpack's, the Shrine's) gets a gold
--     flash, a shine sweep and a spray of sparks, and the gain rises off it as a coin + "+12.4/s";
--   * with nothing to change, the button only nods (a small wiggle) with a gold tick mark on it.
-- Purely local: the server already placed the relics.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Motion = require(script.Parent.Parent.UI.Motion)
local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)
local UIKit = require(script.Parent.Parent.UI.UIKit)

local EquipFlourish = {}

local GOLD = Color3.fromRGB(255, 205, 110)
local VIOLET = Color3.fromRGB(190, 150, 240)
-- Seconds between one changed pedestal lighting up and the next.
local STAGGER = 0.12
local PILLAR_HEIGHT = 16
local PILLAR_SECONDS = 0.9
local SPARKS = 10

local buttons: { GuiObject } = {}

-- Each Equip Best button registers itself; the flourish plays on whichever is on screen.
function EquipFlourish.Register(button: GuiObject)
	table.insert(buttons, button)
end

local function onScreen(gui: GuiObject): boolean
	if not gui:IsDescendantOf(game) then
		return false
	end
	local current: Instance? = gui
	while current do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif current:IsA("ScreenGui") then
			return current.Enabled
		end
		current = current.Parent
	end
	return false
end

local function ownPlot(): Model?
	local index = Players.LocalPlayer:GetAttribute("PlotIndex")
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if not plots or index == nil then
		return nil
	end
	for _, candidate in plots:GetChildren() do
		if candidate:IsA("Model") and candidate:GetAttribute("PlotIndex") == index then
			return candidate
		end
	end
	return nil
end

local function effectPart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = workspace
	return part
end

-- The pillar, ring and sparks over one pedestal.
local function lightPedestal(pedestal: Model)
	local top = pedestal:FindFirstChild("Top")
	local dais = pedestal:FindFirstChild("Dais")
	if not top or not top:IsA("BasePart") then
		return
	end
	-- Top is a cylinder rolled 90 degrees: its height runs along X.
	local face = top.Position.Y + top.Size.X / 2
	local base = Vector3.new(top.Position.X, face, top.Position.Z)
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	local low = Settings.LowEffects()

	-- Pillar: a thin bright core inside a wider soft sheath, both shooting up then thinning out.
	for index, layer in { { Width = 0.5, Color = Color3.new(1, 0.95, 0.85), From = 0.05 }, { Width = 1.6, Color = GOLD, From = 0.55 } } do
		local pillar = effectPart({
			Name = "EquipPillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.2, layer.Width, layer.Width),
			CFrame = CFrame.new(base) * upright,
			Color = layer.Color,
			Transparency = layer.From,
		})
		local grow = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(pillar, grow, {
			Size = Vector3.new(PILLAR_HEIGHT, layer.Width, layer.Width),
			CFrame = CFrame.new(base + Vector3.new(0, PILLAR_HEIGHT / 2, 0)) * upright,
		}):Play()
		task.delay(0.22, function()
			TweenService:Create(pillar, TweenInfo.new(PILLAR_SECONDS - 0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Size = Vector3.new(PILLAR_HEIGHT * 1.15, 0.05, 0.05),
				CFrame = CFrame.new(base + Vector3.new(0, PILLAR_HEIGHT * 0.6, 0)) * upright,
				Transparency = 1,
			}):Play()
		end)
		Debris:AddItem(pillar, PILLAR_SECONDS + 0.1)
		if index == 2 then
			local light = Instance.new("PointLight")
			light.Color = GOLD
			light.Range = 14
			light.Brightness = 3
			light.Shadows = false
			light.Parent = pillar
			TweenService:Create(light, TweenInfo.new(PILLAR_SECONDS), { Brightness = 0 }):Play()
		end
	end

	-- Ring of light spreading over the dais.
	local floorY = if dais and dais:IsA("BasePart") then dais.Position.Y + dais.Size.Y / 2 + 0.05 else face - 3
	local ring = effectPart({
		Name = "EquipRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, 2, 2),
		CFrame = CFrame.new(top.Position.X, floorY, top.Position.Z) * upright,
		Color = VIOLET,
		Transparency = 0.2,
	})
	TweenService:Create(ring, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.06, 9, 9),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.8)

	-- Sparks bursting off the stand's face.
	if low then
		return
	end
	local holder = effectPart({ Name = "EquipSparks", Size = Vector3.one * 0.2, Transparency = 1, CFrame = CFrame.new(base) })
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(GOLD, VIOLET)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	sparks.Lifetime = NumberRange.new(0.5, 0.9)
	sparks.Speed = NumberRange.new(8, 14)
	sparks.SpreadAngle = Vector2.new(60, 60)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Acceleration = Vector3.new(0, -14, 0)
	sparks.Rate = 0
	sparks.Parent = attachment
	sparks:Emit(24)
	Debris:AddItem(holder, 1.2)
end

-- Gold sparks thrown out of a button's center, falling away.
local function sparkButton(button: GuiObject)
	local screen = button:FindFirstAncestorOfClass("ScreenGui")
	if not screen or Settings.LowEffects() then
		return
	end
	local center = button.AbsolutePosition + button.AbsoluteSize / 2 - screen.AbsolutePosition
	for index = 1, SPARKS do
		local angle = (index / SPARKS) * math.pi * 2 + math.random() * 0.4
		local spark = UIKit.create("Frame", {
			Name = "EquipSpark",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(center.X, center.Y),
			Size = UDim2.fromOffset(8, 8),
			Rotation = 45,
			BackgroundColor3 = if index % 3 == 0 then VIOLET else GOLD,
			BorderSizePixel = 0,
			ZIndex = 60,
			Parent = screen,
		})
		local distance = 60 + math.random() * 50
		local goal = center + Vector2.new(math.cos(angle) * distance, math.sin(angle) * distance * 0.7)
		TweenService:Create(spark, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(goal.X, goal.Y),
			Size = UDim2.fromOffset(2, 2),
			Rotation = 45 + math.random(-90, 90),
			BackgroundTransparency = 1,
		}):Play()
		Debris:AddItem(spark, 0.6)
	end
end

-- The gain rising off the button: a coin and "+12.4/s" in gold, fading as it climbs.
local function riseGain(button: GuiObject, gain: string)
	local screen = button:FindFirstAncestorOfClass("ScreenGui")
	if not screen then
		return
	end
	local at = button.AbsolutePosition - screen.AbsolutePosition + Vector2.new(button.AbsoluteSize.X / 2, 0)
	local holder = UIKit.create("Frame", {
		Name = "EquipGain",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromOffset(at.X, at.Y - 4),
		Size = UDim2.fromOffset(10, 34),
		BackgroundTransparency = 1,
		ZIndex = 61,
		Parent = screen,
	}, { UIKit.create("UIScale", { Name = "Juice" }) })
	local row, label = UIKit.coinValue(holder, 28, 26, GOLD)
	row.AnchorPoint = Vector2.new(0.5, 0.5)
	row.Position = UDim2.fromScale(0.5, 0.5)
	label.Text = `+{gain}`
	for _, item in row:GetDescendants() do
		if item:IsA("GuiObject") then
			item.ZIndex = 61
		end
	end
	Motion.pop(holder, 0, 0.3)
	local info = TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(holder, info, { Position = UDim2.fromOffset(at.X, at.Y - 70) }):Play()
	task.delay(0.8, function()
		local fade = TweenInfo.new(0.6)
		for _, item in holder:GetDescendants() do
			if item:IsA("TextLabel") then
				TweenService:Create(item, fade, { TextTransparency = 1 }):Play()
			elseif item:IsA("ImageLabel") then
				TweenService:Create(item, fade, { ImageTransparency = 1 }):Play()
			elseif item:IsA("Frame") and item.BackgroundTransparency < 1 then
				TweenService:Create(item, fade, { BackgroundTransparency = 1 }):Play()
			elseif item:IsA("UIStroke") then
				TweenService:Create(item, fade, { Transparency = 1 }):Play()
			end
		end
	end)
	Debris:AddItem(holder, 1.5)
end

-- Nothing to change: a gold tick stamps on the button, which gives a small nod.
local function nod(button: GuiObject)
	local tick = UIKit.create("Frame", {
		Name = "EquipTick",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -14, 0, 4),
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = GOLD,
		ZIndex = 62,
		Parent = button,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(Color3.fromRGB(60, 40, 20), 2, 0.2),
		UIKit.create("UIScale", { Name = "Juice" }),
	})
	-- The tick mark, drawn as two ink strokes.
	for _, stroke in { { X = 9, Y = 15, W = 8, R = 45 }, { X = 15, Y = 12, W = 14, R = -50 } } do
		UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(stroke.X, stroke.Y),
			Size = UDim2.fromOffset(stroke.W, 3),
			Rotation = stroke.R,
			BackgroundColor3 = Color3.fromRGB(48, 32, 28),
			BorderSizePixel = 0,
			ZIndex = 63,
			Parent = tick,
		}, { UIKit.corner(2) })
	end
	Motion.pop(tick, 0, 0.2)
	Motion.shake(button, 25)
	Sounds.Play("Click")
	task.delay(1.1, function()
		if tick.Parent then
			TweenService:Create(tick, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
			for _, item in tick:GetDescendants() do
				if item:IsA("Frame") then
					TweenService:Create(item, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
				elseif item:IsA("UIStroke") then
					TweenService:Create(item, TweenInfo.new(0.3), { Transparency = 1 }):Play()
				end
			end
		end
	end)
	Debris:AddItem(tick, 1.5)
end

local function shownButtons(): { GuiObject }
	local list = {}
	for index = #buttons, 1, -1 do
		local button = buttons[index]
		if not button.Parent then
			table.remove(buttons, index)
		elseif onScreen(button) then
			table.insert(list, button)
		end
	end
	return list
end

function EquipFlourish.Start()
	local Notify = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent
	Notify.OnClientEvent:Connect(function(text: any, kind: any)
		if kind == "EquipBestNone" then
			for _, button in shownButtons() do
				nod(button)
			end
			return
		elseif kind ~= "EquipBest" or type(text) ~= "string" then
			return
		end
		local slotList, gain = string.match(text, "^(.-)|(.*)$")
		for _, button in shownButtons() do
			Motion.purchased(button)
			Motion.shine(button, 0.6)
			sparkButton(button)
			if gain and gain ~= "" then
				riseGain(button, gain)
			end
		end
		local plot = ownPlot()
		local folder = plot and plot:FindFirstChild("Pedestals")
		if not folder then
			return
		end
		local order = 0
		for slot in string.gmatch(slotList or "", "%d+") do
			local pedestal = folder:FindFirstChild("Pedestal" .. slot)
			if pedestal and pedestal:IsA("Model") then
				local step = order
				task.delay(step * STAGGER, function()
					lightPedestal(pedestal)
					Sounds.Play("Shine", nil, 1 + step * 0.06)
				end)
				order += 1
			end
		end
	end)
end

return EquipFlourish
