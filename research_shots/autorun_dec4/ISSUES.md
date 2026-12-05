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

## Tool notes (not game bugs)
- The Studio MCP resets the camera to Scriptable if a long `execute_luau` spans a camera change
  (the intro end). Looks like a stuck camera; it isn't the game.
- The test Studio must be rebuilt (`rojo build`) after code changes; the first run tonight was on
  an old build.
