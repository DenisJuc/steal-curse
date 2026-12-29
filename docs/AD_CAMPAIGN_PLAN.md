# Ad campaign plan: launch, Dec 18 2026

Made Dec 15 from Roblox's Ads Manager and Kids & Select docs, then reworked twice with GPT 6.3.
All times are **your time (US Eastern, EST)**. Ads Manager and Roblox docs often show UTC, which is 5 hours ahead (12:00 noon Eastern = 17:00 UTC).
**†** marks a guess or a rule of thumb, not a Roblox number.

## The one thing that changes everything

Your dashboard says **"Reach 100 highly engaged players" (0 as of Dec 15)**. Until that hits 100:

- Only **age-checked players 16 and older** can find and play the game, and that includes ads.
- We expect many of our players to be 9–15 †, so Roblox Select (9–15) is the real prize, right as winter break starts.
- A **highly engaged player (HEP)** must be 16+ and age-checked, have an account that is old enough, have **spent on Roblox in the last 60 days** (anywhere, not only in our game), and have played our game enough. Roblox doesn't publish the exact amounts. You need 100 different ones within 60 days. The counter updates every hour.
- The skip-the-wait fee is 50,000 Robux (refundable later). You have 201 Robux, so that option is out.

So the ads run in **two phases**:

| | Phase 1: unlock | Phase 2: grow |
|---|---|---|
| When | Launch → 100 HEPs | As soon as Select is unlocked |
| Who can see it | 16+ only | Everyone the game is rated for |
| Ads Manager goal | **Qualify for Kids and Select** | **Plays** |
| Money | $10–20 | $50 (about $10/day for 5 days) |
| Stop when | the counter reaches 100 | the budget runs out or the stop rules below say so |

**First check what you can pay with.** A card needs an 18+ account. Under 18, or using a group, you can only pay with ad credits bought with Robux, and that conversion can't be undone. If you have no money for ads at all, do Phase 1 for free (see below). It still works, it is just slower.

---

## Timeline

| When (Eastern) | What you do |
|---|---|
| **Tue Dec 15 – Wed Dec 16** | Open Ads Manager (needs 13+ and a verified email). If it asks for a time zone, choose Eastern so the dates match this plan. Check your payment options. **Upload the 4 thumbnails** from `store/ad_creatives/` to the asset library now, because image review can take up to 48 h. |
| Wed Dec 16 | In Creator Hub → your game → **Publish Settings → Manage Audience**: check that every other step is done: verification, 2-step verification, content rating, and the 1,000 Robux publishing fee *or* 2 months of Premium. Note the HEP count. Make sure **Exclude from Recommendations** is off. |
| Thu Dec 17, 6 pm | Check that the thumbnails passed review. If any was rejected, leave it out. |
| **Fri Dec 18, 12:00 noon** | Launch: `Config.Launch.Live = true`, publish, **Restart Servers for Updates**. |
| Fri 12:00–1:30 pm | Play on an account that isn't a tester: new save, roll, pedestal, codes, one purchase screen. |
| **Fri 1:30 pm** | Tell your friends (below). If the game is healthy, **create the Phase 1 campaign** and schedule it to start **Sat Dec 19 at 7 pm**. That leaves time for the ~24 h campaign review. |
| Sat Dec 19, 1 pm | Last moment to cancel (6 h before the start) if something is broken. After that, use the Off switch. |
| Sat Dec 19, 7 pm → | Phase 1 runs. Look at the HEP counter morning, afternoon and evening (about 9 am, 1 pm, 6 pm). |
| Wed Dec 23 | First fair look at ad numbers (plays show up to 48 h late). |
| **Counter hits 100** | Roblox should stop Phase 1 on its own; check that it did, and switch it Off if not. Wait until the dashboard says the game is eligible for Select, then create the Phase 2 campaign. It starts about 24 h later, after review. |
| Dec 24–26 | If nobody can check on it over Christmas, pause before you go. |

If the launch slips, move everything by the same amount. Never start ads before the launch: those players' saves would be wiped.

---

## Phase 1: get to 100 highly engaged players

### Free help (Friday afternoon)

- **Friends 16+** who play Roblox and bought something on it lately: ask them to play for real for a while. Only people 16+ count.
- **The 7 testers** count only if they're 16+ and meet the rules. Assume they're **not** counted until the dashboard number moves.
- Post the launch in the game's **Roblox group** (a shout) and invite your friends list from inside the game.
- No social media accounts? That's fine: a new account rarely gets views at first. Then the **paid campaign is the main way** to 100, and friends only add a few.
- Message you can paste:
  > I just launched Seal a Curse, an anime RNG game: roll relics, build your shrine, hunt and seal spirits. Right now it's open to age-checked 16+ players. I'd love to hear what you think of the first 5 minutes!
- **Don't** pay anyone, give rewards for "qualifying", or use alt accounts. That can get the game flagged.

### Paid (schedule it Friday; cancel before Sat 1 pm if friends already got you close)

| Setting | Value |
|---|---|
| Name | `SAC_HEP_Dec19` |
| Goal | **Qualify for Kids and Select** |
| Audience | Leave it to Roblox (this goal picks its own players) |
| Budget | **Lifetime $10**, top up once to $20 if it's working |
| Schedule | Start Sat Dec 19, 7 pm, run 3 days |
| Thumbnails | **A + B** (one of them alone if the budget is tiny) |
| Auto-reload credits | **Off** |

**What 100 HEPs might cost †:** nobody knows yet for our game, so treat the first $10 as an experiment. Very rough range: $10–50, bad case $100+. Creators have reported both "about $85 for 250" and "$40 for only 3 more".

**Decision after $10 spent †:**

| HEPs gained since the start | What to do |
|---|---|
| 25 or more | Working. Check what the rest would cost first; add money only up to your Phase 1 cap, and never after 100. |
| 10–24 | Work out what the rest would cost: remaining HEPs × (money spent ÷ HEPs gained). Friends joining for free make ads look cheaper than they are. Only continue if it fits. |
| Fewer than 10 | Stop paying. Go back to free outreach and look at the first 5 minutes of the game. |
| No change after 3–5 days | Roblox's own advice: improve the first-time experience before spending more. |

---

## Phase 2: winter break (after Select unlocks)

| Setting | Value |
|---|---|
| Name | `SAC_Winter_Plays` |
| Goal | **Plays** |
| Audience | **All Players**, no location/age/device limits (new games do better broad) |
| Budget | **Lifetime** budget matching your tier (recommended: $50 over 5 days, about $10/day), fixed end date |
| Thumbnails | **A + C + B**. Turn off the weakest one after it has had about 10,000 impressions. |
| Auto-reload | Off |

**What $10 a day buys †** (plays are visits, not always new people):

| Cost per play | Plays per day | Players online from ads (10-min visits †) |
|---|---|---|
| $0.010 | 1,000 | about 7 |
| $0.025 | 400 | about 3 |
| $0.040 | 250 | about 2 |
| $0.100 | 100 | under 1 |

Roblox's last published average was $0.008, but that was in 2025 and the holidays cost more. **The game has to be fun with only 1–2 people in a server.**

### Budget tiers

| You have | Phase 1 | Phase 2 | Keep back |
|---|---|---|---|
| Nothing | free outreach | — | — |
| About $15 | $10 | $5, or keep it | — |
| About $30 | $15 | $15 | — |
| **About $70 (recommended)** | **$20** | **$50** | — |
| About $150 (most) | $40 | $70 | $40 for later |

Money Phase 1 doesn't use moves to Phase 2. Don't start with more than $150: the only real data so far is 7 friends AFKing with free passes.

### Daily check, Phase 2 (use numbers at least 48 h old; Roblox can keep crediting return visits to ads for 30 days)

**Pause right away** (any amount spent) if saves break, purchases don't deliver, there are mass crashes, tester perks show up for the public, or mobile is broken.

| Number | Bad | OK | Great |
|---|---|---|---|
| Cost per play | over $0.040 | $0.020–0.040 | under $0.020 |
| Click rate (clicks ÷ impressions) | under 0.5% | 0.5–1.2% | over 1.2% |
| Minutes per play | under 4 | 4–10 | over 10 |
| Players who do their first roll | under 65% | 65–85% | over 85% |
| Day-1 return (come back next day) | under 8% | 8–15% | over 15% |

- **Pause** if cost per play is over $0.08 after $15, under 3 minutes per play after 200 plays, or under 6% day-1 return after 300 new players.
- **Add money** only if all hold: 500+ plays, cost ≤ $0.025, day-1 ≥ 15%, first roll ≥ 80%. Then raise the budget about 20% every 3 days (edit the budget amount). Never pass your cap, and don't add money while the analytics numbers are still missing.
- AFK auto-roll makes play time look long, so trust day-1 return more than minutes.
- **The real win:** players arriving from **Home recommendations** (Creator Analytics → Acquisition) keep growing after the ads stop.

---

## Thumbnails (in `store/ad_creatives/`, 1920×1080)

| File | Headline | Use in |
|---|---|---|
| `A_seal_a_curse.png` | SEAL A CURSE! | both phases (the control) |
| `B_build_your_shrine.png` | BUILD YOUR SHRINE! | both phases |
| `C_roll_a_cosmic.png` | ROLL A COSMIC! | Phase 2 |
| `D_hunt_spirits.png` | HUNT SPIRITS! | backup |

- All are from real gameplay with no odds number on them. Pictures with a number (Dec 29): the "1 in 5,500,000,000,000,000" grimoire picture (`store/thumbnails/01_reveal_v2.png`) is **wrong**: it was worked out with the old Ladder rules, which the live game does not use. The live odds at 1x luck are Five-Leaf Grimoire **1 in 191,767,221,026** and Red Stone of Aja **1 in 58,077,361,464**. Use `01_reveal_v3.jpg` and `06_keyart_rainbow_odds.jpg`. To work out odds outside Studio, first set `BalanceTrials.AllowNonStudioActive = true` and `Active = StudioTrialId`.
- **No famous anime characters** in ads: they risk rejection. C's grimoire is an in-game relic, but it looks like an existing anime book. Approval doesn't mean it's allowed, so if you're unsure, run D instead of C.
- Change one thumbnail at a time, and give a new one 2–3 days before judging it.

---

## Before launch: things that make paid players stay

- [x] **Paid luck policy check: done (Dec 15).** The shop greys out luck items ("Not in your region") for players where `PolicyService` says paid random items are restricted, and the server refuses those purchases. Every luck item has a Details button with the odds as percentages, now vs with the item, for each rarity, each relic, mutations and sizes. **Still to do (Denis):** declare paid random items in the content questionnaire, and check it once in Studio with Test > Player Emulator (paid random items restricted).
- [ ] Store page: icon, 3+ thumbnails with current odds, description that mentions code LAUNCH.
- [ ] Test LAUNCH and SEALED on a fresh account after the launch.
- [ ] Optional: tag ad joins via the campaign's launch data (`SAC_AD_HEP`, `SAC_AD_WINTER`) so you can tell ad players apart later.
- [ ] Full Creator Analytics needs more than 10 daily players and 10 play hours for 7 days in a row. Until then, rely on Ads Manager, the HEP counter and our own funnel events.
- [ ] Experience notifications need at least 100 visits first, which is separate from the 100 HEPs.

## Settings you can't change after you publish a campaign

Goal, audience, budget type (daily or lifetime) and payment method. That's why Phase 2 is a **new** campaign. Name, budget amount, dates and thumbnails can still be edited.
