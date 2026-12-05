# Why the base shows the same relic twice (Dec 5 research, round 2 at the end)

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

## Round 1 recommendation (rejected)

The first pass recommended:
- **C:** Equip Best prefers variety within 80% income.
- **E:** a variety bonus.

Denis turned both down (Dec 5):
- He doesn't want Equip Best to skip the best relics.
- He doesn't want a buff just for picking different relics.

## Round 2: options that keep Equip Best honest and add no variety buff

The sim is in the second half of `lune run tests/duplicateDisplayReport`. Each row is 300 seeds, and income is a percentage of today's Equip Best.

### S. Copies stack on their relic's pedestal (recommended)

- A relic is shown on **one** pedestal.
- Extra copies (same relic, same mutation) **stack onto it** instead of taking another pedestal, up to x3.
- The pedestal shows one relic with a **x2 / x3 badge**, and the display grows with the stack (a second aura ring at x2, a brighter one at x3).
- Each stacked copy earns a share of its income.

Why this fits both rules:
- **Equip Best still equips the best.** It computes the most income possible under the rule. Copies aren't hidden or skipped; they count, on their own pedestal.
- **There's no variety bonus.** Nothing pays you for having different relics. Copies simply stop taking up extra pedestals, so the free pedestals fill with your next-best relics.
- **Copies become satisfying.** The 2nd and 3rd Jotaro's Cap make *that* pedestal look grander instead of repeating it next door.

How much each stacked copy should pay:

| Stage | Pedestals | Distinct today → with stacks | Copy pays 100% | 50% | **25%** | **10%** |
|---|---|---|---|---|---|---|
| early | 4 | 3.6 → **4.0** | 121% | 109% | 103% | 99% |
| early | 8 | 6.2 → **8.0** | 127% | 110% | 101% | 96% |
| mid | 6 | 4.8 → **6.0** | 134% | 113% | 103% | 97% |
| mid | 8 | 5.9 → **8.0** | 136% | 112% | 101% | 94% |
| late | 4 | 2.6 → **4.0** | 153% | 124% | 110% | 102% |
| late | 6 | 3.0 → **6.0** | 166% | 130% | 112% | 102% |
| late | 8 | 3.6 → **8.0** | 170% | 131% | 112% | 101% |

What the numbers say:
- At **10–25% per stacked copy**, income stays within about −6% to +12% of today, and **every pedestal shows a different relic**.
- At 100% it would be a big hidden buff (+20–70%). That's not wanted.

Suggested values:
- **Start at 20% per copy, x3 max.** It's roughly income-neutral, with a small reward for copies late game.
- Put both numbers in `Config.Pedestals` (`StackMax`, `StackShare`) so the balance sim can tune them.

What it would touch:
- `Economy.equipBest`: group candidates by relic + mutation, then rank groups by "best copy + stacked share".
- Pedestal data: a pedestal holds up to 3 Uids.
- `PedestalVisuals`: stack badge and stack rings.
- The Backpack "on pedestal" marks.
- Manual placing: putting a copy of a displayed relic on another pedestal offers "Stack it" instead. You can't show two copies separately.

### R. Duplicate protection on rolls (doesn't fix it)

How it was modelled: a roll that lands on a relic you already own is redrawn inside the same tier.

Why it doesn't work:
- Late-game distinct relics on display don't move (3.0 → 3.0 on 6 pedestals). The best relic of your top tier still repeats, because you only need 2–3 copies of it.
- It also changes what players roll, which works against chasing a specific relic.
- (The sim's income change for this row isn't trustworthy: the redraw uses base weights, not the luck sampler.)

**Not recommended.**

### Considered and dropped

- **Flat income per tier, so ties pick variety.** It's honest, but it removes the reason to chase the rarest relic in a tier. That rewrites the economy.
- **Hard one-of-each with copies earning nothing.** That's S at 0%: it costs 3–7% income and makes copies worthless. Stacking is the same rule with copies still mattering.
- **Copies only look different** (variant auras). That's cosmetic only; the base still holds the same relic twice.

## Recommendation

**S: copies stack on one pedestal (x3, about 20% each), with the stack shown on the pedestal.**

- Equip Best stays truthful.
- There's no variety bonus.
- Every pedestal shows a different relic.
- Income stays about where it is today.
- The 2nd and 3rd copies finally *do* something you can see.
