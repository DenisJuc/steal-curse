## Style guide

**Look in one sentence.** Build a moonlit shrine town of matte lacquer, broad painted stone, and amber lanterns, surrounded by haunted terrain where pale violet magic makes relic signals easy to spot on a phone.

**Touchstones.** *The Wind Waker* for broad painted surfaces and clear silhouettes. *Ōkami* for ink-like forms and restrained supernatural accents. *Spirited Away* for warm lantern pools against cool night.

### Palette

| Role | Hex | Role | Hex |
|---|---|---|---|
| Night sky / fog | `#191D35` / `#626D88` | Shadow | `#25243A` |
| Stone | `#666578` | Wood | `#533C42` |
| Foliage | `#465E54` | Lantern light | `#FFD6A1` |
| Spirit light | `#C8A9ED` | UI and seal gold | `#EBC17B` |

**Zone accents** · Town `#A54946` lacquer red · Hub `#B69BCD` wisteria · Forest `#6F967F` fern green · Village `#B68160` clay · Ruins `#8194B8` weathered blue.

- Pure-red torii → `#A54946` Wood with matte lacquer. Cyan mushrooms → `#6F967F` SmoothPlastic. Crimson neon lilies → `#A45A68` SmoothPlastic.
- Magenta street guides and borders → `#A7A2AE` Slate inlays or standing markers. Magenta pagoda ring and leaderboard caps → `#B69BCD` SmoothPlastic. Active spirit effects → `#C8A9ED` Neon.

### Materials

Generate every variant as **seamless, hand-painted, low-noise PBR**. Use broad value changes, shallow relief, and matte finishes. Skip photographic grain and moss blotches.

| Surface | Roblox base | Generate-material prompt |
|---|---|---|
| Street paving | Cobblestone | Broad rounded blue-gray setts, shallow joints, soft painted edges. |
| Plaza | Slate | Large square charcoal slabs, sparse seams, subtle violet value shifts. |
| Plot floor | Slate | Medium ash-gray flagstones, soft bevels, quiet joints under seals. |
| Plot walls | Brick | Broad charcoal masonry courses, faint edge wear, readable mortar. |
| Wood | Wood | Matte lacquered timber, wide painted grain strokes, soft edge wear. |
| Roofs | Slate | Overlapping indigo tiles, broad rounded ridges, soft edge highlights. |
| Forest ground | Ground | Cool soil with broad fern-green wash and sparse leaf silhouettes. |
| Village ground | Mud | Packed umber earth, broad dry patches, faint worn foot tracks. |
| Ruins ground | Limestone | Cool gray stone dust, broad worn slabs, sparse rounded chips. |
| Rock | Rock | Rounded blue-gray facets, soft painted planes, sparse edge chips. |

### Glow and lighting

**Neon budget.** Use amber Glass and warm point lights for lanterns. Reserve violet Neon for active hunt signals and gold Neon for collection. Cap emitter colors at **50% HSV saturation**. Allow up to **24 Neon parts across the wild**, plus **two lit seal rings per plot** on the nearest ready pads. Keep every seal outline visible in matte gold. Set Bloom Intensity **0.2**, Size **18**, Threshold **1.6**.

Keep ClockTime **0**. Color triplets are RGB. Use a Creator Store night skybox with one soft moon, sparse stars, a muted blue-gray horizon, and seamless cube faces. Reduce the current 3,000 stars to roughly 150 if using Roblox’s star field.

| Zone | Ambient / OutdoorAmbient | Atmosphere Color / Decay / Density | CC Tint / Saturation / Contrast |
|---|---|---|---|
| Town | 106,100,127 / 128,123,151 | 111,111,142 / 58,55,81 / .24 | 250,242,255 / −.08 / .06 |
| Hub | 112,104,132 / 138,128,158 | 119,112,148 / 65,57,86 / .20 | 255,244,250 / −.07 / .08 |
| Forest | 83,98,109 / 106,121,130 | 93,117,119 / 46,63,75 / .31 | 230,247,243 / −.14 / .04 |
| Village | 99,94,105 / 120,113,123 | 122,108,108 / 67,55,65 / .27 | 255,242,232 / −.12 / .05 |
| Ruins | 87,98,120 / 111,124,146 | 101,115,148 / 51,61,91 / .29 | 234,241,255 / −.15 / .06 |

Use the Forest preset in the intro glade with density **.20**.

### Sound direction

- **Town** · Soft koto, low crickets, occasional wind chimes. Search `soft koto instrumental`.
- **Forest** · Canopy drizzle and sparse branch snaps. Search `light rain leaves loop`.
- **Village** · Wind through timber and a distant bell. Search `wood creak wind`.
- **Ruins** · Low stone resonance with occasional grit. Search `stone chamber drone`.
- **UI** · Dry wood-block clicks, small bell for rewards. Search `soft woodblock click`, `small bell chime`.
- **Rough stone** · Gritty heel tap. Search `stone gravel footsteps`.
- **Tile** · Clean, dull clack. Search `slate tile footsteps`.
- **Wood** · Short hollow knock. Search `wood plank footsteps`.
- **Soft ground** · Muffled dirt thud with leaf or damp variants. Search `dirt leaf footsteps`, `mud footsteps`.
- **OfferingOpen** · Wooden latch followed by paper rustle. Search `wood latch`, `paper rustle`.
- **WatcherStinger** · One short bowed-metal strike. Search `bowed metal horror sting`.
- **WatcherBreath** · Soft, close, airy exhale. Search `ghost breath whisper`.
- **Mutation** · Rising ceramic scrape ending in a chime. Search `ceramic scrape`, `rising magic chime`.

## Top 12 changes

1. Apply the zone lighting presets so wild paths, bridges, and landmarks read from ground level.
2. Replace the neon street guide and zone borders with pale slate markers at turns and entrances.
3. Recolor torii to matte lacquer red and swap lily heads to dusty rose SmoothPlastic.
4. Remove idle PathGlow and SpiritLane emission. Use violet for active hunt signals.
5. Keep plot seal outlines gold and limit emission to the nearest two ready pads.
6. Replace the default sky with a sparse, moonlit skybox.
7. Give street cobbles, plaza slabs, and plot flagstones distinct scales and the same matte finish.
8. Tint marble lanterns slate gray where supported. Use one matte stone lantern mesh where marble is baked in.
9. Give the hub pagoda matte indigo roof tiles and amber windows. Turn its magenta ring and leaderboard caps matte wisteria.
10. Refinish plot walls in charcoal masonry and lighten coping to define plot edges.
11. Separate wild routes with cool forest soil, packed village earth, and dusty ruin stone.
12. Recolor cyan mushrooms fern green and tint compatible ferns, rocks, and orange logs toward the shared foliage, stone, and wood colors.