# Economy step 2 (Dec 7 2026): income fixed apart from odds, easier top tiers, smaller rewards

Plan: `docs/ECONOMY_PLAN_DEC6.md`. Baseline: `BASELINE_DEC6.md`. Raw run: `STEP2_DEC7_RAW.txt`
(`lune run tests/economyBaseline 30 10 8`, same seeds as the baseline).

## What changed in the game

- **Relic income no longer follows drop odds.** Drops use the new `SoftenD_Top` odds; income is
  still priced from the old `SoftenD` odds (`BalanceTrials.incomeProfile`). Every relic earns
  exactly what it did before (tested).
- **Top tiers easier at high luck.** Mythic difficulty / 1.4, Celestial / 25, Cosmic / 1000
  (`SoftCapRarity.TopTierEase`). Common to Legendary unchanged.
- **Rewards halved.** Playtime gifts 2.5 / 5 / 10 / 15 CE-minutes (were 5 / 10 / 20 / 30);
  bounties 0.5 / 1 / 2 / 6 (were 1 / 2 / 4 / 12); streak chests 2.5 / 4 / 7.5 (were 5 / 8 / 15).
- **Rewards pay from the last 5 minutes' average income**, never above the rate now
  (`IncomeWindow`, `Config.Economy.RewardAverageSeconds = 300`). Applies to gifts, bounties,
  chests, codes, offering boxes and shrine cleansing (the last two used to include the
  Fortune potion).

## Odds at luck x300 / x2,000 (1 roll in N)

| | Mythic | Celestial | Cosmic |
|---|---|---|---|
| Before | 45K / 8.9K | 163M / 32M | 1.3T / 249B |
| Now | 32K / 6.4K | 6.5M / 1.3M | 1.3B / 249M |

## Sim, before -> after (p50)

| | Scan | Hunt | Pass |
|---|---|---|---|
| Gifts, share of all CE (10 h) | 28% -> 16% | 25% -> 15% | 28% -> 16% |
| Rewards share at 10 h | 29% -> 17% | 33% -> 22% | 28% -> 17% |
| First Mythic (share in 10 h) | 3.1 h (63%) -> 3.1 h (80%) | 3.3 h (70%) -> 2.5 h (80%) | 2.3 h (93%) -> 1.8 h (100%) |
| First Celestial in 30 h | 0/8 -> 1/8 (24 h) | 0/8 -> 1/8 (23 h) | 0/8 -> 1/8 (18 h) |
| Rebirth 1 / 5 / 8 | 10m / 60m / 7.0h -> same | 5m / 50m / 6.0h -> 10m / 57m / 6.0h | 9m / 36m / 4.4h -> 9m / 39m / 4.6h |
| Shop empty | 6.4 h -> 7.1 h | 5.8 h -> 6.4 h | 4.2 h -> 4.4 h |

What it means:

1. Rewards are now a much smaller part of CE. The 25%-of-CE target is met at 10 h and 30 h.
2. Mythic now turns up for 80 to 100% of players in 10 h, inside the 2 to 4 h target.
   Celestial is now possible (about 1 in 8 players by 30 h) at today's luck. It reaches the
   15 to 30 h target once step 3 lets luck keep growing.
3. Pacing barely moved: Rebirths still come too fast early, the shop still runs dry at
   4 to 7 h, and players still wait 13 to 17 h near the end. Step 3 (Rebirth-gated luck
   ranks, pedestal curve, skill prices) is what fixes that.
4. Rebirths still land on gift payouts (10 / 25 / 60 m) because the early prices are tiny.
   Step 3's prices fix that too.

Still open from the plan: size x mutation softened to about x28 (decision 4), friends
(step 4).
