# Economy baseline, Dec 6 2026 (plan step 1)

What the live balance does today, from the simulator (`lune run tests/economyBaseline 30 10 8`).
Raw output: `BASELINE_DEC6_RAW.txt`. Plan: `docs/ECONOMY_PLAN_DEC6.md`. Later steps compare
against these numbers.

## How the simulator matches the live game now

`tests/lib/coreLoopSim.luau` was checked against the live code and these gaps were closed:

| Gap | Live code | Before | Now |
|---|---|---|---|
| Skill prices after Rebirth | `SkillConfig.cost(..., rebirths)`: x5 and x2.5 per Rebirth | no Rebirth growth | same as live |
| Skill nodes bought | all 15 nodes | 6 nodes | all nodes; Huge/Titanic Attunement change size odds |
| Income stack | Energy + Codex + Showcase + pass + Fortune, then Rebirth | Energy only | same as live |
| Luck stack | Core x Rebirth x Codex x Showcase x potion x pass x lightning | rough Showcase guess | same as live (no friends, events, Server Luck) |
| Pedestal copy stacks | 3 copies, extras earn 20% | none | same as live |
| Playtime gifts | CE-minutes at 10/25/60/90 min + potions | none | same as live |
| Daily bounties, weekly, streak chests | 3 dailies + weekly, free reroll | none | Scan players finish only "Seal" bounties |
| Potions | x2 luck, x0.75 roll time, +50% income, stack to 1 h | none | same as live; group reward 3 Luck Potions |
| Offline pay | 25% of income, 2 h cap (+Reservoir) | none | paid between 2 h sessions |
| Passes | 2x Luck, Faster Rolls, +50% Income | none | Pass cohort |
| Hunt | captures, bonus rolls, streak, lightning luck, offering boxes | none | Hunt cohort, 30% of play time |
| Mutation pick | by Weight | uniform | by Weight |

Cohorts: **Scan** = F2P, scans only. **Hunt** = F2P, hunts 30% of the time. **Pass** = scans
only with all three passes. A "day" passes every 120 minutes of play.

## Calibration against Denis's playtest

Denis (passes, started at Rebirth 2) vs the Pass cohort, minutes after Rebirth 2 (p50):

| | R4 | R5 | R6 | R7 |
|---|---|---|---|---|
| Denis | 17 | 29 | 45 to 49 | 82 |
| Sim | 15 | 26 | 49 | 96 |

Close enough to use. Denis's luck at R2 (x749) is pass + potion + Core 25 + a little Codex,
exactly as in the sim. From R4 on his luck is about x1.4 above anything the sim stacks, which
fits 2 or 3 friends in his server (the sim has none). To confirm, check
`MultiplierService.Breakdown` in Studio.

## What the baseline says (p50 unless stated)

| | Scan | Hunt | Pass |
|---|---|---|---|
| Rebirth 1 | 10 m | 5 m | 9 m |
| Rebirth 5 | 60 m | 50 m | 36 m |
| Rebirth 8 | 7.0 h | 6.0 h | 4.4 h |
| Core Luck capped | 43 m | 33 m | 26 m |
| Shop empty (all but Rebirth) | 6.4 h | 5.8 h | 4.2 h |
| First Mythic (share in 10 h) | 3.1 h (63%) | 3.3 h (70%) | 2.3 h (93%) |
| First Celestial | never | never | never |
| Luck at 1 h / 10 h / 30 h | x240 / x324 / x380 | x258 / x324 / x380 | x540 / x720 / x760 |
| Rebirths at 30 h | 9 | 9 | 9 |
| Longest wait between purchases, 30 h runs | 14 h | 13.5 h | 17 h |

Target for comparison: first Rebirth at 15 to 20 min, R5 around 2.5 to 4 h, shop never empty
before 30 h, p90 purchase gap at most 30 min, Mythic at 2 to 4 h, Celestial at 15 to 30 h.

Findings:

1. **Early game is two to four times too fast.** R1 at 5 to 10 min, R5 inside the first hour,
   Core Luck maxed in 26 to 45 minutes.
2. **The shop runs dry at 4 to 6 h, then nothing happens for 13 to 17 h.** Luck barely moves
   after hour 1 (x240 to x380 over 29 hours) and R9 takes the rest of the 30 h.
3. **Rewards are a quarter of all CE and decide when Rebirths happen.** Gifts pay 24 to 28% of
   all CE, offline pay about 20%. Rebirths land on the 10, 25, 60 and 90 minute gift payouts
   (most p50 times are exactly 10 m, 25 m, 60 m, 90 m). Rewards make up 20 to 33% of CE at
   3 h to 30 h, against the 25%-of-first-hour target. They look small at 1 h (2 to 8%) only
   because the big gifts come at 60 and 90 minutes.
4. **Bounties are small in total (1 to 5%).** Denis's "millions from bounties" was the
   CE-minutes rule meeting a high income, not their share.
5. **Mythic is already reachable for most players in 10 h; Celestial is out of reach.** At
   the luck players reach (x300 to x700) Celestial is 1 in 60M to 160M rolls. Denis seeing no
   Mythic in 100 minutes was bad luck plus a short window.
6. **Hunting is worth about +10 to 40% on early milestones** (bonus rolls, offering CE), and
   about the same as scanning later.

## For step 2

Separate relic income from drop odds, then try the top-tier odds (Mythic R / 1.4, Celestial
/ 25, Cosmic / 1000) and the smaller reward payouts, and compare against this file.
