# Honest review, Dec 5 (Claude), written before reading GPT's

Shots: this folder. Dev-only RECORDING box and SFX button ignored.

## Why it reads "AI-made"
1. **One panel style for everything.** HUD buttons, tip bubbles, menus, timers, travel bar, roll-result card:
   all dark purple rounded box + thin gold line + gold corner diamonds. Nothing has more weight than
   anything else, so the eye has nowhere to go. Hit Roblox sims use 2-3 button styles: chunky,
   brightly filled, thick dark outline, a bevel or drop shadow, and big text with a stroke.
2. **Relic art fights the UI.** Menu icons are flat bright cartoons (backpack, chest, scroll, potions), and
   they look good. The relic thumbnails are dark, low-contrast 3D renders on near-black tiles (Akatsuki
   Ring black on black, Boar Mask grey, Kunai, Leaf Headband), so the Backpack and Codex grids look
   muddy. Two art styles side by side is a classic "generated" tell. Hisoka's Cards is hot pink (breaks the palette).
3. **Label soup in the world.** At home: "Empty pedestal", "Fox Mask 7/s Lv 1", "Pedestal 4 2.5K Unlock it
   at the Seal Shrine", floating "113" coin piles, a cut-off "Ancient K…", plus an italic serif
   "RAREST FIND" sign. 4 text styles floating at once, overlapping the scene.
4. **Neon everywhere.** Bright violet lane strips on every path edge, plus neon yellow magic-circle
   decals that look like flat stickers, plus neon red zone lines in the wild. When every edge glows, nothing is special.
5. **Text that sounds like a system log.** "Haunted Forest: signals 5/5 | full", "Common | 1 in 14.5",
   decimals on common odds, pipes and middots. Tutorial copy "Like in the forest: press Q…" said while
   standing in the Haunted Forest. Long relic names shrink to ~8 px (TextScaled), so every card has a different font size.
6. **Empty ground in the wild.** Flat noisy terrain with a few props; the lilies help, but large dark areas look unfinished. The heavy purple screen vignette in Spirit Sight makes it muddier.
7. **HUD crowding.** Left column (Pedestals, Codex, Rebirth with "25/100" and red "25" badges), right
   column (Shop, Gifts, Bounties with red dots), top travel bar, top-center progress, bottom roll row,
   bottom-right Spirit Sight plus timers. Red dots on 3-4 buttons at once means none of them matter.
8. **Seal papers** show empty cream rectangles while they reveal, and a rarity "COMMON" stamp hangs half off the first paper.

## What already works
- The red omikuji ROLL card: distinct, on theme, the best thing on screen.
- Home base mood: warm lanterns against violet night, torii, pagoda. Spider lilies in the wild.
- The flat cartoon icon set (Shop, Gifts, Bounties, Backpack, potions).
- New Items, Gifts and Bounties layouts: clear hierarchy, icon first.

## What to do next (impact / effort)
1. Relic thumbnails: brighter key light and a rarity-tinted radial glow behind each relic (Codex/Backpack/seal papers). Rarity color on the tile background, not just the name.
2. Two button styles: primary actions (Roll, Equip Best, Claim, Use) chunky with a bright fill, a 3 px dark outline and a 4 px bottom shadow. Everything else stays dark. Drop the corner diamonds from small elements.
3. Cut world labels: show a pedestal's name/rate only when near it or looking at it; remove "Empty pedestal" text (use a ghost outline); one billboard font.
4. Tone the neon down: lane strips 50% thinner and dimmer, magic circles to a subtle engraved gold, keep glow only for interactive things.
5. Plain-language strings: "5 spirits nearby" instead of "signals 5/5 | full"; round odds (1 in 15); fix "Like in the forest".
6. Fixed text sizes per card (no TextScaled); 2-line wrap for long names.
7. One red dot at a time (the most important claimable), other badges as a soft gold glow.
8. Wild dressing: grass/rock clusters, fog cards at the edges, lighter vignette.

## The one decision
Make the *relic* the star: every screen should show relics big, bright and rarity-lit, with the UI
around them going quiet (dark, flat, fewer strokes). Right now the chrome is loud and the relics are dim; flip that.
