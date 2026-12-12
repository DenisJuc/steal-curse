-- Garden dressing (Dec 12, Denis: "the garden looks lacking, some of it looks pixelated and bad").
-- The theme's props (BaseDecor.Gardens) stood alone on a flat square, so every garden also gets
-- clean cartoon dressing from primitives (no textures to go blurry): a stepping-stone path from the
-- court corner, soft shrubs against the two walls, grass tufts, and one feature per theme. More of
-- it shows as the garden grows (stage 1-3). Everything is decor: no collisions, no shadows.
--
-- Garden space: the anchor is the bed's centre, the bed is 18 x 18, its top 0.15 above the anchor;
-- the court (where players look from) is toward +X / -Z, the walls are at -X and +Z.

local CollectionService = game:GetService("CollectionService")

local BuildUtil = require(script.Parent.BuildUtil)

local GardenKit = {}

local TOP = 0.15

type Palette = {
	Path: Color3, -- stepping stones
	Shrub: Color3, -- shrubs along the walls
	Tuft: Color3, -- grass tufts
	Accent: Color3, -- the theme's feature
	Rocks: boolean?, -- low rocks instead of shrubs along the walls
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- stylua: ignore
local PALETTES: { [string]: Palette } = {
	Sakura   = { Path = rgb(72, 68, 80),  Shrub = rgb(34, 56, 36),  Tuft = rgb(70, 104, 56),  Accent = rgb(232, 120, 170) },
	Bamboo   = { Path = rgb(70, 72, 68),  Shrub = rgb(30, 56, 34),  Tuft = rgb(66, 108, 52),  Accent = rgb(170, 160, 96) },
	Withered = { Path = rgb(62, 56, 56),  Shrub = rgb(58, 54, 56),  Tuft = rgb(120, 98, 66),  Accent = rgb(120, 200, 255), Rocks = true },
	Stone    = { Path = rgb(68, 68, 74),  Shrub = rgb(38, 60, 40),  Tuft = rgb(78, 104, 62),  Accent = rgb(112, 108, 102) },
	Rune     = { Path = rgb(58, 52, 78),  Shrub = rgb(44, 38, 70),  Tuft = rgb(100, 80, 150), Accent = rgb(170, 110, 255) },
}

local function decor(parent: Instance, props: { [string]: any }): BasePart
	local part = BuildUtil.decor(BuildUtil.part(parent, props))
	return part
end

-- An ellipsoid (a squashed sphere), for shrubs and soft mounds.
local function blob(parent: Instance, cframe: CFrame, size: Vector3, color: Color3, name: string): BasePart
	local part = decor(parent, { Name = name, Size = size, CFrame = cframe, Color = color })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- A flat disc lying on the bed, `height` thick, its top `lift` above the bed.
local function disc(parent: Instance, base: CFrame, x: number, z: number, diameter: number, height: number, lift: number, color: Color3, name: string): BasePart
	local part = BuildUtil.decor(BuildUtil.cylinder(parent, base * CFrame.new(x, TOP + lift - height / 2, z), height, diameter, { Name = name, Color = color }))
	return part
end

-- Stepping stones from the court corner toward the centre feature.
local function path(parent: Instance, base: CFrame, palette: Palette, rng: Random)
	local steps = { { 7.4, -7.4, 2.3 }, { 5.6, -5.3, 2 }, { 3.6, -3.6, 2.2 } }
	for index, step in steps do
		local x, z = step[1] + rng:NextNumber(-0.25, 0.25), step[2] + rng:NextNumber(-0.25, 0.25)
		local color = palette.Path:Lerp(Color3.new(1, 1, 1), if index % 2 == 0 then 0.08 else 0)
		disc(parent, base, x, z, step[3], 0.2, 0.12, color, "PathStone")
	end
	-- A few rounded pebbles beside the first stone.
	for _, pebble in { { 8.1, -5.4, 0.9 }, { 7.3, -5.9, 0.6 }, { 5.2, -7.9, 0.75 } } do
		local size = pebble[3]
		blob(parent, base * CFrame.new(pebble[1], TOP + size * 0.22, pebble[2]), Vector3.new(size, size * 0.6, size * 0.85), palette.Path:Lerp(Color3.new(1, 1, 1), 0.12), "Pebble")
	end
end

-- Soft shrubs along the two walls, so the garden has a back and the props stand in front of it.
local function shrubs(parent: Instance, base: CFrame, palette: Palette, stage: number, rng: Random)
	-- {wall, along, width, height, stage}: the back wall (+Z) or the side wall (-X), `along` it.
	local spots = {
		{ "Back", -6.6, 4.2, 2.6, 1 },
		{ "Back", 0.5, 3.6, 2.1, 1 },
		{ "Side", -0.5, 3.4, 2.2, 1 },
		{ "Back", 5.5, 3, 1.7, 2 },
		{ "Side", -5.6, 3, 1.8, 2 },
		{ "Back", -2.8, 2.6, 1.6, 3 },
		{ "Side", 3.2, 2.6, 1.5, 3 },
	}
	for _, spot in spots do
		-- Drawn for every spot (shown or not), so a later stage never reshapes the earlier clumps.
		local tint, side = rng:NextNumber(0, 0.25), if rng:NextNumber() < 0.5 then -1 else 1
		if spot[5] <= stage then
			local width, height = spot[3], spot[4] * (if palette.Rocks then 0.55 else 0.85)
			-- The clump runs along its wall and reaches 0.45 x width out from it: kept inside the bed.
			local inset = 8.8 - 0.45 * width
			local at = if spot[1] == "Back"
				then base * CFrame.new(spot[2], TOP, inset)
				else base * CFrame.new(-inset, TOP, spot[2]) * CFrame.Angles(0, math.pi / 2, 0)
			local color = palette.Shrub:Lerp(palette.Tuft, tint)
			-- A clump: one big mound half sunk in the bed, a smaller one leaning on it.
			blob(parent, at * CFrame.new(0, height * 0.3, 0), Vector3.new(width, height, width * 0.8), color, "Shrub")
			blob(parent, at * CFrame.new(side * width * 0.42, height * 0.2, -width * 0.2), Vector3.new(width * 0.55, height * 0.62, width * 0.5), color:Lerp(palette.Tuft, 0.2), "Shrub")
		end
	end
end

-- Grass tufts: three thin blades fanned out, dotted around the bed.
local function tufts(parent: Instance, base: CFrame, palette: Palette, stage: number, rng: Random)
	local spots = { { 2, -6.6 }, { 6.6, -2.4 }, { -3.5, -6.8 }, { 6.8, 3.2 }, { -2.5, 3.5 }, { 2.8, 5.8 } }
	local count = 2 + stage * 1
	for index = 1, math.min(count, #spots) do
		local spot = spots[index]
		local at = base * CFrame.new(spot[1], TOP, spot[2]) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		for blade = 0, 4 do
			local height = rng:NextNumber(1.1, 1.8)
			local leaf = BuildUtil.decor(BuildUtil.wedge(parent, {
				Name = "Tuft",
				Size = Vector3.new(0.1, height, 0.5),
				Color = palette.Tuft:Lerp(Color3.new(1, 1, 1), 0.05 * (blade % 3)),
				Material = Enum.Material.SmoothPlastic,
			}))
			leaf.CFrame = at * CFrame.Angles(0, blade * (math.pi * 2 / 5), 0) * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, height / 2, 0)
		end
	end
end

-- Theme features ------------------------------------------------------------------------------------

-- Sakura: fallen petals on the grass, more as the tree grows.
local function sakuraPetals(parent: Instance, base: CFrame, palette: Palette, stage: number, rng: Random)
	for _ = 1, 4 + stage * 3 do
		local angle, radius = rng:NextNumber(0, math.pi * 2), rng:NextNumber(1.8, 6.5)
		local petal = decor(parent, {
			Name = "Petal",
			Size = Vector3.new(0.42, 0.05, 0.28),
			Color = palette.Accent:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0, 0.2)),
		})
		petal.CFrame = base * CFrame.new(math.cos(angle) * radius, TOP + 0.025, math.sin(angle) * radius) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	end
end

-- Bamboo: a low bamboo fence (takegaki) along the back wall: posts and two rails.
local function bambooFence(parent: Instance, base: CFrame, palette: Palette, stage: number)
	local cane = palette.Accent
	local from, to = -8.3, if stage >= 2 then 8.3 else 4
	local z = 8.5
	for x = from, to, 1.5 do
		BuildUtil.decor(BuildUtil.cylinder(parent, base * CFrame.new(x, TOP + 1.6, z), 3.2, 0.32, { Name = "FencePost", Color = cane:Lerp(Color3.new(0, 0, 0), 0.15) }))
	end
	for _, height in { 1, 2.5 } do
		local rail = decor(parent, { Name = "FenceRail", Size = Vector3.new(to - from + 0.6, 0.2, 0.2), Color = cane })
		rail.Shape = Enum.PartType.Cylinder
		rail.CFrame = base * CFrame.new((from + to) / 2, TOP + height, z - 0.18)
	end
end

-- Withered: spirit wisps hanging over the dead ground, each with a small glow.
local function witheredWisps(parent: Instance, base: CFrame, palette: Palette, stage: number)
	local spots = { { -2.5, 3.2, 2.2 }, { 3.5, 1, 3 }, { -4.5, -3, 2.6 } }
	for index = 1, math.min(stage, #spots) do
		local spot = spots[index]
		local wisp = decor(parent, {
			Name = "Wisp",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.55,
			Color = palette.Accent,
			Material = Enum.Material.Neon,
			Transparency = 0.15,
		})
		wisp.CFrame = base * CFrame.new(spot[1], TOP + spot[3], spot[2])
		local glow = Instance.new("PointLight")
		glow.Color = palette.Accent
		glow.Range = 7
		glow.Brightness = 1.2
		glow.Shadows = false
		glow.Parent = wisp
		CollectionService:AddTag(glow, "MapLight") -- the client switches far ones off
	end
end

-- Stone: raked rings in the sand around the centre rock (alternating bands of sand).
local function stoneRings(parent: Instance, base: CFrame)
	local dark, light = rgb(118, 114, 108), rgb(140, 136, 130)
	local rings = { { 8.2, dark }, { 7.3, light }, { 6.4, dark }, { 5.5, light } }
	for index, ring in rings do
		disc(parent, base * CFrame.new(0, 0, 1), 0, 0, ring[1], 0.05, 0.02 + index * 0.012, ring[2], "RakeRing")
	end
end

-- Rune: a glowing rune circle inlaid around the obelisk, and rune stones at its edge.
local function runeCircle(parent: Instance, base: CFrame, palette: Palette, stage: number)
	disc(parent, base, 0, 0, 7.4, 0.05, 0.03, palette.Accent, "RuneRing").Material = Enum.Material.Neon
	disc(parent, base, 0, 0, 6.9, 0.05, 0.045, rgb(56, 48, 74), "RuneRingInner")
	local stones = 2 + stage * 2
	for index = 1, stones do
		local angle = (index / stones) * math.pi * 2 + 0.4
		local stone = decor(parent, {
			Name = "RuneStone",
			Size = Vector3.new(0.5, 0.7, 0.18),
			Color = palette.Accent,
			Material = Enum.Material.Neon,
		})
		stone.CFrame = base * CFrame.new(math.cos(angle) * 3.55, TOP + 0.35, math.sin(angle) * 3.55) * CFrame.Angles(0, -angle + math.pi / 2, 0)
	end
end

-- Dresses a garden (`gardenId`) at `stage` into `parent`, around the anchor `base`.
function GardenKit.dress(parent: Instance, base: CFrame, gardenId: string, stage: number)
	local palette = PALETTES[gardenId]
	if not palette then
		return
	end
	-- Same layout every rebuild (no flicker between stages): seeded by the theme.
	local seed = 0
	for index = 1, #gardenId do
		seed = seed * 31 + string.byte(gardenId, index)
	end
	-- One stream per layer, so a stage that adds shrubs does not move the tufts or petals.
	path(parent, base, palette, Random.new(seed))
	shrubs(parent, base, palette, stage, Random.new(seed + 1))
	tufts(parent, base, palette, stage, Random.new(seed + 2))
	if gardenId == "Sakura" then
		sakuraPetals(parent, base, palette, stage, Random.new(seed + 3))
	elseif gardenId == "Bamboo" then
		bambooFence(parent, base, palette, stage)
	elseif gardenId == "Withered" then
		witheredWisps(parent, base, palette, stage)
	elseif gardenId == "Stone" then
		stoneRings(parent, base)
	elseif gardenId == "Rune" then
		runeCircle(parent, base, palette, stage)
	end
end

return GardenKit
