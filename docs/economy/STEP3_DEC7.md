# Economy step 3 (Dec 7 2026): Rebirth gates, luck-rank budgets, pedestal curve

Plan: `docs/ECONOMY_PLAN_DEC6.md`. Before: `STEP2_DEC7.md`. Raw run: `STEP3_DEC7_RAW.txt`
(`lune run tests/economyBaseline 30 10 8`, same seeds). Prices were fitted with the new
`lune run tests/economyTune [rounds] [seeds]` (30 h Scan runs against the stage targets).

## What changed in the game

- **Rebirth prices come from a table** (`Config.Rebirth.Costs`), fitted to the stage targets:
  500K, 170M, 3.4B, 38B, 56B, 680B, 2.4T, 7.1T, 11T, 24T, 43T, 63T, 82T, 100T, 220T, 340T.
  Past R16 each costs x3 the one before. Rebirth income step 0.5 -> 0.25 (luck stays +0.1).
- **Core Luck ranks are gated by Rebirths**: cap 18 at R0, 25 at R1, +3 a Rebirth to R6, then
  +2 to rank 60 at R16 (`SkillConfig.CoreLuckCaps`). Ranks 19 to 60 have their own fitted prices
  (`SkillConfig.CoreLuckCosts`, 3M up to 84T, each 10-60% above the one before).
- **Skill tree prices no longer grow x2.5 per Rebirth.** Huge Attunement rank 5 needs R5;
  Titanic Attunement ranks 2 / 3 need R5 / R7.
- **Pedestal curve**: level cap 30 + 6 per Rebirth (hard cap 126 at R16). Income x1.10 a level
  to 50, then x1.04. Cost x1.28 a level to 50, then x1.22, and x1.5 per later slot. Slot 5 needs
  R1, slot 6 needs R3 (prices 5K / 500K / 25M unchanged).
- **Size x mutation overlap** (decision 4): `1 + s + m + s*m/4` instead of `S x M`, where s and m
  are the bonuses above x1. Each alone pays in full; Titanic Abyssal is x28.5 (was x60).
- **Menus**: Rebirth panel shows what the next Rebirth unlocks (luck rank, pedestal level cap,
  new pedestal slot). A capped pedestal shows a "REBIRTH +6 LV" pill; a gated slot shows
  "Unlocks at Rebirth N" instead of a buy button; capped skill nodes say which Rebirth raises them.
  The server refuses gated buys with the same wording.

## Sim, step 2 -> step 3 (Scan, 30 h runs, p50)

| | Step 2 | Step 3 | Target |
|---|---|---|---|
| Rebirth 1 | 15 m | 17 m | 15-20 m |
| Rebirth 2 / 3 / 4 / 5 | 25 m / 35 m / 46 m / 60 m | 57 m / 1.5 h / 2.5 h / 3.1 h | 30-60 m apart |
| Rebirth 6 / 7 / 8 | 1.5 h / 3.0 h / 6.6 h | 5.0 h / 7.3 h / 9.7 h | 1.5-3 h apart |
| Rebirths in 30 h | 9 | 16 | R16 near 28 h |
| Core Luck capped | 46 m | 26 h | late |
| Luck at 30 h | x342 | x429K | |
| First Mythic | 5.1 h | 3.2 h | 2-4 h |
| First Celestial | 1/8 (24 h) | 7/8 (23 h) | 15-30 h |
| Skill tree but luck done | - | 7.3 h | 6-10 h |
| p90 purchase gap | 34 m | 9 m | <= 30 m |
| Longest wait per run | 13.3 h | 2.9 h | |
| Rewards share at 30 h | 16% | 17% | <= 25% |

10 h runs: Rebirth 1 at 15 / 10 / 10 m (Scan / Hunt / Pass), Rebirth 5 at 2.9 / 2.6 / 2.0 h,
first Mythic 2.6 / 2.5 / 1.6 h, p90 purchase gap 11-12 m.

What it means:

1. The early game is slower and steady: about 45 m between Rebirths to R5, then about
   2 h each. The 13 h waits at the end are gone; luck keeps growing all 30 hours.
2. Mythic lands in 2.5-3.2 h for free players. Celestial lands at 22-23 h for free players
   and about 12 h for pass owners.
3. The tree (without deep luck) is done at 6-7.5 h for free players, 4 h for pass owners.
4. One miss stays open: the "shop empty" check (everything but Rebirth maxed) now first
   happens at about 4 h, because each Rebirth stage ends with its levels and luck ranks
   bought and the player saving for the Rebirth. The waits are short (p90 gap 9 m, longest
   about 3 h and mostly across session breaks), but the plan's "never empty before 30 h"
   is not met as written. Pass owners reach R16 by about 20 h and then wait 5+ h with
   nothing left (end of content).
5. Tried and dropped: x1.32 late pedestal cost (starved Rebirths 13+). Cap +4 to 94 left
   p90 gaps at 32-41 m; +6 to 126 brought them to 8-12 m.

Still open from the plan: Hunt x1.25 weight for undiscovered relics; friends (step 4).
