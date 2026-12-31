-- "New seal" announcement (SealBadge, when your Lasting Luck reaches the next Config.SealLadder
-- tier). Replaced the generic text card on Dec 5 (Denis: make it prettier). A round seal in the
-- tier's colour, with a gold bezel and the 封 glyph, stamps down into a gold halo: on impact an
-- ink ring spreads, sparks fly and the seal sound plays. Then a ribbon unfurls with the seal's
-- name, and a pill of 12 diamond pips shows the ladder, the new rank popping in gold last.
-- Plays through Banner's queue so it never overlaps another banner. Shared look: BannerArt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Sounds = require(script.Parent.Parent.Sounds)
local Banner = require(script.Parent.Banner)
local BannerArt = require(script.Parent.BannerArt)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local SealUpBanner = {}

local HOLD = 3.2
local SIZE = Vector2.new(600, 236)
local SEAL_SIZE = 78
local GOLD = BannerArt.Gold
local GOLD_DARK = BannerArt.GoldDark
local VIOLET = BannerArt.Violet
local tween = BannerArt.tween

local screenGui: ScreenGui? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Light seals get dark ink, dark seals get cream ink.
local function inkFor(color: Color3): Color3
	local luma = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
	return if luma > 0.6 then BannerArt.Ink else Color3.fromRGB(250, 240, 222)
end

-- The seal: a gold bezel with small studs, the tier-coloured face with an engraved ring and 封.
local function medallion(parent: Instance, color: Color3): (Frame, UIScale)
	local holder = UIKit.create("Frame", {
		Name = "Seal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(SEAL_SIZE + 14, SEAL_SIZE + 14),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 46,
		Parent = parent,
	}, {
		UIKit.corner(999),
		UIKit.create("UIStroke", { Color = GOLD_DARK, Thickness = 2.5 }),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.fromRGB(255, 236, 178), Color3.fromRGB(206, 150, 66)),
		}),
	})
	local scale = UIKit.create("UIScale", { Scale = 2.2, Parent = holder })
	for i = 1, 8 do
		local angle = math.rad(i * 45 - 22.5)
		local radius = (SEAL_SIZE + 14) / 2 - 3.5
		UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.cos(angle) * radius, 0.5, math.sin(angle) * radius),
			Size = UDim2.fromOffset(4, 4),
			BackgroundColor3 = Color3.fromRGB(255, 246, 214),
			BorderSizePixel = 0,
			ZIndex = 47,
			Parent = holder,
		}, { UIKit.corner(999) })
	end
	local face = UIKit.create("Frame", {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SEAL_SIZE, SEAL_SIZE),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = 47,
		Parent = holder,
	}, {
		UIKit.corner(999),
		UIKit.create("UIStroke", { Color = color:Lerp(Color3.new(0, 0, 0), 0.55), Thickness = 2 }),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.28), color:Lerp(Color3.new(0, 0, 0), 0.3)),
		}),
	})
	local ink = inkFor(color)
	UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SEAL_SIZE - 16, SEAL_SIZE - 16),
		BackgroundTransparency = 1,
		ZIndex = 48,
		Parent = face,
	}, {
		UIKit.corner(999),
		UIKit.create("UIStroke", { Color = ink, Thickness = 1.5, Transparency = 0.35 }),
	})
	UIKit.label({
		Text = "\u{5C01}",
		TextSize = 40,
		FontFace = UIKit.TitleFont,
		TextColor3 = ink,
		TextStrokeColor3 = ink,
		TextStrokeTransparency = 0.45,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SEAL_SIZE - 20, SEAL_SIZE - 20),
		ZIndex = 49,
		Parent = face,
	})
	return holder, scale
end

-- A gold ring spreading out from the seal as it lands.
local function inkRing(parent: Instance)
	local ring = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(SEAL_SIZE + 10, SEAL_SIZE + 10),
		BackgroundTransparency = 1,
		ZIndex = 45,
		Parent = parent,
	}, { UIKit.corner(999) })
	local stroke = UIKit.create("UIStroke", { Color = GOLD, Thickness = 4, Parent = ring })
	tween(ring, 0.55, { Size = UDim2.fromOffset(200, 200) })
	tween(stroke, 0.55, { Transparency = 1, Thickness = 1 }).Completed:Once(function()
		ring:Destroy()
	end)
end

local function play(index: number)
	local screen = screenGui
	local tier = Config.SealLadder[index]
	if not screen or not tier then
		return
	end
	local color = rgb(tier.Color)
	local root, juice = BannerArt.root(screen, "SealUpBanner", SIZE)
	local halo = BannerArt.halo(root, 72, GOLD)
	local seal, sealScale = medallion(halo.Frame, color)
	local ribbon = BannerArt.ribbon(root, 170, SIZE.X - 110, string.upper(tier.Name))

	-- Under the ribbon: the rank and the ladder, one pip per seal.
	local pill = BannerArt.pill(root, 204)
	BannerArt.pillLabel(pill, `NEW SEAL  {index}/{#Config.SealLadder}`, 0)
	UIKit.create("Frame", { Size = UDim2.fromOffset(6, 1), BackgroundTransparency = 1, LayoutOrder = 1, Parent = pill })
	local pips = {}
	for i = 1, #Config.SealLadder do
		local slot = BannerArt.pip(pill, i <= index, i + 1, if i == index then GOLD else VIOLET, if i == index then 12 else 9)
		pips[i] = slot
	end

	-- The seal drops in from big and slightly turned, and stamps down.
	task.delay(0.3, function()
		seal.Visible = true
		seal.Rotation = -18
		tween(sealScale, 0.2, { Scale = 0.9 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(seal, 0.2, { Rotation = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end)
	task.delay(0.5, function()
		Spring.target(sealScale, 4, 0.35, { Scale = 1 })
		Sounds.Play("Seal")
		inkRing(halo.Frame)
		Spring.impulse(halo.Scale, 4, 0.35, { Scale = 2.5 })
		BannerArt.sparks(halo.Frame, 0.52, { GOLD, color, VIOLET }, 12)
	end)
	-- The ribbon unfurls; the ladder pips pop in order, the new one last.
	task.delay(0.7, function()
		ribbon.Unfurl()
		task.delay(0.18, function()
			BannerArt.showPill(pill)
		end)
		for i, slot in pips do
			BannerArt.popPip(slot, if i == index then 0.45 + index * 0.04 else 0.25 + i * 0.04)
		end
		task.delay(0.5 + index * 0.04, function()
			Sounds.Play("Shine")
		end)
	end)
	BannerArt.finish(root, juice, HOLD, halo.Stop)
end

function SealUpBanner.Start(screen: ScreenGui)
	screenGui = screen
end

-- index: the new tier in Config.SealLadder. Several while one waits its turn (Luck bought rank after
-- rank with the menu open): only the highest is shown.
local newest: number? = nil

function SealUpBanner.Show(index: number)
	newest = index
	local shown = index
	Banner.Play("SEAL", function()
		shown = newest or shown
		newest = nil
		play(shown)
	end, 1)
end

return SealUpBanner
