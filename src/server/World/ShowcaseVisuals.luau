-- Server-side look of the active Showcase on a plot's podium, so visitors see it too.
-- Every Showcase has its own set piece (binding circle, cursed throne, guardian statue, sacred
-- tree, village bell, star orrery) and its own premade effects from the VFX pack.
--   Level 1: the bare set piece.   Level 2: + segment aura ring and light (and the orrery).
--   Level 3: + three seal slips and the main premade effect.   Level 4: seven slips and a second
--   effect layer. Effects only arrive near the top so every level up shows a clear step.
-- Effects are only anchors here ("ShowcaseVfx" attribute = an Aura_* template); each client
-- builds them near the podium (ShowcaseLOD). Unlocked accessories are added on top (cosmetic
-- only). Podium local -Z faces the hub.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ShowcaseConfig = require(ReplicatedStorage.Shared.ShowcaseConfig)
local MapPropConfig = require(ReplicatedStorage.Shared.MapPropConfig)
local BuildUtil = require(script.Parent.BuildUtil)
local MapProps = require(script.Parent.MapProps)

local ShowcaseVisuals = {}

export type View = {
	Id: string,
	Level: number,
	Accessories: { string },
}

-- Height of the dais top above the plot Base part's centre (see PlotBuilder: FLOOR_TOP 1.2,
-- dais 1.2 tall plus its 0.2 rim cap, Base centre at 0.5).
local DAIS_TOP = 1.2 + 1.4 - 0.5

-- Glow colour per Showcase (art style pass 2026-12-04, docs/ART_STYLE.md): only the two glow
-- families are allowed, pale spirit violet and warm gold / lantern amber (no cyan, mint, magenta or
-- hot red). Each Showcase's own look comes from its set piece and matte colours. The premade pack
-- effects are pulled toward this colour too (VfxTint, applied by the client's ShowcaseLOD).
local ACCENT = {
	Stance = Color3.fromRGB(205, 188, 245),
	Throne = Color3.fromRGB(190, 150, 240),
	Guardian = Color3.fromRGB(235, 193, 123),
	Grove = Color3.fromRGB(255, 214, 161),
	Bell = Color3.fromRGB(240, 182, 112),
	Star = Color3.fromRGB(175, 150, 240),
}
-- How far the pack effects move toward the accent (they come magenta, red, green and orange).
local VFX_TINT_STRENGTH = 0.85

local POSE_TEXT = {
	Stance = "Meditate",
	Throne = "Sit on the throne",
	Guardian = "Pray",
	Grove = "Commune",
	Bell = "Keep the watch",
	Star = "Call the stars",
}

-- Premade effects per Showcase (Aura_* templates in ReplicatedStorage.VFX.Auras): template,
-- {x, y, z} on the dais, scale, and the level the layer appears at.
type Vfx = { Template: string, At: { number }, Scale: number, Level: number, BeamsOnly: boolean? }
local VFX: { [string]: { Vfx } } = {
	-- Binding Circle keeps only the pack effect's fiery beams (BeamsOnly drops its flat circles).
	SimpleStance = {
		{ Template = "Aura_P017", At = { 0, 1, 0 }, Scale = 1.6, Level = 3, BeamsOnly = true },
	},
	CrimsonThrone = {
		{ Template = "Aura_P067", At = { 0, 3.5, 1.5 }, Scale = 1.5, Level = 3 },
		{ Template = "Aura_P027", At = { 0, 0.5, 2.5 }, Scale = 1.4, Level = 4 },
	},
	GoldenGuardian = {
		{ Template = "Aura_P072", At = { 0, 4, 5.4 }, Scale = 1.2, Level = 3 },
		{ Template = "Aura_P142", At = { 0, 9, 6 }, Scale = 1.2, Level = 4 },
	},
	ForestGrove = {
		{ Template = "Aura_P064", At = { 0, 3, 4 }, Scale = 2, Level = 3 },
		{ Template = "Aura_P088", At = { 0, 4, 5.5 }, Scale = 2.2, Level = 4 },
	},
	-- One warm bronze theme: the lit bell, and at the top level a gold ring pulsing like its toll.
	BellWatch = {
		{ Template = "Aura_P052", At = { 0, 6.2, 4 }, Scale = 2, Level = 4 },
	},
	StarCircle = {
		{ Template = "Aura_P071", At = { 0, 4, 0 }, Scale = 1, Level = 3 },
		{ Template = "Aura_P093", At = { 0, 9, 4 }, Scale = 0.9, Level = 4 },
	},
}

-- Sealing chamber materials (match PlotBuilder).
local BASALT = Color3.fromRGB(66, 60, 76)
local PAPER = Color3.fromRGB(228, 216, 184)
local ROPE = Color3.fromRGB(176, 146, 98)

type At = (x: number, y: number, z: number) -> CFrame

local function neon(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, transparency: number?)
	return BuildUtil.decor(BuildUtil.part(parent, {
		Name = name,
		Size = size,
		CFrame = cframe,
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = transparency or 0,
	}))
end

local function stone(parent: Instance, name: string, size: Vector3, cframe: CFrame)
	return BuildUtil.part(parent, {
		Name = name,
		Size = size,
		CFrame = cframe,
		Material = Enum.Material.Slate,
		Color = BASALT,
	})
end

-- A ring of short glowing segments lying flat at height `y` (a flat neon disc reads as plastic).
local function segmentRing(
	parent: Instance,
	at: At,
	name: string,
	radius: number,
	count: number,
	width: number,
	y: number,
	color: Color3,
	transparency: number
)
	local length = 2 * math.pi * radius / count - 0.08
	for i = 1, count do
		local angle = (i - 0.5) / count * math.pi * 2
		neon(
			parent,
			name,
			Vector3.new(length, 0.08, width),
			at(math.cos(angle) * radius, y, math.sin(angle) * radius) * CFrame.Angles(0, -angle + math.pi / 2, 0),
			color,
			transparency
		)
	end
end

-- A paper seal whose ink glows in `ink` (SurfaceGui ignores lighting), on both faces.
local function ofuda(parent: Instance, name: string, size: Vector3, cframe: CFrame, ink: Color3)
	local paper = BuildUtil.decor(BuildUtil.part(parent, {
		Name = name,
		Size = size,
		CFrame = cframe,
		Material = Enum.Material.Fabric,
		Color = PAPER,
	}))
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local label = BuildUtil.surfaceText(paper, face, "封", ink)
		label.Font = Enum.Font.Arial
	end
	return paper
end

-- A small ofuda slip like the intro's seals (Dec 5, option C of research_shots/autorun_dec4/
-- showcase_seals): cream paper, red border and header band, violet 封.
local SLIP_PAPER = Color3.fromRGB(236, 225, 198)
local SLIP_RED = Color3.fromRGB(176, 48, 46)
local SLIP_INK = Color3.fromRGB(128, 82, 196)
local function slip(parent: Instance, name: string, size: Vector3, cframe: CFrame)
	local paper = BuildUtil.decor(BuildUtil.part(parent, {
		Name = name,
		Size = size,
		CFrame = cframe,
		Material = Enum.Material.SmoothPlastic,
		Color = SLIP_PAPER,
	}))
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		-- Half lit: fully unlit cream glared against the night; fully lit took the base's orange.
		gui.LightInfluence = 0.45
		-- Pixels per stud, not the fixed 800x600 canvas, which squashed the 封 on a narrow slip.
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 100
		local sheet = Instance.new("Frame")
		sheet.Size = UDim2.fromScale(1, 1)
		sheet.BackgroundColor3 = SLIP_PAPER
		sheet.BorderSizePixel = 0
		sheet.Parent = gui
		local border = Instance.new("UIStroke")
		border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		border.Color = SLIP_RED
		border.Thickness = 6
		border.Parent = sheet
		local band = Instance.new("Frame")
		band.Position = UDim2.fromScale(0, 0.1)
		band.Size = UDim2.fromScale(1, 0.06)
		band.BackgroundColor3 = SLIP_RED
		band.BorderSizePixel = 0
		band.Parent = sheet
		local ink = Instance.new("TextLabel")
		ink.BackgroundTransparency = 1
		ink.Position = UDim2.fromScale(0.12, 0.26)
		ink.Size = UDim2.fromScale(0.76, 0.56)
		ink.Text = "封"
		ink.TextScaled = true
		ink.TextColor3 = SLIP_INK
		ink.Font = Enum.Font.GothamBlack
		ink.Parent = sheet
		gui.Parent = paper
	end
	return paper
end

-- The pose seat. Only the pose prompt seats anyone (enabled just for that); visitors can't sit by
-- touch. `color` nil = an invisible seat inside a model's own seat.
local function poseSeat(model: Model, name: string, size: Vector3, cframe: CFrame, color: Color3?): Seat
	local seat = Instance.new("Seat")
	seat.Name = name
	seat.Anchored = true
	seat.Disabled = true
	seat.Size = size
	seat.CFrame = cframe
	seat.Material = Enum.Material.Fabric
	seat.Color = color or Color3.new(0, 0, 0)
	seat.Transparency = if color then 0 else 1
	seat.CastShadow = color ~= nil
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if not seat.Occupant then
			seat.Disabled = true
		end
	end)
	seat.Parent = model
	return seat
end

-- Where the Tripo set pieces (MapPropConfig "Showcase*", Dec 4) sit, measured in Studio.
local THRONE_Z = 2
local THRONE_SEAT_Y = 2.5
local LION_Z = 5.6
local BELL_BOTTOM = 4
local POST_TOP = MapPropConfig.Props.ShowcaseWardPost.Size[2]

-- Binding circle: a glowing sigil on the dais ringed by four sealed stone posts.
local function buildStance(model: Model, at: At, accent: Color3)
	segmentRing(model, at, "Circle", 4.2, 24, 0.35, 0.06, accent, 0.5)
	segmentRing(model, at, "CircleInner", 3.3, 18, 0.15, 0.06, accent, 0.72)
	local center = at(0, 2.1, 0).Position
	local carved = MapProps.has("ShowcaseWardPost")
	for index = 0, 3 do
		local angle = math.rad(45 + 90 * index)
		local x, z = math.cos(angle) * 5.8, math.sin(angle) * 5.8
		local post = at(x, 2.1, z).Position
		local inward = (center - post).Unit
		if carved then
			-- One carved panel faces the circle: imports face -Z, so turn -Z toward the centre in the
			-- podium's own frame.
			MapProps.build(model, "ShowcaseWardPost", at(x, 0, z) * CFrame.Angles(0, math.atan2(x, z), 0))
			neon(model, "PostTip", Vector3.new(0.4, 0.4, 0.4), at(x, POST_TOP + 0.12, z) * CFrame.Angles(0, math.rad(45), math.rad(45)), accent)
			ofuda(model, "PostSeal", Vector3.new(0.6, 1.2, 0.05), CFrame.lookAt(post + inward * 0.62, center), accent)
		else
			stone(model, "Post", Vector3.new(1.1, 3.4, 1.1), at(x, 1.7, z))
			stone(model, "PostCap", Vector3.new(1.5, 0.35, 1.5), at(x, 3.55, z))
			neon(model, "PostTip", Vector3.new(0.5, 0.5, 0.5), at(x, 4.05, z) * CFrame.Angles(0, math.rad(45), math.rad(45)), accent)
			-- Seal on the post's inner face, looking at the circle.
			ofuda(model, "PostSeal", Vector3.new(0.7, 1.5, 0.05), CFrame.lookAt(post + inward * 0.58, center), accent)
		end
	end
end

-- Cursed throne: the lacquer throne model with an invisible pose seat in its cushion; without the
-- model, dark stone, a crimson seat, thin glowing inlays, horns and a sacred rope.
local function buildThrone(model: Model, at: At, accent: Color3)
	if MapProps.has("ShowcaseThrone") then
		MapProps.build(model, "ShowcaseThrone", at(0, 0, THRONE_Z))
		poseSeat(model, "ThroneSeat", Vector3.new(3, 0.4, 2.6), at(0, THRONE_SEAT_Y - 0.2, THRONE_Z - 0.4))
		return
	end
	stone(model, "ThroneBase", Vector3.new(4.8, 1.4, 4.4), at(0, 0.7, 1.5))
	poseSeat(model, "ThroneSeat", Vector3.new(4, 0.6, 3.8), at(0, 1.7, 1.4), Color3.fromRGB(120, 44, 44))
	stone(model, "Backrest", Vector3.new(4.8, 6.5, 0.9), at(0, 4.6, 3.6))
	for _, side in { -1, 1 } do
		stone(model, "Armrest", Vector3.new(0.8, 1.2, 4), at(side * 2.4, 2.6, 1.6))
		neon(model, "Inlay", Vector3.new(0.14, 5, 0.1), at(side * 1.6, 4.6, 3.12), accent, 0.1)
		local horn = at(side * 2.1, 8.3, 3.6) * CFrame.Angles(0, 0, math.rad(-side * 28))
		stone(model, "Horn", Vector3.new(0.6, 2.4, 0.6), horn)
		neon(model, "HornTip", Vector3.new(0.45, 0.45, 0.45), horn * CFrame.new(0, 1.35, 0), accent)
	end
	neon(model, "Sigil", Vector3.new(1.1, 1.1, 0.1), at(0, 6.6, 3.12) * CFrame.Angles(0, 0, math.rad(45)), accent, 0.05)
	-- Horizontal rope across the backrest (BuildUtil.cylinder stands cylinders up; turn it back).
	BuildUtil.decor(BuildUtil.cylinder(model, at(0, 7.5, 3.0) * CFrame.Angles(0, 0, math.rad(-90)), 5.4, 0.5, {
		Name = "Shimenawa",
		Material = Enum.Material.Fabric,
		Color = ROPE,
	}))
	for index = -1, 1 do
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "Shide",
			Size = Vector3.new(0.4, 1.2, 0.04),
			CFrame = at(index * 1.6, 6.75, 2.95),
			Material = Enum.Material.Fabric,
			Color = PAPER,
		}))
	end
end

-- Golden guardian: the gold lion-dog statue on its own pedestal (without the model, the Jizo statue
-- scaled up on a plinth), with a glowing halo behind its head.
local function buildGuardian(model: Model, at: At, accent: Color3)
	local haloY, haloZ, radius
	if MapProps.has("ShowcaseLion") then
		MapProps.build(model, "ShowcaseLion", at(0, 0, LION_Z))
		local _, height, depth = MapPropConfig.size("ShowcaseLion")
		-- Wider than the mane, so the ring shows around the head and not as two glints.
		haloY, haloZ, radius = height * 0.78, LION_Z + depth / 2 + 0.3, 2.6
	else
		local plinthTop = 1.2
		stone(model, "GuardianPlinth", Vector3.new(3.8, plinthTop, 3.4), at(0, plinthTop / 2, 5.4))
		neon(model, "PlinthTrim", Vector3.new(3.9, 0.12, 3.5), at(0, plinthTop - 0.1, 5.4), accent, 0.2)
		local scale = 2
		MapProps.build(model, "JizoStatue", at(0, plinthTop, 5.4), scale)
		local _, height = MapPropConfig.size("JizoStatue")
		haloY, haloZ, radius = plinthTop + height * scale * 0.8, 6.7, 1.9
	end
	local count = 20
	for i = 1, count do
		local angle = (i - 0.5) / count * math.pi * 2
		neon(
			model,
			"Halo",
			Vector3.new(2 * math.pi * radius / count - 0.06, 0.18, 0.12),
			at(math.cos(angle) * radius, haloY + math.sin(angle) * radius, haloZ) * CFrame.Angles(0, 0, angle + math.pi / 2),
			accent,
			0.1
		)
	end
end

-- Sacred tree: an ancient tree behind the dais, its trunk bound with a rope and paper streamers,
-- spirit lanterns hanging from it and mossy stones around the roots.
local function buildGrove(model: Model, at: At, accent: Color3)
	-- The tree model is smaller than the old one: a tighter rope and lanterns hung under its canopy.
	local carved = MapProps.has("ShowcaseTree")
	local rope, shide, spots
	if carved then
		MapProps.build(model, "ShowcaseTree", at(0, 0, 5.5))
		rope, shide = { X = 0.3, Y = 3, Z = 5.4, D = 3.5 }, { X = 0.3, Count = 1, Gap = 0.7, Z = 3.6 }
		spots = { { -4.5, 5.2, 4 }, { 4.2, 5.4, 4.5 }, { -2, 5.8, 3.5 }, { 2, 5, 3 } }
	else
		MapProps.build(model, "AncientTree", at(0, 0, 5.5), 0.32)
		rope, shide = { X = 0, Y = 3.2, Z = 5.5, D = 4.4 }, { X = 0, Count = 2, Gap = 0.8, Z = 3.3 }
		spots = { { -4.5, 7.5, 3 }, { 4, 8.5, 4 }, { -1.5, 9.5, 2.5 }, { 2.5, 6.5, 2 } }
	end
	BuildUtil.decor(BuildUtil.cylinder(model, at(rope.X, rope.Y, rope.Z), if carved then 0.5 else 0.7, rope.D, {
		Name = "TreeRope",
		Material = Enum.Material.Fabric,
		Color = ROPE,
	}))
	for index = -shide.Count, shide.Count do
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "Shide",
			Size = Vector3.new(0.4, 1.3, 0.04),
			CFrame = at(shide.X + index * shide.Gap, rope.Y - 0.9, shide.Z),
			Material = Enum.Material.Fabric,
			Color = PAPER,
		}))
	end
	for index, spot in spots do
		local lantern = neon(model, "SpiritLantern", Vector3.new(0.7, 0.9, 0.7), at(spot[1], spot[2], spot[3]), accent, 0.15)
		if index == 1 then
			local light = BuildUtil.light(lantern, accent, 16, 1.2)
			light.Name = "ShowcaseLight"
		end
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "LanternCord",
			Size = Vector3.new(0.06, 1.4, 0.06),
			CFrame = at(spot[1], spot[2] + 1.15, spot[3]),
			Material = Enum.Material.Fabric,
			Color = ROPE,
		}))
	end
	for _, spot in { { -5.5, 4.5 }, { 5, 5.5 }, { -3, 7 } } do
		BuildUtil.part(model, {
			Name = "MossStone",
			Size = Vector3.new(1.8, 1, 1.5),
			CFrame = at(spot[1], 0.5, spot[2]) * CFrame.Angles(0, math.rad(spot[1] * 20), 0),
			Material = Enum.Material.Grass,
			Color = Color3.fromRGB(48, 70, 52),
		})
	end
end

-- Temple bell watch: a dark timber bell house (shoro) with a hanging bronze bell and its striker
-- log on ropes, a cushion before it to sit on, and two stone lanterns at the front.
local function buildBell(model: Model, at: At, accent: Color3)
	local timber = Color3.fromRGB(46, 30, 26)
	local bronze = Color3.fromRGB(122, 86, 44)
	local z = 4
	for _, x in { -3.4, 3.4 } do
		for _, dz in { -1.6, 1.6 } do
			BuildUtil.part(model, {
				Name = "BellPost",
				Size = Vector3.new(0.6, 9, 0.6),
				CFrame = at(x, 4.5, z + dz),
				Material = Enum.Material.Wood,
				Color = timber,
			})
		end
		BuildUtil.part(model, {
			Name = "BellSill",
			Size = Vector3.new(0.7, 0.5, 4),
			CFrame = at(x, 8.6, z),
			Material = Enum.Material.Wood,
			Color = timber,
		})
	end
	BuildUtil.part(model, {
		Name = "BellBeam",
		Size = Vector3.new(8, 0.6, 0.7),
		CFrame = at(0, 8.9, z),
		Material = Enum.Material.Wood,
		Color = timber,
	})
	for _, side in { -1, 1 } do
		BuildUtil.wedge(model, {
			Name = "BellRoof",
			Size = Vector3.new(9.4, 1.6, 3),
			CFrame = at(0, 10, z + side * 1.5) * CFrame.Angles(0, if side < 0 then 0 else math.pi, 0),
			Material = Enum.Material.Slate,
			Color = Color3.fromRGB(34, 32, 40),
		})
	end
	-- The bell: the bronze bell model (without it, a body with a flared lip and a crown loop) with a
	-- glowing striking boss. With the model the boss is only a light: the model has its own lotus.
	if MapProps.has("ShowcaseBell") then
		MapProps.build(model, "ShowcaseBell", at(0, BELL_BOTTOM, z))
		local anchor = BuildUtil.decor(BuildUtil.part(model, {
			Name = "BellBoss",
			Size = Vector3.one * 0.2,
			CFrame = at(0, BELL_BOTTOM + 1.2, z - 2.2),
			Transparency = 1,
		}))
		BuildUtil.light(anchor, accent, 16, 1.4).Name = "ShowcaseLight"
	else
		BuildUtil.part(model, {
			Name = "BellLoop",
			Size = Vector3.new(0.8, 0.8, 0.3),
			CFrame = at(0, 8.3, z),
			Material = Enum.Material.Metal,
			Color = bronze,
		})
		BuildUtil.cylinder(model, at(0, 6.5, z), 3, 2.8, {
			Name = "BellBody",
			Material = Enum.Material.Metal,
			Color = bronze,
		})
		BuildUtil.cylinder(model, at(0, 5.05, z), 0.3, 3.2, {
			Name = "BellLip",
			Material = Enum.Material.Metal,
			Color = bronze,
		})
		BuildUtil.cylinder(model, at(0, 8.05, z), 0.3, 2.2, {
			Name = "BellCrown",
			Material = Enum.Material.Metal,
			Color = bronze,
		})
		local boss = neon(model, "BellBoss", Vector3.new(0.7, 0.7, 0.2), at(0, 6, z - 1.45), accent, 0.1)
		BuildUtil.light(boss, accent, 16, 1.4).Name = "ShowcaseLight"
	end
	-- Striker log hanging on two ropes beside the bell.
	BuildUtil.decor(BuildUtil.cylinder(model, at(-2.2, 6.2, z) * CFrame.Angles(0, 0, math.rad(90)), 3, 0.5, {
		Name = "BellStriker",
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(96, 70, 50),
	}))
	for _, dx in { -3.2, -1.2 } do
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "StrikerRope",
			Size = Vector3.new(0.08, 2.5, 0.08),
			CFrame = at(dx, 7.6, z),
			Material = Enum.Material.Fabric,
			Color = ROPE,
		}))
	end
	-- Cushion before the bell (the pose seat).
	poseSeat(model, "ShowcaseSeat", Vector3.new(2.6, 0.5, 2.6), at(0, 0.25, 0.5), Color3.fromRGB(110, 30, 34))
	for _, side in { -1, 1 } do
		MapProps.build(model, "StoneLantern", at(side * 5.6, 0, -1.5) * CFrame.Angles(0, math.pi, 0), 0.75)
	end
end

-- Star orrery: a rune monolith behind the dais and three tilted rings of light around the
-- caster (the Orrery model; ShowcaseLOD turns it).
local function buildStar(model: Model, at: At, accent: Color3, level: number)
	MapProps.build(model, "RuneMonolith", at(0, 0, 6), 0.9)
	segmentRing(model, at, "StarDial", 4.6, 32, 0.3, 0.06, accent, 0.25)
	for index = 0, 7 do
		local angle = math.rad(index * 45)
		neon(model, "DialStar", Vector3.new(0.5, 0.06, 0.5), at(math.cos(angle) * 3.8, 0.08, math.sin(angle) * 3.8) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(240, 235, 255), 0.1)
	end
	if level < 2 then
		return
	end
	local orrery = Instance.new("Model")
	orrery.Name = "Orrery"
	local center = BuildUtil.decor(BuildUtil.part(orrery, {
		Name = "Center",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = at(0, 5, 0),
		Transparency = 1,
	}))
	orrery.PrimaryPart = center
	for index, ring in { { Radius = 5.2, Tilt = 70, Turn = 0 }, { Radius = 4.6, Tilt = 70, Turn = 60 }, { Radius = 4, Tilt = 70, Turn = 120 } } do
		local frame = center.CFrame * CFrame.Angles(0, math.rad(ring.Turn), 0) * CFrame.Angles(math.rad(ring.Tilt), 0, 0)
		local count = 30
		local length = 2 * math.pi * ring.Radius / count - 0.1
		for i = 1, count do
			local angle = (i - 0.5) / count * math.pi * 2
			neon(orrery, "OrreryRing", Vector3.new(length, 0.12, 0.12), frame * CFrame.Angles(0, -angle, 0) * CFrame.new(0, 0, ring.Radius), if index == 2 then Color3.fromRGB(240, 235, 255) else accent, 0.15)
		end
	end
	orrery.Parent = model
end

local ACCESSORY_BUILDERS: { [string]: (Model, At) -> () } = {
	BoneFluteCharm = function(model, at)
		local bone = Color3.fromRGB(232, 224, 205)
		for _, side in { -1, 1 } do
			local base = at(side * 4.2, 4.1, -4.2)
			BuildUtil.decor(BuildUtil.part(model, {
				Name = "BoneFlute",
				Size = Vector3.new(0.35, 2.4, 0.35),
				CFrame = base * CFrame.Angles(0, 0, math.rad(side * 30)),
				Material = Enum.Material.SmoothPlastic,
				Color = bone,
			}))
			neon(model, "FluteCord", Vector3.new(0.12, 0.9, 0.12), base * CFrame.new(0, -1.3, 0), ACCENT.Stance, 0.3)
		end
	end,
	AshenBanners = function(model, at)
		for _, side in { -1, 1 } do
			BuildUtil.part(model, {
				Name = "BannerPole",
				Size = Vector3.new(0.4, 9, 0.4),
				CFrame = at(side * 5.3, 4.5, 3),
				Material = Enum.Material.Wood,
				Color = Color3.fromRGB(40, 30, 32),
			})
			BuildUtil.decor(BuildUtil.part(model, {
				Name = "Banner",
				Size = Vector3.new(2.2, 5, 0.12),
				CFrame = at(side * 4.0, 6, 3),
				Material = Enum.Material.Fabric,
				Color = Color3.fromRGB(96, 92, 98),
			}))
			neon(model, "BannerSigil", Vector3.new(0.9, 0.9, 0.14), at(side * 4.0, 6.6, 2.97) * CFrame.Angles(0, 0, math.rad(45)), ACCENT.Throne)
		end
	end,
	GuardianSigilTome = function(model, at)
		local book = at(0, 4.4, 3.7) * CFrame.Angles(math.rad(-30), 0, 0)
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "SigilTome",
			Size = Vector3.new(2.4, 0.3, 1.7),
			CFrame = book,
			Material = Enum.Material.Leather,
			Color = Color3.fromRGB(90, 50, 30),
		}))
		local page = neon(model, "SigilPage", Vector3.new(2.1, 0.08, 1.4), book * CFrame.new(0, 0.18, 0), Color3.fromRGB(190, 160, 240), 0.2)
		local light = BuildUtil.light(page, Color3.fromRGB(190, 160, 240), 8, 1.5)
		light.Name = "ShowcaseLight"
	end,
}

local SLIP_SIZE = Vector3.new(1, 2.1, 0.05)
-- The slips stand as a low barrier along the open front edge of the dais (podium -Z, toward the
-- street), at knee-to-waist height, so they frame the set piece instead of covering it. Every set
-- piece stands in the back half; the arc stays between the Binding Circle's two front posts (225
-- and 315 degrees) and inside the Bell's lanterns. They used to orbit straight through the throne,
-- lion, tree and bell posts. Degrees from the podium's +X; 270 is straight toward the hub.
local SLIP_RADIUS = 7
local SLIP_HEIGHT = 1.6
local SLIP_ANGLES = {
	[3] = { 255, 270, 285 },
	[4] = { 240, 250, 260, 270, 280, 290, 300 },
}

local function buildLevelEffects(model: Model, at: At, level: number, accent: Color3)
	if level < 2 then
		return
	end
	-- Faint (Dec 5): at 0.35 the accents bloomed into a solid white or yellow ring.
	segmentRing(model, at, "AuraRing", 7.4, 36, 0.4, 0.1, accent, 0.86)
	local core = BuildUtil.decor(BuildUtil.part(model, {
		Name = "AuraCore",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = at(0, 4, 0),
		Transparency = 1,
	}))
	local light = BuildUtil.light(core, accent, 18, 1.2 + 0.4 * (level - 2))
	light.Name = "ShowcaseLight"
	if level < 3 then
		return
	end
	-- Seal slips: three at level 3, a row of seven at level 4, alternating height and a slight lean
	-- so they look hand-placed. ShowcaseLOD sways the Ornaments model gently ("Sway"), no orbit.
	local ornaments = Instance.new("Model")
	ornaments.Name = "Ornaments"
	ornaments:SetAttribute("Sway", true)
	local center = BuildUtil.decor(BuildUtil.part(ornaments, {
		Name = "Center",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = at(0, SLIP_HEIGHT, 0),
		Transparency = 1,
	}))
	ornaments.PrimaryPart = center
	for index, degrees in SLIP_ANGLES[if level >= 4 then 4 else 3] do
		local angle = math.rad(degrees)
		local y = SLIP_HEIGHT + (index % 2) * 0.6
		local position = at(math.cos(angle) * SLIP_RADIUS, y, math.sin(angle) * SLIP_RADIUS).Position
		local lean = CFrame.Angles(0, 0, math.rad(if index % 2 == 0 then 6 else -6))
		slip(ornaments, "Ornament", SLIP_SIZE, CFrame.lookAt(position, at(0, y, 0).Position) * lean)
	end
	ornaments.Parent = model
end

-- Builds (or clears, with view = nil) the Showcase on `plot`. `onPose` runs when the owner uses
-- the pose prompt. Rebuilds only when something visible changed.
function ShowcaseVisuals.Apply(plot: Model?, view: View?, ownerUserId: number?, onPose: ((Player) -> ())?)
	local podium = plot and plot:FindFirstChild("ShowcasePodium")
	local base = plot and plot.PrimaryPart
	if not podium or not base then
		return
	end
	local key = if view then `{view.Id}|{view.Level}|{table.concat(view.Accessories, ",")}` else ""
	if podium:GetAttribute("ShownKey") == key then
		return
	end
	podium:SetAttribute("ShownKey", key)
	-- The podium's "Showcase" label only marks an empty podium; a display speaks for itself.
	local dais = podium:FindFirstChild("Dais")
	local label = dais and dais:FindFirstChildOfClass("BillboardGui")
	if label then
		label.Enabled = view == nil
	end
	local old = podium:FindFirstChild("Display")
	if old then
		old:Destroy()
	end
	local showcase = view and ShowcaseConfig.ById[view.Id]
	if not view or not showcase then
		return
	end

	local offset = Config.Plots.ShowcaseOffset
	local origin = base.CFrame * CFrame.new(offset[1], DAIS_TOP, offset[2])
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local accent = ACCENT[showcase.Style] or Color3.new(1, 1, 1)
	local model = Instance.new("Model")
	model.Name = "Display"
	model:SetAttribute("Style", showcase.Style)
	model:SetAttribute("Level", view.Level)

	local builders: { [string]: (Model, At, Color3, number) -> () } = {
		Throne = buildThrone,
		Guardian = buildGuardian,
		Grove = buildGrove,
		Bell = buildBell,
		Star = buildStar,
	}
	;(builders[showcase.Style] or buildStance)(model, at, accent, view.Level)
	buildLevelEffects(model, at, view.Level, accent)
	for index, vfx in VFX[showcase.Id] or {} do
		if view.Level >= vfx.Level then
			local anchor = BuildUtil.decor(BuildUtil.part(model, {
				Name = `VfxAnchor{index}`,
				Size = Vector3.new(0.2, 0.2, 0.2),
				CFrame = at(vfx.At[1], vfx.At[2], vfx.At[3]),
				Transparency = 1,
			}))
			anchor:SetAttribute("ShowcaseVfx", vfx.Template)
			anchor:SetAttribute("VfxScale", vfx.Scale)
			anchor:SetAttribute("VfxBeamsOnly", vfx.BeamsOnly == true)
			anchor:SetAttribute("VfxTint", accent)
			anchor:SetAttribute("VfxTintStrength", VFX_TINT_STRENGTH)
		end
	end
	for _, accessoryId in view.Accessories do
		local build = ACCESSORY_BUILDERS[accessoryId]
		if build then
			build(model, at)
		end
	end

	local posePoint = BuildUtil.decor(BuildUtil.part(model, {
		Name = "PosePoint",
		Size = Vector3.new(1, 1, 1),
		CFrame = at(0, 0.5, 0),
		Transparency = 1,
	}))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PosePrompt"
	prompt.ActionText = POSE_TEXT[showcase.Style] or "Pose"
	prompt.ObjectText = `{showcase.Name} (Lv {view.Level})`
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonL1
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OwnerUserId", ownerUserId or 0)
	prompt.Parent = posePoint
	if onPose then
		prompt.Triggered:Connect(onPose)
	end
	model.Parent = podium
end

-- Menu previews (2026-11-09): every Showcase at every level, built once at the origin on a copy
-- of the podium dais into ReplicatedStorage.ShowcasePreviews ("<Id>_<level>"), so the Showcases
-- menu can show what each one looks like in a ViewportFrame. No prompt, no effect anchors
-- (viewports draw no particles); every accessory is on.
function ShowcaseVisuals.BuildPreviews()
	local ReplicatedStorageService = game:GetService("ReplicatedStorage")
	if ReplicatedStorageService:FindFirstChild("ShowcasePreviews") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "ShowcasePreviews"
	local function at(x: number, y: number, z: number): CFrame
		-- Turned so the set piece's front (podium -Z faces the hub) faces the viewport camera.
		return CFrame.Angles(0, math.pi, 0) * CFrame.new(x, y, z)
	end
	local builders: { [string]: (Model, At, Color3, number) -> () } = {
		Throne = buildThrone,
		Guardian = buildGuardian,
		Grove = buildGrove,
		Bell = buildBell,
		Star = buildStar,
	}
	for _, showcase in ShowcaseConfig.Showcases do
		local accent = ACCENT[showcase.Style] or Color3.new(1, 1, 1)
		for level = 1, ShowcaseConfig.MaxLevel do
			local model = Instance.new("Model")
			model.Name = `{showcase.Id}_{level}`
			-- Same stack as the plot podium: stone dais, a glowing rim disc, then a slightly smaller
			-- stone cap on top. No two top faces share a height (the rim used to sit flush with the
			-- dais top and flickered through it like holes).
			local dais = BuildUtil.cylinder(model, CFrame.new(0, -0.8, 0), 1.2, 16, {
				Name = "PreviewDais",
				Material = Enum.Material.Basalt,
				Color = Color3.fromRGB(30, 27, 36),
			})
			model.PrimaryPart = dais
			BuildUtil.cylinder(model, CFrame.new(0, -0.15, 0), 0.1, 16.2, {
				Name = "PreviewEdge",
				Material = Enum.Material.Neon,
				Color = accent,
				Transparency = 0.88,
			})
			BuildUtil.cylinder(model, CFrame.new(0, -0.05, 0), 0.1, 15.8, {
				Name = "PreviewCap",
				Material = Enum.Material.Basalt,
				Color = Color3.fromRGB(30, 27, 36),
			})
			;(builders[showcase.Style] or buildStance)(model, at, accent, level)
			buildLevelEffects(model, at, level, accent)
			for _, accessory in showcase.Accessories do
				local build = ACCESSORY_BUILDERS[accessory.Id]
				if build then
					build(model, at)
				end
			end
			for _, light in model:GetDescendants() do
				if light:IsA("Light") or light:IsA("ProximityPrompt") or light:IsA("Script") then
					light:Destroy()
				end
			end
			model.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorageService
end

-- Where a posing character stands (on the dais centre, facing the hub) and the throne seat.
function ShowcaseVisuals.PoseTarget(plot: Model?): (CFrame?, Seat?)
	local podium = plot and plot:FindFirstChild("ShowcasePodium")
	local display = podium and podium:FindFirstChild("Display")
	local point = display and display:FindFirstChild("PosePoint")
	if not display or not point or not point:IsA("BasePart") then
		return nil, nil
	end
	local seat = display:FindFirstChildWhichIsA("Seat", true)
	return point.CFrame * CFrame.new(0, -0.5, 0), seat
end

return ShowcaseVisuals
