# Autorun brief: Dec 4 evening (Denis away ~3 h)

Read this whole file at the start of every wake-up, then carry on from the progress log at the
bottom. Work through the queue top to bottom. Each item: fix it, check it in the test Studio
(screenshot), run `lune run tests/run.luau` (326+ pass) and `selene src` (baseline 2 errors /
17 warnings), then commit locally. Commit message from a file, ending with
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Then add a line to the progress log.

## Hard rules (unchanged, no exceptions)
- Never publish the game. Never print ROBLOX_API_KEY.
- Never touch Denis's own Studio (RelicCollector.rbxl, id 47c05126-29ca-4bfe-befb-d385c53d1037).
  Only use the test Studio: `.studio-lock` → `rojo build -o work/street/ShrineStreet.rbxl` → launch
  `$env:LOCALAPPDATA\Roblox\Versions\version-63eb6055af4e4688\RobloxStudioBeta.exe` with that file.
  Close it and delete `.studio-lock` when you stop.
- Tripo: Denis allowed up to **500 credits total** for this run, spent however I judge best
  (new decorations, textures, remakes). Tripo is open in his Chrome (Claude in Chrome). Keep a
  running credit tally in the progress log and stop at 500. Model rules still apply
  (Roblox cartoon look, relics must look like the anime item). Image uploads are free.
- Push only if Denis said so in chat before leaving (see "Denis's answers" below). Never stash,
  reset or switch branches. Commit only files you changed.
- Palette: glows pale violet #BE96F0 or gold/amber; surfaces under 60% saturation; no cyan,
  teal, magenta or pink (docs/ART_STYLE.md).
- Denis hates text-only UI: prefer icons, cards and motion over more words.
- Item 5 (floating seals on Showcases) is Denis's decision: research and mock only, don't ship it.

## Queue
1. **Pulse icon** is a satellite dish (off theme). Make a theme-fitting icon (e.g. a ripple
   ring around a paper talisman), upload it, and use it in IntroController and HuntHUD.
2. **Spirit tutorial re-teaches Pulse and Bind** right after the intro taught them
   (ISSUES.md 10). Shorten it to what's new in the wild (spirit types, signals, streak).
3. **Spirit tutorial step 7/7 never shows** (ISSUES.md 14). Find out why and fix it.
4. **Fast-travel tip shows after you've already travelled** (ISSUES.md 11). Skip a tip when its
   action is already done.
5. **Bind feel**: 1.8 s gold chains in the intro vs 6 s grey-washed bar in the wild
   (ISSUES.md 13). Make the wild bind use the same chain look and gold fill. Keep the timings
   in Config, and write down the numbers you'd suggest.
6. **3.5 s cooldown on the very first rolls** (ISSUES.md 16). Check Config.Roll and the
   upgrades. If the first ~10 rolls feel slow, propose a shorter start (Config only) in the log.
   Don't change balance curves without Denis.
7. **World labels clipping** under the travel bar and off the top edge (release review S8).
8. **Item 5 research (no shipping)**: look at the floating seals on every Showcase
   (`/allshowcases`). Make 2-3 alternative looks as screenshots in
   `research_shots/autorun_dec4/showcase_seals/`, with a short note on each.
9. **Fresh-player playtest, minutes 5-25**: `/wipedata`, skip the intro, then play: rolls,
   pedestals, upgrades, a few hunts, the Codex, Gifts, Bounties, Shrines. Log every rough spot
   with a screenshot in `research_shots/autorun_dec4/ISSUES.md` (numbered, plain words). Fix the
   small ones (under ~30 min each). Leave the big ones listed for Denis.
10. **Console cleanliness on join** (release review M3): any errors or warnings from our own
    scripts. Fix them.
11. **Badges wiring (S2)**: add a BadgeService module with 10 badges (first seal, first
    Legendary/Mythic/Cosmic, Codex 25/50/100, first Rebirth, first hunt streak x2, first
    Showcase). Ids stay empty in Config; it does nothing until Denis fills them. Add tests.
12. **Tripo (≤500 credits)**: pick the highest-value models, e.g. the Fox Mask and the other
    "later" relics (S4), base pad / ring decor (S6), wild ground decor (S5). Test one first and
    judge it in Studio before spending on more.
13. If there's time left, take the next Should-fix from docs/RELEASE_REVIEW_DEC3.md that needs
    neither Denis nor Tripo (S6 base pads look, S10 name fallback switch check). Ask first
    before anything big.

## When stopping (credits run out or queue done)
- Close the test Studio, delete `.studio-lock`, make sure everything is committed.
- Write `research_shots/autorun_dec4/SUMMARY.md`: what was done (commit ids and screenshots),
  what was found but not fixed, and decisions waiting for Denis. Keep it short.

## Denis's answers (filled in before he left)
- Push at the end: YES, `git push origin HEAD:claude/project-thread-bpsr32`, once, when stopping.
- Tripo: up to 500 credits, my choice what to make (1.6k left before the run).

## Progress log
- (start) Brief updated with Denis's answers. Credits used: 0/500.
- f02e13a: items 1-5 done (Pulse icon, 5-step spirit tutorial, 7/7 fix, travel tip merged, gold wild bind). Checked in Studio (research_shots/autorun_dec4/01-05).
- Item 6 (first-roll cooldown): it's Config.Scan.BaseIntervalSeconds = 4 s, the core pacing. Not changed. Suggestion for Denis: a 2 s interval for the first ~15 rolls (onboarding boost), then 4 s.
- Item 7 (label clipping): already done on Dec 4 (674b57a, LabelEdges). Skipped.
- Wild bind timing: intro 1.8 s vs wild 6 s (Config.Bind.HoldSeconds). Not changed; suggestion: 4 s for the first 3 captures, 6 s after.
- Still seen: at the intro bind spot the fox sits behind the player's head (ISSUES 7). Note for later.
- bcaa63f: HuntRolls kept visible in the hunt tutorial (stuck "Sealed!" header, papers never shown). Item 8 done: 4 looks in research_shots/autorun_dec4/showcase_seals (pick: C, intro-style slips). Credits used: 0/500.
- 6aba596: item 9 (fresh-player playtest) done. Fixed: signal line stuck after the hunt tutorial, "Tap Home" collect tip in the wild (and bcaa63f's papers fix checked on a rebuilt place). 11 open points for Denis in research_shots/autorun_dec4/ISSUES.md. Note: rebuild the test Studio after code changes (first run was on an old build). Test Studio now 87e728d2-b383-4c8b-9800-9d9c77fd1ae3. Credits used: 0/500.
- Next: item 10 (console on join), 11 (badges), 12 (Tripo).
- Item 10 (console on join): clean for our scripts (only Roblox CoreScripts TopBar errors and the old 203785492 audio id, both Roblox-side). No change.
- Item 11 done: badges module + service + 6 tests. Denis: create 10 badges in the Creator Dashboard and paste ids into Config.Badges. Credits used: 0/500.
- Item 12 (Tripo) started. Concepts in work/models/concepts_dec4 (prompts.json), franchise names removed from the prompts, but the results still copy the anime props (the fruit's swirl, the hammer's tomoe drum), so they are NOT original designs. Test model QuinsyBangle (star-charm chain bracelet, H3.0): looked fine in Studio. Credits used: 40/500.
- SonaSonaFruit generating (H3.0). Credits used: 80/500 (Tripo balance 1,540).
- All 5 remakes generated and looked at in Studio. Credits used: 200/500 (balance 1,420). Not committed and not in the game: parked in work/models/tripo/remakes_dec4 (gitignored, with Studio shots); the committed old models are unchanged. The fruit and hammer copy recognisable franchise designs; Denis decides whether these ship. No more relic models made to match specific anime items. Old models in work/models/tripo/rejected_dec4. Remaining credits: original decor only (S5: spider lily, path stones).
- Spider lily (original flower, S5): Tripo H3.0, 600 tris, palette-fit; assets/MapProps/SpiderLily.rbxmx. WildDressing lily patches use it per stem (old stem-and-ball parts stay as the fallback). Checked in Studio (research_shots/autorun_dec4/models/spider_lily_patch.jpg). Credits used: 240/500 (balance 1,380). Stopped spending there.
