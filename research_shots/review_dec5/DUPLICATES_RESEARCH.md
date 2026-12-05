# Why the base shows the same relic twice (Dec 5 research)

Denis's note: 4 pedestals, two of them Jotaro's Cap and two Benihime, same aura twice. "It doesn't diversify the base."

This is research only. Nothing is changed in the game yet.

## Cause

Three rules together put copies on the pedestals:

1. **Equip Best looks at income only** (`Economy.equipBest`, src/shared/Economy.luau:139). It sorts every relic you own by CE/sec and fills the pedestals from the top. It never checks whether a relic is already on display.
2. **Income comes from rarity** (`RelicIncome`, from each relic's 1-in-N odds). Inside a tier, the rarest relic always earns the most. So once you own a few copies of the best relic in your top tier, all of them beat everything else you have.
   - Example: Jotaro's Cap is Rare weight 44 and Benihime is Rare weight 64. Both are among the best-paying Rares, so two copies of each beat any Uncommon.
3. **Nothing removes the copies.** The default auto-sell is Keep All, and Protect First / Protect Mutated keep even more. Fusion (copies → rank) exists in CollectionConfig but is gated off.

Also: the aura on a pedestal comes from the relic and its tier. The same relic always gives the same aura, so copies look exactly alike.

`FillEmpty` (free auto-fill of empty pedestals) can also place copies. It takes the best new finds from a batch, but those happen less often.

## How often it happens (sim)

The sim is `lune run tests/duplicateDisplayReport`. Each row is 300 seeds, rolling on the live Ladder odds with everything kept, then Equip Best.

| Stage | Pedestals | Runs with a repeat on display | Distinct relics shown | Most repeated |
|---|---|---|---|---|
| early (150 rolls, luck x2) | 4 | 37% | 3.6 / 4 | (spread out) |
| early | 6 | 67% | 5.0 / 6 | Inosuke's Blades 13% |
| early | 8 | 91% | 6.2 / 8 | Inosuke's Blades 43% |
| mid (600 rolls, luck x6) | 4 | 52% | 3.4 / 4 | Demon-Slayer Sword 8% |
| mid | 6 | 79% | 4.8 / 6 | Jotaro's Cap 10% |
| mid | 8 | 94% | 5.9 / 8 | **Jotaro's Cap 35%** |
| late (2000 rolls, luck x20) | 4 | 84% | 2.6 / 4 | **Demon-Slasher Katana 71%** |
| late | 6 | **100%** | **3.0 / 6** | Demon-Slasher Katana 89% |
| late | 8 | **100%** | 3.6 / 8 | Katana 89%, Nezuko's Box 61% |

It gets worse the longer you play:
- Mid-game, about half the bases show a repeat.
- Late game, every base does, and 6 pedestals hold only about 3 different relics.

What Denis saw is the normal result, not bad luck.

## Options

Income below is a percentage of today's Equip Best income. The sim compares A–D head to head.

| | Rule | Income kept | Distinct shown (late, 6 ped.) | Notes |
|---|---|---|---|---|
| A | **One of each relic on display** (hard rule) | 93–97% | 6 / 6 | Simplest and clearest. Costs 3–7% income. Blocks a player who *wants* two Katanas. |
| B | One per relic + mutation (a Golden copy may sit next to a plain one) | same as A today | same as A | Mutations are rare at rank 0, so in practice B equals A. It becomes meaningful later. |
| C | **Equip Best prefers a new relic if it earns ≥ 80% of the copy it replaces** | **97–99.5%** | **5.9 / 6** | Changes only the button, not the rules. Manual placing still allows copies. Almost free. |
| D | Each extra copy of a relic earns half | 92–98% | partly | Punishes the player. Feels bad and is hard to read on the UI. |
| E | **Variety bonus**: +X% income for each different relic on display (e.g. +3% each, so 6 different = +15%) | > 100% | ~6 / 6 (Equip Best maximizes it) | Turns variety into a reward instead of a rule. Needs a small HUD/shrine line ("6 different relics: +15%"). Adds a new goal. Needs balancing. |
| F | Turn on Fusion (3/5/4 copies → rank up) | n/a | indirect | Copies get spent instead of displayed. It is a larger feature with its own gate (`BalanceTrials.collectionEnabled`). |

A cosmetic option that can go with any of the above: give a repeated relic a different aura look (a second aura template per tier), so two copies at least don't look identical. It doesn't fix the base feeling samey, so it's not a fix on its own.

## Recommendation

1. **Now: C.** Equip Best (and Auto Equip, which calls it) prefers variety within 80% income.
   - Cost: 1–3% income. Late-game bases go from 3 to almost 6 different relics on 6 pedestals.
   - Players keep full control: you can still place two copies by hand.
   - It is a small change in `Economy.equipBest`, plus a pure spec test.
   - Do the same in `FillEmpty`: skip a relic id that is already displayed when another new find is within 80%.
2. **Next: E, a variety bonus** if Denis wants variety to feel *rewarding*, not just enforced.
   - Once there is a bonus, Equip Best maximizes income including it, so C is no longer needed: the button picks variety because it pays.
   - Show it on the shrine panel with an icon and "+15%". Don't make it a text-only line.
   - Tune the per-relic % in the balance sim so it doesn't break pacing.
3. Skip D, which punishes the player. Keep A as a fallback if C still feels samey.

The 80% threshold is a tunable (it would live in `Config.Pedestals`). At 70% the sim shows even more variety for about 1% more income lost. At 90% it is nearly invisible.
