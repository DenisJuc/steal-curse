# Fresh-player playtest, Dec 4 evening (intro → hunt tutorial → first ~10 min)

Fresh Studio player, intro played (not skipped) so the tutorials run. Shots in `playtest/`.

## Fixed tonight
1. **Hunt tutorial hid the seal's papers, then left an empty "Sealed!" panel stuck on screen**
   (`01_old_build_stuck_header`). HuntRolls is now kept visible in the hunt tutorial
   (`02_papers_now_shown`). bcaa63f.
2. **"Haunted Forest: signals 5/5 | full" stuck on screen after the hunt tutorial**, at home base and
   behind menus (`03`, `07`, `09`). Same root cause as 1: the tutorial hid it, Sight showed it, then
   Sight hid it again, which changed nothing because it was already hidden, so endHunt "restored" it.
   Spirit Sight's own HUD lines (signal, quarry, streak, capture summary) now stay up during the
   hunt tutorial, like HuntRolls. Checked on a fresh player: gone after the tutorial.
3. **Collect-coins tip says "follow the arrows" while you're in the wild** (`06`): the hunt tutorial
   ends in the wild, ~450 studs from your pedestals. Far from the pad, it now says "Tap Home, then
   walk over the glowing pad" (`12`); at home it's back to "follow the arrows" (`13`).

## For Denis (bigger, or a design call)
4. **Tutorial order**: right after the intro the player is sent to the wild for the spirit
   tutorial before ever pressing ROLL. The base loop (roll, backpack, equip, collect) then runs
   out in the wild. Option: run the roll tutorial first at home, then unlock Spirit Sight.
5. **Tip bubbles cover the roll card** (`04`) and relic cards in the Backpack (`05`). The bubble
   picks a side by its target only; it doesn't avoid the roll card.
6. **Auto Roll on: Backpack/Upgrades drop ~80 px** and their labels touch the bottom edge
   (`08`). Clicks near the bottom of those buttons miss.
7. **Big red "Sell all 14 (+5.59K)"** at the top of the Backpack for a brand-new player with 0 CE
   (`05`). Very tempting, easy to regret. Consider hiding it until the first Rebirth, or a
   confirm step.
8. **Bounties are a wall of text** (`10`), no icons. "EASY: Reach a x1.3 Hunt Streak" isn't easy in
   the first 10 minutes; "Open 3 lost offering boxes" isn't explained anywhere yet.
9. **Codex icons are tiny** (~40 px in a 130 px card; `11`): Kunai, Leaf Village Headband,
   Quincy Bangle barely read.
10. **Equip Best gives no feedback**: cards just reshuffle. A small "Equipped 5" pop with the
    pedestal icon would help.
11. **Seal-results footer** ("4 new to your Codex") sits right over the player's head (`02`).
12. **Palette**: small cyan dots float in the Haunted Forest (`03`, `07`), and the salmon-red
    neon lines on the hills read pink. Brighter pedestal rune bands look magenta (`07`).
13. **Gifts panel** has ~150 px of empty space under the grid (`09`).
14. **Rebirth unlocks within ~50 rolls** ("Rebirth unlocks in 8 rolls" at minute 6): very early to
    show a Rebirth button to someone who just started. Maybe intended; worth a look.

## Denis's calls (Dec 5) and what shipped
- 4: roll tutorial at home first, then the wild. Spirit Sight unlocks once the intro and roll tutorial are done (or at 50 rolls).
- 5: tip bubbles move to the side, and the roll reel lifts when a bubble would cover it.
- 6: Auto Roll no longer drops the Backpack/Upgrades buttons.
- 7: no change (selling already needs a double tap).
- 8: Bounties have icon tiles, difficulty pills, a one-line "how" hint and a progress bar; "x1.3 streak" moved from Easy to Medium.
- 9: Codex icons fill most of the card.
- 10: Equip Best shows an "Equipped N relics +X/s" pop above the button, or "already equipped".
- 11: the footer moved into a dark pill with the Codex icon, below the papers, next to Skip.
- 12: wisps and pedestal spirit glow are violet; zone lines deep red; the teal cap is gold; Haste potion is blue.
- 13: the Gifts panel fits its grid.
- 14: **kept for later** (Rebirth still unlocks early).
- Also: Items tab redesigned (one big card per potion), chain textures preload, Spirit Sight sits above the timer stack, the intro glade is dark past its edge.

## Tool notes (not game bugs)
- The Studio MCP resets the camera to Scriptable if a long `execute_luau` spans a camera change
  (the intro end). Looks like a stuck camera; it isn't the game.
- The test Studio must be rebuilt (`rojo build`) after code changes; the first run tonight was on
  an old build.
