# Autorun Dec 4: summary

## Done
- **f02e13a**: items 1-5 (Pulse icon, 5-step spirit tutorial, 7/7 fix, travel tip merged, gold wild bind). Shots 01-05.
- **bcaa63f**: the hunt tutorial keeps the seal results visible (no more stuck empty "Sealed!" panel). Item 8: 4 Showcase seal looks in `showcase_seals/` (pick: C, intro-style slips). Research only, not shipped.
- **6aba596**: item 9 fresh-player playtest. The signal line no longer stays stuck after the hunt tutorial; the collect tip says "Tap Home" in the wild. Details in `ISSUES.md` (shots in `playtest/`).
- Item 10: console on join is clean for our scripts. The only errors are Roblox CoreScripts and an old audio id.
- **8b35f25**: item 11, 10 badges (module, service, 6 tests). They do nothing until the ids are filled in.
- Item 12 (Tripo): spider lily mesh for the wild (S5). Lily patches now use it, and fall back to the old parts if it is missing (`models/spider_lily_patch.jpg`). Tests: 332 pass.

## Tripo credits: 240 of 500 used (balance 1,380)
- 200: concept-first remakes of the 5 "Later" relics (bangle, fruit, grimoire, finger, hammer).
  **Not in the game and not committed.** The brief asks for each relic to match a specific
  anime item, and two of the results copy those designs closely (the fruit's swirl pattern, the
  hammer's tomoe drum head). Taking the franchise names out of the prompts did not make them
  original. I stopped making models aimed at specific anime items. The 5 files and Studio shots
  are in `work/models/tripo/remakes_dec4` (gitignored); the committed old models are unchanged.
- 40: spider lily (an original flower), shipped as above.
- I did not spend the other 260: the only remaining planned uses were more relics of the same kind.

## Waiting for Denis
1. The 5 relic remakes: whether any of them should ship (the bangle, grimoire and finger are fairly
   generic shapes; the fruit and hammer are close copies). Worth deciding how the relic roster
   handles franchise items in general.
2. Badges: create the 10 badges in the Creator Dashboard and paste the ids into `Config.Badges`.
3. Design calls from `ISSUES.md` 4-14: tutorial order, tip bubbles over the roll card, Auto Roll
   button drop, the early "Sell all" button, text-only Bounties, tiny Codex icons, no Equip Best
   feedback, palette spots, Gifts spacing, early Rebirth.
4. Pacing suggestions (not changed): faster first ~15 rolls (2 s), 4 s bind hold for the first 3 wild captures.

Not done: item 13 (S6 pads were already redone earlier today; S10 not started).
