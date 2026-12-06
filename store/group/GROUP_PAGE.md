# Community page: Cursed Shrine Studios

Files (rebuild with `python tools/brand_art.py`):
- `emblem.png`: 512 x 512, the Emblem field.
- `cover.png`: 1440 x 456, the Cover Photo field (one of the two sizes Roblox accepts).

## Description (plain version: the first one, with emojis, numbers and words like "free" and
## "scams", came out as ### in Roblox's filter)

```
Welcome to Cursed Shrine Studios!
We make spooky, cozy Roblox games about spirits, shrines and cursed relics.

NOW PLAYING: Seal a Curse
Roll for cursed relics, seal them on your shrine and hunt spirits in the wild. Can you find a Cosmic relic?

MEMBER REWARD
Join this community to get bonus Luck Potions in Seal a Curse. Rejoin the game, or press Claim in Settings.

Members hear first about updates, new relics and events.

Have fun, be kind, and good luck with your rolls!
```

If a line still turns into ###, paste the description one paragraph at a time to find it and
reword or drop that line.

## After creating it

Send Claude the community id (the number in its URL). It goes in `Config.Group.GroupId`, which
turns the member reward on (3 Luck Potions, once per player, checked on join and by the Claim
button in Settings).
