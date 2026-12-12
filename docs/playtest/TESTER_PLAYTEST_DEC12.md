# Tester playtest, Dec 12

What changed since Denis's Dec 11 run, a 10-minute self-check before the testers come in, and how
to pull their play data afterwards.

## Built since Dec 11

| What | Commit |
|---|---|
| Upgrades between Rebirths: pedestal levels 31-55 cost more, Rebirth gates on Sanctuary and Binding Arts ranks, Rebirth 3-12 refitted | 45ee8e6 |
| Fortune Slips: Epic+ from Rebirth 1, Legendary+ from Rebirth 3; own card ("FORTUNE SLIP"), queued, click to close | 45ee8e6, 4a8f5fe |
| Moonlit / Sunlit Codex pages, first find of a relic always plain, no event sky beam | 4a8f5fe |
| Thicker Wild haze, street banners hang outward, Golden Guardian aura halved | 45ee8e6 |
| Common / Uncommon / Rare Huges about equally rare (were backwards) | 603b8cc |
| Codex: size + variant filter (Huge + Corrupted), real odds for the pair | 603b8cc, e691455 |
| Playtest log: every tester session recorded in the published game | this commit |

## Self-check in Studio (about 10 minutes)

Chat commands work in Studio only.

1. **Slips.** `/rebirths 1`, then `/gifts 60`. Open Gifts: the Slip reads "an Epic+". Claim it: a
   FORTUNE SLIP card shows, click to close. `/rebirths 3` and the next one reads "a Legendary+".
2. **Things to buy between Rebirths.** `/rebirths 2`, open Upgrades: Binding Arts and Sanctuary
   ranks past the gate show their Rebirth lock; the open ones cost a real share of your CE.
   `/pedlevel 1 30` and the next level (31) costs about 7.7x what level 30 did.
3. **Huges.** `/rebirths 5`, open the Codex, pick Huge: Common, Uncommon and Rare relics show
   similar odds (no more Commons 10x rarer than Rares).
4. **Codex filter.** Pick Huge, then Golden: "Huge Golden Codex", tiles show the pair's odds.
   Tap Golden again to go back to Huge alone. A variant not unlocked yet shows "Locked".
5. **Looks.** Walk to the Wild edge (fog hides the end), the street banners, a Golden Guardian.

## Before the testers join

- Publish the place (Claude never publishes).
- `Config.PlaytestLog.Enabled`, `Config.Feedback.Enabled` and `Config.TesterGrants.Enabled` are on.
- Saves are `PlayerData_v4`. Everyone starts fresh only if no tester has played the published v4
  yet; otherwise move to `PlayerData_v5` first.

## Their play data

Every session in the published game is saved to the `PlaytestSessions_v1` data store every 5
minutes and when the player leaves. It records:
- finds by rarity, every upgrade bought and its price, Rebirth times;
- a snapshot each minute: CE, income, luck, skills, pedestals, Codex and Huge counts, passes,
  AFK, Auto Roll and where they are;
- AFK stretches and anti-AFK hops, gifts claimed, Codex rewards, passes and Robux/code products.

Testers see nothing of it.

```powershell
python tools/fetch_playtests.py
```

This writes `work/playtests/PLAYSTYLES.md`, one section per tester: time played, where the time
went (rolling, hunting, AFK, menus), Auto Roll use, CE spent per upgrade group, Rebirth times,
gifts and purchases. Each session's full files sit next to it. It needs `ROBLOX_API_KEY` with
Data Stores list + read on the experience (the key `fetch_feedback.py` uses). If a tester asks to
have their data removed, delete their entries in the store and run
`python tools/fetch_playtests.py --forget <userId>`.

Turn `Config.PlaytestLog.Enabled` off for the public launch, with the Notes button.
