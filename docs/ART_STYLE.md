# Art style guide (Dec 4 2026)

Drafted with GPT 6.2 from screenshots of every area (research_shots/art_pass_dec4/before_*.jpg),
then cut down to what fits the game. Where it lives in code: prop tints and matte flowers in
`src/shared/MapPropConfig.luau` (`Tint`, `Matte`, applied by `MapProps`), the spirit violet in the
world builders' `SPIRIT` / `PATH_GLOW` constants, bloom and saturation in `MapBuilder`, the street
material in `assets/Materials/ShrineMaterials.model.json`. After shots: `after_*.jpg` in the same folder.

**Tint gotcha:** `SurfaceAppearance.Color` acts in linear light, so a tint darkens far more than its
numbers suggest under lanterns. (180,100,100) still read as bright red on the torii; (70,36,36) reads
as lacquer. Check tints in Studio near lights, not from far away.

**The look in one sentence:** a moonlit shrine town of matte lacquer, broad painted stone and amber
lanterns, ringed by haunted wild where pale violet spirit light marks what matters.
Touchstones: *The Wind Waker* (broad painted surfaces), *Ōkami* (restrained supernatural accents),
*Spirited Away* (warm lantern pools against a cool night).

## Palette

| Role | Hex | RGB |
|---|---|---|
| Night sky / fog | `#191D35` / `#626D88` | 25,29,53 / 98,109,136 |
| Shadow | `#25243A` | 37,36,58 |
| Stone | `#666578` | 102,101,120 |
| Wood | `#533C42` | 83,60,66 |
| Foliage | `#465E54` | 70,94,84 |
| Lantern light (warm) | `#FFD6A1` | 255,214,161 |
| Spirit light | `#BE96F0` | 190,150,240 (GPT said `#C8A9ED`; kept a little stronger so it reads on phones) |
| UI and seal gold | `#EBC17B` | 235,193,123 |

Zone accents: Town `#A54946` lacquer red · Hub `#B69BCD` wisteria · Forest `#6F967F` fern green ·
Village `#B68160` clay · Ruins `#8194B8` weathered blue.

## Rules

- **No pure, saturated colors on surfaces.** Torii are lacquer red, not traffic-light red. Keep
  surface colors under about 60% saturation; only light and UI may go brighter.
- **Two kinds of glow only.** Warm amber = lanterns and places (Glass or light, not Neon). Gold =
  money and collection (seal circles, collect pads). Pale violet = spirit things (spirit lane, hunt
  signals, hub crystal). No magenta, pink or cyan glows.
- **Decoration does not glow.** Flowers, mushrooms and petals are matte. Neon is for gameplay.
- **One finish.** Matte, hand-painted, low-noise materials. No photo grain, no moss blotches on
  paving. Realistic-textured Creator Store props get tinted toward the palette so they sit with the
  cartoon ones.
- **Warnings** (locked zone lines) are a warm coral, not hot pink.

## Materials (generate-material prompts)

Studio's material generator leans hard toward saturated colors (asked three times for gray stone, it
painted blue, yellow and red cobbles). What worked: keep its normal/roughness maps and turn its color
map grayscale (`assets/Materials/ShrineCobble_color.png`), so the part color sets the tone.

Every variant: seamless, hand-painted, low-noise, broad value changes, shallow relief, matte.

| Surface | Base | Prompt |
|---|---|---|
| Street paving | Cobblestone | Broad rounded blue-gray setts, shallow joints, soft painted edges |
| Plaza / plot floor | Slate | Large square charcoal slabs, sparse seams, subtle violet value shifts |
| Plot walls | Brick | Broad charcoal masonry courses, faint edge wear, readable mortar |
| Wood | Wood | Matte lacquered timber, wide painted grain strokes, soft edge wear |
| Forest ground | Ground | Cool soil, broad fern-green wash, sparse leaf silhouettes |
| Village ground | Mud | Packed umber earth, broad dry patches |
| Ruins ground | Limestone | Cool gray stone dust, broad worn slabs |
| Rock | Rock | Rounded blue-gray facets, soft painted planes |

## Sound direction

- Town: soft koto, low crickets, wind chimes now and then. Forest: drizzle on leaves, branch snaps.
  Village: wind through timber, a distant bell. Ruins: low stone resonance.
- UI: dry wood-block clicks, a small bell for rewards.
- Footsteps: stone = gritty tap, tile = dull clack, wood = short hollow knock, soft ground = muffled
  thud.
- Offering box opening: wooden latch + paper rustle. False Watcher stinger: one short bowed-metal
  strike. Watcher breath: soft close exhale. Mutation: rising ceramic scrape ending in a chime.

## Not adopted (and why)

- Darker town lighting: the town light was tuned on Nov 8 so relics read on a phone at low
  brightness. Kept.
- Removing the spirit lane / path glow / most plot seal glow: they are gameplay cues. Kept, recolored.
- Brighter wild: the dark is part of the hunt (pulses open the fog). Kept.
