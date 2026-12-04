# Seal a Curse: release review, Dec 3 2026

For Denis. Harsh on purpose. Evidence is from the code, `git log` since Nov 1, the roadmap checklist
(51 items), the Nov 7 review, and a Studio play of a fresh save today (second Studio, build of
`6c3a36e`). Screenshots: `research_shots/release_dec3/`. Shareable page:
https://claude.ai/artifact/PxZq87YNvbRnomxYTZJwqs

## Verdict

**Not ready for a public release yet. It's close on content, but far on launch work.** In five weeks
the content side made a big jump: 100/100 relics modelled, VFX on every relic, Shrine Street, the
intro hunt, music, the roll card. What's missing now is mostly launch work that has never been done
even once:

- No save has ever been written to a real DataStore.
- No purchase has ever gone through.
- No phone has ever shown the game.
- No more than one player has ever been in a server.
- Every shop button says "Soon".

None of this is hard, but it all has to happen before strangers play. The second gap is the first
5 minutes, which still have visible rough edges (below).

Checks today: `lune run tests/run` = 326 pass, `selene src` = 2 errors / 17 warnings (same as the
baseline). Tests passing doesn't mean the game is release-ready.

## 1. The old checklist, item by item

Source: the roadmap artifact (`items`, 51 rows), HANDOFF_NOV9, TRANSFER.md (Nov 7 notes).

### Done (with evidence)

| Item | Evidence |
|---|---|
| review-1 Hunt right after the intro | 302eabb; the Studio run today went from the intro straight into "Spirit Sight unlocked" |
| review-3 Brighter world | fe5e09d; the wild reads as moonlit, not black (shot 08). Still not seen on a phone |
| review-4 Stand-in for unmodelled relics | No longer needed: 100/100 relics have models (2f81306, 39a9a50, e53a53f, d2869c8) |
| Roll card, one font, bigger Legendary+ card | b6d6ed8, 220da8d; the Cosmic card looks right (shot 06) |
| Shrine Street + polish, base interior, altar, gardens, lighting, materials, props | c604437, 66314a9, 9002796, 27f90b1, a2acdc2, 0e38d61 |
| HUD declutter, Nov 8 notes, fresh-eyes pass, tutorial fixes | 8883c52, c5908ef, a8b29a6, 2898128 |
| First seal in the first minute | The intro hunt (7e5e562..a4a80d0) |
| Rebirth curve G | 0f83a29 (but never hand-played, see below) |
| Relic list v2 (real names, 10 swaps, 7 new) | 97dd2fc, 39a9a50, d2869c8 (now 100 relics) |
| Look-alike remakes + broken-model remakes | 24 remade on Nov 11 (e53a53f), plus Shinobu, Death Painting, Tobi's Mask, Zangetsu (a8399d2), Yoru (e790b4e, Sketchfab CC-BY) |
| Tripo test + last-40 batch | done Nov 10 |
| Names check | f47ded4 |
| Denis's 6 notes from Nov 7 (cut-off text, sealing tutorial, wall instead of teleport, text off the first rolls, unlock chip at the top, stud look) | fbb9433, b9ddb54, 8831870, 4ce0c2f; stud look dropped by Denis |
| Relic VFX (new, not on the old list) | 6c3a36e, all 100 locked |

### Partly done

| Item | What's left |
|---|---|
| review-2 Skittish spirits | Built and rule-tested, but the feel (distances, how often) has never been hand-played |
| review-7 UI icon pass | The skill tree still reuses other icons; the Shop tile icon is a grey barrel (shot 04) |
| Cinematic intro hunt | The fox spirit is still a glowing white ball (shot 01). There's a strange orange "exploded stump" prop right beside the path. Never hand-played start to finish |
| Give each rarity its own feel (shine + sting) | The Rare/Epic sting sounds have never been listened to |
| Wild: composed scenes, better ground | Scatter done. The paths and flat grass are still voxel. The path glow stones read as untextured white cubes (shot 08) |
| Model quality | 6 models were kept for later and are still weak (Quincy Bangle, Fox Mask, Suna Suna, Four-Leaf Grimoire, **Sukuna's Finger (Mythic), Kamutoke (Celestial)**). New: **Red Stone of Aja (Cosmic) reads as a dull brown lump** (shot 06) |

### Not started

review-5 limited-time event relics, review-6 server great spirit, Christmas event, floating best relic
(needs a save field), 10-12 pedestals, UI artist, Berserk secret set, **private test place, 5 real
players, passes and products, icon and thumbnail**, throne model. From TRANSFER: **the phone emulator
check and the 2-player test were never done.**

## 2. New problems found today

### First 5 minutes (fresh save, played in Studio)

- **The intro spirit is a ball of light.** The hook of the game is "seal a fox spirit". Players chase a
  white sphere (shot 01).
- **"Skip intro" may not be clickable.** It sits at y = 20 inside the Roblox top-bar strip
  (`IntroController.luau:197-208`). Studio clicks on it did nothing three times; it only worked
  when selected and activated with Enter. Must be checked on a device, and it's safer to move it down.
- **After the intro the player sees no ROLL button.** The screen shows only a text bubble that covers
  the "PAPER CHARM · x1 LUCK" label, plus Spirit Sight (shot 03). The bubble sits over the label that
  explains your first relic.
- **The tutorial highlight draws over the Shop panel** (the yellow focus box on top of "+50% Income",
  shot 07).
- **The wild landing spot is bare:** flat ground, white cubes, and a huge pink "NEEDS x3 LUCK" wall
  filling the top of the screen, with its label clashing with the travel bar (shot 08).
- **Pedestal pads are flat yellow discs and the binding ring is neon magenta** (shots 04-05). Next
  to the good relic models they look like placeholders.
- **World labels clip at the top edge and run under the travel bar** ("Empty pedest…", shot 03).

### Core loop and pacing

- **Rebirth curve G, skittish spirits and the zone luck gates have only been simulated, never
  hand-played.** The sim says R1 is at about 17 minutes. Nobody has checked that this feels good.
- **Nothing to come back for yet.** No limited relics, no events beyond the 3 zone events, no
  badges (`BadgeService` isn't used anywhere), no daily login beyond playtime gifts. In RNG games,
  limited items and events are the main reason players return.
- **It's December.** Launching without a winter/Christmas event wastes the best moment of the year.

### UI and readability

- **Phone layout has never been seen.** It was code-audited only, because this PC's Studio can't
  resize the window (memory, Nov 9).
- The shop looks like a big game now (shot 07). Good.
- The skill-tree icons are still reused, and the Shop tile icon doesn't read as a shop.

### Visuals and models

- **Top tiers fail the owner's own bar** ("Celestial and Cosmic must be the best-looking"). Red
  Stone of Aja (Cosmic) is a brown potato-shaped lump with no glow. Sukuna's Finger (Mythic) and
  Kamutoke (Celestial) are still on the "weak" list. All 4 Cosmic and 11 Celestial models need
  judging side by side at the top bar.
- Fox Mask (the relic every new player gets from the intro) still renders as a smeared white mask
  from some angles (shot 05).

### VFX (live since today)

- **3 aura textures fail to load: "Asset is not approved for the requester"** (14687560696,
  15576935481, 12026515010). They're used by `Aura_P015`, `Aura_P031`/`P031_AuraKurama`,
  `P025_AuraTimeKillingA`, `Aura_P038`, `A25_Unnamed25`. Affected relics: **Sukuna's Finger, Death
  Painting Womb, Requiem Arrow, Ope Ope Fruit, Demon-Slasher Katana**. Part of each of those effects
  never shows for any player.
- **About 200 "Asset type does not match requested type" errors per join.** These are relic mesh
  ids and pack texture ids fed to `ContentProvider:PreloadAsync` in
  `src/first/LoadingScreen.client.luau:237`. The preload wastes loading time and floods the log.
- **Performance unknown at full server.** Today, one player with a few relics gave **156 live
  emitters and 17,673 workspace instances**. Eight endgame bases with auras on every pedestal,
  the altar and showcases could be several times that. Low effects on touch devices exists
  (`PedestalAuras` reads `LowEffects`), but has never been profiled.

### Audio

- Music, ambience and footsteps exist, but **the mix has never been heard by anyone** (volumes were
  set blind, REVIEW_NOV8 item 7). The roll stings are unheard too.

### Monetization

- **All 4 passes and 6 products are id 0** (`Config.luau:323-343`), so every button says "Soon". No
  prices. `Config.Group.GroupId = 0`, so the group reward is off.
- The receipt code (`ShopService.ProcessReceipt`) has never processed a real receipt.

### Live-ops and events

- 3 summonable zone events exist. There are no limited relics and no scheduled events. Codes LAUNCH
  and SEALED are ready.

### Saves and data safety

- ProfileStore with session lock and migrations: good. **But it has never run outside Studio's
  Mock** (`DataService.luau:35`). It needs a published test place: join, play, leave, rejoin,
  two servers, a purchase, and a Rebirth.
- `BalanceTrials.ShipTrial = true` (`BalanceTrials.luau:89`), so live runs the Studio trial balance
  on purpose (decided Oct 30). Fine, but write it into the release notes so nobody "fixes" it.
- Debug commands and the Studio SFX mixer are Studio-only (`DebugCommands.luau:2053`,
  `Main.client.luau:275`). Good.

### Launch logistics

- No icon, no thumbnails, no description, no group.
- The server size must be 8 (there are 8 plots).
- Analytics (`LiveAnalytics.luau`) is off in Studio, so funnel events have never been seen arriving.
- Leaderboards use OrderedDataStores, so they're also untested live.
- IP risk: the shown names are real anime items (Sukuna's Finger, DIO's Diary). Other Roblox anime
  games do this, but a DMCA takedown is possible. Keep the old parody names (RENAMES.md) as a
  one-switch fallback.

## 3. Ranked tasks

Size: S = under a day, M = 1-3 days, L = 4+ days. **Tripo** = uses credits (about 1,900 left,
40 per model, 3 free retries each). Rule: show Denis concepts or test models before any batch.

### Must-fix before release

| # | Task | Size | Why | Done looks like |
|---|---|---|---|---|
| M1 | Publish a private test place and run the data checklist | M (Denis publishes) | Saves, purchases, leaderboards, analytics and the friend bonus have never run for real | Join, play, leave, rejoin keeps everything; 2 servers can't double-load; a test purchase grants once; leaderboards fill; analytics events show in the Creator Dashboard |
| M2 | Create passes and products, set prices, create the group | S-M (Denis in Creator Hub, Claude wires the ids) | Every shop button says "Soon"; no revenue | All 10 ids filled in `Config.luau`, prices shown, one test purchase of each kind, group reward works |
| M3 | Fix the broken aura textures and the preload spam | S | 5 relics have missing VFX layers; about 200 errors per join slow the loading screen | Zero "not approved" errors; the preload only lists images and sounds; the console is clean on join |
| M4 | Real phone pass | M | The phone layout has never been seen; Skip intro sits in the top-bar strip | Denis plays 10 minutes on a phone (private place); a list of fixes is applied; Skip, ROLL, Pulse and the menus can all be tapped |
| M5 | Full-server performance test | M | 156 emitters for one fresh player; endgame x8 is unknown | Studio "8 players" test with endgame saves; MicroProfiler numbers recorded; emitter cap or LOD if FPS drops below 30 on low settings |
| M6 | First-5-minutes fixes | M | It's the hook, and it shows rough edges | Real fox spirit (see Tripo plan); Skip intro below the top bar; the post-intro bubble doesn't cover the relic label; the tutorial highlight never draws over menus; a nicer wild landing spot (no wall in your face, textured path stones) |
| M7 | Top-tier model pass | M + Tripo | Cosmic and Celestial must be the best-looking; Red Stone of Aja and Kamutoke aren't | All 4 Cosmic + 11 Celestial + Sukuna's Finger judged on one contact sheet; failing ones remade from approved concepts |
| M8 | Hand playtest: 30 minutes as a new player, plus 5 real players | M (Denis + testers) | Curve G, skittish spirits, stings and the sound mix are unplayed or unheard | Notes from 5 people; tutorial completion and R1 time measured in analytics; fixes applied |
| M9 | Store page | S-M | No icon, thumbnail or description | 512 px icon (one relic + glow, no text), 3 thumbnails (Cosmic reveal, Shrine Street at night, a hunt), description, server size 8, maturity questionnaire filled |

### Should-fix (first weeks after release, or before if time allows)

| # | Task | Size | Why | Done looks like |
|---|---|---|---|---|
| S1 | Winter/Christmas event with 3-5 limited relics (review-5 + Christmas) | L + Tripo | It's December; limited items are the top reason to return | Event banner, timer, 3-5 event-only relics with models and VFX, ends on a date; odds approved by Denis |
| S2 | Badges | S | Free retention and discovery signal; none exist | 8-12 badges (first seal, first Legendary/Mythic/Cosmic, Codex 25/50/100, first Rebirth) |
| S3 | Server great spirit event (review-6) | L | Nothing social besides banners and boards | A giant spirit for everyone, joint pulse and bind, rewards for all who helped |
| S4 | The 6 "later" models | S + Tripo | The Fox Mask is the first relic every player gets | Fox Mask, Quincy Bangle, Suna Suna, Four-Leaf Grimoire remade or passed by Denis |
| S5 | Wild ground pass | M | Voxel paths, flat grass and white cubes look unfinished | Textured path stones, terrain material overrides, a spider-lily mesh |
| S6 | Base look: pads and ring | S | Flat yellow discs and neon magenta read as placeholders | Pads with a talisman texture and a soft glow; the ring toned down or patterned |
| S7 | Skill-tree icons + Shop tile icon | S-M | review-7 leftover | Each skill node has its own icon; the Shop tile reads as a shop |
| S8 | World label clipping | S | Labels run under the travel bar and off the top edge | Labels hide or fade when near the screen top |
| S9 | Floating best relic behind the player (Denis's call, save field) | S | Shows progress to others, as big RNG games do | Behind-the-back relic for everyone in the server |
| S10 | Name fallback switch | S | DMCA risk on real anime names | One Config flag swaps to the parody names |

### Nice-to-have

| # | Task | Size | Notes |
|---|---|---|---|
| N1 | Berserk secret set (Behelit, Dragon Slayer) | M + Tripo | Fits after launch as an update |
| N2 | 10-12 pedestals per base | S | Balance call |
| N3 | Showcase throne remodel | S + Tripo | Old item |
| N4 | UI artist commission | money | Only if the in-house pass falls short |
| N5 | Trading | L | Later; scam and dupe risk |

## 4. Tripo credit plan (about 1,900 left)

| Use | Models | Credits | When |
|---|---|---|---|
| M7 top tiers: redo whatever fails the side-by-side (expect 5-8 of 16) | 5-8 | 200-320 | First; concepts to Denis first |
| M6 real fox spirit for the intro (glowing, cartoon) | 1-2 | 40-80 | With M7 |
| S4 the 4 Common/Epic "later" models | 4 | 160 | With M7 |
| S1 Christmas event relics | 3-5 | 120-200 | After Denis approves the event and concepts |
| Hunt spirit creatures (if Denis wants them to look like creatures, not orbs) | 3-4 | 120-160 | Optional |
| N1 Berserk set + N3 throne | 3 | 120 | Later |
| **Total planned** | | **760-1,040** | Keep about 800 as a reserve for retries and later events |

Free retries first (3 per model) before paying for a new generation.

## 5. Suggested order

1. M3 (today, small), then M6 + M7 concepts to Denis.
2. Denis: M2 ids + group, then M1 private place.
3. M1 checklist, M5 perf test, M4 phone pass on the private place.
4. M8 playtest with 5 people, then fix.
5. M9 store page, then release. S1 Christmas event right after, or with the release if it lands
   before ~Dec 15.
