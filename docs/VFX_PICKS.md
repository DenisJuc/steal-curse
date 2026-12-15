# Relic VFX picks

Status (Dec 15): **live**. Denis approved all 100 (79 in round 1, the reworked 21 in round 2), then the 9 Ethereals (Dec 15); every relic is
locked in `RelicVfxPicks.Locked` (96 effects) or `None` (13 bare), 109 in all. `Config.RelicAuras = true`; Effects/PedestalAuras
puts each relic's effect and Style tweaks on pedestals, base altars and the floating relic, from templates
installed in `assets/VFX/Auras` under the same names. Absolute tweaks (Scale, Lift) follow the display's
`DisplayScale` attribute, so they look the same as in `/vfxassign` at any relic size. Huge / Titanic keep their
extra boost and Titanic its extra layer; bare relics only glow when Huge / Titanic. To rework a relic, move its
line from `Locked` back to `Picks` and it shows up in `/vfxassign` again.

## Ethereal round (Dec 15): the 9 new relics, approved by Denis Dec 15

Picked by Claude on the new Tripo models, in play mode on a night stage (sheet:
research_shots/ethereal_auras/ethereal_auras_sheet.png, not committed). Denis approved all 9 the same day, so they are
in `Locked`. 2-4 candidates were tried per relic. The long blades
(4.2 studs) take Boost 0.6-0.7, because the size-derived scale made them fill the stage.

| Relic | Effect | Style | Why |
|---|---|---|---|
| Death Note | A19_SasukeCurseAura | Boost 1.6, tint #E0102A at 1 | curse flame turned crimson, Kira's red; the book stays readable (black smoke P127 and the dark bubble A25 hid it or were too quiet) |
| Kaneki's Mask | P031_AuraKurama | tint #E01428 at 0.9 | red-black claw tendrils read as his kagune; the tint drops Kurama's purple |
| Pochita | P087_SSJ3 | Boost 1.6, tint #FF8C28 at 0.5 | orange sparks and a crackle, the chainsaw revving (A22's red slashes were second) |
| Kyoka Suigetsu | P098_Silvaorbs2 | Boost 0.7 | violet electric rings hug the blade, Aizen's reiatsu (Mystic P092 is already on two white blades) |
| Totsuka Blade | P013_AuraSusanooArms | Boost 0.6, tint #FF4A1E at 0.85 | the Susanoo arms in Itachi's orange-red |
| Behelit | A21_VortexFreeVFX | tint #C8001E at 1 | a red sun over a summoning vortex: the Eclipse. Shares the effect with Hogyoku, which wears it lavender; the red vortex A26 covered the egg |
| Rinnegan | P026_AuraAtomic | Boost 1.3 | purple flames and a ground ripple, the "ripple eye" |
| Dragon Slayer | P094_Kaiokenx4 | none | dark red ki flicker, Guts' berserker rage; Kaioken x20 and the black smoke swamped the sword |
| Frieren's Staff | P106_Unnamed | Boost 1.3, tint #B4E6FF at 0.75 | sparkle stars in pale blue, starlight magic (gold at Boost 2 hid the staff; DIO's Diary keeps the gold) |

## Round 2: the 21 reworked relics

Denis's notes were: effect hides the object (Gojo), can't see it (DIO, Nezuko's Box), already used / overused
(Demon-Slayer Sword, Four-Star Ball, Hanafuda, Tengen, Prison Realm, Nimbus + Straw Hat), doesn't fit (Goro Goro,
Tobi, Kamutoke, Mahoraga, Gura Gura), underwhelming or not strong enough for the tier (Pika Pika, Inverted Spear,
Super Dragon Ball, Yoriichi), and Ope Ope's effect didn't make sense.

What changed:
- **No repeats** among the 21, and none of them reuses an effect from the locked set except where a tint makes it
  read as something else (Nimbus's gold cloud puffs are A20, Ope Ope's blue ROOM bubble is A25).
- **New effects** from the pack's non-aura set that also loop well on a relic: P010, P058, P062, P063, P082, P086,
  P095, P106, P116, P127, P138, P139, P140 (now in the `/vfxassign` picker too).
- **Size and colour tweaks** (`RelicVfxPicks.Style`): `Scale` shrinks the giant flare packs to Celestial/Cosmic
  size, `Boost` enlarges small effects, `Tint` recolours to match the model, `Upright` keeps the effect level for relics modelled lying down, `Lift` moves it up or down. `/vfxassign` shows them. A tweak only
  applies while the relic still wears that effect, so swapping an effect in `/vfxassign` drops the tweak.
- Hogyoku keeps A21 (you liked it); it is now the only relic with that vortex.

| Tier | Relic | Effect | Tweak | Why |
|---|---|---|---|---|
| Rare | Gojo's Blindfold | `P010_End` | Boost=0.5 | blue burst ring, Lapse Blue (shrunk so the blindfold shows) |
| Rare | DIO's Diary | `P106_Unnamed` | Boost=2.5 | big gold sparkle stars, The World's gold, the book stays in view |
| Epic | Demon-Slayer Sword | `P082_MeteorSpawn` |  | purple halo rings and grey smoke, anti-magic seal |
| Epic | Nezuko's Box | `P138_Model` |  | pink crackle, Nezuko's pink Blood Demon Art |
| Legendary | Four-Star Dragon Ball | `P139_Meteor` |  | orange flames and a glowing bowl, a burning ball |
| Legendary | Goro Goro Fruit | `A24_Unnamed24` | Tint="#FFDC3C", TintStrength=0.85 | lightning ring tinted gold to match the yellow fruit |
| Legendary | Pika Pika Fruit | `P062_Stuff` | Boost=1.6, Tint="#FFEB78", TintStrength=0.8 | big flash of yellow-white light |
| Legendary | Tobi's Mask | `P140_Hiken` |  | orange-red fire burst, Uchiha fire on the orange mask |
| Legendary | Tanjiro's Hanafuda Earrings | `P034_AuraRainbFlame` | Boost=2.4, Tint="#FF781E", TintStrength=0.7 | dancing orange flames, Hinokami Kagura |
| Mythic | Inverted Spear of Heaven | `P098_Silvaorbs2` |  | purple electric rings, techniques unravelling |
| Mythic | Ope Ope Fruit | `A25_Unnamed25` | Boost=1.6, Tint="#5AC8FF", TintStrength=1 | see-through bubble tinted pale blue, ROOM |
| Mythic | Tengen's Nichirin Cleavers | `P095_Model` | Boost=2 | flashy pink-white flare, Sound Breathing blasts |
| Celestial | Hogyoku | `A21_VortexFreeVFX` |  | purple vortex and floating orb (now the only relic with it) |
| Celestial | Super Dragon Ball | `P071_Purple` | Scale=0.5, Tint="#FFC83C", TintStrength=0.9 | big energy flares tinted gold |
| Celestial | Kamutoke | `P058_Model` | Boost=1.3 | red lightning web, Sukuna's lightning |
| Celestial | Prison Realm | `P127_Model` | Boost=0.9, Tint="#A00A14", TintStrength=0.6, Lift=2 | cursed smoke tinted blood red, around and behind the cube so it stays visible |
| Celestial | Flying Nimbus | `A20_AuraVFX` | Boost=1.6, Tint="#FFD750", TintStrength=0.9 | golden cloud puffs |
| Celestial | Luffy's Straw Hat | `P070_Orange` | Scale=0.5 | big orange-red energy flares, straw and the red band |
| Celestial | Mahoraga's Wheel | `P121_TechSphere` | Boost=2.5, Tint="#FFD25A", TintStrength=0.8, Upright=true, Lift=-2.4 | golden orbit rings spinning level under the wheel |
| Cosmic | Gura Gura Fruit | `P141_Teal` | Scale=0.6 | huge blue shock bursts on the blue cracked fruit |
| Cosmic | Yoriichi's Nichirin Blade | `P072_Red` | Scale=0.6 | huge red bursts, the red blade's sun |

Shots: `research_shots/vfx_picks/round2_contact_sheet.jpg`.

## Approved and locked (66 with an effect)

| Tier | Relic | Effect | Why |
|---|---|---|---|
| Common | Vivre Card | `P033_Aurapumpk` | a tiny flame at the singed paper edge |
| Common | Quincy Bangle | `P020_AuraFrozenBloom` | faint pale-blue glow, Quincy reishi light |
| Common | Ichiraku Ramen | `P037_AuraAnon` | small white curls read as steam |
| Common | Wisteria Poison | `P035_AuraPurp` | faint lilac-pink flecks match the liquid |
| Common | Nobara's Hammer & Nails | `A13_Electrocuted` | tiny blue sparks, Resonance |
| Uncommon | Explosive Tag | `P033_Aurapumpk` | the ink smolders, tiny flame |
| Uncommon | Eternal Pose | `P037_AuraAnon` | soft white curls, sea breeze |
| Uncommon | Yuta's Ring | `P022_AuraRedWings` | floating red hearts and a bat, Rika's cursed love |
| Uncommon | Stone Mask | `P085_Kaioken` | tiny red flickers, blood wakes it |
| Uncommon | Scouter | `P064_SuperNamekian` | small green-teal sparks, Dragon Ball, green lens |
| Uncommon | Dragon Radar | `A06_Unnamed6` | little yellow stars, the Dragon Ball blips |
| Uncommon | Three-Leaf Grimoire | `A06_Unnamed6` | little gold stars, match the gold clover |
| Uncommon | Killua's Yo-yos | `A13_Electrocuted` | tiny blue electricity, Killua's lightning |
| Uncommon | Bara Bara Fruit | `P094_Kaiokenx4` | small red flicker on the red fruit |
| Uncommon | Hana Hana Fruit | `P027_AuraRomanticBloom` | soft pink bloom glow |
| Uncommon | Suna Suna Fruit | `P087_SSJ3` | warm gold sparks, desert heat on a sandy fruit |
| Uncommon | Zangetsu | `P066_SSJ2` | blue reiatsu flicker, Getsuga blue |
| Uncommon | Power Pole | `P065_SSJ` | pale gold Super Saiyan flicker, Goku's staff |
| Uncommon | Zenitsu's Nichirin Blade | `A15_HeatLightning` | small yellow zap, Thunder Breathing |
| Rare | Substitute Soul Reaper Badge | `P020_AuraFrozenBloom` | pale spirit glow |
| Rare | Rokakaka | `A19_SasukeCurseAura` | small purple wisp, matches the purple gems |
| Rare | Hie Hie Fruit | `P021_AuraSnowFlakes` | frost wisps and snowflakes on a light-blue fruit |
| Rare | Mochi Mochi Fruit | `P037_AuraAnon` | white curls, fresh steamed mochi |
| Rare | Hisoka's Cards | `P067_PureMajin` | pink nen flicker, Bungee Gum |
| Rare | Samehada | `P066_SSJ2` | blue chakra flicker on the blue blade |
| Rare | Zabimaru | `P094_Kaiokenx4` | red flicker, Renji's red |
| Rare | Benihime | `P094_Kaiokenx4` | red flicker, the crimson princess |
| Rare | Rengoku's Nichirin Blade | `A22_aura` | red-orange flame puffs and slashes, Flame Breathing |
| Rare | Shinobu's Nichirin Blade | `A20_AuraVFX` | tiny green and pink puffs, butterfly and poison |
| Rare | Demon-Dweller Sword | `A19_SasukeCurseAura` | small purple wisp, its dark aura |
| Rare | Playful Cloud | `P085_Kaioken` | tiny red zaps on red staffs, thunderclaps |
| Rare | Jotaro's Cap | `A06_Unnamed6` | little stars, Star Platinum |
| Epic | Four-Leaf Grimoire | `A32_WindAwakening` | green wind arcs, wind off the pages |
| Epic | Mera Mera Fruit | `A22_aura` | red-orange flame puffs (Fire Fist P015 barely shows on small relics) |
| Epic | Gomu Gomu Fruit | `P026_AuraAtomic` | purple flames and ripple on the purple fruit |
| Epic | Senbonzakura | `P027_AuraRomanticBloom` | pink petal glow |
| Epic | Stand Disc | `P019_safeaura` | white halo and glints, a shiny disc |
| Epic | Judgment Chain | `A23_ChainAuraVFX` | blue spectral chains, Kurapika's chains |
| Epic | Gaara's Gourd | `P087_SSJ3` | warm gold sparks, drifting sand |
| Epic | Madara's Gunbai | `P013_AuraSusanooArms` | Susanoo arms (anime match; louder than other Epics) |
| Epic | Hyorinmaru | `A28_Unnamed28` | cyan frost swirl with snowflakes, the ice dragon coiling |
| Epic | Potara Earrings | `P065_SSJ` | pale gold Super Saiyan flicker, fusion |
| Epic | Demon-Slasher Katana | `A25_Unnamed25` | grey dark bubble, its grey aura |
| Legendary | Kubikiribocho | `P093_Kaiokenx20` | big red ki, it drinks blood |
| Legendary | Stand Arrow | `P089_SSJCharge` | gold rays streaking off the gold arrowhead |
| Legendary | Split Soul Katana | `P092_Mystic` | pale white flames, a ghost copy |
| Legendary | Zoro's Three Swords | `A32_WindAwakening` | green wind slashes, Tatsumaki |
| Legendary | Bashosen | `P091_Omni` | white and red flames, match the red-white fan |
| Legendary | Amber Purifying Jar | `P087_SSJ3` | warm amber glow |
| Legendary | Quincy Medallion | `P019_safeaura` | white halo with a star-cross |
| Legendary | Demon-Destroyer Sword | `A22_aura` | red bursts and slashes, red runes |
| Mythic | Hollow Mask | `P093_Kaiokenx20` | big red ki, matches the red stripes |
| Mythic | Sukuna's Finger | `P031_AuraKurama` | purple smoke and red-black tendrils, cursed |
| Mythic | Death Painting Womb | `P031_AuraKurama` | purple smoke and red-black tendrils, match the purple figure on red |
| Mythic | Yami Yami Fruit | `A16_Dummy` | big black-purple smoke, darkness |
| Mythic | Yoru | `A16_Dummy` | black-purple smoke around the black blade |
| Mythic | Saint's Corpse Part | `P019_safeaura` | holy white halo on the gilded reliquary |
| Mythic | Tori Tori Fruit (Phoenix) | `A12_POFREAURABlueHeat` | blue rising flames, Marco's fire |
| Mythic | Benihisago | `A26_Aura` | red swirling vortex, it sucks you in |
| Mythic | Hokage Hat | `P017_AuraFlameCrown` | a crown of fire, the Will of Fire |
| Celestial | Requiem Arrow | `P025_AuraTimeKillingA` | golden clock rings, the loop that never ends |
| Celestial | Shichiseiken | `P092_Mystic` | white light flames, a blade of light |
| Celestial | Uo Uo Fruit (Azure Dragon) | `A28_Unnamed28` | cyan swirl, the dragon coiling |
| Celestial | Blue Spider Lily | `A12_POFREAURABlueHeat` | pale-blue rising glow |
| Cosmic | Red Stone of Aja | `A26_Aura` | red vortex with a sun flare, focused sunlight |
| Cosmic | Five-Leaf Grimoire | `A16_Dummy` | huge black-purple smoke, the devil inside |

## Approved bare (13)

| Relic | Why no effect |
|---|---|
| Gon's Fishing Rod | plain wooden rod |
| Kunai | plain steel |
| Sealing Scroll | plain paper and rods |
| Steel Ball | plain metal ball |
| Den Den Mushi | a snail phone |
| Fox Mask | white wood mask |
| Hunter License | a card |
| Akatsuki Ring | small ring |
| Leaf Village Headband | cloth and steel |
| Inosuke's Boar Mask | grey fur |
| Nezuko's Bamboo Muzzle | bamboo (Nezuko's Box carries the pink flames) |
| Tanjiro's Nichirin Blade | the only blue wisps read as lightning, not water |
| Inosuke's Nichirin Blades (Uncommon) | nothing fits Beast Breathing |

## Effect notes (what each looks like on a 3-stud relic)
Loudness: 1 quiet, 2 small, 3 medium, 4 loud, G giant (fills the screen), 0 empty.

| Effect | Looks like | Colours | Loud |
|---|---|---|---|
| A04_Unnamed4 | faint wisps / tiny arcs | blue | 1 |
| A06_Unnamed6 | little 4-point star sparkles | yellow | 2 |
| A12_POFREAURABlueHeat | rising flame aura | bright blue | 3 |
| A13_Electrocuted | tiny electric sparks hugging the object | blue | 1-2 |
| A15_HeatLightning | small lightning zaps | yellow, a bit of purple | 1 |
| A16_Dummy | huge dark smoke plume with veins | purple, black | 4 |
| A19_SasukeCurseAura | small flame wisp and a thin ring | purple | 2 |
| A20_AuraVFX | small smoke puffs | teal-green, lavender, black | 1-2 |
| A21_VortexFreeVFX | spinning ground vortex and a floating orb | lavender | 4 |
| A22_aura | flame puffs, slashes, crescents (pulses) | red-orange, white | 3 |
| A23_ChainAuraVFX | spectral chains spreading out, ground glow | blue | 3 |
| A24_Unnamed24 | spinning disc of lightning | white-blue | 4 |
| A25_Unnamed25 | see-through dark bubble with black wisps | grey, black | 3 |
| A26_Aura | swirling vortex with a lens flare | red | 4 |
| A27_Dummy | soft crescents, sometimes a dark star | pale green, pink, purple | 2 |
| A28_Unnamed28 | swirling disc with snowflakes | cyan | 3-4 |
| A29_Unnamed29 | (empty at relic size) | blue | 0 |
| A32_WindAwakening | wind slash arcs and specks | green, black | 3 |
| P012_AuraBlindObsession | glyphs and compass ring, **text baked in** | teal, black | excluded |
| P013_AuraSusanooArms | big spectral Susanoo arms (beams) and dark flames | magenta, purple | 4 |
| P014_AuraDarkRoger | cartoon emblem face billboard and flakes | purple | excluded |
| P015_AuraFireFist | fire clumps at the sides (barely shows on small relics) | orange | 1-2 |
| P016_AuraBlazingPinkHeart | tiny hearts | pink | 1 |
| P017_AuraFlameCrown | burning crown above, flame ribbons, red ground ring | orange, gold, red | 4 |
| P018_toxicaura | small toxic splats | lime green | 1 |
| P019_safeaura | white halo ring with a star-cross glint, light streaks | white, pale blue | 2-3 |
| P020_AuraFrozenBloom | faint glow and droplets | pale blue | 1 |
| P021_AuraSnowFlakes | frost wind wisps and snowflakes | white, ice blue | 2-3 |
| P022_AuraRedWings | floating hearts and a bat | red, pink, black | 2 |
| P023_AuraSaiyan | (empty at relic size) | red | 0 |
| P024_AuraThund | (empty at relic size) | mixed | 0 |
| P025_AuraTimeKillingA | rotating golden clock faces with Roman numerals | gold, red | 4 |
| P026_AuraAtomic | flame wisps and a ground ripple | purple | 3 |
| P027_AuraRomanticBloom | soft glow, petals and tiny hearts | pink | 2 |
| P028_AuraWaterBubbleTrio | cartoon ghost characters under a spotlight | blue, yellow | excluded |
| P029_AuraAether | holographic grid walls and hex floor | purple, blue | excluded |
| P030_AuraWhiteWings | floating feathers and a heart outline | white | 2 |
| P031_AuraKurama | smoke clouds with red-black claw tendrils | purple, pink, red, black | 4 |
| P032_AuraRedHeartFire | a tiny heart | pink | 1 |
| P033_Aurapumpk | flame (same setup as P015; big on tall relics) | orange | 1-3 |
| P034_AuraRainbFlame | small flame flecks | pink, orange | 2 |
| P035_AuraPurp | faint flecks | pink-lilac | 1 |
| P036_powerdropaura | neon glow and swirl | lime green | 3 |
| P037_AuraAnon | small curly wisps (steam, breeze) | white, grey | 1 |
| P038_AuraBinary404 | hacker screen with glyphs | green, black | excluded |
| P041_Event | rainbow smoke trail and coloured floor patches | rainbow | excluded (messy) |
| P052_Particles | sparse falling streaks | white | 0 |
| P064_SuperNamekian | small electric bolts | teal-green | 2 |
| P065_SSJ | ki flickers | pale gold | 2 |
| P066_SSJ2 | ki flickers | blue | 2 |
| P067_PureMajin | ki flickers | pink, purple | 2 |
| P070_Orange | screen-filling energy flares | orange-red | G |
| P071_Purple | screen-filling energy flares | purple | G |
| P072_Red | screen-filling energy flares | red | G |
| P085_Kaioken | tiny zaps | red | 1 |
| P087_SSJ3 | sparks and a warm glow | gold | 2 |
| P089_SSJCharge | streaks shooting out, white wind ring | gold, white | 3 |
| P090_SSJGCharge | (all emitters off) | - | 0 |
| P091_Omni | tall rising ki flames | white, red | 3 |
| P092_Mystic | tall rising ki flames, sometimes a blue spirit swirl | white, blue | 3 |
| P093_Kaiokenx20 | big ki flames | red-pink | 3-4 |
| P094_Kaiokenx4 | small ki flicker | red | 2 |
| P098_Silvaorbs2 | electric rings circling | purple | 3 |
| P121_TechSphere | small rings and an orbit line | cyan, green | 2 (tech look, unused) |
| P141_Teal | screen-filling energy blast | blue, purple | G |
| P142_HealAoe | wide faint drifting leaves and sparks | green | 1-2 (too faint, unused) |

Non-aura pack effects added in round 2 (they loop fine on a relic):

| Effect | Looks like | Colours | Loud |
|---|---|---|---|
| P010_End | jagged burst ring with a bright core and a ground splash | blue, white | 4 (use Boost 0.5 on small relics) |
| P058_Model | crackling lightning web and a red ground glow | red | 3-4 |
| P062_Stuff | big starburst flash with streaks (pulses) | white, pale blue | 3-4 |
| P063_Stuff | star flare with rays, floods the area with blue light (pulses) | blue, purple | 3 |
| P082_MeteorSpawn | halo ring above, ring on the ground, grey smoke | purple | 3 |
| P086_GiganticCrush | huge white shockwave ring and gold streaks | white, gold | G |
| P095_Model | flashy flare and a streak (pulses) | pink, white, blue | 2-3 |
| P106_Unnamed | 4-point sparkle stars (tiny unless boosted) | pale gold | 1, 3 at Boost 2.5 |
| P116_ball | starburst with a dark core (covers small objects) | red-orange | 3 |
| P127_Model | black smoke cloud with dark lightning (hides dark objects) | black | 3 |
| P138_Model | crackle hugging the object | magenta, purple | 2-3 |
| P139_Meteor | flames rising from a glowing bowl | orange, red, white | 3 |
| P140_Hiken | fire burst splash | red-orange | 3 |

Not usable: most other non-aura effects are directional attacks (beams flying off), offset slashes, or huge
explosions; P096 GigChain comes with a giant ring curtain; P130 DarkOrbSkill sits off to one side and floods the
area with red light; the L01-L05 level-up effects render empty.
