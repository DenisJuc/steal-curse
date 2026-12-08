# Realistic player simulation (Dec 7 2026)

What it is: thousands of simulated players on top of the exact economy simulator
(`tests/lib/coreLoopSim.luau`). They behave like people, not robots, and they can get bored and
quit. Designed with GPT 6.2 (archetypes, quit model, scoring), built and run by Claude.

Run it:

```
lune run tests/playerPopulation pop 6000 <shard> <shards> work/pop/pop_<shard>.jsonl
lune run tests/playerPopulation replay 300 <shard> <shards> work/pop/rep_<shard>.jsonl
lune run tests/playerPopulation pass:<Free|Luck|Rolls|Income|AutoEquip|All> 300 0 1 work/pop/pass_<arm>.jsonl
python tests/playerPopulationReport.py work/pop
```

`work/pop/runall.sh` starts all of them on 16 processes (about 5 minutes). Results:
`PLAYERS_DEC7_RESULTS.md`.

## The players

Five types. Shares are for new players arriving from Roblox discovery. Most leave quickly, as on
any Roblox game.

| Type | Share | Planned session (median) | Plays on a later day | AFK share | Shop visits | Patience |
|---|---|---|---|---|---|---|
| Tourist | 60% | 4.5 min | 16% | rarely | every 2.5 min | 3.6 min |
| Casual | 25% | 11 min | 32% | some | every 95 s | 7.5 min |
| Regular | 9% | 22 min | 60% | often | every 65 s | 12 min |
| AFK farmer | 4% | 55 min | 75% | most of the session | every 50 s | 19 min |
| Hunter | 2% | 25 min | 54% | some | every 110 s | 11 min |

Randomness on top, per player or per session:
- **Habit:** a habit multiplier on session length, from x0.5 to x2.
- **Daily plan:** 1-4 sessions on a day played, at random times.
- **AFK:** at the end of a session. Rolls keep coming, but nothing is bought, and better finds wait
  for Equip Best on return.
- **Shopping:** sometimes they skip the shop when they could buy something. They Rebirth late
  (tourists wait until they have 1.65x the price).
- **Social and passes:** friends in the server and group membership vary. A few buy a game pass at
  minute 20.

## Boredom and quitting

- **Reward moments**, as GPT 6.2 weighted them:

  | Moment | Weight |
  |---|---|
  | New relic | 0.25 (Common) to 7.5 (Cosmic) |
  | First relic of a tier | +0.35 to +4 |
  | First Huge or Titanic of a relic | 2.5 or 6.5 |
  | New mutation | 0.25 |
  | Worthwhile purchase (30+ s of income) | 1 |
  | Slot | 3 |
  | Rebirth | 4.5 |
  | Bounty | 0.75 |
  | Playtime gift | 0.3 |

  Up to 12 points count per minute. A moment worth 0.75 or more is a "good moment".
- **Boredom meter:** it rises each attended minute, and faster the longer since a good moment.
  Rewards push it down. When it passes the player's patience, the session ends early.
- **Quit chance after each session:** it starts from a reference rate per type and day. A day-0
  tourist has 83%, a day-10 regular 6.5%. That rate is then moved by an experience score S. S
  combines:
  - reward points per 10 minutes;
  - the longest dry spell;
  - income growth in the session;
  - minutes to the next Rebirth.

  S = 0 is an average game. Positive S keeps players, negative S loses them.
- **Calibration:** at S = 0 for everyone, the reference rates give 12% / 2.5% / 0.9% retention on
  days 1 / 7 / 30. That is GPT 6.2's average Roblox simulator, from GameAnalytics 2026.

## What it can't tell you

- **Absolute retention:** S is measured against an "average game" whose reward rate GPT 6.2 had to
  guess. Read changes and stage-by-stage drops, not the absolute retention numbers.
- **Not modelled:** the hub, zone events, Server Luck, social play, music, art, or a first
  impression of the world. Players stay purely for the economy.
- **Simplified:** AFK only at the end of a session. Several purchases per shop visit (GPT 6.2
  suggested one). Hunting as a fixed share of each 30 minutes.
