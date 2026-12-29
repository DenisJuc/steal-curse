# Store page

Everything for the experience's page in the Creator Hub (Experience → Configure → Basic Info, and
Places → Thumbnails). Nothing here is uploaded by Claude; Denis pastes and uploads.

## Name

The docs say **Seal a Curse**; the hub crystal in game still reads `Config.GameName =
"Supernatural Relic Collector"`. Pick one and Claude will make the game match it.

## Description (paste as is, about 900 characters)

```
Draw cursed relics from the omikuji box, seal them on your pedestals and grow your shrine!

🎴 ROLL for 100+ cursed relics across 9 rarities, from Common to Cosmic (up to 1 in 348 billion!)
🏯 SEAL them on pedestals to earn Cursed Energy, even while you're away
👁 HUNT spirits in the Haunted Forest, the Abandoned Village and the Ancient Ruins with Spirit Sight
✨ Find Huge and Titanic relics and rare mutations
📖 Complete the Codex, climb the seal ladder from Paper Charm to Eternal Seal
🔁 REBIRTH for permanent luck and income
🌙 Server events: Blood Moon, Spirit Storm and Star Fall

Play with friends for a luck bonus! Codes in Settings.

Like and favorite to hear about the next update!
```

## Settings

- Genre: Simulator (or RPG). Server size: **8**. Devices: computer, phone, tablet (console after a
  controller pass).
- Maturity questionnaire: mild fantasy only (no blood, no realistic violence), expected
  "Minimal". Denis fills it in; Claude can't.

## Icon (512 × 512)

`store/game_icon.png`: a torii gate before a full moon with two talismans, no text (tools/brand_art.py; replaced the Fox Mask render, which had see-through eye holes and an anime-IP risk).

## Thumbnails (1920 × 1080)

`store/thumbnails/`:
1. `01_reveal.png`: a Cosmic find.
2. `02_shrine_street.png`: the street and pagoda at night.
3. `03_hunt.png`: a spirit hunt in the wild.

## Pass, product and badge icons (512 × 512)

`store/icons/passes`, `store/icons/products`, `store/icons/badges`, one PNG per Config key (see
`docs/STORE_SETUP_GUIDE.md`). Rebuild them with `python tools/store_icons.py`.
