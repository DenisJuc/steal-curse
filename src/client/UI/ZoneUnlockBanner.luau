-- "New zone open" announcement (ZoneGateView, when a luck gate lifts). Replaced the generic text
-- card on Dec 5 (Denis: the zone banners "look somewhat ugly"). A gold torii stands in a violet
-- glow, sealed by an ofuda hanging in it; the paper tears apart with a flash and sparks, then a ribbon
-- unfurls under the gate with the zone's name, and diamond pips show how deep it is (Edge, Deep,
-- Heart). Several zones at once: one gate, a count, and their names on the ribbon.
-- Plays through Banner's queue so it never overlaps another banner. Never blocks clicks.
-- Low effects: no rays, sparks or light streak.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)
local Banner = require(script.Parent.Banner)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local ZoneUnlockBanner = {}

local HOLD = 3.4
local SIZE = Vector2.new(600, 236)
local GOLD = Color3.fromRGB(240, 194, 104)
local GOLD_DARK = Color3.fromRGB(122, 86, 38)
local VIOLET = Color3.fromRGB(190, 150, 240)
local PAPER = Color3.fromRGB(236, 226, 204)
local INK = Color3.fromRGB(40, 26, 52)
local BAND_DEPTH = { Edge = 1, Deep = 2, Heart = 3 }
local BAND_NAMES = { Edge = "EDGE", Deep = "DEEP", Heart = "HEART" }

local screenGui: ScreenGui? = nil

local function tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

local function fadeLine(parent: Instance, y: number, width: number, z: number)
	UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, y),
		Size = UDim2.new(width, 0, 0, 2),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	}, {
		UIKit.create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

-- A gold bar of the torii with a dark outline.
local function beam(parent: Instance, size: Vector2, position: UDim2, rotation: number?, z: number?): Frame
	return UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(size.X, size.Y),
		Rotation = rotation or 0,
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		ZIndex = z or 46,
		Parent = parent,
	}, {
		UIKit.corner(2),
		UIKit.create("UIStroke", { Color = GOLD_DARK, Thickness = 2 }),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.fromRGB(255, 232, 170), Color3.fromRGB(214, 160, 76)),
		}),
	})
end

-- The torii, 112 x 100, centred in `parent`.
local function torii(parent: Instance): Frame
	local gate = UIKit.create("Frame", {
		Name = "Torii",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(112, 100),
		BackgroundTransparency = 1,
		ZIndex = 45,
		Parent = parent,
	})
	-- The opening glows violet: the zone behind the seal.
	UIKit.create("Frame", {
		Name = "Portal",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(56, 34),
		Size = UDim2.fromOffset(52, 64),
		BackgroundColor3 = VIOLET,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 45,
		Parent = gate,
	}, {
		UIKit.create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(1, 0.85),
			}),
		}),
	})
	-- Kasagi (top beam) with upturned ends, shimaki under it, nuki, the centre strut, the pillars.
	beam(gate, Vector2.new(100, 10), UDim2.fromOffset(56, 9))
	beam(gate, Vector2.new(16, 9), UDim2.fromOffset(6, 6), -16)
	beam(gate, Vector2.new(16, 9), UDim2.fromOffset(106, 6), 16)
	beam(gate, Vector2.new(84, 6), UDim2.fromOffset(56, 17))
	beam(gate, Vector2.new(8, 12), UDim2.fromOffset(56, 24))
	beam(gate, Vector2.new(90, 7), UDim2.fromOffset(56, 32))
	beam(gate, Vector2.new(10, 78), UDim2.fromOffset(28, 60), 2)
	beam(gate, Vector2.new(10, 78), UDim2.fromOffset(84, 60), -2)
	return gate
end

-- The seal: one paper ofuda hanging in the gate's opening, in two halves that tear apart.
-- `side` -1 = the top half, 1 = the bottom half.
local SEAL_AT = Vector2.new(56, 64)
local function ofudaHalf(parent: Instance, side: number): Frame
	local strip = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, if side < 0 then 1 else 0),
		Position = UDim2.fromOffset(SEAL_AT.X, SEAL_AT.Y),
		Size = UDim2.fromOffset(20, 26),
		BackgroundColor3 = PAPER,
		BorderSizePixel = 0,
		ZIndex = 48,
		Parent = parent,
	}, {
		UIKit.create("UIStroke", { Color = GOLD_DARK, Thickness = 1.5 }),
	})
	-- Violet ink strokes: a mark on the top half, two on the bottom.
	local marks = if side < 0 then { { 0.62, 10 } } else { { 0.3, 10 }, { 0.68, 6 } }
	for _, mark in marks do
		UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, mark[1]),
			Size = UDim2.fromOffset(mark[2], 3),
			BackgroundColor3 = Color3.fromRGB(120, 80, 170),
			BorderSizePixel = 0,
			ZIndex = 49,
			Parent = strip,
		})
	end
	return strip
end

local function diamond(parent: Instance, filled: boolean, order: number): Frame
	local slot = UIKit.create("Frame", {
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		ZIndex = 47,
		Parent = parent,
	})
	UIKit.create("Frame", {
		Name = "Gem",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(12, 12),
		Rotation = 45,
		BackgroundColor3 = if filled then VIOLET else INK,
		BorderSizePixel = 0,
		ZIndex = 47,
		Parent = slot,
	}, {
		UIKit.create("UIStroke", { Color = if filled then Color3.fromRGB(240, 226, 255) else GOLD_DARK, Thickness = 1.5 }),
		UIKit.create("UIScale", { Scale = 0 }),
	})
	return slot
end

local function play(zones: { { Name: string, Band: string } })
	local screen = screenGui
	if not screen then
		return
	end
	local low = Settings.LowEffects()
	local menuOpen = UIKit.anyMenuOpen(screen)

	local root = UIKit.create("Frame", {
		Name = "ZoneUnlockBanner",
		AnchorPoint = if menuOpen then Vector2.new(0.5, 0) else Vector2.new(0.5, 0.5),
		Position = if menuOpen then UDim2.new(0.5, 0, 0, 2) else UDim2.fromScale(0.5, 0.22),
		Size = UDim2.fromOffset(SIZE.X, SIZE.Y),
		BackgroundTransparency = 1,
		ZIndex = 44,
		Parent = screen,
	})
	UIKit.scaler(root)
	local juice = UIKit.create("UIScale", { Parent = root })

	-- Emblem: rays, glow rings, the gate, the seal.
	local emblem = UIKit.create("Frame", {
		Name = "Emblem",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 72),
		Size = UDim2.fromOffset(150, 150),
		BackgroundTransparency = 1,
		ZIndex = 44,
		Parent = root,
	})
	local emblemScale = UIKit.create("UIScale", { Scale = 0.3, Parent = emblem })
	local rings = {}
	for index, spec in { { 170, 0.86 }, { 128, 0.76 }, { 92, 0.64 } } do
		local ring = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromOffset(spec[1], spec[1]),
			BackgroundColor3 = VIOLET,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 44,
			Parent = emblem,
		}, { UIKit.corner(999) })
		rings[index] = { Frame = ring, Alpha = spec[2] }
		tween(ring, 0.4, { BackgroundTransparency = spec[2] })
	end
	local rays = {}
	if not low then
		for i = 1, 8 do
			local ray = UIKit.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.52),
				Size = UDim2.fromOffset(6, 210),
				Rotation = i * 22.5,
				BackgroundColor3 = GOLD,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ZIndex = 44,
				Parent = emblem,
			}, {
				UIKit.create("UIGradient", {
					Rotation = 90,
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0.2),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			})
			table.insert(rays, ray)
			tween(ray, 0.6, { BackgroundTransparency = if i % 2 == 0 then 0.55 else 0.75 })
		end
	end
	local gate = torii(emblem)
	local seal = { ofudaHalf(gate, -1), ofudaHalf(gate, 1) }
	Spring.target(emblemScale, 3, 0.5, { Scale = 1 })

	-- Ribbon: a dark band with gold rules and swallowtail ends, the zone name on it.
	local ribbon = UIKit.create("Frame", {
		Name = "Ribbon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 170),
		Size = UDim2.fromOffset(0, 56),
		BackgroundColor3 = Color3.fromRGB(24, 16, 34),
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 46,
		Parent = root,
	}, {
		UIKit.create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.7),
				NumberSequenceKeypoint.new(0.12, 0),
				NumberSequenceKeypoint.new(0.88, 0),
				NumberSequenceKeypoint.new(1, 0.7),
			}),
		}),
	})
	fadeLine(ribbon, 0, 1, 47)
	fadeLine(ribbon, 1, 1, 47)
	local tails = {}
	for _, side in { -1, 1 } do
		local tail = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 170),
			Size = UDim2.fromOffset(22, 22),
			Rotation = 45,
			BackgroundColor3 = Color3.fromRGB(74, 50, 104),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 48,
			Parent = root,
		}, { UIKit.create("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 1 }) })
		tails[side] = tail
	end
	local single = #zones == 1
	local nameText = if single then string.upper(zones[1].Name) else `{#zones} NEW ZONES`
	local nameLabel = UIKit.label({
		Name = "ZoneName",
		Text = nameText,
		FontFace = UIKit.TitleFont,
		TextSize = 34,
		TextColor3 = Color3.fromRGB(250, 240, 222),
		TextStrokeTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -40, 1, -8),
		TextTransparency = 1,
		ZIndex = 48,
		Parent = ribbon,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 34, MinTextSize = 16, Parent = nameLabel })
	nameLabel.TextScaled = true

	-- Under the ribbon: the depth pips with the band's name, or the list of zones.
	local foot = UIKit.create("Frame", {
		Name = "Depth",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 204),
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(17, 13, 24),
		BackgroundTransparency = 1,
		ZIndex = 46,
		Parent = root,
	}, {
		UIKit.corner(14),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
	})
	local gems = {}
	local footLabel = UIKit.label({
		Text = if single then BAND_NAMES[zones[1].Band] or string.upper(zones[1].Band) else "",
		TextSize = 18,
		FontFace = UIKit.TitleFont,
		TextColor3 = GOLD,
		TextStrokeTransparency = 0.4,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 24),
		TextTransparency = 1,
		LayoutOrder = 0,
		ZIndex = 47,
		Parent = foot,
	})
	if single then
		local depth = BAND_DEPTH[zones[1].Band] or 1
		UIKit.create("Frame", { Size = UDim2.fromOffset(6, 1), BackgroundTransparency = 1, LayoutOrder = 1, Parent = foot })
		for i = 1, 3 do
			table.insert(gems, diamond(foot, i <= depth, i + 1))
		end
	else
		local names = {}
		for index, zone in zones do
			if index > 3 then
				table.insert(names, `+{#zones - 3}`)
				break
			end
			table.insert(names, `{zone.Name} {zone.Band}`)
		end
		footLabel.Text = table.concat(names, "  \u{00B7}  ")
		footLabel.TextSize = 17
	end

	-- Timeline.
	Sounds.Play("Shine")
	local spin: RBXScriptConnection? = nil
	if #rays > 0 then
		local start = os.clock()
		spin = RunService.RenderStepped:Connect(function()
			local t = os.clock() - start
			for i, ray in rays do
				ray.Rotation = i * 22.5 + t * 14
			end
			local pulse = 0.5 + 0.5 * math.sin(t * 3)
			for _, ring in rings do
				ring.Frame.BackgroundTransparency = ring.Alpha + 0.06 * pulse
			end
		end)
	end

	-- The seal tears: the two paper halves fly apart, a flash fills the gate, sparks burst out.
	task.delay(0.5, function()
		for index, half in seal do
			local side = if index == 1 then -1 else 1
			tween(half, 0.5, {
				Position = UDim2.fromOffset(SEAL_AT.X + side * 34, SEAL_AT.Y + side * 30),
				Rotation = side * 50,
				BackgroundTransparency = 1,
			}, Enum.EasingStyle.Quad)
			local stroke = half:FindFirstChildOfClass("UIStroke")
			if stroke then
				tween(stroke, 0.3, { Transparency = 1 })
			end
			for _, mark in half:GetChildren() do
				if mark:IsA("Frame") then
					tween(mark, 0.3, { BackgroundTransparency = 1 })
				end
			end
		end
		local portal = gate:FindFirstChild("Portal") :: Frame?
		if portal then
			portal.BackgroundColor3 = Color3.new(1, 1, 1)
			portal.BackgroundTransparency = 0
			tween(portal, 0.5, { BackgroundColor3 = VIOLET, BackgroundTransparency = 0.25 })
		end
		Spring.impulse(emblemScale, 4, 0.35, { Scale = 2.5 })
		if not low then
			for i = 1, 10 do
				local angle = (i / 10) * math.pi * 2 + math.random() * 0.4
				local spark = UIKit.create("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.55),
					Size = UDim2.fromOffset(7, 7),
					Rotation = 45,
					BackgroundColor3 = if i % 3 == 0 then VIOLET else GOLD,
					BorderSizePixel = 0,
					ZIndex = 49,
					Parent = emblem,
				})
				local distance = 70 + math.random() * 30
				tween(spark, 0.55, {
					Position = UDim2.new(0.5, math.cos(angle) * distance, 0.55, math.sin(angle) * distance),
					Size = UDim2.fromOffset(2, 2),
					BackgroundTransparency = 1,
				}).Completed:Once(function()
					spark:Destroy()
				end)
			end
		end
	end)

	-- The ribbon unfurls and the name settles in; the depth pips pop one by one.
	task.delay(0.65, function()
		tween(ribbon, 0.42, { Size = UDim2.fromOffset(SIZE.X - 70, 56) }, Enum.EasingStyle.Back)
		for side, tail in tails do
			tween(tail, 0.42, { Position = UDim2.new(0.5, side * (SIZE.X / 2 - 35), 0, 170), BackgroundTransparency = 0 }, Enum.EasingStyle.Back)
			local stroke = tail:FindFirstChildOfClass("UIStroke")
			if stroke then
				tween(stroke, 0.3, { Transparency = 0.2 })
			end
		end
		task.delay(0.18, function()
			tween(nameLabel, 0.3, { TextTransparency = 0 })
			tween(footLabel, 0.3, { TextTransparency = 0 })
			tween(foot, 0.3, { BackgroundTransparency = 0.3 })
		end)
		for index, slot in gems do
			task.delay(0.3 + index * 0.12, function()
				local gem = slot:FindFirstChild("Gem")
				local scale = gem and gem:FindFirstChildOfClass("UIScale")
				if scale then
					Spring.target(scale, 4, 0.4, { Scale = 1 })
				end
			end)
		end
		if not low then
			task.delay(0.5, function()
				local streak = UIKit.create("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(-0.15, 0.5),
					Size = UDim2.new(0, 70, 1.6, 0),
					Rotation = 16,
					BackgroundColor3 = Color3.new(1, 1, 1),
					BorderSizePixel = 0,
					ZIndex = 49,
					Parent = ribbon,
				}, {
					UIKit.create("UIGradient", {
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1),
							NumberSequenceKeypoint.new(0.5, 0.6),
							NumberSequenceKeypoint.new(1, 1),
						}),
					}),
				})
				tween(streak, 0.8, { Position = UDim2.fromScale(1.15, 0.5) }, Enum.EasingStyle.Sine).Completed:Once(function()
					streak:Destroy()
				end)
			end)
		end
	end)

	task.wait(HOLD)
	tween(juice, 0.28, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.wait(0.3)
	if spin then
		spin:Disconnect()
	end
	root:Destroy()
end

function ZoneUnlockBanner.Start(screen: ScreenGui)
	screenGui = screen
end

-- zones: each newly open cell with its display name ("Abandoned Village") and band ("Deep").
function ZoneUnlockBanner.Show(zones: { { Name: string, Band: string } })
	if #zones == 0 then
		return
	end
	local keys = {}
	for _, zone in zones do
		table.insert(keys, `{zone.Name}|{zone.Band}`)
	end
	Banner.Play(`ZONE:{table.concat(keys, ",")}`, function()
		play(zones)
	end, 1)
end

return ZoneUnlockBanner
