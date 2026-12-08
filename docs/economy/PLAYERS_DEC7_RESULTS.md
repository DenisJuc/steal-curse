# Realistic player simulation: results (Dec 7 2026)

How the model works: `PLAYERS_DEC7.md`. Full raw report: `work/pop/report.md` (not committed;
re-run with `work/pop/runall.sh`, about 5 minutes on 16 cores).

**Runs**

| Run | Players | What it shows |
|---|---|---|
| Population | 6,000 new players over 31 days, quitting on | Retention, where players stop |
| Replay | 300 committed players followed up to 76 h of play, no quitting | Milestone timings |
| Game passes | The same 300 players with no pass, each single pass, and all passes, to 9 h | What each pass changes |
| What-if | Population and replay again with offline pay at 10% instead of 25% | Effect of offline pay |

Evidence: SIMULATION only. Live economy as of 07a93f2 (economy step 6).

## Ratings (1-10)

| | GPT 6.2 rubric (computed) | GPT 6.2 judgement | Claude judgement |
|---|---|---|---|
| Fun (moment to moment) | 10.0 | 7 | 7 |
| Progression feel | 6.5 | 6 | 6 |
| Retention | 9.5 | 7 | 6-7 |
| Game pass pull | 3.5 | 4 | 4 |
| Would players stay | - | 6 | 6.5 |

The computed Fun and Retention scores are too high. The quit model counts any reward as good, and
this game hands out rewards far more often than GPT's "average game", so almost every session
lowers the chance to quit. **Trust the trends between stages, not the absolute numbers.**

## Headline numbers

**Retention** (all new players): D1 20%, D7 9%, D30 5%. For comparison, an average Roblox
simulator gets 12% / 2.5% / 0.9%, and the top 1% of Roblox 22% / 9% / 4.7%. These are probably
optimistic; see above.

**Where players stop**
- Half of all quits happen before the first Rebirth, after a median of 5 minutes. These are
  mostly tourists.
- A quarter quit after the first Rebirth and before the second, after a median of 25 minutes.

**Sessions get duller as players progress**

| Stage | Reward points / 10 min | Sessions ended by boredom | Experience score |
|---|---|---|---|
| Before Rebirth 1 | 20.8 | 1.8% | +1.45 |
| Rebirth 1-4 | 20.3 | 2.3% | +1.23 |
| Rebirth 5-9 | 14.2 | 13.0% | +0.49 |
| Rebirth 10-15 | 12.4 | 19.4% | +0.39 |
| Rebirth 16+ | 10.2 | 26.0% | +0.15 |

**Milestones for committed players** (time online, AFK included; median, with p10-p90 for the
first two rows):

| Milestone | Median time | p10-p90 | Median day |
|---|---|---|---|
| Rebirth 1 | 14 min | 9-21 min | day 0 |
| Rebirth 5 | 2.4 h | 1.7-4 h | day 14 |
| Rebirth 16 | 17 h | - | day 129 |
| First Mythic | 2.5 h | - | day 13 |
| First Celestial | 14.5 h | - | day 94 |
| Skill tree done | 5 h | - | day 35 |

**Empty shop:** after Rebirth 1, players spend 55% of their active time with nothing left to buy
except the next Rebirth.

**Offline pay is 77% of all CE** for these players; pedestal income while playing is 16%.
- Every rejoin pays 25% of income for up to 2 h away, and most sessions are 10-25 minutes.
- So realistic players reach milestones 1.5-2x sooner per hour played than the 2-hour-session bot
  the economy was tuned on.
- This is in the live code (`EconomyService.PayOffline`), not a simulator bug.

**Game passes** (bought at minute 20, against the same players without):

| Pass | Rebirth 5 sooner by | More Rare+ relics by 3 h |
|---|---|---|
| 2x Luck | 12% | 9% |
| +50% Income | 9.5% | - |
| Faster Rolls | 7% | 4% |
| Auto Equip | 6% | - |
| All four | 28% | 15% |

## What works

- **Opening:** the first purchase lands at about 2 minutes, and 97% of new players get a good
  moment in their first 2 minutes.
- **First Rebirth** at about 14 minutes for players who stay. Keeping relics, skills and levels
  makes it easy to understand.
- **Mythic** at about 2.5 h of play is a believable early chase.
- **Celestial** is a real long-term prize: median day 94, and 1.5% of all new players by day 30.
- **Longevity:** the calendar lasts. A committed casual player needs about 170 days to reach
  Rebirth 16.

## What doesn't

1. **The middle runs dry.**
   - Over half the active time after Rebirth 1 has nothing to buy.
   - Sessions ended by boredom jump from 2% to 13% at Rebirth 5-9, and keep rising.
   - This is the clearest problem, and matches the "shop empties at about 4 h" seen in step 3.
2. **Offline pay outweighs playing.**
   - Waiting earns more than playing for most players.
   - Milestones come sooner per hour played than tuned: Rebirth 16 at 17 h against a 24-38 h
     target, the tree at 5 h against 6-11 h.
3. **The first Rebirth has no follow-up.**
   - A quarter of all quits sit between Rebirth 1 and 2.
   - Rebirth 2 is about 37 minutes of play after Rebirth 1, but on calendar day 4 for a median
     committed player.
4. **Passes feel small.**
   - A single pass changes progress by 6-12%.
   - +50% Income is additive with the other income bonuses, so it shows up as about 10%.
   - Auto Equip's value (less clicking) isn't visible in this model at all.
5. **The first 5 minutes lose half of everyone.** That is normal for Roblox tourists, and more
   early rewards won't fix it (they already come every minute). A clear goal might help.

## The offline what-if (10% instead of 25%)

| | 25% (live) | 10% |
|---|---|---|
| Rebirth 5 (committed, median) | 2.4 h, day 14 | 3.0 h, day 18 |
| Rebirth 16 | 17 h, day 129 | 22 h, day 174 |
| First Celestial | 14.5 h | 18 h |
| Skill tree done | 5 h | 6.4 h |
| Milestones inside their target band | 3 of 8 | 6 of 8 |
| D1 / D7 / D30 (all players) | 20.1 / 9.1 / 5.1% | 20.1 / 9.2 / 5.0% |
| Offline share of CE | 77% | 58% |
| Boredom endings at Rebirth 5-9 | 13.0% | 15.7% |

At 10%, timings match what the economy was tuned for, and retention doesn't measurably change.
**Caveat:** the model gives no reward for "coming back to a Welcome Back payout", so it can't see
the pull a big offline payout has on returning. A middle value (15%) is the safer test.

## Changes to consider (biggest expected effect first)

1. **Fill the middle.** From Rebirth 3, offer 2-3 permanent upgrades between Rebirths, priced at
   10-20% of the next Rebirth (GPT suggests counting them toward the Rebirth). Target: empty shop
   under 40% of active time, and the p90 gap between progress moments under 8 minutes (now 10).
2. **Lower offline pay to 15%,** or keep 25% but cap payouts to 2-3 per day. Optionally raise
   income while online. Target: offline under 60% of CE, milestones back in band, and no drop in
   D7.
3. **A goal right after Rebirth 1:** a permanent upgrade affordable within about 3 minutes, plus a
   named next goal (Rebirth 2, the 5th pedestal). Target: fewer quits between Rebirth 1 and 2.
4. **Make passes feel bigger:** +50% Income multiplying the total instead of adding to it, and
   Faster Rolls at x0.67 instead of x0.75. Re-run the pass check; aim for each single pass at 15%+.
5. **(GPT) Collection you can aim at:** from Rebirth 3, short relic-family hunts that let you pick
   a missing Rare or Epic after a few completions.

Each can be checked with the same runs: `work/pop/runall.sh`, or a single setting via the
`Section.Key=value` overrides (for example `Offline.Rate=0.15`).

## Known limits of this run

- The quit model rates the game against a guessed "average game", so the absolute scores and
  retention are optimistic.
- Not modelled: social play, the hub, events, and a first impression of the art.
- Simplified:
  - AFK only at the end of a session.
  - Several purchases per shop visit.
  - Hunting as a fixed share of each 30 minutes.
  - Passes and group membership only at start or minute 20.
- Gap and empty-shop numbers stop at Rebirth 16.
