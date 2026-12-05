-- The Spirit Resonator monument on each shrine's back terrace (Dec 5, replaces the imported
-- crystal-on-a-tripod prop every base shared). It is drawn from parts in five tiers that follow the
-- owner's Rebirths (BaseDecor.ResonatorTiers); each tier keeps what the one below has and adds a
-- layer:
--   1 Dormant Stone  stepped stone plinth, a roped basalt pillar with paper streamers, a small
--                    violet crystal held in a wooden cradle
--   2 Awakened       bigger crystal, a gold ring turning round it, stone lanterns at the sides
--   3 Consecrated    a vermilion torii in front frames it, two counter-turning rings, ofuda slips
--                    circling the pillar, two shards beside the crystal
--   4 Radiant        a gold lotus seat instead of the cradle, a crystal cluster, a halo of gold rays
--                    turning behind it, gold trim on the plinth
--   5 Celestial      a grand base step, four lanterns, a soft beam of light up into the sky and
--                    twin crystals orbiting high above
-- Unclaimed shrines show tier 1 asleep (dark crystal, no light). Moving pieces carry the "Spinner"
-- tag; the client's MonumentSpin turns them (the server only places them).
-- Palette: glows violet (#BE96F0) or amber/gold; stone, wood and lacquer stay under 60% saturation.

local CollectionService = game:GetService("CollectionService")

local BuildUtil = require(script.Parent.BuildUtil)

local ResonatorMonument = {}

local SLATE = Color3.fromRGB(88, 86, 96)
local SLATE_LIGHT = Color3.fromRGB(112, 110, 120)
local BASALT = Color3.fromRGB(44, 40, 54)
local WOOD = Color3.fromRGB(78, 52, 36)
local STRAW = Color3.fromRGB(190, 168, 116)
local PAPER = Color3.fromRGB(236, 226, 204)
local LACQUER = Color3.fromRGB(150, 66, 54)
local GOLD = Color3.fromRGB(205, 168, 96)
local VIOLET = Color3.fromRGB(190, 150, 240)
local CRYSTAL = Color3.fromRGB(150, 118, 205)
local CRYSTAL_ASLEEP = Color3.fromRGB(70, 64, 86)
local AMBER = Color3.fromRGB(255, 190, 110)

-- Where a CornerWedgePart's apex sits, as signs of its local half-size (checked in Studio, Dec 5).
local CORNER_APEX = Vector3.new(1, 1, -1)

type Ctx = { Model: Model, Anchor: CFrame, Awake: boolean }

local function at(ctx: Ctx, x: number, y: number, z: number): CFrame
	return ctx.Anchor * CFrame.new(x, y, z)
end

local function solid(parent: Instance, props: { [string]: any }): Part
	return BuildUtil.part(parent, props)
end

local function decor(parent: Instance, props: { [string]: any }): Part
	return BuildUtil.decor(BuildUtil.part(parent, props)) :: Part
end

local function spinner(item: Instance, pivot: Vector3, axis: Vector3, speed: number, bob: number?)
	item:SetAttribute("SpinPivot", pivot)
	item:SetAttribute("SpinAxis", axis.Unit)
	item:SetAttribute("SpinSpeed", speed)
	if bob then
		item:SetAttribute("SpinBob", bob)
	end
	CollectionService:AddTag(item, "Spinner")
end

-- A square pyramid of four corner wedges, apex up (or down with `down`), base centered on `base`.
local function pyramid(parent: Instance, base: CFrame, width: number, height: number, down: boolean, props: { [string]: any })
	local flip = if down then CFrame.Angles(math.pi, 0, 0) else CFrame.identity
	local half = width / 2
	for _, dir in { Vector2.new(1, 1), Vector2.new(-1, 1), Vector2.new(-1, -1), Vector2.new(1, -1) } do
		-- Turn the wedge so its apex points at the pyramid's middle (inward and up/down).
		local best, bestScore = CFrame.identity, -math.huge
		for quarter = 0, 3 do
			local turn = flip * CFrame.Angles(0, quarter * math.pi / 2, 0)
			local apex = turn:VectorToWorldSpace(CORNER_APEX)
			local score = -apex.X * dir.X - apex.Z * dir.Y
			if score > bestScore then
				best, bestScore = turn, score
			end
		end
		local center = base * CFrame.new(dir.X * half / 2, (if down then -1 else 1) * height / 2, dir.Y * half / 2)
		local wedge = Instance.new("CornerWedgePart")
		wedge.Anchored = true
		wedge.Size = Vector3.new(half, height, half)
		wedge.CFrame = center * best
		for key, value in props do
			(wedge :: any)[key] = value
		end
		BuildUtil.decor(wedge)
		wedge.Parent = parent
	end
end

-- A crystal: a square prism with a pyramid tip at each end, turned 45 degrees so it reads as a
-- diamond from the front. Returns its model (so it can bob and turn) and its center.
local function crystal(ctx: Ctx, parent: Instance, center: CFrame, width: number, height: number): Model
	local model = Instance.new("Model")
	model.Name = "Crystal"
	local turned = center * CFrame.Angles(0, math.rad(45), 0)
	local prism = height * 0.55
	local tip = (height - prism) / 2
	local look = {
		Material = Enum.Material.Glass,
		Color = if ctx.Awake then CRYSTAL else CRYSTAL_ASLEEP,
		Transparency = if ctx.Awake then 0.25 else 0.1,
		Reflectance = 0.1,
	}
	local body = decor(model, {
		Name = "Body",
		Size = Vector3.new(width, prism, width),
		CFrame = turned,
		Material = look.Material,
		Color = look.Color,
		Transparency = look.Transparency,
		Reflectance = look.Reflectance,
	})
	pyramid(model, turned * CFrame.new(0, prism / 2, 0), width, tip, false, look)
	pyramid(model, turned * CFrame.new(0, -prism / 2, 0), width, tip, true, look)
	if ctx.Awake then
		-- A glowing core seen through the glass.
		decor(model, {
			Name = "Core",
			Size = Vector3.new(width * 0.4, height * 0.62, width * 0.4),
			CFrame = turned,
			Material = Enum.Material.Neon,
			Color = VIOLET,
			Transparency = 0.15,
		})
	end
	model.PrimaryPart = body
	model.Parent = parent
	return model
end

-- A ring of `count` short segments around `center` in the plane whose normal is the center's Y.
local function ring(parent: Instance, center: CFrame, radius: number, thickness: number, color: Color3, material: Enum.Material, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local count = math.max(16, math.floor(radius * 12))
	local length = 2 * math.pi * radius / count + 0.04
	for index = 1, count do
		local angle = (index - 0.5) / count * math.pi * 2
		decor(model, {
			Name = "Segment",
			Size = Vector3.new(length, thickness, thickness),
			CFrame = center * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, radius),
			Color = color,
			Material = material,
		})
	end
	model.Parent = parent
	return model
end

-- A thin gold border round the top edge of a square step `width` wide whose top is at `y`.
local function trim(ctx: Ctx, width: number, y: number)
	for side = 0, 3 do
		decor(ctx.Model, {
			Name = "Trim",
			Size = Vector3.new(width + 0.1, 0.14, 0.18),
			CFrame = at(ctx, 0, y, 0) * CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 0, width / 2 - 0.04),
			Color = GOLD,
			Material = Enum.Material.Metal,
		})
	end
end

local function lantern(ctx: Ctx, x: number, y: number, z: number)
	local model = Instance.new("Model")
	model.Name = "Lantern"
	solid(model, { Name = "Foot", Size = Vector3.new(0.9, 0.3, 0.9), CFrame = at(ctx, x, y + 0.15, z), Color = SLATE_LIGHT, Material = Enum.Material.Slate })
	solid(model, { Name = "Post", Size = Vector3.new(0.4, 1.2, 0.4), CFrame = at(ctx, x, y + 0.9, z), Color = SLATE_LIGHT, Material = Enum.Material.Slate })
	solid(model, { Name = "Box", Size = Vector3.new(0.85, 0.75, 0.85), CFrame = at(ctx, x, y + 1.875, z), Color = SLATE, Material = Enum.Material.Slate })
	local fire = decor(model, {
		Name = "Fire",
		Size = Vector3.new(0.88, 0.4, 0.5),
		CFrame = at(ctx, x, y + 1.9, z),
		Color = if ctx.Awake then AMBER else BASALT,
		Material = if ctx.Awake then Enum.Material.Neon else Enum.Material.Slate,
		Transparency = if ctx.Awake then 0.2 else 0,
	})
	decor(model, { Name = "Fire2", Size = Vector3.new(0.5, 0.4, 0.88), CFrame = fire.CFrame, Color = fire.Color, Material = fire.Material, Transparency = fire.Transparency })
	solid(model, { Name = "Roof", Size = Vector3.new(1.3, 0.22, 1.3), CFrame = at(ctx, x, y + 2.36, z), Color = SLATE_LIGHT, Material = Enum.Material.Slate })
	decor(model, { Name = "Cap", Size = Vector3.new(0.6, 0.25, 0.6), CFrame = at(ctx, x, y + 2.58, z), Color = SLATE_LIGHT, Material = Enum.Material.Slate })
	decor(model, { Name = "Knob", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.3, CFrame = at(ctx, x, y + 2.8, z), Color = SLATE_LIGHT, Material = Enum.Material.Slate })
	if ctx.Awake then
		BuildUtil.light(fire, AMBER, 9, 1.1)
	end
	model.Parent = ctx.Model
end

-- A paper slip with a red band, `width` x `height`, hanging (or flying) at `cframe`.
local function ofuda(parent: Instance, cframe: CFrame, width: number, height: number)
	decor(parent, { Name = "Ofuda", Size = Vector3.new(width, height, 0.05), CFrame = cframe, Color = PAPER, Material = Enum.Material.SmoothPlastic })
	decor(parent, {
		Name = "Band",
		Size = Vector3.new(width * 0.7, height * 0.12, 0.06),
		CFrame = cframe * CFrame.new(0, height * 0.3, 0),
		Color = LACQUER,
		Material = Enum.Material.SmoothPlastic,
	})
	decor(parent, {
		Name = "Ink",
		Size = Vector3.new(width * 0.12, height * 0.45, 0.06),
		CFrame = cframe * CFrame.new(0, -height * 0.08, 0),
		Color = Color3.fromRGB(48, 32, 28),
		Material = Enum.Material.SmoothPlastic,
	})
end

-- A shide (zigzag paper streamer) hanging from the rope at `cframe`.
local function shide(parent: Instance, cframe: CFrame)
	for step = 0, 3 do
		decor(parent, {
			Name = "Shide",
			Size = Vector3.new(0.32, 0.26, 0.04),
			CFrame = cframe * CFrame.new((if step % 2 == 0 then 0.08 else -0.08), -0.13 - step * 0.24, 0),
			Color = PAPER,
			Material = Enum.Material.SmoothPlastic,
		})
	end
end

local function torii(ctx: Ctx, base: number, z: number)
	local model = Instance.new("Model")
	model.Name = "Torii"
	-- Tall enough that the nuki and plaque pass over even the tier 5 crystal.
	local height = 12
	for _, side in { -1, 1 } do
		BuildUtil.cylinder(model, at(ctx, side * 2.1, base + height / 2, z), height, 0.5, {
			Name = "Pillar",
			Color = LACQUER,
			Material = Enum.Material.Wood,
		})
		BuildUtil.cylinder(model, at(ctx, side * 2.1, base + 0.3, z), 0.6, 0.7, {
			Name = "Foot",
			Color = BASALT,
			Material = Enum.Material.Slate,
		})
	end
	decor(model, { Name = "Nuki", Size = Vector3.new(5.6, 0.32, 0.36), CFrame = at(ctx, 0, base + height - 1.4, z), Color = LACQUER, Material = Enum.Material.Wood })
	decor(model, { Name = "Shimaki", Size = Vector3.new(6.2, 0.3, 0.55), CFrame = at(ctx, 0, base + height + 0.15, z), Color = LACQUER, Material = Enum.Material.Wood })
	decor(model, { Name = "Kasagi", Size = Vector3.new(7, 0.42, 0.75), CFrame = at(ctx, 0, base + height + 0.5, z), Color = BASALT, Material = Enum.Material.Wood })
	-- The kasagi's tips turn up a little.
	for _, side in { -1, 1 } do
		decor(model, {
			Name = "Tip",
			Size = Vector3.new(0.8, 0.3, 0.75),
			CFrame = at(ctx, side * 3.6, base + height + 0.62, z) * CFrame.Angles(0, 0, math.rad(side * 12)),
			Color = BASALT,
			Material = Enum.Material.Wood,
		})
	end
	local plaque = decor(model, { Name = "Gakuzuka", Size = Vector3.new(0.7, 1.05, 0.14), CFrame = at(ctx, 0, base + height - 0.62, z - 0.05), Color = BASALT, Material = Enum.Material.Wood })
	decor(model, { Name = "PlaqueGold", Size = Vector3.new(0.5, 0.82, 0.04), CFrame = plaque.CFrame * CFrame.new(0, 0, -0.08), Color = GOLD, Material = Enum.Material.Metal })
	model.Parent = ctx.Model
end

-- Builds the monument for `tier` (1..5) with its base centered on `anchor` (the terrace top; the
-- anchor's look vector is the side facing the shrine's entrance). Replaces any earlier one in
-- `parent`.
function ResonatorMonument.Build(parent: Instance, anchor: CFrame, tier: number, awake: boolean): Model
	local old = parent:FindFirstChild("SpiritResonator")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "SpiritResonator"
	model:SetAttribute("Anchor", anchor)
	model:SetAttribute("Tier", tier)
	model:SetAttribute("Awake", awake)
	local ctx: Ctx = { Model = model, Anchor = anchor, Awake = awake }

	-- Plinth (tier 5 stands it on one more, wider step).
	local y = 0
	if tier >= 5 then
		solid(model, { Name = "GrandStep", Size = Vector3.new(8.8, 0.6, 8.8), CFrame = at(ctx, 0, 0.3, 0), Color = SLATE, Material = Enum.Material.Slate })
		trim(ctx, 8.8, 0.6)
		y = 0.6
	end
	solid(model, { Name = "Step1", Size = Vector3.new(7, 0.8, 7), CFrame = at(ctx, 0, y + 0.4, 0), Color = SLATE_LIGHT, Material = Enum.Material.Slate })
	solid(model, { Name = "Step2", Size = Vector3.new(5.2, 0.8, 5.2), CFrame = at(ctx, 0, y + 1.2, 0), Color = SLATE, Material = Enum.Material.Slate })
	if tier >= 4 then
		trim(ctx, 5.2, y + 1.6)
	end
	local top = y + 1.6

	-- Pillar with its straw rope.
	BuildUtil.cylinder(model, at(ctx, 0, top + 2, 0), 4, 2.2, { Name = "Column", Color = BASALT, Material = Enum.Material.Basalt })
	BuildUtil.decor(BuildUtil.cylinder(model, at(ctx, 0, top + 3.1, 0), 0.4, 2.55, { Name = "Rope", Color = STRAW, Material = Enum.Material.Fabric }))
	local rope = at(ctx, 0, top + 2.9, 0)
	if tier >= 2 then
		for quarter = 0, 3 do
			ofuda(model, rope * CFrame.Angles(0, quarter * math.pi / 2, 0) * CFrame.new(0, -0.5, -1.3), 0.42, 0.9)
		end
	else
		for quarter = 0, 2 do
			shide(model, rope * CFrame.Angles(0, quarter * math.pi * 2 / 3, 0) * CFrame.new(0, 0, -1.29))
		end
	end
	BuildUtil.cylinder(model, at(ctx, 0, top + 4.15, 0), 0.3, 2.7, { Name = "Cap", Color = if tier >= 4 then GOLD else WOOD, Material = if tier >= 4 then Enum.Material.Metal else Enum.Material.Wood })
	local seat = top + 4.3

	-- Cradle (tiers 1-3) or gold lotus (4+).
	if tier >= 4 then
		for petal = 0, 7 do
			local angle = petal / 8 * math.pi * 2
			local wedge = BuildUtil.wedge(model, {
				Name = "Petal",
				Size = Vector3.new(0.7, 1, 0.8),
				CFrame = at(ctx, 0, seat + 0.45, 0) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 0.95) * CFrame.Angles(math.rad(-18), math.pi, 0),
				Color = GOLD,
				Material = Enum.Material.Metal,
			})
			BuildUtil.decor(wedge)
		end
	else
		for post = 0, 3 do
			local angle = post / 4 * math.pi * 2 + math.pi / 4
			decor(model, {
				Name = "CradlePost",
				Size = Vector3.new(0.22, 1.7, 0.22),
				CFrame = at(ctx, 0, seat + 0.8, 0) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 0.85) * CFrame.Angles(math.rad(-10), 0, 0),
				Color = WOOD,
				Material = Enum.Material.Wood,
			})
		end
	end

	-- The crystal (and its shards from tier 3).
	local size = ({ { 1.3, 2.6 }, { 1.6, 3.4 }, { 1.7, 3.8 }, { 1.9, 4.2 }, { 2.1, 4.8 } })[math.clamp(tier, 1, 5)]
	local crystalY = seat + 0.3 + size[2] / 2
	local main = crystal(ctx, model, at(ctx, 0, crystalY, 0), size[1], size[2])
	local center = at(ctx, 0, crystalY, 0).Position
	local up = anchor.UpVector
	spinner(main, center, up, if awake then 0.35 else 0, if awake then 0.18 else nil)
	if tier >= 3 then
		for _, side in { -1, 1 } do
			local shard = crystal(ctx, model, at(ctx, side * (size[1] * 0.72 + 0.1), seat + 0.9, 0.3) * CFrame.Angles(0, 0, math.rad(-side * 20)), size[1] * 0.34, size[2] * 0.34)
			shard.Name = "Shard"
		end
	end
	if awake then
		local glow = decor(model, { Name = "GlowAnchor", Size = Vector3.one * 0.2, CFrame = at(ctx, 0, crystalY, 0), Transparency = 1 })
		BuildUtil.light(glow, VIOLET, 10 + tier * 2, 0.8 + tier * 0.25)
		if tier >= 2 then
			BuildUtil.sparkles(glow, VIOLET, 2 + tier)
		end
	end

	-- Rings turning round the crystal.
	if tier >= 2 then
		local first = ring(model, at(ctx, 0, crystalY, 0) * CFrame.Angles(math.rad(20), 0, math.rad(8)), math.min(size[2] * 0.6, 2.3), 0.14, GOLD, Enum.Material.Metal, "Ring")
		spinner(first, center, up, if awake then 0.5 else 0)
	end
	if tier >= 3 then
		local second = ring(model, at(ctx, 0, crystalY, 0) * CFrame.Angles(math.rad(-24), 0, math.rad(-10)), math.min(size[2] * 0.72, 2.8), 0.1, GOLD, Enum.Material.Metal, "Ring2")
		spinner(second, center, up, if awake then -0.32 else 0)
		-- Ofuda slips circling the pillar under the cradle.
		local slips = Instance.new("Model")
		slips.Name = "OrbitingOfuda"
		local count = if tier >= 5 then 6 else 4
		for index = 1, count do
			local angle = (index - 1) / count * math.pi * 2
			ofuda(slips, at(ctx, 0, top + 3.6 + (index % 2) * 0.25, 0) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -1.85) * CFrame.Angles(0, math.pi / 2, math.rad(8)), 0.36, 0.8)
		end
		slips.Parent = model
		spinner(slips, at(ctx, 0, top + 3.6, 0).Position, up, if awake then 0.6 else 0)
		torii(ctx, y + 0.8, -3.1)
	end

	-- Halo of gold rays behind the crystal.
	if tier >= 4 then
		local halo = Instance.new("Model")
		halo.Name = "Halo"
		-- Far enough back that the widest ring (2.8) never cuts through it.
		local haloCenter = at(ctx, 0, crystalY + 0.3, 3)
		ring(halo, haloCenter * CFrame.Angles(math.pi / 2, 0, 0), 2.2, 0.12, GOLD, Enum.Material.Metal, "HaloRing")
		for ray = 0, 15 do
			local angle = ray / 16 * math.pi * 2
			local long = if ray % 2 == 0 then 1.3 else 0.8
			decor(halo, {
				Name = "Ray",
				Size = Vector3.new(0.14, long, 0.08),
				CFrame = haloCenter * CFrame.Angles(0, 0, angle) * CFrame.new(0, 2.25 + long / 2, 0),
				Color = GOLD,
				Material = Enum.Material.Metal,
			})
		end
		halo.Parent = model
		spinner(halo, haloCenter.Position, anchor.LookVector, if awake then 0.12 else 0)
	end

	-- Lanterns on the lower step: a pair at the sides from tier 2 (the torii takes the front), a
	-- back pair at tier 5.
	if tier >= 2 then
		for _, side in { -1, 1 } do
			lantern(ctx, side * 3.03, y + 0.8, -1.2)
			if tier >= 5 then
				lantern(ctx, side * 3.03, y + 0.8, 2.4)
			end
		end
	end

	-- Tier 5: a beam into the sky and twin crystals orbiting high above.
	if tier >= 5 then
		local topOfCrystal = crystalY + size[2] / 2
		if awake then
			for _, layer in { { 0.22, 0.7 }, { 0.8, 0.93 } } do
				BuildUtil.decor(BuildUtil.cylinder(model, at(ctx, 0, topOfCrystal + 20, 0), 40, layer[1], {
					Name = "Beam",
					Color = VIOLET,
					Material = Enum.Material.Neon,
					Transparency = layer[2],
				}))
			end
		end
		local twins = Instance.new("Model")
		twins.Name = "TwinCrystals"
		for _, side in { -1, 1 } do
			crystal(ctx, twins, at(ctx, side * 2.4, topOfCrystal + 4.2, 0), 0.75, 1.5)
		end
		twins.Parent = model
		spinner(twins, at(ctx, 0, topOfCrystal + 4.2, 0).Position, up, if awake then 0.4 else 0)
	end

	model.Parent = parent
	return model
end

return ResonatorMonument
