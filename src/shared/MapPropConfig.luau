-- Map props (Slice 11): every model the map places, with the size it is scaled to. Imported models
-- live in ServerStorage.MapProps as "<PropId>" (synced from assets/MapProps/<PropId>.rbxm); without
-- one the server builds the primitive Fallback shape of the same size, so the map always works.
--   Size:     {W, H, D} studs. Imports are scaled so their height matches H.
--   Fit:      "Length" = scale imports by their longest ground side instead (to the larger of W and D)
--             and turn that side along local Z. For long, flat props (bridge, log).
--   Sink:     studs the prop is pushed into the ground (models with an uneven or hanging bottom);
--             negative lifts it.
--   Tilt:     degrees an imported model's front (-Z) is pitched up toward the sky; the tilted model
--             is stood back on the ground.
--   Collide:  "Box" = an invisible box collider of Collider size (default Size), "None" = walk through.
--   Light:    optional warm/cold glow (PointLight, switched off by distance on the client).
--   Posts:    for a gate whose own box would seal its doorway ("None"): where its two posts and the
--             lower crossbeam are, at the configured Size, so a builder can give just those solid
--             colliders. Inner/Outer = post edges from the center line, Depth = post depth, Beam =
--             height of the crossbeam's underside (the doorway clearance), BeamH = its thickness.
--   Tint:     optional {R, G, B} multiplied into an import's SurfaceAppearance colors (art pass Dec 4,
--             docs/ART_STYLE.md): pulls realistic or loud Creator Store textures toward the palette.
--   Matte:    optional {R, G, B}: the import's Neon parts become SmoothPlastic in this color
--             (decoration does not glow).
--   MeshColor: optional {R, G, B} multiplier (1 = unchanged, may go above 1) for the import's
--             SpecialMesh VertexColor: shifts old textured meshes, which ignore Part colour.
--   ParticleColor: optional {R, G, B} 0-255 that replaces the import's ParticleEmitter colours.
-- Pure, so Lune can test it.

local MapPropConfig = {}

export type Light = { Color: { number }, Range: number, Brightness: number, Height: number }
export type Prop = {
	Size: { number },
	Collide: "Box" | "None",
	Collider: { number }?,
	Fit: "Length"?,
	Sink: number?,
	Tilt: number?,
	Fallback: string,
	Light: Light?,
	Posts: { Inner: number, Outer: number, Depth: number, Beam: number, BeamH: number }?,
	Tint: { number }?,
	Matte: { number }?,
	MeshColor: { number }?,
	ParticleColor: { number }?,
}

local WARM: Light = { Color = { 255, 170, 90 }, Range = 16, Brightness = 1.4, Height = 0.8 }
local FUNGUS: Light = { Color = { 165, 145, 235 }, Range = 10, Brightness = 1, Height = 0.4 }
-- Dimmer since Dec 4: the rune monolith was the loudest thing in the intro forest.
local RUNE: Light = { Color = { 160, 130, 230 }, Range = 12, Brightness = 0.6, Height = 0.7 }

-- Tints (art pass Dec 4): lacquer red torii, slate stone instead of white marble, moss and ferns
-- pulled toward the cool foliage green, the orange log toward the wood brown.
-- SurfaceAppearance.Color is applied in linear light, so tints darken more than the numbers
-- suggest; the torii needed a low one to read as lacquer under the street lanterns.
local LACQUER = { 70, 36, 36 }
local SLATE = { 100, 98, 115 }
local MOSS_STONE = { 170, 170, 190 }
local FOLIAGE = { 140, 165, 160 }

-- stylua: ignore
MapPropConfig.Props = {
	-- Shrine town
	-- Posts measured from ShrineGate.rbxm's collision mesh at height 18 (posts x 4.7..7.3 at the
	-- feet, lower crossbeam from 11.9 up): a 9.4-stud doorway between them.
	ShrineGate         = { Size = { 22, 18, 3 },  Collide = "None", Fallback = "Gate", Tint = LACQUER,
		Posts = { Inner = 4.7, Outer = 7.3, Depth = 2.6, Beam = 11.9, BeamH = 1.6 } },
	HubTemple          = { Size = { 26, 40, 26 }, Collide = "Box",  Fallback = "Temple", Light = WARM },
	StoneLantern       = { Size = { 3, 7, 3 },    Collide = "Box",  Fallback = "Lantern", Light = WARM, Tint = SLATE },
	-- The .rbxm's colour map is a recoloured copy (Dec 5 review): the Tripo texture's electric-violet
	-- glyphs calmed to dusty lavender (saturation 0.35, value x0.65). Original: rbxassetid://73023044636965.
	RelicPedestal      = { Size = { 7.5, 4.6, 7.5 }, Collide = "Box", Fallback = "Pedestal" },
	SpiritResonator    = { Size = { 8, 14, 8 },   Collide = "Box",  Fallback = "Resonator", Light = RUNE },
	CodexLectern       = { Size = { 4, 6, 3 },    Collide = "Box",  Fallback = "Lectern" },
	RuneMonolith       = { Size = { 5, 12, 3 },   Collide = "Box",  Fallback = "Monolith", Light = RUNE },
	OfferingBox        = { Size = { 5, 3.6, 4 },  Collide = "Box",  Sink = -0.4, Fallback = "Box" },
	-- Home plot: sakura with falling petals (Creator Store, free, no scripts; CREDITS.md). Trunk-only
	-- collider so the canopy never blocks anyone.
	-- Pink is off-palette (docs/ART_STYLE.md), so the canopy is pulled to a dusty plum: red cut,
	-- green kept, which desaturates the pink texture (cutting green too only made it magenta, and
	-- boosting blue glowed electric violet under the night light). Petals and sparkles go pale
	-- lavender (Dec 5 review).
	HomeBlossomTree    = { Size = { 12, 18, 14 }, Collide = "Box",  Collider = { 2, 18, 2 }, Fallback = "DeadTree",
		MeshColor = { 0.62, 0.8, 0.78 }, ParticleColor = { 205, 195, 250 } },
	-- Haunted Forest
	DeadTree1          = { Size = { 10, 22, 10 }, Collide = "Box",  Collider = { 2.4, 22, 2.4 }, Fallback = "DeadTree" },
	DeadTree2          = { Size = { 12, 18, 12 }, Collide = "Box",  Collider = { 2.4, 18, 2.4 }, Fallback = "DeadTree" },
	AncientTree        = { Size = { 40, 60, 40 }, Collide = "Box",  Collider = { 9, 60, 9 }, Fallback = "AncientTree" },
	MossyRocks         = { Size = { 8, 5, 7 },    Collide = "Box",  Fallback = "Rocks", Tint = MOSS_STONE },
	GlowMushrooms      = { Size = { 4, 2.5, 4 },  Collide = "None", Fallback = "Mushrooms", Light = FUNGUS, Tint = { 235, 225, 240 } }, -- caps re-textured dusty violet (were teal)
	JizoStatue         = { Size = { 2.5, 4, 2.5 }, Collide = "Box", Fallback = "Jizo" },
	-- Abandoned Village
	RuinedHouse        = { Size = { 18, 16, 14 }, Collide = "Box",  Fallback = "House" },
	RuinedHut          = { Size = { 11, 11, 10 }, Collide = "Box",  Fallback = "Hut" },
	OldWell            = { Size = { 7, 8, 7 },    Collide = "Box",  Fallback = "Well" },
	BrokenCart         = { Size = { 9, 5, 5 },    Collide = "Box",  Fallback = "Cart" },
	CrateBarrelPile    = { Size = { 10, 7, 9 },   Collide = "Box",  Fallback = "Crates" },
	BellTower          = { Size = { 10, 34, 10 }, Collide = "Box",  Fallback = "Tower", Light = WARM },
	-- Ancient Ruins
	BrokenPillar1      = { Size = { 4, 13, 4 },   Collide = "Box",  Fallback = "Pillar" },
	BrokenPillar2      = { Size = { 4, 7, 4 },    Collide = "Box",  Fallback = "Pillar" },
	RuinArch           = { Size = { 18, 18, 4 },  Collide = "Box",  Collider = { 18, 18, 2 }, Fallback = "Arch" },
	GuardianStatueHead = { Size = { 18, 16, 18 }, Collide = "Box",  Sink = 2, Tilt = 70, Fallback = "StatueHead" },
	RuneObelisk        = { Size = { 4, 16, 4 },   Collide = "Box",  Fallback = "Obelisk", Light = RUNE },
	-- Creator Store imports (scripts stripped). Ofudas by Reverse_Polarity, see CREDITS.md.
	OfudaDemon         = { Size = { 1.3, 2.6, 0.06 }, Collide = "None", Fallback = "Box" },
	OfudaFear          = { Size = { 1.3, 2.6, 0.06 }, Collide = "None", Fallback = "Box" },
	OfudaMisfortune    = { Size = { 1.3, 2.6, 0.06 }, Collide = "None", Fallback = "Box" },
	IronChain          = { Size = { 0.6, 5.5, 0.6 }, Collide = "None", Fallback = "Pillar" },
	SpiderLilyPatch    = { Size = { 5, 3.2, 5 },  Collide = "None", Fallback = "Bush", Matte = { 190, 105, 120 } },
	-- One flower (Tripo, Dec 4): WildDressing's lily patches use it per stem when it is imported,
	-- else they keep their stem-and-ball parts. Scaled per stem, so Size is the 1x flower.
	SpiderLily         = { Size = { 1, 1.5, 1 },  Collide = "None", Fallback = "Bush", Tint = { 220, 120, 115 } }, -- pink texture pulled to deep crimson (Dec 5 review)
	BambooGrove        = { Size = { 10, 18, 13 }, Collide = "Box",  Collider = { 4, 18, 4 }, Fallback = "DeadTree" },
	BambooGrove2       = { Size = { 11, 18, 14 }, Collide = "Box",  Collider = { 4, 18, 4 }, Fallback = "DeadTree" },
	-- Shared / blend zones
	FernBush           = { Size = { 5, 3, 5 },    Collide = "None", Fallback = "Bush", Tint = FOLIAGE }, -- texture desaturated (was loud green)
	-- The bridge collider is a flat walkway level with the banks (the bridge base sits just below).
	WoodenBridge       = { Size = { 8, 4, 26 },   Collide = "Box",  Collider = { 7, 1, 26 }, Fit = "Length", Fallback = "Bridge" },
	Signpost           = { Size = { 6, 9, 2 },    Collide = "Box",  Collider = { 1, 9, 1 }, Fallback = "Signpost" },
	FallenLog          = { Size = { 5, 4, 16 },   Collide = "Box",  Collider = { 3, 3, 15 }, Fit = "Length", Fallback = "Log", Tint = { 165, 145, 140 } }, -- texture desaturated (was loud orange)
	-- Creator Store imports, 2026-11-08 (free, scripts and lights stripped; CREDITS.md): street and
	-- plaza lanterns, a taller bamboo for the Bamboo garden, mossy rocks and a flat slab for the town.
	ToroLantern        = { Size = { 3, 7, 3 },    Collide = "Box",  Fallback = "Lantern", Light = WARM, Tint = SLATE },
	MossLantern        = { Size = { 3.2, 7, 3.3 }, Collide = "Box", Fallback = "Lantern", Light = WARM, Tint = SLATE },
	BambooTall         = { Size = { 13, 18, 12 }, Collide = "Box",  Collider = { 4, 18, 4 }, Fallback = "DeadTree" },
	MossRock1          = { Size = { 5, 4, 5 },    Collide = "Box",  Fallback = "Rocks", Tint = MOSS_STONE },
	MossRock2          = { Size = { 3.2, 5, 3.2 }, Collide = "Box", Fallback = "Rocks", Tint = MOSS_STONE },
	MossRock3          = { Size = { 6, 4.2, 4.3 }, Collide = "Box", Fallback = "Rocks", Tint = MOSS_STONE },
	MossRock4          = { Size = { 6, 3.2, 5.2 }, Collide = "Box", Fallback = "Rocks", Tint = MOSS_STONE },
	MossSlab           = { Size = { 5, 0.8, 4 },  Collide = "None", Fallback = "Rocks", Tint = MOSS_STONE },
	-- Showcase set pieces (Tripo, Dec 4; ShowcaseVisuals uses them when the import is present and
	-- keeps its primitive build otherwise, so the Fallback here is never seen). Colour maps were
	-- toned down before upload (tools/models/fit_palette.py); the tints cool what the warm podium
	-- light pushes orange.
	ShowcaseThrone     = { Size = { 5, 7.5, 4 },  Collide = "None", Fallback = "Box", Tint = { 170, 150, 165 } },
	ShowcaseLion       = { Size = { 4, 7, 4 },    Collide = "Box",  Fallback = "Jizo" },
	ShowcaseBell       = { Size = { 3.5, 4.6, 3.5 }, Collide = "None", Fallback = "Box" },
	ShowcaseTree       = { Size = { 12.8, 11, 9 }, Collide = "Box", Collider = { 2.5, 11, 2.5 }, Fallback = "AncientTree", Tint = { 170, 190, 190 } },
	ShowcaseWardPost   = { Size = { 1.5, 3.6, 1.5 }, Collide = "Box", Fallback = "Pillar" },
} :: { [string]: Prop }

-- Shapes the server knows how to build without an imported model.
MapPropConfig.FallbackKinds = {
	"Gate", "Temple", "Lantern", "Pedestal", "Resonator", "Lectern", "Monolith", "Box",
	"DeadTree", "AncientTree", "Rocks", "Mushrooms", "Jizo",
	"House", "Hut", "Well", "Cart", "Crates", "Tower",
	"Pillar", "Arch", "StatueHead", "Obelisk",
	"Bush", "Bridge", "Signpost", "Log",
}

function MapPropConfig.size(propId: string): (number, number, number)
	local prop = MapPropConfig.Props[propId]
	return prop.Size[1], prop.Size[2], prop.Size[3]
end

-- Footprint radius (half the larger ground side).
function MapPropConfig.radius(propId: string): number
	local prop = MapPropConfig.Props[propId]
	return math.max(prop.Size[1], prop.Size[3]) / 2
end

return MapPropConfig
