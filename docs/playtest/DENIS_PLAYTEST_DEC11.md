# Denis's playtest, Dec 11 (pt_153530464_cb357848)

76 minutes in Studio, all game passes owned (x2 Luck, +50% income, Faster Rolls, Auto Equip,
Golden Pedestal, Starter Pack). Mostly AFK after Rebirth 1, few hunts (13 captures).
Recording read from the Play session's ServerStorage (HTTP was off, so it never reached disk).

## Pace

| Time | Event | Income |
|---|---|---|
| 09:51 | Rebirth 1 | 26K/s |
| 21:17 | Pedestal 5 | 34K/s, then 566K/s by 25:00 (Core Luck 21-25, Legendaries) |
| 32:18 | Rebirth 2 | 0.8M/s, 6.2M/s by 46:00 |
| 70:07 | Rebirth 3 | 7M/s, 17M/s by 75:00 |
| 71:30 | Pedestal 6 (25M) | |

Pedestal level caps were hit at 21:13 (36), 33:44 (42) and 70:27 (48): each Rebirth's 6 new
levels on every pedestal were bought within a minute or two.

## What Denis reported

- Binding Arts maxed at Rebirth 2 (whole tree ~6.5M CE, about 10 s of income at the end of R1).
- Sanctuary maxed up to its R5 lock at Rebirth 2 (~0.5B CE, 2-6 minutes of R2 income).
- Pedestal levels after a Rebirth cost next to nothing (~30M for all six pedestals at R2, ~20 s).
- From R2-3 the loop is "wait for Rebirth, upgrade everything, repeat".
- The Rare Fortune Slip (25 min of play) arrived when he was already finding Legendaries.

## Cause

Income grows about x10-20 per Rebirth; pedestal level prices only grow 1.28^6 = x4.4 per
Rebirth's 6 levels and the skill trees not at all (SkillConfig.RebirthGrowth = 1 since Dec 7,
because Rebirth-scaled prices punished early Rebirths). So the Rebirth caps, not prices, set the
pace, and every cap is reached within minutes of a Rebirth.

## Why the simulator missed it

The sim predicted the pace well (all-passes cohort: Rebirths at ~8 / 30 / 72 min vs Denis's
9:51 / 32:18 / 70:07). But the tuners only fitted Rebirth times and Core Luck prices, and the only
"nothing to buy" alarm was "the whole shop is empty", which never fired because Core Luck always had
a next rank. Nothing checked each upgrade group on its own. `tests/sinkStudy.luau` now does.

## Balance pass (approved by Denis Dec 11, fitted by tests/economyTuneDec11)

- Pedestal levels 31-55 cost a real part of each stage (x7.68 at level 31, then x1.6 a level to
  42, x1.25 to 48, x1.631 to 55); level 56 onward is unchanged.
- Rebirth gates: Energy Conduction 13-20 (R1-R4), Pedestal Mastery 4-5 (R2-R3), Spirit Merchant
  3-5 (R1-R3), Spirit Reservoir 2 (R2), Kindred 3-4 (R1, R3), Binding Arts across R1-R7 (whole tree
  ~1.4e11 CE, was ~6.5M). Each gated rank costs a share of the regular player's stage CE.
- Rebirth 3-12 prices refitted so the regular player keeps the calendar (R3 5.3e9, R4 1.2e10,
  R5 4.2e10 ...); Rebirth 13+ unchanged.
- Fortune Slips: Epic+ from Rebirth 1, Legendary+ from Rebirth 3 (Config.SlipFloors).

Share of each stage with nothing left to buy but the Rebirth (sinkStudy WAIT):

| Stage | all passes, before | after | regular F2P, before | after |
|---|---|---|---|---|
| 3 (R2-R3) | 71% | 37% | 43% | 22% |
| 4 (R3-R4) | 92% | 20% | 80% | 0% |
| 5 (R4-R5) | 61% | 8% | 48% | 0% |

Regular F2P Rebirths after: 15 / 40 / 90 / 120 / 180 / 240 min (calendar 15 / 33 / 84 / 126 /
180 / 240). The all-passes, buy-everything player now Rebirths later from R4 (146 vs 116 min)
because they spend on upgrades in between, which is the point.
