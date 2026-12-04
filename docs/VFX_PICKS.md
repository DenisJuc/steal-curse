# Relic VFX picks (Dec 3, first pass)

Claude picked an effect (or none) for all 100 relics so Rosselle only has to review. The picks live in
`src/shared/RelicVfxPicks.luau` (`Picks` = 87 relics, `None` = 13 deliberately bare relics). Not live yet:
`Config.RelicAuras` is still false.

## How to review

1. Open the place in Studio, Play, type `/vfxassign`. The effect stands are in front, the relics by rarity behind,
   already wearing these picks (green label = has an effect).
2. Don't like one? Walk to an effect, press **E** (take it), walk to the relic, press **E** (put it on).
   E with empty hands clears a relic.
3. When done, type `/vfxassign export` and paste the printed table over `RelicVfxPicks.Picks` (or send it to Claude).

Contact sheet of every pick on its real model: `research_shots/vfx_picks/contact_sheet.jpg` (raw shots in
`research_shots/vfx_picks/raw/`, the 66 effects on their own in `research_shots/vfx_picks/effects/`).

## Rules used

1. Element and anime first (fire on fire items, frost on ice, lightning on lightning, cursed smoke on cursed items,
   Susanoo on Madara's Gunbai, Kamui vortex on Tobi's Mask, chains on Judgment Chain, Super Saiyan ki on Dragon Ball
   items, Infinity bubble on Gojo's Blindfold).
2. Colours checked on the real models in Studio. Swapped after the check: Bara Bara (red fruit, was purple ki),
   Rokakaka (orange with purple gems, now purple wisp), Death Painting (purple figure on red, was green glow), Goro Goro
   (yellow fruit, was purple rings), Three-Leaf Grimoire (gold clover, now gold stars), Bashosen (red-white fan).
3. Louder with rarity: Commons get quiet flecks or nothing, Celestial and Cosmic get the vortexes, rings, clocks and
   fire crowns.
4. 13 relics stay bare on purpose (plain objects where every effect would be random).
5. Only purchased-pack effects. Not used: text or logos baked in (P012 compass text, P014 emblem face, P038 hacker
   screen, P028 cartoon characters, P029 tech grid), screen-filling ones (P070, P071, P072, P141), empty ones.

## Things to look at first

- **Madara's Gunbai (Epic)** has the Susanoo arms (P013), the loudest effect below Mythic. It is the anime match the
  owner asked for; swap to something quieter if it out-shines the Mythics.
- **Tobi's Mask (Legendary)** has the Kamui vortex (A21), same as Hogyoku and Mahoraga's Wheel (Celestial).
- Effects scale with the model's size, so a tall Common (Explosive Tag) can look bigger than a small Epic, and flat
  or small top-tier relics (Luffy's Straw Hat, Super Dragon Ball) look only medium. When this is wired into the
  pedestals, a per-tier size boost (RelicAura already takes `Boost`) would fix that without re-picking.
- P015 Fire Fist hardly shows on small relics, so Mera Mera uses A22 (red-orange flame puffs) instead.
- Dark smoke (A16, A25) shows well on the grey test wall; check it against the real night base.
- 40 different effects cover 87 relics, so many repeat (most used 4 times). Repeats are kept inside one theme
  (for example P094 red flicker on four red items).

## Picks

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
| Rare | Gojo's Blindfold | `A25_Unnamed25` | see-through dark bubble, Infinity |
| Rare | DIO's Diary | `P094_Kaiokenx4` | faint red flicker, DIO's vampire red on a red-brown book |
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
| Epic | Demon-Slayer Sword | `P026_AuraAtomic` | purple-black flames, anti-magic |
| Epic | Nezuko's Box | `P034_AuraRainbFlame` | pink flame flecks, Exploding Blood |
| Epic | Demon-Slasher Katana | `A25_Unnamed25` | grey dark bubble, its grey aura |
| Legendary | Kubikiribocho | `P093_Kaiokenx20` | big red ki, it drinks blood |
| Legendary | Stand Arrow | `P089_SSJCharge` | gold rays streaking off the gold arrowhead |
| Legendary | Split Soul Katana | `P092_Mystic` | pale white flames, a ghost copy |
| Legendary | Four-Star Dragon Ball | `P087_SSJ3` | gold sparks and glow, Super Saiyan |
| Legendary | Goro Goro Fruit | `A24_Unnamed24` | blue-white lightning ring, Enel |
| Legendary | Pika Pika Fruit | `P019_safeaura` | white halo and light beams |
| Legendary | Zoro's Three Swords | `A32_WindAwakening` | green wind slashes, Tatsumaki |
| Legendary | Bashosen | `P091_Omni` | white and red flames, match the red-white fan |
| Legendary | Amber Purifying Jar | `P087_SSJ3` | warm amber glow |
| Legendary | Quincy Medallion | `P019_safeaura` | white halo with a star-cross |
| Legendary | Demon-Destroyer Sword | `A22_aura` | red bursts and slashes, red runes |
| Legendary | Tobi's Mask | `A21_VortexFreeVFX` | swirling vortex, Kamui (anime match; loud) |
| Legendary | Tanjiro's Hanafuda Earrings | `P089_SSJCharge` | gold rays, the sun of Hinokami Kagura |
| Mythic | Hollow Mask | `P093_Kaiokenx20` | big red ki, matches the red stripes |
| Mythic | Sukuna's Finger | `P031_AuraKurama` | purple smoke and red-black tendrils, cursed |
| Mythic | Death Painting Womb | `P031_AuraKurama` | purple smoke and red-black tendrils, match the purple figure on red |
| Mythic | Inverted Spear of Heaven | `P026_AuraAtomic` | purple flames, techniques unravel |
| Mythic | Ope Ope Fruit | `A28_Unnamed28` | pale-blue swirling disc, ROOM |
| Mythic | Yami Yami Fruit | `A16_Dummy` | big black-purple smoke, darkness |
| Mythic | Yoru | `A16_Dummy` | black-purple smoke around the black blade |
| Mythic | Saint's Corpse Part | `P019_safeaura` | holy white halo on the gilded reliquary |
| Mythic | Tori Tori Fruit (Phoenix) | `A12_POFREAURABlueHeat` | blue rising flames, Marco's fire |
| Mythic | Benihisago | `A26_Aura` | red swirling vortex, it sucks you in |
| Mythic | Hokage Hat | `P017_AuraFlameCrown` | a crown of fire, the Will of Fire |
| Mythic | Tengen's Nichirin Cleavers | `A24_Unnamed24` | crackling shockwave ring, Sound Breathing |
| Celestial | Hogyoku | `A21_VortexFreeVFX` | purple vortex and floating orb around the purple orb |
| Celestial | Super Dragon Ball | `P093_Kaiokenx20` | big red ki, Super Saiyan God red |
| Celestial | Requiem Arrow | `P025_AuraTimeKillingA` | golden clock rings, the loop that never ends |
| Celestial | Kamutoke | `A24_Unnamed24` | blue-white lightning ring |
| Celestial | Prison Realm | `P031_AuraKurama` | cursed purple smoke and red-black tendrils |
| Celestial | Shichiseiken | `P092_Mystic` | white light flames, a blade of light |
| Celestial | Uo Uo Fruit (Azure Dragon) | `A28_Unnamed28` | cyan swirl, the dragon coiling |
| Celestial | Blue Spider Lily | `A12_POFREAURABlueHeat` | pale-blue rising glow |
| Celestial | Flying Nimbus | `P089_SSJCharge` | gold speed streaks on the yellow cloud |
| Celestial | Luffy's Straw Hat | `P089_SSJCharge` | gold rays and a wind ring, Sun God Nika |
| Celestial | Mahoraga's Wheel | `A21_VortexFreeVFX` | big spinning vortex, the wheel turns as it adapts |
| Cosmic | Red Stone of Aja | `A26_Aura` | red vortex with a sun flare, focused sunlight |
| Cosmic | Gura Gura Fruit | `A24_Unnamed24` | cracking shockwave ring, the quake |
| Cosmic | Five-Leaf Grimoire | `A16_Dummy` | huge black-purple smoke, the devil inside |
| Cosmic | Yoriichi's Nichirin Blade | `P017_AuraFlameCrown` | crown of fire, Sun Breathing |
| Common | Gon's Fishing Rod | no effect | plain wooden rod |
| Common | Kunai | no effect | plain steel |
| Common | Sealing Scroll | no effect | plain paper and rods |
| Common | Steel Ball | no effect | plain metal ball |
| Common | Den Den Mushi | no effect | a snail phone |
| Common | Fox Mask | no effect | white wood mask |
| Common | Hunter License | no effect | a card |
| Common | Akatsuki Ring | no effect | small ring |
| Common | Leaf Village Headband | no effect | cloth and steel |
| Common | Inosuke's Boar Mask | no effect | grey fur |
| Common | Nezuko's Bamboo Muzzle | no effect | bamboo (Nezuko's Box carries the pink flames) |
| Common | Tanjiro's Nichirin Blade | no effect | the only blue wisps read as lightning, not water |
| Uncommon | Inosuke's Nichirin Blades | no effect | nothing fits Beast Breathing |

## The 66 effects (what each looks like on a 3-stud relic)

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

## Next step (after Rosselle approves)

Install the picked templates into `assets/VFX/Auras`, make PedestalAuras read `RelicVfxPicks` (with a per-tier size
boost), then set `Config.RelicAuras = true`.
