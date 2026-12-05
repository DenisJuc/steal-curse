# Toast audit (Dec 5)

Denis: "all the toasts that are left in the game are bad and ugly and should eventually all be either replaced or removed."

A toast here means a line of text in a dark card above the bottom bar (`src/client/UI/Toasts.luau`). Two kinds of code send them:
- the server, through the `Notify` remote;
- the client, through `Toasts.Show`.

Two kinds of Notify message already skip the toast:
- `Milestone` becomes a Banner;
- `EquipBest` becomes the pop over the Backpack button.

That leaves **about 50 call sites**. Each one is listed below with what it should become.

## Where each one should go

Every toast fits one of four places:

| Destination | What it is | Use for |
|---|---|---|
| **REMOVE** | Nothing. The game already shows it another way. | Repeats and nags |
| **INLINE** | Feedback on the thing that was pressed: the button shakes, the price flashes red, a lock icon appears, a short line shows inside the panel or the world prompt | "You can't do that" errors |
| **POP** | An existing reward channel with icons: `RewardPop` (icons fly to the Backpack) or `Banner` (title + icon), plus a sound | Unlocks, titles, rewards |
| **STATE** | A lasting badge on the HUD button it concerns, which stays until the cause is fixed | Ongoing conditions (inventory full) |

Once everything has moved, `Toasts.luau` can be deleted. The `Notify` remote stays only as a debug and fallback channel.

## Every toast

### Pedestals and shrine (`PedestalService`, all "Error" kind via `fail()`)
| Message | Trigger | → | Replacement |
|---|---|---|---|
| "All pedestal slots are already unlocked." | Unlock with nothing left | REMOVE | The button doesn't exist in that state. Server guard only. |
| "Pedestal N costs X CE." | Unlock while too poor | INLINE | Shake the unlock card and flash its price red. It's already shown as unaffordable. |
| "This pedestal is already at max level." | Upgrade at 50 | REMOVE | The card already shows MAX. Server guard only. |
| "Next level costs X CE." | Upgrade while too poor | INLINE | Shake the Upgrade button and flash the cost red. It fires on every spam click past your balance. |
| "You have no spare copy of that relic." | Place from Backpack | INLINE | Grey out the relic's Place button with a count of 0. |
| "Every copy of that relic is already on a pedestal." | Same | INLINE | Same. |
| "Your unlocked pedestals already hold better relics. Use Choose…" | Place when all are better | INLINE | Make the pedestal picker open straight away instead of explaining. |
| "Nothing to place. Float a relic from your Backpack first." | Hold E on an empty pedestal with nothing floating | INLINE | The world prompt on the pedestal reads "Pick a relic" and opens the Backpack. |
| "Auto-equip is part of the Auto-equip game pass…" | Toggle without the pass | INLINE | Put a pass lock icon on the toggle. Tapping it opens the pass prompt. |
| "Took <relic>. Hold E on an empty pedestal to place it." | Taking a relic off | REMOVE | The floating relic over your head already says it. Add a prompt label on empty pedestals ("Place <relic>"). |
| "Your best relics are already equipped." | Equip Best with no change | INLINE | The Equip Best pop says "Already best" (same pop as a real equip). |
| "Equipped N relics: +X CE" (menu closed) | Equip Best from the HUD | POP | A small CE pop over the HUD income number. |

### Rolling, scanning, buffs
| Message | Trigger | → | Replacement |
|---|---|---|---|
| "[INVENTORY FULL] Scanning paused…" (`ScanService`, `DebugCommands`) | Backpack full | STATE | A red "FULL" badge on the Backpack button and the roll button greyed with a backpack icon, until there's room. This is the one toast that *must* be impossible to miss, and a toast is easy to miss. |
| "<potion> wore off." (`ItemService`) | Potion timer ends | REMOVE | `BuffTimers` already shows the timer. Add a short shrink-and-fade on the icon. |
| "Lightning Luck faded." (`LightningAura`) | Lightning buff ends | REMOVE | The aura visibly goes away and BuffTimers loses the icon. |
| "Codex: N more relics → <reward>" (`CodexService`) | Close to a Codex milestone, after a roll | REMOVE (or STATE) | It nags during rolling. If kept, show it as a progress ring on the Codex HUD button. |
| "<Frequency> is locked / ready…" (`SettingsService`) | Picking a locked frequency | INLINE | A lock icon and goal text on that option in Settings. A "ready" option gets a glow and a claim button. |

### Wild, hunts, zones
| Message | Trigger | → | Replacement |
|---|---|---|---|
| "<Area> <band> needs xN LUCK (you: xM)" (`ZoneGateView`, twice) | Walking into a locked gate | INLINE (world) | A billboard on the gate with a luck icon, "x50" and your "x12" in red. It is already a physical gate, so say it on the gate. |
| "Finish or cancel the cleansing/bind before traveling." + other travel reasons (`TravelService`) | Travel while busy | INLINE | The travel button shakes and its icon shows the blocker (seal or bind icon). |
| "Travel ready in Ns" (`TravelBar`) | Pressing a cooling travel button | INLINE | A radial cooldown sweep on the button itself. |
| "Cleanse a Cursed Shrine in the wild to travel to it." (`TravelBar`) | Travel with no shrine cleansed | INLINE | A locked travel button with a shrine icon and tooltip. |
| "<Area> is purified! New title: X" (`CurseService`) + client copy (`CursedShrines` :324) | Cleansing a shrine | POP | A "SHRINE CLEANSED" Banner already plays, so this is a **duplicate**. Fold the title into the Banner's subline and delete both toasts. |
| "The cleansing failed." / reason text (`CursedShrines` :342) | Releasing or failing the hold | INLINE (world) | The ring around the shrine flashes red and the hold prompt shows the reason. |
| "The False Watcher fed on your Hunt Streak (−xN)" / "…leaves nothing behind" (`WildFinds`) | Hitting the fake | INLINE | The scare itself plus the Hunt Streak meter visibly draining (red tick-down on the HuntHUD). |
| "Your pulse scared the Lost One away." (`WildFinds`) | Pulsing near the Lost One | REMOVE | Its vanish is already the feedback. |
| "<tier>: <text>" gift fallback (`WildFinds` :347) | Old-server fallback only | REMOVE | RewardPop already handles it. |
| "<Area> mastery N!" / "New title…" / "<Area> perk: …" (`MasteryService`) | Mastery level up | POP | One Banner "MASTERY N" with the area icon and the perk or title as the subline. Today it can be **3 toasts in a row**. |

### Cosmetics, panels, codes
| Message | Trigger | → | Replacement |
|---|---|---|---|
| "New lantern colour: X – pick it at the Spirit Wardrobe" (`LanternService`) | Lantern unlock | POP | RewardPop with a lantern icon flying to the Wardrobe/menu button, plus a "NEW" dot. |
| "Showcase unlocked: X! Open Shrine > Showcases." (`ShowcaseService`) | Showcase unlock | POP | Banner with the showcase thumbnail and a "NEW" dot on the Shrine button. |
| Bounty errors (`BountyPanel`) | Reroll or claim failed | INLINE | A short red line at the bottom of the board. |
| Gift claim message (`GiftPanel`) | Claiming a gift | INLINE / POP | Success already plays RewardPop. Errors go inline in the panel. |
| Code redeem result (`SettingsPanel`) | Typing a code | INLINE | A line under the code box (green ✓ / red ✗). Toast-only today. |
| Skill buy result (`SkillListPanel`, `SkillTreePanel`) | Buying a skill fails | INLINE | Shake the node and flash its cost red. |
| "<menu>: Unlocks at 50 rolls (you: 12)" (`HudUnlocks.Explain`) | Tapping a locked HUD button | INLINE | A tooltip bubble anchored to that button, with a lock icon and a progress bar. |
| "Anti-AFK server hop failed…" (`AfkService`) | Rare | KEEP as Banner | Rare system message. |

### Collection / Fusion (`CollectionService`): gated off today (`BalanceTrials.collectionEnabled`)
"Seeker Attune…", "Choose Resonance…", "Binder Free Signal nearby", "Daily Collector Attune ticket", "<goal> unlocked", "Fused!…".
- **POP or REMOVE** when Collection ships.
- No work while it's gated.

### Debug only
- `DebugCommands` (Debug kind) and the `[Studio]` AFK line: **KEEP**. They are Studio/admin only.

## Counts and order

| → | Call sites |
|---|---|
| REMOVE | 10 |
| INLINE | 24 |
| POP | 9 |
| STATE | 2 |
| Keep (debug / rare) | 4 |
| Gated (Collection) | 6 |

Suggested order, by how often a player sees each one:
1. **The pedestal and Upgrade cost errors** (button shake + red cost). Denis hits these while spam-upgrading.
2. **Inventory full** as a lasting badge.
3. **The duplicates.** Fold Shrine purified into its Banner, Mastery's 3 toasts into one Banner, and delete "wore off", "Lightning faded", "Took…", the Codex nag and "Lost One".
4. **The world ones.** Zone gate billboard, cleanse ring flash, travel button cooldown sweep.
5. **The panel errors.** Codes, skills, bounties, HUD locks.
6. Delete `Toasts.luau` and route any leftover `Notify` to a debug-only print.

One shared helper does most of the INLINE work: `Motion.deny(button, costLabel?)` shakes the button, flashes the cost red and plays the Cancel sound.
- Motion already has `shake`, and `Motion.onDisabledPress` already fires when a disabled button is pressed.
- So most "Error" toasts become one line at the button that caused them.
