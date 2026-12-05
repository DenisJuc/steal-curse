# GPT 6.2 review, Dec 5 (blind: it did not see Claude's)

## 1. Looks AI / generic

- **Every menu wears the same costume.** `backpack_full.jpg`, `codex.jpg`, `bounties.jpg`, and `gifts.jpg` repeat the purple gradient, gold corner brackets, floating icon medallion, and outlined boxes inside outlined boxes. The outer frame gets more visual attention than the thing you came to do. In Bounties, the difficulty pill, progress bar, reward, and Reroll button all fight for attention inside each row.
- **The font makes everything sound equally urgent.** In `backpack_full.jpg` and `codex.jpg`, the same chunky rounded weight handles titles, tabs, item names, odds, and counters. Long names shrink to fit while the chrome stays huge. In `home_street.jpg`, the tiny roll popup makes the relic you just earned feel like a status notification.
- **The layouts expose their templates.** `backpack_early.jpg` gives an unselected relic a full-height blank inspector. `items.jpg` stretches three short potion descriptions into tall columns, complete with “Not active” bars. `items_active.jpg` shrinks those cards and leaves a blank lower third, while “Sell all” still appears on the potions tab. The panel feels assembled from slots with fixed jobs.
- **The assets speak different visual languages.** `items.jpg` has thick black cartoon outlines on cyan-highlighted bottles. `backpack_full.jpg` puts softly lit 3D relics beside emoji-like lock and star icons, with hot pink cards in the preview. `wild_sight.jpg` adds pink flowers beside icy spirit effects. These treatments compete with the muted shrine world and break the stated palette.
- **The world too often reads as black space with bright overlays.** In `intro_glade.jpg`, the space beyond the glade can stay dark. The problem is inside the glade, where the blown-out avatar and mushrooms overpower the path and its destination. In `hunt_unlock_arrows.jpg`, the giant yellow chevrons read like debug markers over a beautifully textured courtyard. In `wild_entry.jpg`, the gate silhouette is strong, but the ground around it barely reads.
- **The tutorial narrates controls that are already visible.** `tutorial_roll.jpg` points to ROLL and tells you to tap ROLL. `backpack_early.jpg` describes Equip Best in a box nearly twice as wide as the button. `wild_entry.jpg` packs a callback, a keyboard instruction, and a navigation instruction into one tip beside the Pulse button.

## 2. Looks right

- Keep the **home courtyard**. The rope, lanterns, warm paving, hovering relics, and collection circles in `home_street.jpg` and `tutorial_roll.jpg` make the income loop tangible. The floating CE totals tell you where to walk.
- Keep the **paper reveal** in `seal_results.jpg`. Cream stock, dark ink, and rarity stamps give the reward a visual identity. Even mid-reveal, it feels like something being opened. The red roll ticket already belongs to that same world.
- Keep the **hunt’s spatial cues**. The gate in `wild_entry.jpg` makes a good threshold, and the distant spirit beams and local binding circle in `wild_sight.jpg` distinguish where to search from where to act.

## 3. Top 8 improvements by impact per effort

1. **Strip nested chrome.** Keep one 1 px warm border on each modal. Remove the floating header medallion and gold corners, use tonal fills for ordinary rows, and reserve a bright outline for the selected card or claimable gift.
2. **Fix the mobile reading hierarchy.** At the smallest supported layout, aim for 20 px titles, 15–16 px item names and actions, and 13–14 px metadata. Use medium weight for odds and counters. Let names wrap to two lines and reduce grid columns before shrinking type. Give touch controls at least 44 px hit areas.
3. **Make empty states compact.** Hide the Backpack inspector until selection and give that width to the grid. Use one potion card height across states, show a countdown only when active, and place Sell All on Relics.
4. **Cut tutorials to the next action.** Highlight the control and use “Draw a relic,” “Equip Best,” or “Pulse to find a spirit.” Show the keyboard hint on keyboard input. For travel, highlight Wild directly. In the forest, show three low-bloom chevrons ahead after Pulse.
5. **Enforce the palette in existing assets.** Recolor the pink cards and flowers to muted plum, replace cyan potion highlights with warm ivory, and keep surface saturation below 60%. Use `#BE96F0` for spirit effects and gold for rewards and collection.
6. **Light the path players need.** Lower the avatar and mushroom bloom in the glade. Place soft light on the first few stepping stones and the destination. Give the forest gate a small warm pool of light so its base and the route through it read together.
7. **Normalize icon rendering.** Use one camera angle, key light, and apparent object size for relic thumbnails. Match utility icons to one silhouette and outline treatment.
8. **Carry the paper reveal into regular rolls.** Unfold one compact paper card above ROLL with the relic silhouette, name, and rarity stamp. Reuse that stamp in the Backpack and Codex.

## 4. The single art-direction decision

Make **printed shrine talismans** the visual language of the game. The red roll ticket and the cream seal-results papers already give it a recognizable shape, material, and reveal. Use that paper silhouette for relic draws, the same ink stamp for rarity wherever it appears, and dark lacquer for the menus that hold them. Keep gold tied to rewards and violet tied to spirit activity. The player should recognize a Relic Collector reward from its silhouette before reading a word.
