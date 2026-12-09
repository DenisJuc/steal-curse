# Launch plan: release Fri Dec 11 / Sat Dec 12, then promos

Denis (Dec 8): release this Friday or Saturday and buy promos, so wrap up and run one more test
phase first. Think about the Christmas event at the same time.

## Days

| Day | Work |
|---|---|
| Tue Dec 8 | Starter Pack exclusive relic, pass id and pass image; purchases safe to retry (all done). Denis set the new prices |
| Wed Dec 9 | Denis: the "Before the test phase" list below. Claude: leftover review fixes |
| Thu Dec 10 | Test phase (checklist below): Denis plus 2 or 3 friends, phone and PC |
| Fri Dec 11 | Fix what the test found. Denis publishes. Icon, thumbnails, promo ad image |
| Sat Dec 12 | Promos start |

## Christmas event: "Winter Festival" (after launch)

Denis (Dec 8): keep the event for after launch. Target: the first update, around Dec 18.

Same idea as the Starter Pack: objects you can only get now. It reuses parts that already work
(timed zone events, exclusive variants, the login calendar), so it is about half a day of work.
It switches on and off by date (Dec 12 to Jan 4 UTC) with an off switch in Config, and a Studio
command forces it on for testing.

1. **Snowfall event.** Joins the Blood Moon / Spirit Storm / Star Fall rotation while the
   festival runs: snow over one area for 5 minutes. Seals made there have a 1 in 10 chance to
   come out **Frosted**, a new exclusive variant (white and gold, x2.5 income). It never rolls
   after the festival, so Frosted relics stay rare for good.
2. **Summon Snowfall** in the shop, 49 R$ like the other events (Denis creates one more product).
3. **Christmas login gift.** While the festival runs, the 7th day of the login calendar gives a
   Frosted Rare relic instead of its usual gift: a reason to come back every day of launch week.
4. **Snow on Shrine Street** (only if time is left): falling snow and a lit tree by the shrine.

Frosted relics don't count as Codex variants, like Moonlit.

If the test phase finds problems with it, turn it off for launch and ship it on Dec 18 as the
first update (a second reason to buy promos).

## Before the test phase

- Paste the new descriptions on every pass and product (docs/STORE_SETUP_GUIDE.md).
- Upload store/icons/passes/StarterPack.png as the Starter Pack image.
- Create the 5 badges that still have no id (Codex25, Codex50, Codex100, FirstMythic,
  FirstCosmic; icons in store/icons/badges) and send the ids. Until then those 5 never award.
- Push the commits and publish this build to the place, kept private, for the testers.
- Decide whether the testers start from fresh saves. Saves from before the Dec 8 gate rescale can
  show the wrong zones open, which would look like a bug in the test. A new save store
  (Config.Save.StoreName) gives everyone a clean start; launch can get one more fresh store.
- Tester notes are ON for the test (Config.Feedback.Enabled, Dec 8): a Notes button next to the
  Settings gear. Notes land in the TesterFeedback_v1 data store; tools/fetch_feedback.py reads
  them. Turn it OFF before launch (Config and the guard in tests/specs/rebirth_spec.luau).

Purchases (Dec 8): each receipt is granted once even when Roblox sends it again or a retry
overlaps a slow grant, and is confirmed only after the save (src/server/Receipts.luau, 7 tests,
checked in Studio with /receipt). Paid potions ignore the 99 stack cap. Known limit: a live boost
(Server Luck, an event) ends early if the server shuts down, e.g. when an update restarts servers.

## Test phase checklist (Thu Dec 10)

Each line: who checks, pass or fail.

- **New player:** intro, Skip intro, home tutorial 1/8 to 8/8, first zone gate opens, gate signs
  read right.
- **Purchases on the live place** (real Robux, cheapest items first): every pass gives what it
  says, Server Luck reaches everyone in the server, an event summon adds time, the Starter Pack
  gives the Moonlit relic, lantern, title and 9 potions once and its card disappears.
- **Saving:** leave and rejoin, join a different server, Rebirth: relics, passes, lantern and
  title are all still there, and the Moonlit relic survives Rebirth and Sell All.
- **Phone:** shop, Starter Pack card, HUD and menus on a phone screen, both orientations.
- **Several players:** 2 to 4 in one server: events, rare find banners, Server Luck, plots.
- **Long session:** 20 minutes on a low-end phone, no slowdown or crash.

## Still needed from Denis

- Summon Snowfall product id, when the event is built after launch.
- New prices set in the Creator Dashboard (docs/STORE_SETUP_GUIDE.md).
- Icon and thumbnails for the promo ads.
