-- Shared pieces of the big "moment" banners (ZoneUnlockBanner, SealUpBanner), so they read as one
-- set: a centred emblem in a halo of glow rings and turning rays, a dark ribbon with gold rules
-- and diamond ends that unfurls with the name on it, a dark pill under it for pips, sparks, a light
-- streak and the fold-away. All of it ignores clicks. Low effects: no rays, sparks or streak.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Settings = require(script.Parent.Parent.Settings)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local BannerArt = {}

BannerArt.Gold = Color3.fromRGB(240, 194, 104)
BannerArt.GoldDark = Color3.fromRGB(122, 86, 38)
BannerArt.Violet = Color3.fromRGB(190, 150, 240)
BannerArt.Ink = Color3.fromRGB(40, 26, 52)

local GOLD = BannerArt.Gold

function BannerArt.tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end
local tween = BannerArt.tween

function BannerArt.low(): boolean
	return Settings.LowEffects()
end

-- A thin gold rule across `parent` at scale height y, fading out at both ends.
function BannerArt.fadeLine(parent: Instance, y: number, z: number)
	UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, y),
		Size = UDim2.new(1, 0, 0, 2),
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

-- What is on screen now, and how it leaves when a menu opens (Banner calls `away`).
local current: { Gui: GuiObject, Leave: () -> () }? = nil

function BannerArt.onScreen(gui: GuiObject, leave: () -> ())
	current = { Gui = gui, Leave = leave }
end

function BannerArt.away()
	local now = current
	current = nil
	if now and now.Gui.Parent then
		now.Leave()
	end
end

-- The banner's frame, upper middle (at the top edge over a menu or the AFK camera), plus its fold scale.
function BannerArt.root(screen: ScreenGui, name: string, size: Vector2): (Frame, UIScale)
	local menuOpen = UIKit.anyMenuOpen(screen)
	local root = UIKit.create("Frame", {
		Name = name,
		AnchorPoint = if menuOpen then Vector2.new(0.5, 0) else Vector2.new(0.5, 0.5),
		Position = if menuOpen then UDim2.new(0.5, 0, 0, 2) else UDim2.fromScale(0.5, 0.22),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
		ZIndex = 44,
		Parent = screen,
	})
	UIKit.scaler(root)
	local juice = UIKit.create("UIScale", { Parent = root })
	BannerArt.onScreen(root, function()
		tween(root, 0.16, { Position = UDim2.fromScale(0.5, -0.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Once(function()
			root.Visible = false
		end)
	end)
	return root, juice
end

export type Halo = { Frame: Frame, Scale: UIScale, Stop: () -> () }

-- A 150 px emblem holder at height y in `root`, with glow rings in `glow` and gold rays turning
-- behind it. The emblem springs in from small.
function BannerArt.halo(root: Instance, y: number, glow: Color3): Halo
	local emblem = UIKit.create("Frame", {
		Name = "Emblem",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.fromOffset(150, 150),
		BackgroundTransparency = 1,
		ZIndex = 44,
		Parent = root,
	})
	local scale = UIKit.create("UIScale", { Scale = 0.3, Parent = emblem })
	local rings = {}
	for index, spec in { { 170, 0.86 }, { 128, 0.76 }, { 92, 0.64 } } do
		local ring = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromOffset(spec[1], spec[1]),
			BackgroundColor3 = glow,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 44,
			Parent = emblem,
		}, { UIKit.corner(999) })
		rings[index] = { Frame = ring, Alpha = spec[2] }
		tween(ring, 0.4, { BackgroundTransparency = spec[2] })
	end
	local rays = {}
	if not Settings.LowEffects() then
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
	Spring.target(scale, 3, 0.5, { Scale = 1 })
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
	return {
		Frame = emblem,
		Scale = scale,
		Stop = function()
			if spin then
				spin:Disconnect()
				spin = nil
			end
		end,
	}
end

-- Small diamond sparks bursting out of `parent` from scale point (0.5, y).
function BannerArt.sparks(parent: Instance, y: number, colors: { Color3 }, count: number?)
	if Settings.LowEffects() then
		return
	end
	local n = count or 10
	for i = 1, n do
		local angle = (i / n) * math.pi * 2 + math.random() * 0.4
		local spark = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.fromOffset(7, 7),
			Rotation = 45,
			BackgroundColor3 = colors[(i % #colors) + 1],
			BorderSizePixel = 0,
			ZIndex = 49,
			Parent = parent,
		})
		local distance = 70 + math.random() * 30
		tween(spark, 0.55, {
			Position = UDim2.new(0.5, math.cos(angle) * distance, y, math.sin(angle) * distance),
			Size = UDim2.fromOffset(2, 2),
			BackgroundTransparency = 1,
		}).Completed:Once(function()
			spark:Destroy()
		end)
	end
end

export type Ribbon = { Frame: Frame, Label: TextLabel, Unfurl: () -> () }

-- The dark ribbon at height y with the name on it; closed until Unfurl().
function BannerArt.ribbon(root: Instance, y: number, width: number, text: string): Ribbon
	local ribbon = UIKit.create("Frame", {
		Name = "Ribbon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, y),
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
	BannerArt.fadeLine(ribbon, 0, 47)
	BannerArt.fadeLine(ribbon, 1, 47)
	local tails = {}
	for _, side in { -1, 1 } do
		tails[side] = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.fromOffset(22, 22),
			Rotation = 45,
			BackgroundColor3 = Color3.fromRGB(74, 50, 104),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 48,
			Parent = root,
		}, { UIKit.create("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 1 }) })
	end
	local label = UIKit.label({
		Name = "Name",
		Text = text,
		FontFace = UIKit.TitleFont,
		TextSize = 34,
		TextScaled = true,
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
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 34, MinTextSize = 16, Parent = label })

	local function unfurl()
		tween(ribbon, 0.42, { Size = UDim2.fromOffset(width, 56) }, Enum.EasingStyle.Back)
		for side, tail in tails do
			tween(tail, 0.42, { Position = UDim2.new(0.5, side * width / 2, 0, y), BackgroundTransparency = 0 }, Enum.EasingStyle.Back)
			local stroke = tail:FindFirstChildOfClass("UIStroke")
			if stroke then
				tween(stroke, 0.3, { Transparency = 0.2 })
			end
		end
		task.delay(0.18, function()
			tween(label, 0.3, { TextTransparency = 0 })
		end)
		if not Settings.LowEffects() then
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
	end
	return { Frame = ribbon, Label = label, Unfurl = unfurl }
end

-- The dark pill under the ribbon (top edge at height y): a row for pips and a short label.
-- Fade it in with BannerArt.showPill.
function BannerArt.pill(root: Instance, y: number): Frame
	return UIKit.create("Frame", {
		Name = "Pill",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, y),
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
end

function BannerArt.pillLabel(pill: Frame, text: string, order: number, color: Color3?): TextLabel
	return UIKit.label({
		Text = text,
		TextSize = 18,
		FontFace = UIKit.TitleFont,
		TextColor3 = color or GOLD,
		TextStrokeTransparency = 0.4,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 24),
		TextTransparency = 1,
		LayoutOrder = order,
		ZIndex = 47,
		Parent = pill,
	})
end

-- One diamond pip in the pill: filled ones in `fill`, empty ones dark. It starts hidden; pop it.
function BannerArt.pip(pill: Frame, filled: boolean, order: number, fill: Color3?, size: number?): Frame
	local gemSize = size or 12
	local slot = UIKit.create("Frame", {
		Size = UDim2.fromOffset(gemSize + 6, gemSize + 6),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		ZIndex = 47,
		Parent = pill,
	})
	UIKit.create("Frame", {
		Name = "Gem",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(gemSize, gemSize),
		Rotation = 45,
		BackgroundColor3 = if filled then fill or BannerArt.Violet else BannerArt.Ink,
		BorderSizePixel = 0,
		ZIndex = 47,
		Parent = slot,
	}, {
		UIKit.create("UIStroke", {
			Color = if filled then Color3.fromRGB(240, 226, 255) else BannerArt.GoldDark,
			Thickness = 1.5,
		}),
		UIKit.create("UIScale", { Scale = 0 }),
	})
	return slot
end

function BannerArt.popPip(slot: Frame, delay: number)
	task.delay(delay, function()
		local gem = slot:FindFirstChild("Gem")
		local scale = gem and gem:FindFirstChildOfClass("UIScale")
		if scale then
			Spring.target(scale, 4, 0.4, { Scale = 1 })
		end
	end)
end

-- Fades the pill and every label in it in.
function BannerArt.showPill(pill: Frame)
	tween(pill, 0.3, { BackgroundTransparency = 0.3 })
	for _, child in pill:GetChildren() do
		if child:IsA("TextLabel") then
			tween(child, 0.3, { TextTransparency = 0 })
		end
	end
end

-- Holds, folds the banner away and cleans up.
function BannerArt.finish(root: Instance, juice: UIScale, hold: number, cleanup: (() -> ())?)
	task.wait(hold)
	tween(juice, 0.28, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.wait(0.3)
	if cleanup then
		cleanup()
	end
	root:Destroy()
end

return BannerArt
