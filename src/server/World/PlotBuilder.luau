-- Builds one shrine plot: stone courtyard, path, walls, gate, raised resonator terrace,
-- pedestals and Showcase podium. Plot local -Z faces the hub.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
local SEAL_GLOW = Color3.fromRGB(170, 130, 245)
local CIRCLE_CENTER = { 0, -10 }

local FLOOR_TOP = 1.2
-- Width of the paved path from the gate to the front cross lane.
local PATH_W = 10
local WALL_H = 8
-- Front wall (the street side) is a low fence so the relics show from Shrine Street.
local FRONT_H = 3
local GATE_GAP = 16
local TERRACE_H = 1.0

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
			Size = Vector3.new(0.5, 0.06, math.abs(to - from)),
			CFrame = at(x, FLOOR_TOP + 0.08, (from + to) / 2),
			Material = Enum.Material.Metal,
			Color = PAD_GOLD,
		}))
	else
		local from = x + (if pedestalX > x then size / 2 else -size / 2)
		local to = pedestalX - (if pedestalX > x then 2.75 else -2.75)
		BuildUtil.decor(BuildUtil.part(model, {
			Name = "CollectLink",
			-- Between the floor top (+0.06) and the lane top (+0.15), touching neither.
			Size = Vector3.new(math.abs(to - from), 0.06, 0.5),
			CFrame = at((from + to) / 2, FLOOR_TOP + 0.08, z),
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
	BuildUtil.part(parent, {
		Name = "Floor",
		Size = Vector3.new(size - 4, 0.22, size - 4),
		CFrame = at(0, FLOOR_TOP - 0.05, 0),
		Material = Enum.Material.Limestone,
		Color = STONE,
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
			Color = STONE_DARK,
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
			Color = STONE_DARK,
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

-- Reflecting pool between the lanes: a basalt kerb around dark violet water with a few floating
-- paper lanterns (neon, no lights: many overlapping lights drop in blocky patches).
-- Deep blue-violet: the old (28, 18, 52) read as a black hole in the floor at night.
local POOL_WATER = Color3.fromRGB(46, 66, 112)
local function buildPool(parent: Instance, at: (number, number, number) -> CFrame)
	local plots = Config.Plots
	local w = plots.PoolHalfWidth * 2
	-- The pool stops short of the Golden Pedestal at its head.
	local z0 = plots.LaneFrontZ + plots.LaneWidth / 2 + 1.5
	local z1 = math.min(plots.LaneBackZ - plots.LaneWidth / 2 - 1.5, plots.GoldenOffset[2] - 4.5)
	local depth = z1 - z0
	local cz = (z0 + z1) / 2
	local kerbH, kerbT = 0.9, 0.9
	local model = Instance.new("Model")
	model.Name = "Pool"
	BuildUtil.part(model, {
		Name = "Water",
		Size = Vector3.new(w - kerbT * 2, 0.2, depth - kerbT * 2),
		CFrame = at(0, FLOOR_TOP + 0.45, cz),
		Material = Enum.Material.Glass,
		Color = POOL_WATER,
		Transparency = 0.15,
		Reflectance = 0.35,
	})
	for _, spec in {
		{ w, depth / 2 - kerbT / 2, 0 },
		{ w, -(depth / 2 - kerbT / 2), 0 },
		{ kerbT, 0, w / 2 - kerbT / 2 },
		{ kerbT, 0, -(w / 2 - kerbT / 2) },
	} do
		local long = spec[1] == kerbT
		BuildUtil.part(model, {
			Name = "Kerb",
			-- Long sides stop at the short ones (no doubled corner tops).
			Size = if long then Vector3.new(kerbT, kerbH, depth - kerbT * 2) else Vector3.new(w, kerbH, kerbT),
			CFrame = at(spec[3], FLOOR_TOP + kerbH / 2, cz + spec[2]),
			Material = Enum.Material.Basalt,
			Color = WALL_PILLAR,
		})
	end
	-- (The four floating lanterns were removed on 2026-11-09: from above they read as stray red
	-- squares.)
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
			if i * spacing < Config.Plots.Size - 1 then
				local mid = p + along * (spacing / 2)
				local origin = at(mid.X, FLOOR_TOP + 5, mid.Z)
				seals += 1
				buildOfuda(parent, CFrame.lookAt(origin.Position, origin.Position + inward), seals)
			end
		end
	end
end

-- Sacred rope (shimenawa) with paper streamers across the entrance, inside the gate.
local function buildEntranceRope(parent: Instance, at: (number, number, number) -> CFrame)
	local half = Config.Plots.Size / 2
	local z = -half + 2.2
	local y = FLOOR_TOP + WALL_H - 0.6
	BuildUtil.decor(BuildUtil.cylinder(parent, at(0, y, z) * CFrame.Angles(0, 0, math.rad(90)), GATE_GAP + 2, 0.9, {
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

-- The binding circle around the pedestals: two glowing rings laid from short tangent segments
-- (they sit on the floor and path, inside the pedestal daises) with rune marks between them.
local function buildSealCircle(parent: Instance, at: (number, number, number) -> CFrame)
	local cx, cz = CIRCLE_CENTER[1], CIRCLE_CENTER[2]
	local function ring(
		name: string,
		radius: number,
		count: number,
		width: number,
		gap: number,
		transparency: number,
		lift: number,
		look: { Material: Enum.Material, Color: Color3 }?
	)
		local length = 2 * math.pi * radius / count - gap
		for i = 1, count do
			local angle = (i - 0.5) / count * math.pi * 2
			BuildUtil.decor(BuildUtil.part(parent, {
				Name = name,
				Size = Vector3.new(length, 0.1, width),
				-- Neighbouring segments overlap at their corners: stagger them (and each ring) a
				-- little in height so no two glowing tops share a plane.
				CFrame = at(cx + math.cos(angle) * radius, FLOOR_TOP + lift + (i % 2) * 0.03, cz + math.sin(angle) * radius)
					* CFrame.Angles(0, -angle + math.pi / 2, 0),
				Material = if look then look.Material else Enum.Material.Neon,
				Color = if look then look.Color else SEAL_GLOW,
				Transparency = transparency,
			}))
		end
	end
	-- Clear of the pedestal daises (inside) and the Showcase podium (outside). Dec 4 (review S6):
	-- the outer ring is a gold inlay, not neon, and the violet glow is fainter; all-neon magenta
	-- read as a placeholder next to the relic models.
	ring("SealRing", 31, 44, 0.5, 0.05, 0, 0.2, { Material = Enum.Material.Metal, Color = PAD_GOLD })
	-- Dec 5 review: still the loudest thing on the plot under bloom; dimmer again.
	ring("SealRing", 29.4, 40, 0.25, 0.05, 0.86, 0.2)
	ring("SealRune", 30.2, 16, 0.6, 10.3, 0.78, 0.28)
	-- Dec 10 map review (GPT 6.2: the circle should stand out from the dark tile): a pale gravel
	-- band just outside the gold ring.
	ring("GravelBand", 33.2, 40, 2.4, 0, 0, 0.11, { Material = Enum.Material.Pebble, Color = Color3.fromRGB(122, 116, 136) })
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

	local base = BuildUtil.part(model, {
		Name = "Base",
		Size = Vector3.new(size, 1, size),
		CFrame = at(0, 0.5, 0),
		Material = Enum.Material.Slate,
		Color = STONE_DARK,
	})

	buildCourtyardFloor(model, at)
	buildPool(model, at)
	buildSealCircle(model, at)
	buildWalls(model, at)
	buildWallSeals(model, at)
	buildEntranceRope(model, at)
	buildGate(model, at)
	buildResonatorTerrace(model, at)
	buildResonator(model, at, FLOOR_TOP + TERRACE_H)
	buildShowcasePodium(model, at)
	buildCornerLanterns(model, at)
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

return PlotBuilder
