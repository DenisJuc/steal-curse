# Economy step 5 (Dec 7 2026): Studio test of the whole loop

Test place `work/street/ShrineStreet.rbxl` (rojo build of 8be097c), one player, ProfileStore mock.
Driven through the real client remotes, debug chat commands and the menus.

## Checked and working

| Check | Result |
|---|---|
| Pedestal 4 at R0 | bought for 5K |
| Pedestal 5 at R0 | refused: "Pedestal 5 unlocks at Rebirth 1." |
| Level cap at R0 | Max buy stops at 30; next buy refused: "Level 30 is the cap for now. Rebirth to raise it." |
| Slot price growth | level 1->2 costs 60 / 90 / 135 / 203 / 304 on slots 1-5 (x1.5 a slot) |
| Rebirth 1 | costs 500K; the next costs 170M; CE resets, everything else kept |
| After R1 | pedestal 5 buys, pedestal 6 refused ("unlocks at Rebirth 3"), level cap 36 |
| Core Luck | capped at 18 before R1 and at 25 after R1 |
| Skill tree | Core Luck 25/25 shows "Rebirth 2 unlocks up to rank 28" |
| Rebirth panel | "Luck rank 25 -> 28" and "Pedestal Lv 36 -> 42" chips; income x1.25 -> x1.5 |
| Pedestals panel | capped slot shows Lv 36/36 and the "REBIRTH +6 LV" pill; slot 6 shows "Unlocks at Rebirth 3", no buy button |
| Friends | 3 friends: luck x1.03, HUD chip "Friends +3%"; with Kindred 4: +15% (x1.1165 more) |
| Rewards | gifts paid 2.5 / 5 CE-minutes of the 5-minute average (about 7.5K/s) right after income jumped to 152K/s, not the spike |

## Found and fixed (not re-checked in Studio)

1. The world sign over the next pedestal said "Buy it in the Pedestals menu" even when that slot
   still needs a Rebirth. It now says "Unlocks at Rebirth N" (`PedestalVisuals`, snapshot field
   `Gated`).
2. Buying a skill rank held back by a Rebirth gate after R1 said "Core Luck is already maxed." It
   now says "Core Luck caps at rank 25 for now. Rebirth 2 raises it." (`SkillService`; also covers
   the Huge/Titanic attunement gates).

## Not checked

- The hunt's x1.25 undiscovered weighting live (covered by `softcap_rarity_spec`).
- Simulated mouse clicks did not open the Pedestals menu (the button works when triggered through
  keyboard selection, and the Rebirth and Upgrades buttons open by mouse). Probably the test tool;
  worth one real click in Denis's next playtest.
- Mobile layout of the new chips and pill.

Next: step 6, launch (new data store / save wipe, paid passes still apply, fresh players at R0).
