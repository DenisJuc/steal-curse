# Economy step 4 (Dec 7 2026): friends and the hunt's undiscovered bonus

Plan: `docs/ECONOMY_PLAN_DEC6.md`. Before: `STEP3_DEC7.md`. Raw run: `STEP4_DEC7_RAW.txt`
(`lune run tests/economyBaseline 30 10 8`, same seeds, plus a Scan cohort with 3 friends).

The reward half of this step (smaller gifts, bounties and chests paid from the 5-minute average
income) shipped in step 2; rewards stay at or under 25% of CE (16-23% here).

## What changed in the game

- **Friends** (decision 2): +1% luck per Roblox friend in the server (was +10%), 3 friends max.
  Kindred Spirits now has 4 ranks of +1% per friend (was 2 ranks of +5%), costing
  50K / 250K / 1.25M / 6M before the tree's price scale. Most a player can get: +5% per friend,
  +15% with three (was +60%). Old saves with 2 Kindred ranks keep them.
- **Hunt rolls favour undiscovered relics**: captures and their bonus rolls first roll the tier as
  before, then pick inside that tier with relics you have not found weighted x1.25
  (`Config.Hunt.UndiscoveredWeight`). Tier odds never change. Scans, offerings and bounty rolls are
  unchanged.

## Sim (p50)

| | Step 3 | Step 4 |
|---|---|---|
| Scan 10 h, luck at 10 h | x8.87K | x8.87K (x10.2K with 3 friends) |
| Scan 10 h, Rebirth 5 / 8 with 3 friends | - | 2.8 h / 8.0 h (2.9 h / 8.3 h without) |
| Hunt 30 h, unique relics at 30 h | 89 | 90 |
| Hunt 30 h, first Celestial | 22 h (8/8) | 17 h (7/8) |
| Hunt 30 h, rewards share | 20% | 23% |

What it means:

1. Friends are a small, steady bonus: about 4% faster Rebirths with three friends, so playing
   alone is not a big disadvantage.
2. The undiscovered bonus nudges Codex progress for hunters; it is small by design.
3. Denis's Dec 6 calibration gap (luck about x1.4 above the sim) matched the old friend bonus;
   with the new numbers, friends can explain at most x1.15.

Next: step 5, Studio test of the whole loop (new menus for Rebirth gates, level cap pill, gated
slots, Kindred ranks, friend chip).
