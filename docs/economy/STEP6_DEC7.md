# Economy step 6 (Dec 7 2026): launch prep

The code side of the launch is done. Publishing is Denis's step; nothing here was published.

## What changed

- **Save wipe**: `Config.Save.StoreName` is now `PlayerData_v3`. Everyone, testers included, starts
  fresh at Rebirth 0 with 0 CE. The old `PlayerData_v2` store is left untouched (not deleted).
- **Leaderboards wiped with it**: the hub boards read `Leaderboard_Seals_v2` / `Leaderboard_Rarest_v2`
  (`Config.Save.LeaderboardVersion = 2`), so testers' old scores don't sit on top.
- **Tester notes off**: `Config.Feedback.Enabled = false` hides the Notes pill, and the server no
  longer binds the notes remote or opens the TesterFeedback store, so nothing can write notes.
  Notes already collected stay in `TesterFeedback_v1`.
- **Thank-you code** for the early testers: `EARLYSPIRIT` gives 3 Luck, 2 Haste and 2 Fortune potions,
  once per player. Like every code it works for anyone who knows it.

## What carries over a wipe

| | After the wipe |
|---|---|
| Game passes (Auto-equip, x2 Luck, Faster Seal, +50% Income) | kept: checked with Roblox on every join |
| Unused potions bought with Robux | lost (testers were asked not to buy) |
| Server Luck / zone event products | nothing to lose: they act at once |
| Badges | kept by Roblox; awarding one again is a no-op |
| Group reward (3 Luck Potions) | given again once, to everyone in the group |

## Denis's launch checklist

1. Publish from Studio (rojo build of this branch).
2. Join live once: CE 0, Rebirth 0, no Notes pill, the hub boards empty, owned passes still on.
3. Redeem `EARLYSPIRIT` in Settings and check the three potion stacks.
4. Send the code to the testers with a note that their saves were reset for the new economy.
5. Watch the first day in Creator Hub Analytics: first Rebirth near 15-20 min, Rebirth 5 near 3 h.

Not checked in Studio: the code redemption and the hidden Notes pill (both are config read by code
that already worked in the Dec 5 playtest).
