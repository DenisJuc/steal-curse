-- Builds one shrine plot: stone courtyard, path, walls, gate, raised resonator terrace,
-- pedestals and Showcase podium. Plot local -Z faces the hub.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseDecor = require(ReplicatedStorage.Shared.BaseDecor)
local Config = require(ReplicatedStorage.Shared.Config)
local MapPropConfig = require(ReplicatedStorage.Shared.MapPropConfig)
local BuildUtil = require(script.Parent.BuildUtil)
local MapProps = require(script.Parent.MapProps)
local ResonatorMonument = require(script.Parent.ResonatorMonument)
local PedestalVisuals = require(script.Parent.PedestalVisuals)

local PlotBuilder = {}

local STONE = Color3.fromRGB(72, 74, 82)
local STONE_DARK = Color3.fromRGB(58, 60, 68)
local STONE_TRIM = Color3.fromRGB(110, 112, 120)
local WOOD = Color3.fromRGB(96, 70, 56)
local GATE_RED = Color3.fromRGB(150, 36, 42)
local MARBLE = Color3.fromRGB(205, 200, 215)
local SPIRIT = Color3.fromRGB(185, 150, 245) -- spirit violet, docs/ART_STYLE.md
local WARM = Color3.fromRGB(255, 190, 90)

-- Sealing chamber dressing: dark walls, paper seals, the binding circle around the pedestals.
local WALL = Color3.fromRGB(44, 40, 52)
local WALL_PILLAR = Color3.fromRGB(30, 27, 36)
local PAPER = Color3.fromRGB(228, 216, 184)
local SEAL_INK = Color3.fromRGB(170, 24, 30)
local ROPE = Color3.fromRGB(176, 146, 98)

-- Dec 11 base rework (Denis + GPT 6.2: the floor read as one dark parking lot): warm pale stone
-- on the two collection lanes, cooler charcoal around them, a quieter bronze circle so the gold
-- collect pads are the brightest gold on the floor.
local LANE_STONE = Color3.fromRGB(124, 106, 94)
local FLOOR_CHARCOAL = Color3.fromRGB(54, 56, 66)
local BORDER_DARK = Color3.fromRGB(40, 40, 48)
local PALE_STONE = Color3.fromRGB(150, 144, 166)
local ROOF_TILE = Color3.fromRGB(46, 40, 58)
local LACQUER = Color3.fromRGB(40, 30, 34)
local GOLD = Color3.fromRGB(214, 168, 86)
local SCREEN_VIOLET = Color3.fromRGB(78, 58, 124)
local PAPER_GLOW = Color3.fromRGB(255, 170, 90)
-- Crest symbols: a heavy weight, so the kanji (drawn by the CJK fallback font) read from the gate.
local CREST_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GARDEN_BARE = {
	Material = (Enum.Material :: any)[BaseDecor.BareGround.Material] :: Enum.Material,
	Color = Color3.fromRGB(table.unpack(BaseDecor.BareGround.Color)),
}

local FLOOR_TOP = 1.2
-- Width of the paved path from the gate to the front cross lane.
local PATH_W = 10
local WALL_H = 8
-- Front wall (the street side) is a low fence so the relics show from Shrine Street.
local FRONT_H = 3
local GATE_GAP = 16
local TERRACE_H = 1.0
-- The violet screen on the back wall inside the Resonator hall (between two wall buttresses).
local HALL_SCREEN_W = 9

-- Collect pad in the lane beside each pedestal: the pedestal's CE piles up there and walking onto
-- it claims the lot (PedestalService). A big round pressure plate (2026-11-08): a gold-rimmed
-- diamond seal plate under a dark disc with a glowing rune core, joined to its pedestal by a gold
-- inlay. Clients press it down and ring it on a collect (CollectFX). The trigger is an invisible
-- box so a player touches it the moment they step on. PedestalVisuals shows the amount.
local PAD_STONE = Color3.fromRGB(30, 26, 36)
local PAD_GOLD = Color3.fromRGB(196, 150, 78)

local function buildCollectPad(
	model: Model,
	at: (number, number, number) -> CFrame,
	x: number,
	z: number,
	pedestalX: number,
	pedestalZ: number?
)
	local size = Config.Plots.PadSize
	-- Diamond seal plate (a square turned 45 degrees) under the disc: four gold points show.
	local plate = BuildUtil.part(model, {
		Name = "CollectBase",
		-- Top at FLOOR_TOP + 0.2, clear of the lane top (+0.15): flush faces flickered.
		Size = Vector3.new(size * 0.8, 0.16, size * 0.8),
		CFrame = at(x, FLOOR_TOP + 0.12, z) * CFrame.Angles(0, math.rad(45), 0),
		Material = Enum.Material.Metal,
		Color = PAD_GOLD,
	})
	plate.CanTouch = false
	local trim = BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.14, z), 0.28, size, {
		Name = "CollectTrim",
		Material = Enum.Material.Metal,
		Color = PAD_GOLD,
	})
	trim.CanTouch = false
	local pad = BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.22, z), 0.32, size - 0.7, {
		Name = "CollectPad",
		Material = Enum.Material.Slate,
		Color = PAD_STONE,
	})
	pad.CanTouch = false
	-- The glowing seal on the pad (2026-12-04, review S6: it was one flat neon disc that read as a
	-- placeholder). A small core (CollectGlow, whose transparency PedestalVisuals sets for ready /
	-- idle) inside a ring and an eight-point seal of two crossed squares (CollectRune parts, which
	-- copy the core's transparency).
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.4, z), 0.05, size * 0.16, {
		Name = "CollectGlow",
		Material = Enum.Material.Neon,
		Color = WARM,
		Transparency = 0.75,
	}))
	local function rune(length: number, width: number, cframe: CFrame)
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "CollectRune",
			Size = Vector3.new(length, 0.05, width),
			CFrame = cframe,
			Material = Enum.Material.Neon,
			Color = WARM,
			Transparency = 0.75,
		}))
	end
	local ringRadius, ringCount = size * 0.36, 14
	for i = 1, ringCount do
		local angle = (i - 0.5) / ringCount * math.pi * 2
		local length = 2 * math.pi * ringRadius / ringCount - 0.08
		rune(
			length,
			0.16,
			at(x + math.cos(angle) * ringRadius, FLOOR_TOP + 0.4 + (i % 2) * 0.01, z + math.sin(angle) * ringRadius)
				* CFrame.Angles(0, -angle + math.pi / 2, 0)
		)
	end
	-- Two squares inside the ring, one turned 45 degrees: an eight-point seal.
	local half = ringRadius * 0.62
	for square = 0, 1 do
		local turn = square * math.pi / 4
		for side = 0, 3 do
			local angle = turn + side * math.pi / 2
			local cx, cz = x + math.cos(angle) * half, z + math.sin(angle) * half
			rune(half * 2 + 0.1, 0.1, at(cx, FLOOR_TOP + 0.415 + square * 0.01, cz) * CFrame.Angles(0, -angle + math.pi / 2, 0))
		end
	end
	-- Gold inlay from the pad's rim to the pedestal's dais (along z for the Golden Pedestal, whose
	-- pad sits behind it on the back cross lane).
	if pedestalZ then
		local from = z + (if pedestalZ > z then size / 2 else -size / 2)
		local to = pedestalZ - (if pedestalZ > z then 2.75 else -2.75)
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "CollectLink",
			Size = Vector3.new(0.5, 0.1, math.abs(to - from)),
			CFrame = at(x, FLOOR_TOP + 0.15, (from + to) / 2),
			Material = Enum.Material.Metal,
			Color = PAD_GOLD,
		}))
	else
		local from = x + (if pedestalX > x then size / 2 else -size / 2)
		local to = pedestalX - (if pedestalX > x then 2.75 else -2.75)
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "CollectLink",
			-- Mirror Court: just above the lane (+0.15) and the display platform (+0.16), so the gold
			-- line runs visibly from the pad to the pedestal's socket.
			Size = Vector3.new(math.abs(to - from), 0.1, 0.5),
			CFrame = at((from + to) / 2, FLOOR_TOP + 0.15, z),
			Material = Enum.Material.Metal,
			Color = PAD_GOLD,
		}))
	end
	local trigger = BuildUtil.part(model, {
		Name = "CollectTrigger",
		Size = Vector3.new(size - 0.6, 5, size - 0.6),
		CFrame = at(x, FLOOR_TOP + 2.6, z),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	trigger.CanTouch = true
end

-- The Golden Pedestal (pass slot): gold stand and an amber neon ring (a paler gold read as lime
-- under bloom).
local GOLD_STAND = Color3.fromRGB(232, 178, 70)
local GOLD_TRIM = Color3.fromRGB(255, 168, 56)

local function buildPedestal(parent: Instance, at: (number, number, number) -> CFrame, slot: number)
	local golden = slot == Config.Plots.GoldenSlot
	local offset = if golden then Config.Plots.GoldenOffset else Config.Plots.PedestalOffsets[slot]
	local x, z = offset[1], offset[2]
	local model = Instance.new("Model")
	model.Name = "Pedestal" .. slot
	model:SetAttribute("Slot", slot)
	model:SetAttribute("Golden", golden)

	-- Thin shrine pad around the pedestal (does not change pedestal Y — relic math uses FLOOR_TOP).
	-- Dec 10 map review (Claude + GPT 6.2: the empty slots were plain orange discs): a carved slate
	-- socket, a square pad with a turned square on it, a raised stone ring and a dark hollow with a
	-- faint spirit spark waiting for a relic. The Golden slot keeps its gold ring.
	BuildUtil.part(model, {
		Name = "Dais",
		Size = Vector3.new(5.5, 0.2, 5.5),
		CFrame = at(x, FLOOR_TOP + 0.1, z),
		Material = Enum.Material.Slate,
		Color = STONE_DARK,
	})
	BuildUtil.decor(BuildUtil.part(model, {
		Name = "DaisCorner",
		Size = Vector3.new(3.9, 0.1, 3.9),
		CFrame = at(x, FLOOR_TOP + 0.24, z) * CFrame.Angles(0, math.rad(45), 0),
		Material = Enum.Material.Slate,
		Color = STONE,
	}))
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.36, z), 0.2, 4.4, {
		Name = "DaisRing",
		Material = if golden then Enum.Material.Neon else Enum.Material.Slate,
		Color = if golden then GOLD_TRIM else STONE_TRIM,
	}))
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.4, z), 0.2, 3.3, {
		Name = "DaisHollow",
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(34, 31, 42),
	}))
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.46, z), 0.12, 0.9, {
		Name = "DaisSpark",
		Material = Enum.Material.Neon,
		Color = SPIRIT,
		Transparency = 0.45,
	}))

	local width, height = MapPropConfig.size("RelicPedestal")
	local imported = MapProps.has("RelicPedestal")
	BuildUtil.cylinder(model, at(x, FLOOR_TOP + (height - 0.4) / 2, z), height - 0.4, width * 0.85, {
		Name = "Base",
		Material = if golden then Enum.Material.Foil else Enum.Material.Marble,
		Color = if golden then GOLD_STAND else MARBLE,
	})
	BuildUtil.cylinder(model, at(x, FLOOR_TOP + height - 0.2, z), 0.4, width, {
		Name = "Top",
		Material = if golden then Enum.Material.Foil else Enum.Material.Slate,
		Color = if golden then GOLD_TRIM else STONE,
	})
	-- A small sigil under the relic (PedestalVisuals tints it by rarity), not a full neon plate.
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + height + 0.05, z), 0.1, width * 0.32, {
		Name = "Glow",
		Material = Enum.Material.Neon,
		Color = SPIRIT,
		Transparency = 0.45,
	}))
	-- Small warm uplight from the dais onto the stand (PedestalVisuals turns it on for owned slots).
	-- Kept short: Roblox drops lights in blocky patches when too many large ones overlap.
	local uplight = BuildUtil.decor(BuildUtil.part(model, {
		Name = "Uplight",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = at(x, FLOOR_TOP + 0.6, z),
		Transparency = 1,
	}))
	local up = BuildUtil.light(uplight, Color3.fromRGB(255, 196, 140), 8, 1.4)
	up.Name = "PedestalUplight"
	up.Enabled = false
	-- In the pedestal's lane, level with it.
	if golden then
		buildCollectPad(model, at, x, Config.Plots.LaneBackZ, x, z)
	else
		local side = if x < 0 then -1 else 1
		buildCollectPad(model, at, side * Config.Plots.PadX, z, x)
	end
	-- Sealed lid over a locked slot (PedestalVisuals shows it on slots past the next buyable one).
	local lid = BuildUtil.cylinder(model, at(x, FLOOR_TOP + height + 0.35, z), 0.7, width * 1.02, {
		Name = "SealLid",
		Material = Enum.Material.Slate,
		Color = WALL_PILLAR,
		Transparency = 1,
	})
	lid.CanCollide = false
	local seal = BuildUtil.decor(BuildUtil.part(model, {
		Name = "LidSeal",
		Size = Vector3.new(1.4, 0.06, width * 1.04),
		CFrame = at(x, FLOOR_TOP + height + 0.72, z),
		Material = Enum.Material.Fabric,
		Color = PAPER,
		Transparency = 1,
	}))
	seal.CanCollide = false
	if imported then
		local look = MapProps.build(model, "RelicPedestal", at(x, FLOOR_TOP, z))
		if look then
			look.Name = "Look"
			local collider = look:FindFirstChild("Collider")
			if collider then
				collider:Destroy()
			end
			if golden then
				-- The stand's painted texture (SurfaceAppearance) would hide the gold.
				for _, part in look:GetDescendants() do
					if part:IsA("SurfaceAppearance") or part:IsA("Decal") or part:IsA("Texture") then
						part:Destroy()
					elseif part:IsA("BasePart") and part.Name ~= "LightAnchor" then
						part.Color = GOLD_STAND
						part.Material = Enum.Material.Foil
						if part:IsA("MeshPart") then
							part.TextureID = ""
						end
					end
				end
			end
		end
	end
	model.Parent = parent
end

-- The Spirit Resonator monument: tier 1, asleep, until an owner claims the shrine (BaseDecorService
-- then rebuilds it for their Rebirths). Dec 5: replaces the imported prop every base shared.
local function buildResonator(parent: Instance, at: (number, number, number) -> CFrame, floorY: number)
	local offset = Config.Plots.ResonatorOffset
	ResonatorMonument.Build(parent, at(offset[1], floorY, offset[2]), 1, false)
end

-- A round crest emblem on one face of `part` (a face `width` x `height` studs): a metal ring
-- round a dark disc and the symbol. BaseDecorService paints it (PlotBuilder.paintEmblem).
function PlotBuilder.crestEmblem(part: BasePart, face: Enum.NormalId, width: number, height: number)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "CrestEmblem"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.4
	local size = math.min(width, height) * 0.8 * 40
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.new(0.5, 0, 0, height * 40 * 0.36)
	ring.Size = UDim2.fromOffset(size, size)
	ring.BackgroundColor3 = LACQUER
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Metal"
	stroke.Thickness = size * 0.08
	stroke.Color = WOOD
	stroke.Parent = ring
	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.BackgroundTransparency = 1
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromScale(0.8, 0.8)
	glyph.FontFace = CREST_FONT
	glyph.TextScaled = true
	glyph.Text = BaseDecor.SealGlyph
	glyph.TextColor3 = PAPER
	glyph.Parent = ring
	ring.Parent = gui
	gui.Parent = part
end

local function buildShowcasePodium(parent: Instance, at: (number, number, number) -> CFrame)
	local offset = Config.Plots.ShowcaseOffset
	local x, z = offset[1], offset[2]
	local model = Instance.new("Model")
	model.Name = "ShowcasePodium"

	local dais = BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.6, z), 1.2, 16, {
		Name = "Dais",
		Material = Enum.Material.Basalt,
		Color = WALL_PILLAR,
	})
	-- Warm rim only: neon disc tucked under a slightly smaller basalt plate.
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + 1.25, z), 0.1, 16.2, {
		Name = "Edge",
		Material = Enum.Material.Neon,
		Color = WARM,
		Transparency = 0.9, -- a faint warm line; at 0.5 Neon bloomed into a bright yellow band (Dec 5)
	}))
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + 1.35, z), 0.1, 15.8, {
		Name = "Cap",
		Material = Enum.Material.Basalt,
		Color = WALL_PILLAR,
	}))
	-- Dec 11: a pale collar at the foot of the dais, and a crest standing behind it on the wall
	-- side (a dark tablet in a gold frame with a violet diamond), so the Showcase has a profile.
	BuildUtil.cylinder(model, at(x, FLOOR_TOP + 0.15, z), 0.3, 17.6, {
		Name = "Collar",
		Material = Enum.Material.Slate,
		Color = PALE_STONE,
	})
	local crestX = x + 10.8
	BuildUtil.part(model, {
		Name = "CrestFrame",
		Size = Vector3.new(0.6, 6.4, 4.8),
		CFrame = at(crestX + 0.15, FLOOR_TOP + 3.2, z),
		Material = Enum.Material.Metal,
		Color = GOLD,
	})
	BuildUtil.part(model, {
		Name = "Crest",
		Size = Vector3.new(0.7, 6, 4.4),
		CFrame = at(crestX - 0.05, FLOOR_TOP + 3.1, z),
		Material = Enum.Material.Slate,
		Color = WALL_PILLAR,
	})
	-- Batch 3: the owner's crest on the tablet (BaseDecorService paints it; a plain seal when
	-- unclaimed). It replaced a violet neon diamond.
	local tablet = model:FindFirstChild("Crest") :: BasePart
	PlotBuilder.crestEmblem(tablet, Enum.NormalId.Left, 4.4, 6)
	-- Only up close (Dec 5 audit: all 8 plots' podium labels showed from 400 studs at home).
	local podiumLabel = BuildUtil.billboard(dais, "Showcase", 8, 1.6, 3, Color3.fromRGB(255, 210, 140))
	local podiumGui = podiumLabel.Parent :: BillboardGui
	podiumGui.MaxDistance = 45
	-- Binding chains laid on the rim at the four diagonals (clear of the set pieces at front/back).
	if MapProps.has("IronChain") then
		for k = 0, 3 do
			local angle = math.rad(45 + k * 90)
			local radius = 6.6
			local chain = MapProps.build(model, "IronChain", at(x, FLOOR_TOP + 1.4, z))
			if chain then
				-- Lay it flat along the rim tangent, resting on the cap.
				local box = chain:GetBoundingBox()
				chain.WorldPivot = CFrame.new(box.Position)
				local center = at(x + math.cos(angle) * radius, FLOOR_TOP + 1.65, z + math.sin(angle) * radius)
				chain:PivotTo(center * CFrame.Angles(0, -angle, 0) * CFrame.Angles(math.rad(90), 0, 0))
			end
		end
	end
	model.Parent = parent
end

-- Invisible solid boxes for the imported gate's posts and lower crossbeam (the gate prop itself is
-- walk-through, since its own box would seal the doorway). Each post box runs on out to the wall
-- wing so no gap is left beside it; the doorway between the posts stays open.
local function buildGateColliders(model: Model, at: (number, number, number) -> CFrame, z: number)
	local posts = MapPropConfig.Props.ShrineGate.Posts
	if not posts then
		return
	end
	local outer = math.max(posts.Outer, GATE_GAP / 2)
	local width = outer - posts.Inner
	local top = posts.Beam + posts.BeamH
	local boxes = {
		{ "PostCollider", Vector3.new(width, top, posts.Depth), at(-(posts.Inner + width / 2), FLOOR_TOP + top / 2, z) },
		{ "PostCollider", Vector3.new(width, top, posts.Depth), at(posts.Inner + width / 2, FLOOR_TOP + top / 2, z) },
		{ "BeamCollider", Vector3.new(posts.Inner * 2, posts.BeamH, posts.Depth), at(0, FLOOR_TOP + posts.Beam + posts.BeamH / 2, z) },
	}
	for _, box in boxes do
		BuildUtil.part(model, {
			Name = box[1],
			Size = box[2],
			CFrame = box[3],
			Transparency = 1,
			CastShadow = false,
			CanTouch = false,
		})
	end
end

local function buildGate(parent: Instance, at: (number, number, number) -> CFrame)
	local half = Config.Plots.Size / 2
	local z = -half + 0.7
	local model = Instance.new("Model")
	model.Name = "Gate"

	if MapProps.has("ShrineGate") then
		MapProps.build(model, "ShrineGate", at(0, FLOOR_TOP, z))
		buildGateColliders(model, at, z)
		local _, height, depth = MapPropConfig.size("ShrineGate")
		local sign = BuildUtil.part(model, {
			Name = "OwnerSign",
			Size = Vector3.new(10, 1.6, 0.4),
			CFrame = at(0, FLOOR_TOP + height * 0.7, z - depth / 2 - 0.4),
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(30, 24, 26),
		})
		BuildUtil.surfaceText(sign, Enum.NormalId.Front, "Unclaimed Shrine", Color3.fromRGB(255, 220, 170))
		model.Parent = parent
		return
	end

	for _, side in { -1, 1 } do
		BuildUtil.part(model, {
			Name = "Pillar",
			Size = Vector3.new(1.8, 14, 1.8),
			CFrame = at(side * 8, FLOOR_TOP + 7, z),
			Material = Enum.Material.Wood,
			Color = GATE_RED,
		})
	end
	BuildUtil.part(model, {
		Name = "TopBeam",
		Size = Vector3.new(22, 1.6, 2.4),
		CFrame = at(0, FLOOR_TOP + 14.2, z),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(40, 30, 32),
	})
	BuildUtil.part(model, {
		Name = "LowerBeam",
		Size = Vector3.new(18, 1, 1.6),
		CFrame = at(0, FLOOR_TOP + 11.2, z),
		Material = Enum.Material.Wood,
		Color = GATE_RED,
	})
	local sign = BuildUtil.part(model, {
		Name = "OwnerSign",
		Size = Vector3.new(12, 1.8, 0.4),
		CFrame = at(0, FLOOR_TOP + 12.7, z - 1),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(30, 24, 26),
	})
	BuildUtil.surfaceText(sign, Enum.NormalId.Front, "Unclaimed Shrine", Color3.fromRGB(255, 220, 170))
	model.Parent = parent
end

-- Pond between the lanes. Dec 11 (Denis: "the pond looks fake"): the flat plum slab with its
-- glow and glint streaks is gone. The pond is now real terrain water sunk just below the floor
-- (PlotBuilder.FillPond, after the wild terrain is built), seen through a hole in the floor and
-- Base, with a low natural stone edge, a pebble bed you can wade on, lily pads and reeds.
local POND_SURFACE = 0.9 -- world-relative to the plot frame; the floor top is FLOOR_TOP + 0.06
local POND_EDGE = 0.9
local POND_BED = 0.15 -- top of the wading bed: the water is knee-deep, nobody swims
local function pondRect(): (number, number, number, number)
	local plots = Config.Plots
	-- The pond stops short of the Golden Pedestal at its head.
	local z0 = plots.LaneFrontZ + plots.LaneWidth / 2 + 1.5
	local z1 = math.min(plots.LaneBackZ - plots.LaneWidth / 2 - 1.5, plots.GoldenOffset[2] - 4.5)
	return plots.PoolHalfWidth, z0, z1, POND_EDGE
end

-- The open water inside the edge stones: half width and the z range.
local function pondHole(): (number, number, number)
	local half, z0, z1, edge = pondRect()
	return half - edge, z0 + edge, z1 - edge
end

-- Slab parts covering a `half`-wide square except the pond hole: four pieces around it.
local function slabAroundPond(parent: Instance, at: (number, number, number) -> CFrame, half: number, y: number, props: { [string]: any })
	-- 0.1 wider than the open water, so the cut faces sit inside the edge stones (no shared faces).
	local hx, h0, h1 = pondHole()
	hx, h0, h1 = hx + 0.1, h0 - 0.1, h1 + 0.1
	for _, r in {
		{ -half, -hx, -half, half },
		{ hx, half, -half, half },
		{ -hx, hx, -half, h0 },
		{ -hx, hx, h1, half },
	} do
		local piece = table.clone(props)
		piece.Size = Vector3.new(r[2] - r[1], props.Size.Y, r[4] - r[3])
		piece.CFrame = at((r[1] + r[2]) / 2, y, (r[3] + r[4]) / 2)
		BuildUtil.part(parent, piece)
	end
end

local function buildCourtyardFloor(parent: Instance, at: (number, number, number) -> CFrame)
	local size = Config.Plots.Size
	local half = size / 2

	-- Side aprons: neighbouring plots stand PlotSpacing apart, so the strip between two side walls
	-- used to show bumpy wild grass. Each plot paves half of that strip on both sides (top just
	-- under the Base top so nothing shares a face); WildBuilder clears the terrain above it.
	local apron = (Config.Plots.Street.PlotSpacing - size) / 2
	if apron > 0 then
		for _, side in { -1, 1 } do
			BuildUtil.part(parent, {
				Name = "Apron",
				Size = Vector3.new(apron + 0.5, 1, size),
				CFrame = at(side * (half + apron / 2 - 0.25), 0.45, 0),
				Material = Enum.Material.Slate,
				Color = STONE_DARK,
			})
		end
	end

	-- Inner limestone courtyard (Base is the thick slate pad underneath).
	-- (In four pieces round the pond, which is water seen through a hole.)
	slabAroundPond(parent, at, (size - 4) / 2, FLOOR_TOP - 0.05, {
		Name = "Floor",
		Size = Vector3.new(0, 0.22, 0),
		Material = Enum.Material.Limestone,
		Color = FLOOR_CHARCOAL,
	})

	-- Dark border frame
	local border = 2.4
	local bH = 0.16
	-- The front strip leaves a gap for the gate path (PATH_W) so the two don't overlap.
	local frontPiece = (size - 2 - PATH_W) / 2
	local frames = {
		{ Vector3.new(frontPiece, bH, border), at(-(PATH_W + frontPiece) / 2, FLOOR_TOP + bH / 2, -half + border / 2 + 1) },
		{ Vector3.new(frontPiece, bH, border), at((PATH_W + frontPiece) / 2, FLOOR_TOP + bH / 2, -half + border / 2 + 1) },
		{ Vector3.new(size - 2, bH, border), at(0, FLOOR_TOP + bH / 2, half - border / 2 - 1) },
		{ Vector3.new(border, bH, size - border * 2 - 2), at(-half + border / 2 + 1, FLOOR_TOP + bH / 2, 0) },
		{ Vector3.new(border, bH, size - border * 2 - 2), at(half - border / 2 - 1, FLOOR_TOP + bH / 2, 0) },
	}
	for _, frame in frames do
		BuildUtil.part(parent, {
			Name = "Border",
			Size = frame[1],
			CFrame = frame[2],
			Material = Enum.Material.Slate,
			Color = BORDER_DARK,
		})
	end

	-- Two lanes (one per pedestal row) joined at the front and back, plus a stub to the gate.
	local plots = Config.Plots
	local laneW = plots.LaneWidth
	local front, back = plots.LaneFrontZ, plots.LaneBackZ
	local function path(name: string, sizeX: number, sizeZ: number, x: number, z: number)
		BuildUtil.part(parent, {
			Name = name,
			Size = Vector3.new(sizeX, 0.14, sizeZ),
			CFrame = at(x, FLOOR_TOP + 0.08, z),
			Material = Enum.Material.Cobblestone,
			Color = LANE_STONE,
		})
	end
	for _, side in { -1, 1 } do
		path("Lane", laneW, back - front + laneW, side * plots.PadX, (front + back) / 2)
	end
	-- Cross lanes only fill the gap between the two lanes: overlapping corners had two cobblestone
	-- tops at the same height, which flickered as the camera moved.
	local span = plots.PadX * 2 - laneW
	path("LaneFront", span, laneW, 0, front)
	path("LaneBack", span, laneW, 0, back)
	local gateZ = -half + 2
	path("Path", PATH_W, front - laneW / 2 - gateZ, 0, (gateZ + front - laneW / 2) / 2)
end

local function buildPool(parent: Instance, at: (number, number, number) -> CFrame)
	local half, z0, z1, edge = pondRect()
	local w = half * 2
	local depth = z1 - z0
	local cz = (z0 + z1) / 2
	local hx, h0, h1 = pondHole()
	local model = Instance.new("Model")
	model.Name = "Pool"
	-- Edge stones from below the water up to just over the floor; they also hide the cut edges of
	-- the floor and Base.
	local top, bottom = FLOOR_TOP + 0.3, POND_BED - 1
	for _, spec in {
		{ w, depth / 2 - edge / 2, 0 },
		{ w, -(depth / 2 - edge / 2), 0 },
		{ edge, 0, half - edge / 2 },
		{ edge, 0, -(half - edge / 2) },
	} do
		local long = spec[1] == edge
		BuildUtil.part(model, {
			Name = "Kerb",
			-- Long sides stop at the short ones (no doubled corner tops).
			Size = if long then Vector3.new(edge, top - bottom, depth - edge * 2) else Vector3.new(w, top - bottom, edge),
			CFrame = at(spec[3], (top + bottom) / 2, cz + spec[2]),
			Material = Enum.Material.Slate,
			Color = Color3.fromRGB(76, 78, 84),
		})
	end
	BuildUtil.part(model, {
		Name = "PondBed",
		Size = Vector3.new(hx * 2, 0.4, h1 - h0),
		CFrame = at(0, POND_BED - 0.2, (h0 + h1) / 2),
		Material = Enum.Material.Pebble,
		Color = Color3.fromRGB(58, 62, 60),
	})
	-- Lily pads ({x, z from the front, diameter, lotus?}), floating just on the surface.
	for _, pad in { { -2.9, 5, 2.4, true }, { 2.7, 8.5, 1.7, false }, { -1.8, 17, 2, false }, { 3, 22, 2.6, true }, { -3.1, 28, 1.6, false } } do
		local x, z = pad[1], h0 + pad[2]
		BuildUtil.decor(BuildUtil.cylinder(model, at(x, POND_SURFACE + 0.06, z), 0.06, pad[3], {
			Name = "LilyPad",
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(58, 98, 62),
		}))
		if pad[4] then
			-- A lotus: two crossed pairs of tilted petals round a small gold heart.
			local heart = at(x + 0.3, POND_SURFACE + 0.12, z - 0.2)
			for i = 0, 3 do
				BuildUtil.decor(BuildUtil.part(model, {
					Name = "LotusPetal",
					Size = Vector3.new(0.22, 0.5, 0.08),
					CFrame = heart * CFrame.Angles(0, math.rad(i * 90 + 20), 0) * CFrame.new(0, 0.2, 0.16) * CFrame.Angles(math.rad(28), 0, 0),
					Material = Enum.Material.SmoothPlastic,
					Color = Color3.fromRGB(236, 150, 186),
				}))
			end
			BuildUtil.decor(BuildUtil.part(model, {
				Name = "LotusHeart",
				Size = Vector3.new(0.16, 0.16, 0.16),
				CFrame = heart * CFrame.new(0, 0.12, 0),
				Material = Enum.Material.Neon,
				Color = Color3.fromRGB(255, 214, 120),
			}))
		end
	end
	-- Reeds in the two back corners.
	for _, corner in { { -1, 1 }, { 1, 1 } } do
		local cx, czr = corner[1] * (hx - 0.6), h1 - 0.8
		for i, reed in { { 0, 0, 3.4, 6 }, { 0.5, -0.4, 2.7, -8 }, { -0.4, -0.6, 2.2, 12 }, { 0.2, 0.5, 3, -4 } } do
			local height = reed[3]
			BuildUtil.decor(BuildUtil.part(model, {
				Name = "Reed",
				Size = Vector3.new(0.14, height, 0.14),
				CFrame = at(cx + reed[1] * corner[1], POND_BED + height / 2, czr + reed[2])
					* CFrame.Angles(math.rad(reed[4]), 0, math.rad(reed[4] * corner[1] * (if i % 2 == 0 then -1 else 1))),
				Material = Enum.Material.SmoothPlastic,
				Color = Color3.fromRGB(78, 104, 64),
			}))
		end
	end
	model.Parent = parent
end

local function buildWalls(parent: Instance, at: (number, number, number) -> CFrame)
	local size = Config.Plots.Size
	local half = size / 2
	local t = 1.0
	local wing = (size - GATE_GAP) / 2
	local wallColor = WALL

	local walls = {
		-- Back
		-- (Back and front walls stop at the side walls: overlapping corners flickered.)
		{ Vector3.new(size - t * 2, WALL_H, t), at(0, FLOOR_TOP + WALL_H / 2, half - t / 2) },
		-- Sides
		{ Vector3.new(t, WALL_H, size), at(-half + t / 2, FLOOR_TOP + WALL_H / 2, 0) },
		{ Vector3.new(t, WALL_H, size), at(half - t / 2, FLOOR_TOP + WALL_H / 2, 0) },
		-- Front wings (gate gap in the middle)
		{ Vector3.new(wing - t, FRONT_H, t), at(-(GATE_GAP / 2 + (wing - t) / 2), FLOOR_TOP + FRONT_H / 2, -half + t / 2) },
		{ Vector3.new(wing - t, FRONT_H, t), at(GATE_GAP / 2 + (wing - t) / 2, FLOOR_TOP + FRONT_H / 2, -half + t / 2) },
	}
	for _, wall in walls do
		BuildUtil.part(parent, {
			Name = "Wall",
			Size = wall[1],
			CFrame = wall[2],
			Material = Enum.Material.Slate,
			Color = wallColor,
		})
	end

	-- Capstones
	local capH = 0.32
	local caps = {
		{ Vector3.new(size - (t + 0.25) * 2, capH, t + 0.25), at(0, FLOOR_TOP + WALL_H + capH / 2, half - t / 2) },
		{ Vector3.new(t + 0.25, capH, size), at(-half + t / 2, FLOOR_TOP + WALL_H + capH / 2, 0) },
		{ Vector3.new(t + 0.25, capH, size), at(half - t / 2, FLOOR_TOP + WALL_H + capH / 2, 0) },
		{ Vector3.new(wing, capH, t + 0.25), at(-(GATE_GAP / 2 + wing / 2), FLOOR_TOP + FRONT_H + capH / 2, -half + t / 2) },
		{ Vector3.new(wing, capH, t + 0.25), at(GATE_GAP / 2 + wing / 2, FLOOR_TOP + FRONT_H + capH / 2, -half + t / 2) },
	}
	for _, cap in caps do
		BuildUtil.part(parent, {
			Name = "Capstone",
			Size = cap[1],
			CFrame = cap[2],
			Material = Enum.Material.Basalt,
			Color = WALL_PILLAR,
		})
	end
end

-- Imported talismans, cycled along the walls.
local OFUDA_PROPS = { "OfudaDemon", "OfudaFear", "OfudaMisfortune" }

-- A paper seal (ofuda) on a wall: `cframe` is the wall face point, facing into the chamber.
local function buildOfuda(parent: Instance, cframe: CFrame, variant: number)
	local propId = OFUDA_PROPS[(variant - 1) % #OFUDA_PROPS + 1]
	if MapProps.has(propId) then
		local _, height = MapPropConfig.size(propId)
		MapProps.build(parent, propId, cframe * CFrame.new(0, -height / 2, -0.06))
		return
	end
	local paper = BuildUtil.decor(BuildUtil.part(parent, {
		Name = "Ofuda",
		Size = Vector3.new(1, 2.6, 0.06),
		CFrame = cframe * CFrame.new(0, 0, -0.04),
		Material = Enum.Material.Fabric,
		Color = PAPER,
	}))
	local label = BuildUtil.surfaceText(paper, Enum.NormalId.Front, "封", SEAL_INK)
	label.Font = Enum.Font.Arial
end

-- Buttresses along the walls with a seal between each pair, so the yard reads as a sealed vault.
local function buildWallSeals(parent: Instance, at: (number, number, number) -> CFrame)
	local half = Config.Plots.Size / 2
	local inner = half - 1
	local spacing = 22
	local pillarH = WALL_H + 1.2
	local runs = {
		-- {start, along, face}: start corner, direction along the wall, direction into the chamber.
		{ Vector3.new(-half, 0, inner), Vector3.new(1, 0, 0), Vector3.new(0, 0, -1) },
		{ Vector3.new(-inner, 0, -half), Vector3.new(0, 0, 1), Vector3.new(1, 0, 0) },
		{ Vector3.new(inner, 0, -half), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0) },
	}
	local seals = 0
	local lastPillar = Config.Plots.Size / spacing
	for _, run in runs do
		local start, along, face = run[1], run[2], run[3]
		local inward = at(face.X, 0, face.Z).Position - at(0, 0, 0).Position
		for i = 0, lastPillar do
			local p = start + along * (i * spacing)
			BuildUtil.part(parent, {
				Name = "WallPillar",
				Size = Vector3.new(2.4, pillarH, 2.4),
				CFrame = at(p.X + face.X * 0.7, FLOOR_TOP + pillarH / 2, p.Z + face.Z * 0.7),
				Material = Enum.Material.Basalt,
				Color = WALL_PILLAR,
			})
			-- Iron chains hang down the inner face of the middle pillars (not the corners).
			if i > 0 and i < lastPillar and MapProps.has("IronChain") then
				local _, chainH = MapPropConfig.size("IronChain")
				local hang = at(p.X + face.X * 2.05, FLOOR_TOP + WALL_H - chainH - 0.2, p.Z + face.Z * 2.05)
				MapProps.build(parent, "IronChain", CFrame.lookAt(hang.Position, hang.Position + inward))
			end
			local mid = p + along * (spacing / 2)
			-- The back wall's seal behind the Resonator hall gives way to its screen.
			local behindHall = face.Z < 0 and math.abs(mid.X) < HALL_SCREEN_W / 2 + 1
			if i * spacing < Config.Plots.Size - 1 and not behindHall then
				local origin = at(mid.X, FLOOR_TOP + 5, mid.Z)
				seals += 1
				buildOfuda(parent, CFrame.lookAt(origin.Position, origin.Position + inward), seals)
			end
		end
	end
end

-- Sacred rope (shimenawa) with paper streamers across the entrance, inside the gate. It hangs just
-- under the gate's lower crossbeam, tied between the posts (Dec 14: at wall height its streamers
-- hung to head height in the doorway, and testers with small avatars read it as a bar to get past).
local function buildEntranceRope(parent: Instance, at: (number, number, number) -> CFrame)
	local half = Config.Plots.Size / 2
	local z = -half + 2.2
	local posts = if MapProps.has("ShrineGate") then MapPropConfig.Props.ShrineGate.Posts else nil
	-- The fallback gate's LowerBeam is 1 high at FLOOR_TOP + 11.2; its pillars stand at +-8.
	local beam = if posts then posts.Beam else 10.7
	local span = if posts then posts.Outer * 2 else 16
	local y = FLOOR_TOP + beam - 0.5
	BuildUtil.decor(BuildUtil.cylinder(parent, at(0, y, z) * CFrame.Angles(0, 0, math.rad(90)), span, 0.9, {
		Name = "Shimenawa",
		Material = Enum.Material.Fabric,
		Color = ROPE,
	}))
	for i = -3, 3 do
		local x = i * (GATE_GAP / 8)
		local streamer = if i % 2 == 0 then 1.8 else 1.1
		BuildUtil.decor(BuildUtil.part(parent, {
			Name = "Shide",
			Size = Vector3.new(0.5, streamer, 0.05),
			CFrame = at(x, y - 0.4 - streamer / 2, z),
			Material = Enum.Material.Fabric,
			Color = PAPER,
		}))
	end
end

-- Mirror Court (Dec 11, Denis picked it over a bridge and an entry court; with GPT 6.2): the bronze
-- binding circle is gone ("random circle, nothing too satisfying"). Each pedestal row stands on a
-- long display platform level with the lanes, edged in pale stone on the outside and the ends, so
-- the relics read as a displayed set instead of columns scattered on a dark floor. Raked pale
-- gravel with a few rocks fills the dead floor between the rows and the walls, and a low stone
-- ledge with two small lanterns closes the head of the pond in front of the Golden Pedestal.
local ROW_Z0, ROW_Z1 = -32, 12 -- the platform runs past the first and last pedestal's socket
local ROW_X0, ROW_X1 = 15, 23 -- from the lane's outer edge to past the pedestal sockets
local ROW_STONE = Color3.fromRGB(96, 92, 108)
local ROW_EDGE = Color3.fromRGB(167, 151, 134)
local GRAVEL = Color3.fromRGB(110, 105, 109)
local GRAVEL_RAKE = Color3.fromRGB(86, 82, 90)

local function buildDisplayRows(parent: Instance, at: (number, number, number) -> CFrame)
	local model = Instance.new("Model")
	model.Name = "DisplayRows"
	local length = ROW_Z1 - ROW_Z0
	local width = ROW_X1 - ROW_X0
	local midZ = (ROW_Z0 + ROW_Z1) / 2
	local curb = 0.5
	for _, side in { -1, 1 } do
		local midX = side * (ROW_X0 + ROW_X1) / 2
		-- Top at FLOOR_TOP + 0.16, level with the lanes and just under the pedestal sockets (+0.2).
		BuildUtil.part(model, {
			Name = "RowSlab",
			Size = Vector3.new(width, 0.2, length),
			CFrame = at(midX, FLOOR_TOP + 0.06, midZ),
			Material = Enum.Material.Slate,
			Color = ROW_STONE,
		})
		-- Pale edge on the outer side and both ends (the lane is the inner edge).
		for _, edge in {
			{ curb, length + curb * 2, side * (ROW_X1 + curb / 2), midZ },
			{ width, curb, midX, ROW_Z0 - curb / 2 },
			{ width, curb, midX, ROW_Z1 + curb / 2 },
		} do
			BuildUtil.part(model, {
				Name = "RowEdge",
				Size = Vector3.new(edge[1], 0.34, edge[2]),
				CFrame = at(edge[3], FLOOR_TOP + 0.17, edge[4]),
				Material = Enum.Material.Slate,
				Color = ROW_EDGE,
			})
		end
	end
	model.Parent = parent
end

local function buildResonatorTerrace(parent: Instance, at: (number, number, number) -> CFrame)
	local half = Config.Plots.Size / 2
	local depth = 22
	local width = 36
	local z = half - depth / 2 - 2

	BuildUtil.part(parent, {
		Name = "Terrace",
		Size = Vector3.new(width, TERRACE_H, depth),
		CFrame = at(0, FLOOR_TOP + TERRACE_H / 2, z),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(80, 82, 90),
	})

	for i = 1, 3 do
		local stepH = TERRACE_H / 3
		local stepD = 1.6
		local y = FLOOR_TOP + stepH * (i - 0.5)
		local stepZ = z - depth / 2 - stepD * (4 - i) + stepD / 2
		BuildUtil.part(parent, {
			Name = "TerraceStep",
			Size = Vector3.new(width * 0.55, stepH, stepD),
			CFrame = at(0, y, stepZ),
			Material = Enum.Material.Concrete,
			Color = STONE_TRIM,
		})
	end

	local railH = 1.1
	for _, side in { -1, 1 } do
		BuildUtil.part(parent, {
			Name = "TerraceRail",
			Size = Vector3.new(0.5, railH, depth - 2),
			CFrame = at(side * (width / 2 - 0.4), FLOOR_TOP + TERRACE_H + railH / 2, z),
			Material = Enum.Material.Slate,
			Color = Color3.fromRGB(78, 80, 90),
		})
	end

	-- Dec 11: a pale nosing so the terrace edge reads from the gate, and a paper lantern at each
	-- front corner (glowing paper, no light: lights here patched the floor before).
	local front = z - depth / 2
	BuildUtil.decor(BuildUtil.part(parent, {
		Name = "TerraceNosing",
		Size = Vector3.new(width, 0.08, 0.7),
		CFrame = at(0, FLOOR_TOP + TERRACE_H + 0.04, front + 0.35),
		Material = Enum.Material.Slate,
		Color = PALE_STONE,
	}))
	for _, side in { -1, 1 } do
		local x = side * (width / 2 - 2.6)
		local lz = front + 1.6
		local top = FLOOR_TOP + TERRACE_H
		BuildUtil.part(parent, {
			Name = "AndonPost",
			Size = Vector3.new(0.45, 2.4, 0.45),
			CFrame = at(x, top + 1.2, lz),
			Material = Enum.Material.Wood,
			Color = LACQUER,
		})
		BuildUtil.decor(BuildUtil.part(parent, {
			Name = "AndonPaper",
			Size = Vector3.new(1.3, 1.7, 1.3),
			CFrame = at(x, top + 3.25, lz),
			Material = Enum.Material.Neon,
			Color = PAPER_GLOW,
			Transparency = 0.45,
		}))
		BuildUtil.decor(BuildUtil.part(parent, {
			Name = "AndonCap",
			Size = Vector3.new(1.8, 0.3, 1.8),
			CFrame = at(x, top + 4.25, lz),
			Material = Enum.Material.Wood,
			Color = LACQUER,
		}))
	end
end

-- Dec 11 (GPT 6.2: the gate view had no destination): an open shrine hall over the Resonator. Red
-- posts, tie beams, a shallow tiled gable with gold ridge ends and a sacred
-- rope across the front, and a violet screen on the back wall behind the monument. The front
-- posts stand on the floor before the terrace and the roof only starts behind the monument: the
-- top Resonator tier has a 16.5-stud crystal and a sky beam that must stay open to the sky.
local HALL_X = 11
local HALL_FRONT, HALL_BACK = 24, 46.2
local HALL_POST_H = 14.6 -- above the terrace top
local HALL_ROOF_FRONT = 32.8 -- the roof's front eave, clear of the crystal (radius 4.5 at z 28)
-- The owner's crest on the hall's front beam (diameter) and the seal banners beside it.
local HALL_CREST_D = 4.6
local BANNER_RED = Color3.fromRGB(150, 30, 42)
local function buildResonatorHall(parent: Instance, at: (number, number, number) -> CFrame)
	local model = Instance.new("Model")
	model.Name = "ResonatorHall"
	local base = FLOOR_TOP + TERRACE_H
	for _, z in { HALL_FRONT, HALL_BACK } do
		-- Front posts stand on the floor in front of the terrace, back ones on the terrace.
		local foot = if z == HALL_FRONT then FLOOR_TOP else base
		local height = base + HALL_POST_H - foot
		for _, side in { -1, 1 } do
			BuildUtil.part(model, {
				Name = "HallPost",
				Size = Vector3.new(1.1, height, 1.1),
				CFrame = at(side * HALL_X, foot + height / 2, z),
				Material = Enum.Material.Wood,
				Color = GATE_RED,
			})
		end
		-- The front beam sits on the posts' gate side: the top tier's torii lintel reaches z 24.52.
		local beamZ = if z == HALL_FRONT then z - 0.2 else z
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "HallBeam",
			Size = Vector3.new(HALL_X * 2 + 2, 0.9, if z == HALL_FRONT then 0.8 else 1),
			CFrame = at(0, base + HALL_POST_H - 0.2, beamZ),
			Material = Enum.Material.Wood,
			Color = LACQUER,
		}))
	end
	for _, side in { -1, 1 } do
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "HallBeam",
			Size = Vector3.new(1, 0.9, HALL_BACK - HALL_FRONT - 1),
			CFrame = at(side * HALL_X, base + HALL_POST_H - 0.2, (HALL_FRONT + HALL_BACK) / 2),
			Material = Enum.Material.Wood,
			Color = LACQUER,
		}))
	end
	-- Batch 3: the owner's crest standing on the front beam (a metal ring round a lacquer disc with
	-- their symbol; BaseDecorService paints it, metal by Rebirths) and two seal banners hanging
	-- under the beam behind the rope, shown from Rebirth 3.
	local crest = Instance.new("Model")
	crest.Name = "HallCrest"
	local beamTop = base + HALL_POST_H + 0.25
	local crestAt = at(0, beamTop + HALL_CREST_D / 2, HALL_FRONT - 0.2) * CFrame.Angles(math.rad(90), 0, 0)
	BuildUtil.decor(BuildUtil.cylinder(crest, crestAt, 0.45, HALL_CREST_D, {
		Name = "CrestRim",
		Material = Enum.Material.Wood,
		Color = WOOD,
	}))
	BuildUtil.decor(BuildUtil.cylinder(crest, crestAt, 0.55, HALL_CREST_D - 0.7, {
		Name = "CrestFace",
		Material = Enum.Material.Wood,
		Color = LACQUER,
	}))
	-- The symbol is on an invisible flat plate just in front of the disc: a SurfaceGui on a
	-- cylinder's round face shows mirrored (Studio check, Dec 11).
	local plate = BuildUtil.decor(BuildUtil.part(crest, {
		Name = "CrestPlate",
		Size = Vector3.new(HALL_CREST_D - 0.7, HALL_CREST_D - 0.7, 0.05),
		CFrame = at(0, beamTop + HALL_CREST_D / 2, HALL_FRONT - 0.52),
		Transparency = 1,
	}))
	local glyph = BuildUtil.surfaceText(plate, Enum.NormalId.Front, BaseDecor.SealGlyph, PAPER)
	glyph.Name = "Glyph"
	glyph.FontFace = CREST_FONT
	glyph.Size = UDim2.fromScale(0.8, 0.8)
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	local bannerH = 5.4
	for _, side in { -1, 1 } do
		local banner = BuildUtil.decor(BuildUtil.part(crest, {
			Name = "CrestBanner",
			Size = Vector3.new(1.5, bannerH, 0.08),
			CFrame = at(side * 8.6, base + HALL_POST_H - 0.65 - bannerH / 2, HALL_FRONT - 0.2),
			Material = Enum.Material.Fabric,
			Color = BANNER_RED,
			Transparency = 1,
		}))
		local mark = BuildUtil.surfaceText(banner, Enum.NormalId.Front, BaseDecor.SealGlyph, GOLD)
		mark.Name = "Glyph"
		mark.FontFace = CREST_FONT
		mark.Size = UDim2.fromScale(0.9, 0.3)
		mark.Position = UDim2.fromScale(0.05, 0.12)
		local markGui = mark.Parent :: SurfaceGui
		markGui.Enabled = false
	end
	crest.Parent = model

	-- Gable roof behind the monument, ridge across the plot (X): a short slope toward the gate and
	-- a longer one out over the back wall.
	local eave = base + HALL_POST_H + 0.6
	local rise = 2.6
	local ridgeZ = 39.6
	local backEave = Config.Plots.Size / 2 - 0.4
	for _, run in { ridgeZ - HALL_ROOF_FRONT, -(backEave - ridgeZ) } do
		local slope = math.atan2(rise, math.abs(run))
		local length = math.sqrt(run * run + rise * rise)
		local dir = if run > 0 then -1 else 1
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "HallRoof",
			Size = Vector3.new(HALL_X * 2 + 5.5, 0.7, length),
			CFrame = at(0, eave + rise / 2, ridgeZ - run / 2) * CFrame.Angles(dir * slope, 0, 0),
			Material = Enum.Material.Slate,
			Color = ROOF_TILE,
		}))
	end
	local ridge = BuildUtil.decor(BuildUtil.part(model, {
		Name = "HallRidge",
		Size = Vector3.new(HALL_X * 2 + 5.5, 0.6, 1.1),
		CFrame = at(0, eave + rise + 0.3, ridgeZ),
		Material = Enum.Material.Slate,
		Color = WALL_PILLAR,
	}))
	-- A soft violet light under the roof so the monument and screen read from the gate. It hangs
	-- from an attachment on the ridge (no extra part) and MapLightLOD switches it off far away.
	local glowAt = Instance.new("Attachment")
	glowAt.Name = "HallGlow"
	glowAt.CFrame = ridge.CFrame:ToObjectSpace(at(0, base + 9, 37))
	glowAt.Parent = ridge
	CollectionService:AddTag(BuildUtil.light(glowAt :: any, Color3.fromRGB(196, 176, 255), 16, 1.3), "MapLight")
	-- King posts from the side beams up to the ridge, so the gable sits on the frame.
	for _, side in { -1, 1 } do
		local from = base + HALL_POST_H + 0.25
		local to = eave + rise - 0.2
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "HallStrut",
			Size = Vector3.new(0.7, to - from, 0.7),
			CFrame = at(side * HALL_X, (from + to) / 2, ridgeZ),
			Material = Enum.Material.Wood,
			Color = LACQUER,
		}))
	end
	for _, side in { -1, 1 } do
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "HallRidgeEnd",
			Size = Vector3.new(0.9, 1.3, 1.3),
			CFrame = at(side * (HALL_X + 2.75), eave + rise + 0.55, ridgeZ),
			Material = Enum.Material.Metal,
			Color = GOLD,
		}))
	end
	-- Sacred rope with paper streamers across the open front.
	local ropeY = base + HALL_POST_H - 1.1
	BuildUtil.decor(BuildUtil.cylinder(model, at(0, ropeY, HALL_FRONT - 0.7) * CFrame.Angles(0, 0, math.rad(90)), HALL_X * 2 - 1, 0.8, {
		Name = "HallRope",
		Material = Enum.Material.Fabric,
		Color = ROPE,
	}))
	for i = -1, 1 do
		local streamer = if i == 0 then 1.5 else 1.1
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "HallShide",
			Size = Vector3.new(0.5, streamer, 0.05),
			CFrame = at(i * 6, ropeY - 0.35 - streamer / 2, HALL_FRONT - 0.7),
			Material = Enum.Material.Fabric,
			Color = PAPER,
		}))
	end
	-- The screen on the back wall, framed top and bottom in gold.
	local wallFace = Config.Plots.Size / 2 - 1
	local screenH = 6.5
	BuildUtil.decor(BuildUtil.part(model, {
		Name = "HallScreen",
		Size = Vector3.new(HALL_SCREEN_W, screenH, 0.25),
		CFrame = at(0, base + 0.4 + screenH / 2, wallFace - 0.15),
		Material = Enum.Material.Fabric,
		Color = SCREEN_VIOLET,
	}))
	for _, y in { base + 0.4, base + 0.4 + screenH } do
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "HallScreenTrim",
			Size = Vector3.new(HALL_SCREEN_W + 0.4, 0.25, 0.35),
			CFrame = at(0, y, wallFace - 0.2),
			Material = Enum.Material.Metal,
			Color = GOLD,
		}))
	end
	model.Parent = parent
end

-- Dec 11: a tiled roof along the tops of the back and side walls (an inner slope and a
-- ridge), so the enclosure reads as shrine walls instead of flat slabs.
local function buildWallRoofs(parent: Instance, at: (number, number, number) -> CFrame)
	local size = Config.Plots.Size
	local half = size / 2
	local top = FLOOR_TOP + WALL_H + 0.32
	local tilt = math.rad(22)
	local runs = {
		-- {center x, center z, length, along X?}
		{ 0, half - 0.5, size, true },
		-- Side runs stop where the back run starts, so the corners do not overlap.
		{ -half + 0.5, -0.725 / 2, size - 0.725, false },
		{ half - 0.5, -0.725 / 2, size - 0.725, false },
	}
	for _, run in runs do
		local cx, cz, length, alongX = run[1], run[2], run[3], run[4]
		-- Inner slope only (part budget): the yard side is the one players look at.
		local inward = if alongX then -1 elseif cx < 0 then 1 else -1
		for _, dir in { inward } do
			local offset = dir * 0.62
			local cframe = if alongX
				then at(cx, top + 0.18, cz + offset) * CFrame.Angles(dir * tilt, 0, 0)
				else at(cx + offset, top + 0.18, cz) * CFrame.Angles(0, 0, -dir * tilt)
			BuildUtil.decor(BuildUtil.part(parent, {
				Name = "WallTile",
				-- Side tiles stop at the back tiles' inner edge.
				Size = if alongX then Vector3.new(length, 0.22, 1.4) else Vector3.new(1.4, 0.22, length - 1.2),
				CFrame = if alongX then cframe else cframe * CFrame.new(0, 0, -0.6),
				Material = Enum.Material.Slate,
				Color = ROOF_TILE,
			}))
		end
		BuildUtil.decor(BuildUtil.part(parent, {
			Name = "WallRidge",
			Size = if alongX then Vector3.new(length, 0.3, 0.45) else Vector3.new(0.45, 0.3, length),
			CFrame = at(cx, top + 0.46, cz),
			Material = Enum.Material.Slate,
			Color = WALL_PILLAR,
		}))
	end
end

-- Dec 11: each corner gets its own footprint so the features read as places, not props dropped
-- on the tiles: a stone-edged bed (gravel, moss or pale stone) under the Seal Shrine, the garden
-- and the Great Altar, a pale collar and a crest at the Showcase, and small rock and lily clusters.
local function bed(parent: Instance, at: (number, number, number) -> CFrame, name: string, cx: number, cz: number, sx: number, sz: number, material: Enum.Material, color: Color3, curbColor: Color3?): BasePart
	local ground = BuildUtil.part(parent, {
		Name = name,
		Size = Vector3.new(sx, 0.1, sz),
		CFrame = at(cx, FLOOR_TOP + 0.1, cz),
		Material = material,
		Color = color,
	})
	local curb = 0.45
	for _, edge in {
		{ sx + curb * 2, curb, 0, sz / 2 + curb / 2 },
		{ sx + curb * 2, curb, 0, -(sz / 2 + curb / 2) },
		{ curb, sz, sx / 2 + curb / 2, 0 },
		{ curb, sz, -(sx / 2 + curb / 2), 0 },
	} do
		BuildUtil.part(parent, {
			Name = name .. "Curb",
			Size = Vector3.new(edge[1], 0.32, edge[2]),
			CFrame = at(cx + edge[3], FLOOR_TOP + 0.16, cz + edge[4]),
			Material = Enum.Material.Slate,
			Color = curbColor or PALE_STONE,
		})
	end
	return ground
end

-- Dec 12 (Denis: the gravel beds and gardens were too dark to see, only the Sakura tree had a
-- light): a dim, shadowless moonlight hanging over a bed, offset (dx, dz) from its centre.
-- An Attachment on the bed itself, so no extra parts.
local BED_LIGHT = Color3.fromRGB(176, 184, 232)
local function bedLight(ground: BasePart, dx: number, dz: number, height: number, range: number, brightness: number)
	local attachment = Instance.new("Attachment")
	attachment.Name = "BedLight"
	attachment.Position = Vector3.new(dx, height, dz)
	local light = Instance.new("PointLight")
	light.Color = BED_LIGHT
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = attachment
	attachment.Parent = ground
end

local function prop(parent: Instance, at: (number, number, number) -> CFrame, id: string, x: number, z: number, scale: number, turn: number)
	if MapProps.has(id) then
		MapProps.build(parent, id, at(x, FLOOR_TOP + 0.15, z) * CFrame.Angles(0, math.rad(turn), 0), scale)
	end
end

local function buildCornerDressing(parent: Instance, at: (number, number, number) -> CFrame)
	local plots = Config.Plots
	local model = Instance.new("Model")
	model.Name = "CornerDressing"
	-- Seal Shrine: a gravel bed, a mossy rock behind one corner and lilies by the other.
	local shrine = plots.SealShrineOffset
	bed(model, at, "ShrineBed", shrine[1], shrine[2] - 0.2, 15, 12.2, Enum.Material.Pebble, Color3.fromRGB(104, 98, 118))
	prop(model, at, "MossRock2", shrine[1] - 6, shrine[2] + 4.6, 0.7, 20)
	prop(model, at, "SpiderLilyPatch", shrine[1] + 5.6, shrine[2] + 4.6, 0.8, 0)
	-- Garden: a stone-edged bed, plain gravel until an owner's garden theme gives it its own ground
	-- (BaseDecorService recolours it).
	local garden = plots.GardenOffset
	local gardenBed = bed(model, at, "GardenBed", garden[1], garden[2], 18, 18, GARDEN_BARE.Material, GARDEN_BARE.Color, Color3.fromRGB(70, 66, 78))
	bedLight(gardenBed, 0, 0, 9, 19, 1.8)
	-- Great Altar: a pale stone bed under the plinth and its steps.
	local altar = plots.AltarOffset
	bed(model, at, "AltarBed", altar[1] - 1.5, altar[2], 20, 17, Enum.Material.Slate, Color3.fromRGB(96, 92, 108))
	-- Showcase: rocks either side of its crest.
	local showcase = plots.ShowcaseOffset
	prop(model, at, "MossRock1", showcase[1] + 10.8, showcase[2] + 4.6, 0.55, 40)
	prop(model, at, "MossRock3", showcase[1] + 10.8, showcase[2] - 4.6, 0.5, -30)
	-- Mirror Court: raked pale gravel between each display row and the side wall, from behind the
	-- Showcase and the Seal Shrine to before the garden and the Altar, with two rocks in each.
	-- Four raked lines along each bed keep the big pale area from reading as an empty slab.
	for _, side in { -1, 1 } do
		local gravel = bed(model, at, "CourtGravel", side * 35, -5, 15, 38, Enum.Material.Pebble, GRAVEL, ROW_EDGE)
		-- Two lights along the bed, over its two rocks.
		bedLight(gravel, 0, -9, 6, 17, 1.8)
		bedLight(gravel, 0, 11, 6, 17, 1.8)
		for _, lineX in { 29.5, 33, 37, 40.5 } do
			BuildUtil.decor(BuildUtil.part(model, {
				Name = "CourtRake",
				Size = Vector3.new(0.22, 0.04, 37),
				CFrame = at(side * lineX, FLOOR_TOP + 0.17, -5),
				Material = Enum.Material.Pebble,
				Color = GRAVEL_RAKE,
			}))
		end
		prop(model, at, "MossRock3", side * 36.5, -14, 1, side * 25)
		prop(model, at, "MossRock2", side * 32, 7, 0.95, side * -40)
	end
	model.Parent = parent
end

local function buildLantern(parent: Instance, at: (number, number, number) -> CFrame, x: number, z: number)
	if MapProps.has("StoneLantern") then
		MapProps.build(parent, "StoneLantern", at(x, FLOOR_TOP, z))
		return
	end
	BuildUtil.part(parent, {
		Name = "LanternPost",
		Size = Vector3.new(0.55, 3.2, 0.55),
		CFrame = at(x, FLOOR_TOP + 1.6, z),
		Material = Enum.Material.Wood,
		Color = WOOD,
	})
	local lamp = BuildUtil.decor(BuildUtil.part(parent, {
		Name = "Lantern",
		Size = Vector3.new(1.1, 1.3, 1.1),
		CFrame = at(x, FLOOR_TOP + 3.5, z),
		Material = Enum.Material.Neon,
		Color = WARM,
		Transparency = 0.15,
	}))
	BuildUtil.light(lamp, Color3.fromRGB(255, 200, 120), 18, 1.1)
end

-- Mirror Court: a low stone ledge closing the head of the pond, in front of the Golden Pedestal,
-- with a small amber lantern at each end, so the water ends at something instead of just stopping.
local function buildPoolHead(parent: Instance, at: (number, number, number) -> CFrame)
	local half, _, z1 = pondRect()
	local model = Instance.new("Model")
	model.Name = "PoolHead"
	local width = half * 2 + 0.6
	BuildUtil.part(model, {
		Name = "Ledge",
		Size = Vector3.new(width, 0.5, 1.6),
		CFrame = at(0, FLOOR_TOP + 0.3, z1 - 0.6),
		Material = Enum.Material.Slate,
		Color = ROW_STONE,
	})
	BuildUtil.decor(BuildUtil.part(model, {
		Name = "LedgeCap",
		Size = Vector3.new(width + 0.2, 0.14, 1.8),
		CFrame = at(0, FLOOR_TOP + 0.62, z1 - 0.6),
		Material = Enum.Material.Slate,
		Color = ROW_EDGE,
	}))
	for _, side in { -1, 1 } do
		local x = side * (half - 0.4)
		local base = FLOOR_TOP + 0.69
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "LampFoot",
			Size = Vector3.new(0.9, 0.5, 0.9),
			CFrame = at(x, base + 0.25, z1 - 0.6),
			Material = Enum.Material.Slate,
			Color = STONE_DARK,
		}))
		local window = BuildUtil.decor(BuildUtil.part(model, {
			Name = "LampWindow",
			Size = Vector3.new(0.75, 0.75, 0.75),
			CFrame = at(x, base + 0.88, z1 - 0.6),
			Material = Enum.Material.Neon,
			Color = Color3.fromRGB(255, 168, 82),
			Transparency = 0.25,
		}))
		BuildUtil.light(window, Color3.fromRGB(255, 200, 130), 10, 0.8)
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "LampCap",
			Size = Vector3.new(1.25, 0.25, 1.25),
			CFrame = at(x, base + 1.38, z1 - 0.6),
			Material = Enum.Material.Slate,
			Color = STONE_DARK,
		}))
	end
	model.Parent = parent
end

local function buildCornerLanterns(parent: Instance, at: (number, number, number) -> CFrame)
	local half = Config.Plots.Size / 2
	local inset = 3.5
	buildLantern(parent, at, -half + inset, -half + inset)
	buildLantern(parent, at, half - inset, -half + inset)
	buildLantern(parent, at, -half + inset, half - inset)
	buildLantern(parent, at, half - inset, half - inset)
	-- Flanking the gate
	buildLantern(parent, at, -GATE_GAP / 2 - 2, -half + 4)
	buildLantern(parent, at, GATE_GAP / 2 + 2, -half + 4)
end

-- Seal Shrine (front-left, facing the street): a small hokora with a lit plaque for the owner's
-- name and seal rank (PlotService fills it), and the owner's prompt for the pedestal upgrades
-- (opens the Shrine menu; the client shows it to the owner only).
local function buildSealShrine(parent: Instance, at: (number, number, number) -> CFrame)
	local offset = Config.Plots.SealShrineOffset
	local x, z = offset[1], offset[2]
	local model = Instance.new("Model")
	model.Name = "SealShrine"
	BuildUtil.part(model, {
		Name = "Base",
		Size = Vector3.new(9, 1, 6),
		CFrame = at(x, FLOOR_TOP + 0.5, z),
		Material = Enum.Material.Basalt,
		Color = WALL_PILLAR,
	})
	BuildUtil.part(model, {
		Name = "Hokora",
		Size = Vector3.new(5, 4.4, 3.6),
		CFrame = at(x, FLOOR_TOP + 1 + 2.2, z + 0.8),
		Material = Enum.Material.Wood,
		Color = WOOD,
	})
	BuildUtil.part(model, {
		Name = "Roof",
		Size = Vector3.new(6.6, 0.6, 5),
		CFrame = at(x, FLOOR_TOP + 1 + 4.7, z + 0.6) * CFrame.Angles(math.rad(-8), 0, 0),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(56, 48, 66),
	})
	for _, side in { -1, 1 } do
		BuildUtil.part(model, {
			Name = "Post",
			Size = Vector3.new(0.5, 5.6, 0.5),
			CFrame = at(x + side * 3.6, FLOOR_TOP + 1 + 2.8, z - 2.2),
			Material = Enum.Material.Wood,
			Color = GATE_RED,
		})
	end
	-- Plaque on the street side (-Z), lit from inside.
	local plaque = BuildUtil.part(model, {
		Name = "Plaque",
		Size = Vector3.new(6.6, 2.6, 0.3),
		CFrame = at(x, FLOOR_TOP + 1 + 3.6, z - 2.3),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(30, 24, 26),
	})
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PlaqueGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Parent = plaque
	for _, row in { { "OwnerName", 0.06, 0.5, "Unclaimed" }, { "SealRank", 0.56, 0.36, "" } } do
		local label = Instance.new("TextLabel")
		label.Name = row[1]
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.04, row[2])
		label.Size = UDim2.fromScale(0.92, row[3])
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.Text = row[4]
		label.TextColor3 = Color3.fromRGB(255, 236, 200)
		label.TextStrokeTransparency = 0.4
		label.Parent = gui
	end
	local lamp = BuildUtil.decor(BuildUtil.part(model, {
		Name = "ShrineLamp",
		Size = Vector3.new(1.2, 1.4, 1.2),
		CFrame = at(x, FLOOR_TOP + 1 + 1.2, z - 1.6),
		Material = Enum.Material.Neon,
		Color = WARM,
		Transparency = 0.1,
	}))
	BuildUtil.light(lamp, Color3.fromRGB(255, 200, 130), 18, 2)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UpgradePrompt"
	prompt.ActionText = "Upgrade pedestals"
	prompt.ObjectText = "Seal Shrine"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpensMenu", "Shrine")
	prompt:SetAttribute("OwnerOnly", true)
	prompt.Parent = lamp
	model.Parent = parent
end

-- Great Altar (back-right): a raised stone plinth with steps toward the aisle. The owner's best
-- Huge or Titanic relic rests on it (BaseDecorService); empty, it shows a sealed stone.
local ALTAR_TOP = 3.2

local function buildAltar(parent: Instance, at: (number, number, number) -> CFrame)
	local offset = Config.Plots.AltarOffset
	local x, z = offset[1], offset[2]
	local model = Instance.new("Model")
	model.Name = "GreatAltar"
	BuildUtil.part(model, {
		Name = "Plinth",
		Size = Vector3.new(13, ALTAR_TOP, 13),
		CFrame = at(x, FLOOR_TOP + ALTAR_TOP / 2, z),
		Material = Enum.Material.Basalt,
		Color = Color3.fromRGB(48, 44, 58),
	})
	BuildUtil.part(model, {
		Name = "Cap",
		Size = Vector3.new(13.6, 0.4, 13.6),
		CFrame = at(x, FLOOR_TOP + ALTAR_TOP + 0.2, z),
		Material = Enum.Material.Slate,
		Color = STONE_TRIM,
	})
	for i = 1, 3 do
		local h = ALTAR_TOP * i / 4
		BuildUtil.part(model, {
			Name = "Step",
			Size = Vector3.new(1.6, h, 7),
			CFrame = at(x - 6.5 - (4 - i) * 1.6 + 0.8, FLOOR_TOP + h / 2, z),
			Material = Enum.Material.Concrete,
			Color = STONE_TRIM,
		})
	end
	BuildUtil.decor(BuildUtil.cylinder(model, at(x, FLOOR_TOP + ALTAR_TOP + 0.45, z), 0.1, 9, {
		Name = "AltarRing",
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 205, 110),
		Transparency = 0.45,
	}))
	local anchor = BuildUtil.decor(BuildUtil.part(model, {
		Name = "AltarAnchor",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = at(x, FLOOR_TOP + ALTAR_TOP + 0.4, z),
		Transparency = 1,
	}))
	local stone = BuildUtil.part(model, {
		Name = "SealedStone",
		Size = Vector3.new(3, 3.6, 3),
		CFrame = at(x, FLOOR_TOP + ALTAR_TOP + 0.4 + 1.8, z) * CFrame.Angles(0, math.rad(45), 0),
		Material = Enum.Material.Slate,
		Color = STONE_DARK,
	})
	-- Dec 11: a stepped backboard on the wall side with red posts either side, framing the relic.
	local backX = x + 7.4
	for tier, spec in { { 7.5, 11 }, { 1.4, 8 }, { 1, 4.6 } } do
		local below = if tier == 1 then 0 elseif tier == 2 then 7.5 else 8.9
		BuildUtil.part(model, {
			Name = "Backboard",
			Size = Vector3.new(0.6, spec[1], spec[2]),
			CFrame = at(backX, FLOOR_TOP + below + spec[1] / 2, z),
			Material = Enum.Material.Wood,
			Color = LACQUER,
		})
	end
	BuildUtil.decor(BuildUtil.part(model, {
		Name = "BackboardGem",
		Size = Vector3.new(0.1, 1.1, 1.1),
		CFrame = at(backX - 0.35, FLOOR_TOP + 8.2, z) * CFrame.Angles(math.rad(45), 0, 0),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 205, 110),
		Transparency = 0.3,
	}))
	for _, side in { -1, 1 } do
		BuildUtil.part(model, {
			Name = "AltarPost",
			Size = Vector3.new(0.9, 9, 0.9),
			CFrame = at(backX - 0.2, FLOOR_TOP + 4.5, z + side * 7.3),
			Material = Enum.Material.Wood,
			Color = GATE_RED,
		})
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "AltarPostCap",
			Size = Vector3.new(1.2, 0.4, 1.2),
			CFrame = at(backX - 0.2, FLOOR_TOP + 9.2, z + side * 7.3),
			Material = Enum.Material.Metal,
			Color = GOLD,
		}))
	end
	-- Only up close: from afar all 8 altars' signs piled over the pedestal labels (Dec 5 audit).
	local altarLabel = BuildUtil.billboard(anchor, "Huge & Titanic finds rest here", 12, 1.4, 6, Color3.fromRGB(255, 215, 150))
	local altarGui = altarLabel.Parent :: BillboardGui
	altarGui.MaxDistance = 35
	-- A low gold glow on the plinth top, lit or empty.
	BuildUtil.light(anchor, Color3.fromRGB(255, 205, 120), 14, 1.2)
	stone.CanCollide = false
	model.Parent = parent
end

function PlotBuilder.Build(index: number, cframe: CFrame, parent: Instance): Model
	local size = Config.Plots.Size
	local function at(x: number, y: number, z: number): CFrame
		return cframe * CFrame.new(x, y, z)
	end

	local model = Instance.new("Model")
	model.Name = "Plot" .. index
	model:SetAttribute("PlotIndex", index)

	-- The plot's pivot part: invisible, so the pond can show through the slab pieces below.
	local base = BuildUtil.decor(BuildUtil.part(model, {
		Name = "Base",
		Size = Vector3.new(size, 1, size),
		CFrame = at(0, 0.5, 0),
		Transparency = 1,
	}))
	slabAroundPond(model, at, size / 2, 0.5, {
		Name = "BaseSlab",
		Size = Vector3.new(0, 1, 0),
		Material = Enum.Material.Slate,
		Color = STONE_DARK,
	})

	buildCourtyardFloor(model, at)
	buildPool(model, at)
	buildDisplayRows(model, at)
	buildWalls(model, at)
	buildWallSeals(model, at)
	buildEntranceRope(model, at)
	buildGate(model, at)
	buildResonatorTerrace(model, at)
	buildResonatorHall(model, at)
	buildWallRoofs(model, at)
	buildCornerDressing(model, at)
	buildResonator(model, at, FLOOR_TOP + TERRACE_H)
	buildShowcasePodium(model, at)
	buildCornerLanterns(model, at)
	buildPoolHead(model, at)
	buildSealShrine(model, at)
	buildAltar(model, at)
	-- The owner's garden goes here (BaseDecorService); unclaimed shrines keep the corner bare.
	local garden = BuildUtil.decor(BuildUtil.part(model, {
		Name = "GardenAnchor",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = at(Config.Plots.GardenOffset[1], FLOOR_TOP, Config.Plots.GardenOffset[2]),
		Transparency = 1,
	}))
	garden.CanCollide = false

	local pedestals = Instance.new("Folder")
	pedestals.Name = "Pedestals"
	pedestals.Parent = model
	for slot = 1, Config.Plots.MaxPedestals do
		buildPedestal(pedestals, at, slot)
	end
	buildPedestal(pedestals, at, Config.Plots.GoldenSlot)
	PedestalVisuals.Reset(model)

	local spawnOffset = Config.Plots.SpawnOffset
	BuildUtil.decor(BuildUtil.part(model, {
		Name = "SpawnPad",
		Size = Vector3.new(6, 1, 6),
		CFrame = at(spawnOffset[1], FLOOR_TOP, spawnOffset[2]),
		Transparency = 1,
	}))

	model.PrimaryPart = base
	model.Parent = parent
	return model
end

-- Fills the pond of the plot built at `cframe` with terrain water. Run after the wild terrain:
-- WildBuilder clears the terrain above every plot. The water runs a few studs under the floor
-- round the hole, so the 4-stud voxels never leave a dry rim at the edge stones.
function PlotBuilder.FillPond(cframe: CFrame)
	local hx, h0, h1 = pondHole()
	local center = cframe * CFrame.new(0, 0, (h0 + h1) / 2)
	local bottom = -4
	local margin = 6
	workspace.Terrain:FillBlock(
		CFrame.new(center.X, (POND_SURFACE + bottom) / 2, center.Z) * center.Rotation,
		Vector3.new(hx * 2 + margin * 2, POND_SURFACE - bottom, h1 - h0 + margin * 2),
		Enum.Material.Water
	)
end

return PlotBuilder
