# Store page (Dec 13 launch prep)

Where things go: Creator Dashboard (create.roblox.com/dashboard/creations) > Seal a Curse.

## 1. Content questionnaire (Audience > Content questionnaire)

- **Genre:** Simulation. Subgenre, if asked: Incremental Simulator. Genres can only change every 3 months.
- **Description:** the public store description below (section 2). A rater-style text was
  rejected by the filter.
- Answers: violence = fantasy only (chains, no blood, nobody dies); fear = mild (spooky
  setting, the rare False Watcher close-up); paid random items / gambling = no (rolls are free,
  potions and passes only make free rolls luckier); in-app purchases = yes; chat = yes; blood,
  gore, language, drugs/alcohol, romance, crude humor = no.

## 2. Store description (Places > Seal a Curse > Basic info, max 1000 characters)

The first two lines are all the preview shows: they carry the hook. No franchise names (the
relics' own names stay in the game).

```
🔮 ROLL CURSED RELICS • SEAL SPIRITS • BUILD YOUR SHRINE 🔮
100 cursed relics, from common charms to ultra-rare Cosmic treasures. Every roll could be the one!

⛩️ Put your best relics on pedestals and earn Cursed Energy, even while you're away
👁️ Turn on Spirit Sight and hunt cursed spirits in the Haunted Forest, Abandoned Village and Ancient Ruins
⛓️ Seal spirits for bonus rolls and cleanse Cursed Shrines for luck
✨ Find HUGE relics and glowing rare variants
🔁 Rebirth for permanent luck, spirit companions and titles
📖 Fill your Codex for milestone rewards
🎁 Free gifts while you play + a 7-day login calendar

🆕 UPDATE: LAUNCH!
🎟️ CODES (in Settings): LAUNCH • SEALED
👥 Join the group for 3 free Luck Potions!
👍 Like + ⭐ Favorite for updates!
```

Code rewards (Config.Codes, Dec 13): LAUNCH = Epic+ Fortune Slip + "Day One" title + Hanabi
lantern + a Luck Potion; SEALED = Rare+ Fortune Slip + a Mystery gift. Retire LAUNCH after launch
week by adding `Retired = true` to it in Config.Codes (never delete it: earned titles would vanish from the Wardrobe). The title and lantern then become day-one only.

## Promotional text (Places > Seal a Curse > Basic info, the short field shown above the page)

```
🎆 LAUNCH WEEK! Code LAUNCH = free Epic+ roll, the "Day One" title + a launch-only lantern!
```

Change the UPDATE line and the codes every patch. The questionnaire's Description box is this
same public description: the first, rater-style text (listing "no blood, no drugs...") was
rejected by Roblox's text filter on Dec 13, so this text goes in both.

Real odds at base luck (`/photo odds`, Dec 13): rarest is Yoriichi's Nichirin Blade (Cosmic),
1 in 348,464,133,110; the four Cosmics run 1 in 58B to 348B, Celestials 1 in 1.3B to 9.3B.

## 3. Icon and thumbnails

Style from Denis's references (Anime Dice, Tap Simulator, +1 Jutsu, Grow Wings): one big hero,
a huge rainbow or gold "1 in N" number with a thick outline, speed lines or a sunburst, high
saturation. Plan:

- Shots: `/photo` in Studio (all UI, chat and name tags hidden; Shift+P flies the camera;
  Ctrl+Shift+G hides Roblox's top bar; leave Freecam, then F7 leaves photo mode), with the scene set up by the existing commands: `/relicfx <ids>` (relics on stands
  wearing their aura), `/rolldemo cosmic`, `/hunt forest` plus Spirit Sight. Full-screen
  screenshots (Win+Shift+S on the maximised viewport) at 1920x1080 or more.
- Claude composites: speed lines or sunburst, outlined rainbow/gold numbers and short words.
  - Icon 512x512: one Cosmic relic glowing on its pedestal + "1 in ???".
  - Thumbnail 1: hero relic with aura + "1 in <rarest>" (the Anime Dice layout).
  - Thumbnail 2: the player binding a spirit with chains in Spirit Sight + "+6 ROLLS!".
  - Thumbnail 3: a shrine full of glowing relics + "BUILD YOUR SHRINE".
  - Thumbnail 4: the rebirth ceremony + "REBIRTH = MORE LUCK".
- Illustrated key art instead: one test first for Denis to approve before any credit batch.
