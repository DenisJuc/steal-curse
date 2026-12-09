# Game review (Dec 8): unlocks, fun, monetization

Denis played and wasn't fully convinced. This review checks three things: do unlocks work, is the
game fun, and do players have a reason to buy.

How it was checked:
- Code read of every unlock path.
- A fresh-profile playthrough in the test Studio.
- New simulator runs: `work/diag/unlockTimeline.luau` and `work/diag/luckCurve.luau`.
- A second opinion from GPT 6.2 (`work/review_dec8b/gpt_out.md`).

Evidence types: CODE, STUDIO and SIMULATION. There is no live player data yet.

## 1. Unlocks

### Works (checked)

| Unlock | Evidence |
|---|---|
| HUD unlocks: Pedestals at 10 rolls, Codex at 8 found, Gifts/Bounties at 25, Luck pill at 40, Rebirth at 60 | STUDIO, fresh profile: each opened at its count; the "next unlock" chip counted down |
| Spirit Sight and travel open after the intro + home tutorial | STUDIO (open right after Skip, see 1.3) |
| Pedestal slots 4/5/6: 5K, then 500K + Rebirth 1, then 25M + Rebirth 3 | CODE: server checks the price and the Rebirth count |
| Skill ranks capped by Rebirth | CODE: server enforces it; the tree shows the real cap (e.g. 18/18), not 100 |
| Zone walls | STUDIO: "Ancient Ruins Edge needs x25 LUCK (you: x2)", pushed back out |
| Rebirth menu | STUDIO: lose CE; keep skills, pedestals, relics; shows the next caps (luck rank 18→25, level 30→36, pedestal 5) |
| Huge order (hybrid gate) | SIMULATION: first Huge at ~4 min (the find that completes the Commons); first Titanic ~54 min |

### Bugs fixed in this pass

1. **Auto Equip turned itself back on.**
   - At join, if the pass check finished after the save loaded, a saved "off" was switched back on.
   - Now only a purchase made in this session switches it on.
   - Files: `GamePassService`, `PedestalService`.
2. **Paid events wasted most of the purchase.**
   - Buying Blood Moon / Spirit Storm / Star Fall while that event was running restarted it at
     5 minutes, so with 4 minutes left the buyer got 1 extra minute.
   - It now adds a full 5 minutes, and the chat line says so.
   - Files: `ZoneEventService`, `Announcements`.
3. **A paid pass could stop working for a session.**
   - One failed Roblox ownership lookup left the pass "not owned" until the player rejoined.
   - It now retries 3 times, after 2, 5 and 15 s.
   - File: `GamePassService`.
4. **The simulator did not apply the new Huge order rule.**
   - The rule was only used in the one-off study.
   - The sim now applies it by default, like the live game, and exposes Lasting Luck.
   - File: `tests/lib/coreLoopSim`.

### 1.1 Biggest problem: the whole wild unlocks in the first hour (SIMULATION)

Zone gates (x1 to x200 Lasting Luck) were set on Nov 7, before economy step 7 changed the luck
curve (Core Luck now reaches x100,000). For a regular player (3 x 20 min a day):

| Zone gate | Opens after (played) |
|---|---|
| Forest Edge x1 / Deep x3 / Heart x10 | 1 / 2 / 10 min |
| Village Edge x5 / Deep x15 / Heart x40 | 5 / 13 / 21 min |
| Ruins Edge x25 / Deep x75 / Heart x200 | 21 / 32 / **53 min** |

Lasting Luck then keeps climbing for weeks:

| Point in the game | Lasting Luck |
|---|---|
| End of day 1 | x300 |
| Day 7 | x5,700 |
| Day 14 | x51,000 |
| Day 30 | x445,000 |

So for 29 of 30 days the map has nothing left to unlock. The seal on your back (Seal Ladder, top
rank at x600) also maxes out on day 2.

**Done (Denis approved).** The gates now follow the new curve. Simulator medians
(`work/diag/unlock_timeline_rescaled.txt`):

| Cell | Was | Now | Regular (3 x 20 min) | Grinder (3 x 60 min) | Payer (regular + 3 passes) |
|---|---|---|---|---|---|
| Forest Edge / Deep / Heart | 1 / 3 / 10 | 1 / 3 / 20 | 1 / 2 / 15 min | 1 / 2 / 21 min | 1 / 1 / 6 min |
| Village Edge / Deep / Heart | 5 / 15 / 40 | 150 / 700 / 2,500 | 46 min / day 2 / day 4 | 1 h / day 1 / day 3 | 21 min / 41 min / day 2 |
| Ruins Edge / Deep / Heart | 25 / 75 / 200 | 8,000 / 40,000 / 250,000 | day 7 / day 11 / **day 19** | day 4 / day 7 / day 10 | day 3 / day 6 / day 10 |

The Seal Ladder is stretched the same way: 12 seals from x1 to x500,000 (Eternal around day 50
for a regular player). Checked in Studio: "Ancient Ruins Edge needs x8K LUCK (you: x1K)", signs
read x2.5K / x8K / x40K / x250K, and a x1,000 player wears the Jade seal. Saves made before this
keep their peak luck but may lose cells they had opened (pre-launch, so no migration).

What it does for the pass: the 2x Luck pass counts toward gates, so a buyer opens each zone about
one Rebirth sooner. Today that benefit is invisible because everything opens in an hour anyway.

### 1.2 Smaller unlock issues (not fixed)

**Fixed (Denis approved): the intro's "Skip tutorial" also turned off the home tutorial**
(STUDIO: Hints became "Off").
- The intro is a dark ~1-minute hunt with Skip on screen from the first second, so many players
  will press it.
- They then never learned to place relics, walk onto the pads to collect, or upgrade.
- In the test, the skipped profile sat at 0 CE after 79 rolls with CE waiting on its pad.
- Now the button says "Skip intro" and skips only the intro. The home tutorial and the later
  spirit hunt tutorial still play, each with its own Skip. Checked in Studio: after Skip intro
  the home tutorial starts ("Draw another relic!", 1/8).

**A world sign mentions a menu you don't have yet.** Locked pedestal 4 says "Buy it in the
Pedestals menu" before the Pedestals menu unlocks (10 rolls). Cosmetic.

## 2. Fun

What holds up:
- The first hour moves fast:
  - first Huge at ~4 min, Rebirth 1 at ~11 min
  - pedestal 5 at ~20 min, Rebirth 2 at ~40 min
  - first Legendary at ~1 h
- Step 7 fixed the empty mid-game shop: 0% waiting from Rebirth 5 to 15.

Where it breaks, by impact:
1. **No exploration goal after hour 1.** See 1.1. This is probably a large part of the "not
   convinced" feeling: the wild is the most active part of the game and it's spent at once.
2. **Rebirth 1 → 2 is a 300x price jump** (500K → 150M).
   - Already the biggest quit point in the population sim, still ~25% of quits after the 150M pin.
   - GPT's fix: show a 3-step route after Rebirth 1 so there's always a near goal:
     pedestal 5 (500K), Core Luck 19 (3M), a hunt.
3. **Hunting isn't clearly better than AFK rolling.**
   - Deeper zones only raise the hunt streak faster (0.1 / 0.2 / 0.3 per capture, max x2), and
     bonus multipliers cap at x3.
   - Proposal: a sim check that a 10-minute hunt gives 1.5-2x the progress of 10 minutes at home,
     then tune.
4. **The skipped tutorial and walk-to-collect pads** (see 1.2) make the first minutes confusing
   for anyone who skips.
5. **Late game waiting.** 49-64% of each Rebirth from Rebirth 16 on has nothing to buy (known).
   The Size Forge (duplicates → Huge → Titanic) is still the proposed fix.
6. **6 pedestals for a 100-relic collection.**
   - Fine for income, thin for showing off.
   - GPT suggests a free trophy shelf (pin about 12 favourites, no income), separate from the
     6 income slots.
   - The Showcases partly cover this.

## 3. Monetization

Today the only way to buy is the Shop tile. Nothing in the game ever points at a purchase at the
moment it would help.

| Finding | Detail |
|---|---|
| No purchase moments | Never shown: the luck breakdown, the zone wall ("needs x25"), a full Backpack, Equip Best, the end of a free event |
| Shop order | It opens on Server Luck (199, a social buy) before the permanent passes, which are the main earners in RNG games |
| Paid events are poor value | 149 R$ for 5 min of x1.5 luck (Blood Moon), vs 39 R$ for 10 min of x2 (Luck Potion). The timer bug above made it worse |
| No starter pack | Nothing cheap and one-time for a first purchase |
| Potions don't auto-use | A bought Luck Potion goes to the Items tab; the player has to find it and press Use |
| 2x Luck pass sells gates it doesn't visibly open | Fixed by 1.1 |

Prices to set in the Creator Dashboard (Dec 8; also in docs/STORE_SETUP_GUIDE.md). GPT 6.2
suggested retiring the paid events; Denis preferred making them cheap.

| Offer | Price now → new |
|---|---|
| 2x Luck | 399 → 299 |
| Faster Rolls | 249 → 199 |
| +50% Income | 299 → 249 |
| Auto Equip | 99 (unchanged) |
| Luck Potion | 39 (unchanged) |
| Potion Bundle | 99 → 79 |
| Server Luck | 199 → 149 |
| Blood Moon / Spirit Storm / Star Fall | 149 → 49 each |

Built Dec 8 (Denis approved):
- Starter Pack (StarterPack pass, once, 79): Moonlit lantern (put on at once), Shrine Keeper title
  and 9 potions (3 Luck, 3 Haste, 3 Fortune). First card in the shop until owned, with its
  contents as icons. Hidden until its pass id is set. Checked in Studio with `/gamepass
  starterpack on`: card hides, lantern and title shown, potions given; given again after a wipe.
- Shop order: Starter Pack, Passes (2x Luck first), Potions, then Server Luck and the events
  under "For the whole server".
- Starter Pack exclusive relic (Denis: "should for sure have a cursed object in it"): Moonlit
  Gojo's Blindfold. Moonlit is the first exclusive variant (`MutationConfig.Exclusive`): x3
  income, violet, never rolled, not a Codex variant. Gives about 87 CE/s on a pedestal at the
  start, top of the Rare tier and below the first Epics, so it carries the first hour or two and
  is then outgrown. The card shows it as a turning 3D picture. Checked in Studio: auto-equipped
  on pedestal 2 as "Moonlit Gojo's Blindfold", tag "MOONLIT x3", violet particles.

Not built yet: shrine cosmetic theme (new, no stats, 99).

Purchase moments, with no pop-ups or toasts (an in-panel link only, at most one a session,
24 h snooze when dismissed):
- **Luck breakdown:** "2x Luck pass" after your first Legendary.
- **Zone wall message:** "opens sooner with 2x Luck".
- **Equip Best:** an Auto Equip link after the 3rd time it improved your board.
- **Event end:** a "Host Server Luck" link in the recap.
- **Pedestal panel:** your CE/s before → after +50% Income.

Fairness:
- Everything stays earnable for free.
- Paid luck only moves a zone about one Rebirth earlier.
- Keep showing real odds when a boost changes them.

## Re-run

- `lune run work/diag/unlockTimeline 5 30` (unlock times, regular / grinder / payer)
- `lune run work/diag/luckCurve 5 60` (Lasting Luck by day and by Rebirth)
- GPT prompt and answer: `work/review_dec8b/`
