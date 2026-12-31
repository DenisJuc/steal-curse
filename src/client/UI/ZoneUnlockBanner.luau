-- "New zone open" announcement (ZoneGateView, when a luck gate lifts). Replaced the generic text
-- card on Dec 5 (Denis: the zone banners "look somewhat ugly"). A gold torii stands in a violet
-- glow, sealed by an ofuda hanging in it; the paper tears apart with a flash and sparks, then a
-- ribbon unfurls under the gate with the zone's name, and diamond pips show how deep it is (Edge,
-- Deep, Heart). Several zones at once: one gate, a count, and their names under the ribbon.
-- Plays through Banner's queue so it never overlaps another banner. Shared look: BannerArt.

local Sounds = require(script.Parent.Parent.Sounds)
local Banner = require(script.Parent.Banner)
local BannerArt = require(script.Parent.BannerArt)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local ZoneUnlockBanner = {}

local HOLD = 3.4
local SIZE = Vector2.new(600, 272)
local GOLD = BannerArt.Gold
local GOLD_DARK = BannerArt.GoldDark
local VIOLET = BannerArt.Violet
local PAPER = Color3.fromRGB(236, 226, 204)
local BAND_DEPTH = { Edge = 1, Deep = 2, Heart = 3 }
local BAND_NAMES = { Edge = "EDGE", Deep = "DEEP", Heart = "HEART" }
-- Dec 21 (Denis: players skim banners): the ribbon says what happened ("NEW ZONE OPEN") and one
-- line says why go, pointing at the beam of light where the arrows end (ZoneGateView). Streak
-- figures are Config.HuntStreak.Gains relative to the Edge (0.1 / 0.2 / 0.3 per seal).
local WHY = {
	Edge = "A new place to hunt \u{00B7} follow the light",
	Deep = "2x hunt streak per seal \u{00B7} follow the light",
	Heart = "3x hunt streak per seal \u{00B7} follow the light",
}
local tween = BannerArt.tween

local screenGui: ScreenGui? = nil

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

local function play(zones: { { Name: string, Band: string } })
	local screen = screenGui
	if not screen then
		return
	end
	local root, juice = BannerArt.root(screen, "ZoneUnlockBanner", SIZE)
	local halo = BannerArt.halo(root, 72, VIOLET)
	local gate = torii(halo.Frame)
	local seal = { ofudaHalf(gate, -1), ofudaHalf(gate, 1) }

	local single = #zones == 1
	local ribbon = BannerArt.ribbon(root, 170, SIZE.X - 70, if single then "NEW ZONE OPEN" else `{#zones} NEW ZONES OPEN`)

	-- Under the ribbon: the band's name and its depth pips, or the list of zones.
	local pill = BannerArt.pill(root, 204)
	local pips = {}
	if single then
		BannerArt.pillLabel(pill, `{string.upper(zones[1].Name)} \u{00B7} {BAND_NAMES[zones[1].Band] or string.upper(zones[1].Band)}`, 0)
		UIKit.create("Frame", { Size = UDim2.fromOffset(6, 1), BackgroundTransparency = 1, LayoutOrder = 1, Parent = pill })
		local depth = BAND_DEPTH[zones[1].Band] or 1
		for i = 1, 3 do
			table.insert(pips, BannerArt.pip(pill, i <= depth, i + 1))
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
		BannerArt.pillLabel(pill, table.concat(names, "  \u{00B7}  "), 0).TextSize = 17
	end

	-- Why go there, and where: the beam of light the ground arrows lead to.
	local why = BannerArt.pill(root, 240)
	BannerArt.pillLabel(
		why,
		if single then WHY[zones[1].Band] or WHY.Edge else "Follow the light to a new zone",
		0,
		Color3.fromRGB(244, 238, 255)
	).TextSize = 16

	Sounds.Play("Shine")
	-- The seal tears: the two paper halves fly apart, a flash fills the gate, sparks burst out.
	task.delay(0.5, function()
		for index, half in seal do
			local side = if index == 1 then -1 else 1
			tween(half, 0.5, {
				Position = UDim2.fromOffset(SEAL_AT.X + side * 34, SEAL_AT.Y + side * 30),
				Rotation = side * 50,
				BackgroundTransparency = 1,
			})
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
		Spring.impulse(halo.Scale, 4, 0.35, { Scale = 2.5 })
		BannerArt.sparks(halo.Frame, 0.55, { GOLD, GOLD, VIOLET })
	end)
	-- The ribbon unfurls and the name settles in; the depth pips pop one by one.
	task.delay(0.65, function()
		ribbon.Unfurl()
		task.delay(0.18, function()
			BannerArt.showPill(pill)
		end)
		task.delay(0.45, function()
			BannerArt.showPill(why)
		end)
		for index, slot in pips do
			BannerArt.popPip(slot, 0.3 + index * 0.12)
		end
	end)
	BannerArt.finish(root, juice, HOLD, halo.Stop)
end

function ZoneUnlockBanner.Start(screen: ScreenGui)
	screenGui = screen
end

-- zones: each newly open cell with its display name ("Abandoned Village") and band ("Deep"). What opens
-- while one waits its turn, or before the last one could be read, joins it: one gate for all of them.
type Zone = { Name: string, Band: string }
local opened: { Zone } = {}

function ZoneUnlockBanner.Show(zones: { Zone })
	if #zones == 0 then
		return
	end
	for _, zone in zones do
		table.insert(opened, zone)
	end
	local shown = 0
	Banner.Play("ZONE", function()
		shown = #opened
		if shown > 0 then
			play(table.clone(opened))
		end
	end, 1, {
		Done = function()
			for _ = 1, shown do
				table.remove(opened, 1)
			end
		end,
	})
end

return ZoneUnlockBanner
