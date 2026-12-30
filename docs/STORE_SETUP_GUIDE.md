# Passes, products, badges and the group: how to make them

Everything below lives in the **Creator Hub** (create.roblox.com → Creations). When each one is
made, copy its **ID** (the number in its page URL, or "Copy Asset ID" in its ⋯ menu) and paste
them all to Claude in one message. Claude puts them in `src/shared/Config.luau` and tests a
purchase of each kind in Studio.

## 0. The game has to exist on Roblox first

Passes, products and badges belong to an experience. If the game isn't on Roblox yet:
Studio → File → **Publish to Roblox As…** → new experience, then in the Creator Hub keep it
**Private** (Experience → Configure → Audience / Privacy) until release. Only you publish.

## 1. Game passes (6): one-time buys

Creator Hub → your experience → **Monetization → Passes** → **Create a Pass**. Upload a 512×512
image (any placeholder works now; Claude can make proper icons), give the name and description,
Create. Then open the pass → **Sales** → turn on **Item for Sale** → set the price → Save.

| Config key | Name | Description | Suggested price |
|---|---|---|---|
| `DoubleLuck` | 2x Luck | Double luck on every roll, forever. Counts toward opening new zones. | 299 |
| `FasterSeal` | Faster Rolls | 33% more rolls, forever | 199 |
| `MoreIncome` | +50% Income | More Cursed Energy from every pedestal | 249 |
| `AutoEquip` | Auto Equip | Your best relics placed on your pedestals for you | 49 |
| `StarterPack` | Starter Pack | The One Piece, a treasure relic that always earns as much as your best relic (only in this pack), Moonlit lantern, Shrine Keeper title and 9 potions (3 Luck, 3 Haste, 3 Fortune). Once only. | 79 |
| `GoldenPedestal` | Golden Pedestal | A 7th pedestal at your best pedestal's level. The relic on it earns +50%. | 199 |

The Starter Pack (Dec 8) is pass 2113253397 (`Config.GamePasses.StarterPack`). Its image is
`store/icons/passes/StarterPack.png` (made by `python tools/starter_pack_icon.py`). It's a pass, so Roblox sells it only once; the game gives the
contents the first time it sees the pass (bought in game, on the website, or after a data wipe).
Its relic is The One Piece (Dec 30; before that the Moonlit Gojo's Blindfold), in a gold variant that
rolls never give (`RelicConfig.Exclusive`, `MutationConfig.Exclusive`); it is favourited on arrival so
auto-sell and Sell All skip it. Players who bought the pack before keep the blindfold and get The One
Piece once, the next time they join.

The Golden Pedestal (Dec 10) is pass 2116609060 (`Config.GamePasses.GoldenPedestal`). Its image is
`store/icons/passes/GoldenPedestal.png`.

Dec 8 review: prices lowered from 399 / 249 / 299 (2x Luck is the main earner in RNG games, and
since the zone gate rescale it also opens each zone about one Rebirth sooner).

## 2. Developer products (6): buy again and again

Creator Hub → your experience → **Monetization → Developer Products** → **Create a Developer
Product**. Image (optional), name, description, price → Save.

| Config key | Name | Description | Suggested price |
|---|---|---|---|
| `LuckPotion` | Luck Potion | x2 Luck for 10 minutes. Not shown in the shop since Dec 29 (the bundle replaces it); keep the product so old receipts still work. | 19 |
| `PotionBundle` | Potion Bundle | 3 Luck, 3 Haste and 3 Fortune potions. Shown once the player owns the Starter Pack. | 99 |
| `ServerLuck` | Server Luck x2 | x2 Luck for everyone in the server for 15 minutes | 149 |
| `EventBloodMoon` | Blood Moon | x1.5 Luck for everyone in the server for 5 minutes. Buying again adds 5 minutes. | 49 |
| `EventSpiritStorm` | Spirit Storm | x2 bonus rolls from every seal and lightning across the wild, for everyone, 5 minutes. Buying again adds 5 minutes. | 49 |
| `EventStarFall` | Star Fall | x2 mutation chance for everyone in the server for 5 minutes. Buying again adds 5 minutes. | 49 |

Dec 8 review: events were 149 R$ for 5 minutes of x1.5, worse than a 39 R$ Luck Potion (10 minutes
of x2); now a cheap server-wide impulse buy, priced per minute like Server Luck. Bundle 99 → 79 and
Server Luck 199 → 149 for the same reason.

Prices are a starting point; the shop reads the real price from Roblox, so you can change them
any time without a code change.

## 3. Badges (10)

Creator Hub → your experience → **Engagement → Badges** → **Create a Badge** (or the experience's
⋯ menu → Create Badge). Name, description, a 512×512 icon, Enabled on → Create.
**5 badges are free per game per day (GMT); more that day cost 100 Robux each**, so make 5 today
and 5 tomorrow to pay nothing.

| Config key | Name | Description |
|---|---|---|
| `FirstSeal` | First Seal | Seal your first relic |
| `FirstShowcase` | Showcase Owner | Own a Showcase |
| `HuntStreak2` | On the Hunt | Reach a x2 hunt streak |
| `FirstLegendary` | Legendary Find | Find a Legendary relic |
| `Codex25` | Collector | 25 relics in the Codex |
| `Codex50` | Archivist | 50 relics in the Codex |
| `FirstRebirth` | Reborn | Rebirth for the first time |
| `FirstMythic` | Mythic Find | Find a Mythic relic |
| `FirstCosmic` | Cosmic Find | Find a Cosmic relic |
| `Codex100` | Keeper of Curses | Complete the Normal Codex |

## 4. The group (optional, gives members 3 Luck Potions once)

roblox.com → Communities → **Create Community** (costs 100 Robux). Send Claude the community id
(the number in its URL).

## What to send back

```
DoubleLuck = …, FasterSeal = …, MoreIncome = …, AutoEquip = …
LuckPotion = …, PotionBundle = …, ServerLuck = …, EventBloodMoon = …, EventSpiritStorm = …, EventStarFall = …
FirstSeal = …, FirstShowcase = …, … (badges)
GroupId = …
```

Sources: [Roblox Badges docs](https://create.roblox.com/docs/production/publishing/badges),
[Free badge announcement](https://devforum.roblox.com/t/announcing-free-badge-creations/1680515).
