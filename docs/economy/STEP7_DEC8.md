# Economy step 7 (Dec 8 2026): the long game

Denis asked for:
- **A long game:** reach a good point in a few days, with an endgame that takes much longer and
  progress you can always see.
- **Upgrades in the middle:** the mid game should be buying things, not Rebirth spam.
- **Sizes as the ladder:** progress from normals to Huge to Titanic, with an endgame of Huge and
  Titanic only.

Research and the target curve came from GPT 6.2. It looked at Pet Simulator 99's golden/rainbow
crafting and Huge hatching, Sol's RNG gear, Bee Swarm's quest milestones, Cookie Clicker's prestige
shop and Melvor's level 120. Tuning and checks were done in the simulator by Claude.

Evidence: SIMULATION only.

## The problem (before)

`tests/rebirthGapDiagnose`, one row per Rebirth:

| Rebirths | Purchases per Rebirth | Time with only the next Rebirth left to buy |
|---|---|---|
| 0-5 | 3-27 | 0% |
| 6-12 | 2-5 | 67-97%; the shop ran out 6-20 minutes after each Rebirth |
| 13-16 | 19-29 | lower |
| 17+ | 0 | 100%; everything maxed at Rebirth 16 |

Why the middle ran dry:
- **Pedestal cap:** +6 levels per Rebirth, which cost seconds of mid-game income.
- **Skill tree:** apart from Core Luck it was done at about 5 h.

Why sizes never took over: the board never held more than 2-3 Huge, and almost never a Titanic.
- Size chances were flat and low.
- Attunement gave at most x2.25 (Huge) and x1.75 (Titanic).

## What changed

**Pedestals**
- The level cap rises +6 per Rebirth to Rebirth 4, +3 to Rebirth 15, then +2, reaching 126 at
  Rebirth 35. It was +6 per Rebirth to 126 at Rebirth 16.
- The level curve comes in segments (`Config.Economy.LevelSegments`). From level 43 to 55 each
  level costs x2, so mid-game levels are a real price.
- Income per level: x1.10 to level 50, x1.06 to 87, then x1.035.

**Energy Conduction**
- 60 ranks, up from 20.
- Ranks 21-40 open two per Rebirth from Rebirth 5 to 14; ranks 41-60 open one per Rebirth from 15
  to 34.
- Each rank is +2% income.

**Huge Attunement**
- 15 ranks, up from 5.
- Each rank multiplies the Huge chance by x1.25, compounding, so rank 15 is x28.
- Ranks open with Rebirths, up to Rebirth 19.

**Titanic Attunement**
- 12 ranks, up from 3.
- Each rank is x1.3, so rank 12 is x23.
- Ranks open from Rebirth 3 to 27.
- Titanic rank 1 now needs Rebirth 3.

**Rebirth prices**
- Re-fitted up to Rebirth 30 for a 1 h/day player (3 x 20 min sessions).
- After Rebirth 30 each costs x1.32 more (was x3 after Rebirth 16).

**Gated skill ranks** are priced as a share of the CE players earn in the Rebirth where they open
(`RankCosts`, absolute CE):
- Core Luck: 15%.
- Energy Conduction: 7% and 13% for its two ranks, 15% from Rebirth 15.
- Huge and Titanic Attunement: 8% each.

**Offline pay** is now 15% of income, down from 25%. The 2 h cap is unchanged.

**Player-visible fix:** the pedestal "REBIRTH +N LV" tag now shows the real next step
(`PedestalService` sends `maxLevel(R+1) - maxLevel(R)`).

## Results

What a player has on each day (`tests/progressionCurve 5 90`). Regular = 1 h/day, grinder =
3 h/day; both as three sessions a day.

| Day | Regular: Rebirth | Regular: best tier | Regular: Huge/Titanic of 6 | Grinder: Rebirth | Grinder: best tier | Grinder: Huge/Titanic of 6 |
|---|---|---|---|---|---|---|
| 1 | 1 | Legendary | 0/0 | 3 | Legendary | 1/0 |
| 3 | 4 | Legendary | 1/0 | 7 | Mythic | 2/0 |
| 7 | 7 | Mythic | 3/1 | 14 | Celestial | 3/0 |
| 14 | 13 | Mythic | 5/0 | 19 | Celestial | 5/0 |
| 30 | 18 | Celestial | 4/1 | 23 | Cosmic | 4/2 |
| 60 | 23 | Celestial | 4/1 | 28 | Cosmic | 1/3 |
| 90 | 24 | Celestial | 4/2 | 31 | Cosmic | 1/3 |

At day 60-90 the grinder's two normal pedestals hold new Cosmics, which out-earn a Titanic
Celestial. The chase from there is Huge and Titanic Cosmics.

Shop between Rebirths, regular:

| Stage | Purchases per Rebirth, before → after | Waiting, before → after |
|---|---|---|
| Rebirths 6-10 | 3 → 17 | 84% → 0% |
| Rebirths 11-15 | 17 → 23 | 45% → 0% |
| Rebirths 16-20 | 0 → 11 | 63% → 49% |
| Rebirths 21+ | 0 → 10 | 100% → 64% |

Realistic players (`tests/playerPopulation`, 6,000 new players and 300 committed; compare
`docs/economy/PLAYERS_DEC7_RESULTS.md`):

| | Step 6 | Step 7 |
|---|---|---|
| Sessions ended by boredom, Rebirth 5-9 / 10-15 / 16+ | 13% / 19% / 26% | 5% / 9% / 22% |
| D1 / D7 / D30 retention | 20.1 / 9.1 / 5.1% | 20.0 / 9.2 / 5.6% |
| Regular D30 / AFK farmer D30 | 8.6 / 13.7% | 10.8 / 19.9% |
| Quits at Rebirth 5-7 / 8-11 | 372 / 101 | 156 / 61 |
| Quits between Rebirth 1 and 2 | 25% of quits | 28% of quits |
| Active time after Rebirth 1 with nothing to buy | 55% | 40% |
| Offline share of CE (committed players) | 77% | 67% |
| Committed: Rebirth 5 / 16 (median day) | day 14 / 129 | day 25 / 146 |

## Still open

1. ~~**Rebirth 1 to 2 is a wall**~~ (fixed Dec 8): Rebirth 2 is pinned at 150M (fitted 410M; was
   170M before step 7). Population re-run (work/pop7b, same seeds): quits stuck at Rebirth 1 fell
   1382 -> 1198 (28.3% -> 24.6% of quits); some now stop at Rebirth 2 instead (368 -> 492), but
   Rebirth 3 by day 30 rose 17.1 -> 18.1% and D1/D7/D30 went 20.0/9.2/5.6 -> 20.1/9.4/5.6%.
   Regular calendar: Rebirth 2 on day 1 (was 1), Rebirth 5 on day 3 (was 4), day 7 / 14 unchanged
   (8 / 13). Stages 1-5 still 15 purchases a Rebirth, 0% empty. The tuner keeps the pin.
2. **Late game:** 49-64% of each Rebirth is still waiting, and Rebirths are 10-20 h apart from
   about Rebirth 20. That's acceptable as an idle endgame, but the Size Forge below would give
   those hours a goal.
3. **Size Forge** (GPT 6.2's proposal, not built): turn duplicate copies into a Huge, and Huge
   copies into a Titanic, for CE. Duplicates get a use (they sell for nearly nothing now) and the
   endgame gets a chase you control. It needs new UI and server code.

Re-run everything: `lune run tests/economyTune7 6 8` (fit), `lune run tests/progressionCurve 5 90`,
`lune run tests/rebirthGapDiagnose 6`, `bash work/pop/runall.sh` (with the folder changed) and
`python tests/playerPopulationReport.py <folder>`.
