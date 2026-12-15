# Lantern and title perks (proposal Dec 14; approved and built Dec 15)

Denis: "titles and lanterns should give a bit more money or luck or something else like rolling
speed or more spirits spawning faster small boosts like that so that say you wanna hunt you equip
those that boosts your hunting, if you wanna grind money you equip a money one".

Status (Dec 15): Denis approved ("add the lantern and title perks"). Built as Config.CosmeticPerks,
shared/CosmeticPerks and server CosmeticPerkService, with a perk line on every Wardrobe card. One
change from the tables below: **Tester has no perk yet** (Denis Dec 15: "not yet"). Denis also asked
for **sets** ("filter them by sets so it's easy to re-equip sets, but you'd have to unlock the full set
to be able to equip it as a set"): Config.CosmeticSets pairs a lantern with its title (16 sets), and
the Wardrobe's Sets tab wears both with one tap once both are yours. A set gives no extra bonus.
Luck perks are a normal Luck source ("Lantern and title" in Your Luck) and do not count as Lasting
Luck, so swapping a lantern never opens a zone gate.

## Rules

- Each lantern and each title gives **one** small perk. You wear one lantern and one title, so
  at most two perks at once.
- There are five kinds:

  | Kind | What it does | Who wants it |
  |---|---|---|
  | Luck | +x% luck on every roll | everyone |
  | Income | +x% Cursed Energy from pedestals | money grind / AFK |
  | Haste | +x% roll speed | AFK rolling |
  | Spawns | wild spirits appear x% faster around you | hunting |
  | Bind | x% shorter bind hold | hunting |

- The size depends on how hard the item is to get:

  | Size | Perk | Source |
  |---|---|---|
  | Easy | 3% | codes, gifts, first mastery levels |
  | Mid | 5% | mid mastery, early feats |
  | Hard | 8% | late mastery, big feats |
  | Hardest | 10-12% | purifying a zone, Abyssal, 1T CE |

- Paid items (the Starter Pack's Moonlit lantern and Shrine Keeper title) get a Mid perk only. You
  can buy a head start, but the best perks are earned.
- The highest stack in one stat is the Abyss lantern plus Abyss Walker: +24% luck. That is far
  below one Luck Potion or the 2x Luck pass. In Lune terms it is about 20% faster late-tier finds
  for the player who earned both, so it is worth chasing without breaking the curve. Check it with
  tests/dropLadder before shipping.
- Perks are added together and then multiplied in as one source, so they never compound with each
  other. They show as their own "Lantern" and "Title" rows in the Your Luck panel, and as a chip on
  each Wardrobe card ("+8% Luck").
- Seen this way, the default Spirit lantern and having no title are simply "no perk".

## Lanterns (lean hunting)

| Lantern | How you get it | Perk |
|---|---|---|
| Spirit Blue | default | none |
| Moss | Forest mastery 3 | Spawns 3% |
| Firefly | Forest mastery 5 | Bind 5% |
| Willow | Forest mastery 7 | Spawns 8% |
| Forest Heart | purify the Forest | Spawns 12% |
| Ember | Village mastery 3 | Bind 3% |
| Chochin Red | Village mastery 5 | Spawns 5% |
| Bell Bronze | Village mastery 7 | Bind 8% |
| Village Heart | purify the Village | Bind 12% |
| Glyph | Ruins mastery 3 | Luck 3% |
| Moonstone | Ruins mastery 5 | Luck 5% |
| Arcane | Ruins mastery 7 | Luck 8% |
| Ruins Heart | purify the Ruins | Luck 12% |
| Sakura | Sacred Offering | Haste 5% |
| Gold Leaf | Sacred Offering | Income 8% |
| Void | Sacred Offering | Luck 8% |
| Moonlit | Starter Pack (paid) | Haste 5% |
| Starlight | 120-minute gift | Income 3% |
| Hanabi | LAUNCH code | Luck 3% |
| Ofuda Paper | roll 50K charms | Haste 8% |
| Soulfire | bind 250 spirits | Spawns 5% |
| Phoenix | Rebirth 3 | Income 5% |
| Giant's Gold | 10 different Huge | Income 8% |
| Colossus | a Titanic | Luck 8% |
| Abyss | an Abyssal | Luck 12% |

## Titles (lean home: luck, money, speed)

| Title | How you get it | Perk |
|---|---|---|
| Night Owl | 120-minute gift | Income 3% |
| Day One | LAUNCH code | Luck 3% |
| Early Spirit | EARLYSPIRIT code | Luck 3% |
| Shrine Keeper | Starter Pack (paid) | Income 5% |
| Tester | SHRINETESTER code | none yet (proposed Luck 10%; Denis Dec 15: "not yet") |
| Forest Warden | Forest mastery 9 | Spawns 8% |
| Village Keeper | Village mastery 9 | Bind 8% |
| Ruins Seer | Ruins mastery 9 | Luck 8% |
| Forest Purifier | purify the Forest | Spawns 10% |
| Village Purifier | purify the Village | Bind 10% |
| Ruins Purifier | purify the Ruins | Luck 10% |
| Endless Ofuda | roll 50K charms | Haste 10% |
| Exorcist | bind 1,000 spirits | Bind 10% |
| Eternal Pilgrim | Rebirth 10 | Luck 10% |
| Titan Slayer | a Titanic | Income 10% |
| Mutation Sage | all 5 mutations | Luck 10% |
| Abyss Walker | an Abyssal | Luck 12% |
| Spirit Magnate | earn 1T CE | Income 12% |

Codex titles and any title not listed here: none until assigned.

## Example setups

- **Hunting:** Forest Heart (+12% spawns) + Exorcist (+10% bind).
- **Money AFK:** Gold Leaf (+8% income) + Spirit Magnate (+12% income).
- **Rolling:** Abyss (+12% luck) + Abyss Walker (+12% luck), or Ofuda Paper (+8% haste) +
  Endless Ofuda (+10% haste).

## Build notes (once approved)

- Add Config.CosmeticPerks: id -> { Kind, Percent }, for both lanterns and titles.
- MultiplierService adds the luck, income and haste sources, including the LuckSources rows.
- Spawns hooks into the wild spawner, and Bind into the bind hold time.
- The Wardrobe shows a perk chip on each card and on the equipped item.
- Add a Lune test: every perk id exists, sizes stay within the caps, and paid items get at most Mid.
