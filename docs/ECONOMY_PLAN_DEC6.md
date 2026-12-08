# Economy rebalance plan (Dec 6, 2026)

Approved by Denis on Dec 6 ("Approve, start step 1"). Second opinion from GPT 6.2 (Codex).
No balance numbers change before step 2. Every step is checked in the simulator before it ships.

## What is wrong (Denis's Dec 6 playtest + simulator)

- Every CE sink is finite and cheap. Core Luck (2.3e8) and all six pedestals at level 50 (2.3e8)
  cost about 460M together. Of the skill tree's 4.3e10, 98% is two Mutation Resonance ranks.
- Rebirth keeps everything (BPlus), so after about 1 h nothing is left to buy. Core Luck stops at
  x121 and full luck stops around x300 without passes.
- Mythic needs luck around 1e4 to 1e5 to turn up regularly. At x1,957 for 100 minutes Denis still
  had about a 52% chance of seeing no Mythic at all, and he saw none.
- Relic income comes from the drop odds (income ~ odds^0.6), so making top tiers easier also
  cuts their income. The two must be separated before odds change.
- Rewards pay "minutes of current income", which grows with every purchase: Denis made "a bunch
  of millions from bounties". Playtime gifts alone pay 65 CE-minutes in the first 90 minutes.
- Skill prices grow x2.5 per Rebirth (`SkillConfig.RebirthGrowth`). Denis flagged it as a
  possible bug ("upgrades scale with rebirth bug check?"); under BPlus it only punishes early
  Rebirths.

## Targets (normal non-paying player)

- First Rebirth at 15 to 20 min; then 30 to 60 min apart through R5; 1.5 to 3 h apart after.
- Something worth buying at every point: the p90 gap between worthwhile purchases stays at or
  under 30 min through hour 30.
- First Mythic at 2 to 4 h, first Celestial at 15 to 30 h; Cosmic is a months-long chase.
- Whole skill tree except deep luck in 6 to 10 h; pedestals maxed only after several Rebirths.
- Rewards are at most 25% of first-hour CE.

## Decisions (Denis, Dec 6)

1. Rebirth keeps everything (BPlus stays). New luck ranks and pedestal levels unlock per Rebirth.
2. Friends: +1% luck per friend, Kindred raises it to +5% per friend (4 ranks of +1%), 3 friends
   max (15% total).
3. Top tiers get easier at high luck: authored difficulty R divided by about 1.4 (Mythic),
   25 (Celestial), 1000 (Cosmic), with relic income fixed separately from the odds.
4. Huge/Titanic and mutation stacking is softened to about x28 at the top:
   `1 + (S-1) + (M-1) + 0.25(S-1)(M-1)` (was S x M, up to x60).

## Proposed numbers to test (GPT 6.2 review, to be tuned in the sim)

- Core Luck caps: 18 at R0, 25 at R1, +3 per Rebirth to R6, then +2 per Rebirth to R16
  (rank 60 = x100,000). Same `10^(rank/12)`. Ranks from 19 up priced from stage budgets: per
  stage, G = median CE earned in the stage; 20% of G to the new luck ranks (rank j gets
  `1.35^(j-1)` of the share), 20% to other purchases, 60% to the next Rebirth.
- Pedestal level cost for slot k, level l to l+1:
  `ceil(60 x 1.5^(k-1) x 1.28^min(l-1,49) x 1.22^max(l-50,0))`. Level cap 30 + 4 x Rebirths
  up to R16. Income x1.10 per level to 50, then x1.04. Slots 5K / 500K / 25M at R0 / R1 / R3.
- Skill tree: drop the x2.5 per Rebirth; price nodes against stage budgets; gate the last two
  Huge/Titanic attunement ranks at R5 and R7.
- Rebirth: R1 stays 500K; later prices from stage budgets. Income step 0.5 to 0.25, luck step
  stays 0.1.
- Rewards: bounties 0.5 / 1 / 2 / 6 CE-minutes, gifts 2.5 / 5 / 10 / 15, both paid from the
  last 5 minutes' average pedestal income, not the current rate.
- Hunt: x1.25 weight for undiscovered relics within the rolled tier (tier odds unchanged).

## Biggest risk and how it is checked

One lucky early top-income drop can buy several stages; raising prices to slow lucky runs stalls
unlucky ones. The simulator runs paired seeds for three cohorts (F2P scan-first, F2P hunter,
pass owner): one run of each pair gets an early top-income find, the other random draws stay the
same. Flag any jackpot that cuts the median R2 to R5 time by more than 30%. Report p10/p50/p90
milestone times and the p90 purchase gap.

## Steps

1. **Baseline.** Make the simulator match the live game (prices, income by source, rewards,
   potions, passes, hunt) and reproduce today's numbers and Denis's playtest. *(done Dec 6:
   `docs/economy/BASELINE_DEC6.md`, `lune run tests/economyBaseline`)*
2. Separate relic income from drop odds; test the top-tier odds and reward payouts. *(done Dec 7:
   `docs/economy/STEP2_DEC7.md`)*
3. Rebirth gates, luck-rank budgets, pedestal curve. Tune R0 to R5 first, then the 30 h cohorts.
   *(done Dec 7: `docs/economy/STEP3_DEC7.md`, `lune run tests/economyTune`; level cap ended
   up 30 + 6 per Rebirth to 126, not 4 to 94)*
4. Rewards and friends. *(done Dec 7: `docs/economy/STEP4_DEC7.md`; rewards shipped in step 2,
   hunt x1.25 undiscovered weight added here)*
5. Studio test of the whole loop. *(done Dec 7: `docs/economy/STEP5_DEC7.md`; two wording fixes)*
6. Launch: new data store (save wipe), check paid passes still apply, fresh players start at R0.
   *(code done Dec 7: `docs/economy/STEP6_DEC7.md`; publishing and the live check are Denis's)*
7. Long game (added Dec 8, Denis: "make the game long ... end game should be Huge/Titanics only";
   mid game upgrades, not Rebirth spam). *(done Dec 8: `docs/economy/STEP7_DEC8.md`; tuned to a
   calendar for a 1 h/day player with `tests/economyTune7`, checked with `tests/progressionCurve`)*
