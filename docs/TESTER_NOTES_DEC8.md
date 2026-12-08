# Tester notes check (Dec 8)

Denis's 34 in-game notes from the Dec 5 playtest (`work/feedback/FEEDBACK.md`), plus the Dec 6
chat notes, checked one by one against the code on Dec 8.

## Fixed

| Note | Where |
|---|---|
| Lightning spirits stay after sealing | 9dc4bb5 |
| No travel buttons on mobile | 9dc4bb5 |
| "Unlock at shrine" text on pedestals is outdated | 9dc4bb5 |
| 200 luck but the zone wall says no (rounding) | 9dc4bb5 |
| Sell All skips Huge/Titanic | 9dc4bb5 |
| Mutated finds look normal at first | 9dc4bb5 |
| Wrong rarity colours while sealing | 9dc4bb5 |
| Bounties pay millions / progression too fast / skill tree too easy / game nearly done without a Mythic / pedestals maxed fast / do upgrades scale with Rebirth | Economy steps 1-7 |
| Luck cap too low but reached too fast / more, pricier luck tiers | Economy steps 3 and 7 (60 ranks gated by Rebirth) |
| Friends: +1% each, 5% max | Economy step 4 |
| Each new pedestal should cost more | Economy step 3 |
| Huge/Titanic never worth equipping | Income x5 / x15 (Dec 5) |
| Event-zone indicator on screen | 91d1bc4 (now shown everywhere, below) |
| **Events active anywhere, not zone-specific** | **Dec 8**: buffs count for everyone in the server wherever they are. Event luck is part of everyone's luck (home rolls too, and the HUD's xN), mutation chance applies to every roll, bonus rolls to every seal, and Spirit Storm lightning to the whole wild. The chip shows the whole time an event runs, and the banner, chat line and shop cards name no zone. The beam and sky still show over the event's own area. Checked in Studio: Blood Moon took luck from x2 to x3 while standing in town. |
| **Selling dupes is weird: sell discovered relics that are very weak** | **Dec 8**: one rule, "Sell weak finds": already in your Codex and Equip Best would not put it on your board (no pedestal left empty). The Backpack button is now "Sell weak". |
| **Auto-sell menu is confusing** | **Dec 8**: one big switch, an "Always keep" rarity ladder, and two switches (mutations, Huge & Titanic). |
| **Fusion "GOAL" pop-ups still showing** | **Dec 8**: the Fusion-era extras (Essence, Attune tickets, Resonance, Mutation Goals) are retired on the server. |
| **Frequency Focus / families don't exist any more** | **Dec 8**: skill removed; the Codex "Unlocks the X Signal Frequency" rewards removed. |
| **Core Luck numbers** | **Dec 8**: the text said x10 every 10 ranks. Live luck is about x1.21 a rank (x10 every 12 ranks, x100,000 at rank 60). |
| **Seal on players' backs looks like a pill** | **Dec 8**: now a small ofuda talisman with a 封 hanko, tier-coloured border and cord, glowing more at higher tiers. |

## Investigated, decision needed: Huge odds

Note: "how do I find a blue Huge before all the Commons, something is wrong with the luck".

Confirmed in the simulator (`work/diag/hugeLadder.luau`, regular player, 3 x 20 min a day):

| Live odds | Set done | First Huge | First Titanic |
|---|---|---|---|
| Common | 0.1 h | 0.7 h | - |
| Uncommon | 0.2 h | 0.2 h | 1.8 h |
| Rare | 0.4 h | 0.4 h | 1.8 h |
| Epic | 1.3 h | 0.6 h | 3.9 h |
| Legendary | 4.6 h | 2.2 h | 6.1 h |

Cause: the Huge chance rises with rarity (Common 1/1000, Rare 1/170, Epic 1/95...), and the three
free Huge Attunement ranks double it. So a Rare find is 6x more likely to be Huge than a Common,
Huges come in the wrong order, and every tier up to Epic has a Huge within about an hour.

Tried: the same Huge chance for every tier, so Huges follow the normal order. With 1/2000 (Titanic
1/40000) the order is right (Common Huge first) and Huges arrive after the normal sets, but boards
almost never show a Huge by day 30, because a Huge Common earns less than normal top finds. So fixing
the order means re-tuning the step 7 Huge/Titanic endgame (Attunement growth, Titanic rates, income
multipliers) in the simulator. Not changed yet.

## Still open

- Codex: a notification dot on the Rewards tab
- Camera zoom-out limit
- Server / global / rare-roll chat channels
- A light green wall on unlocked zones (to see the better-luck zones)
- Explain what mutations do; make them look worth it (not just dots in the inventory)
- Huge/Titanic: a title to identify them on the board
- Inventory sorting (rarity, income)
- Rebirth count above other players' totems
- Q highlight: a different colour for things you can interact with
- A weekly gift, not just the 2 h playtime one
- Pika Pika and Guardian effects too strong
- Lightning luck visual (maybe a 3D model)
