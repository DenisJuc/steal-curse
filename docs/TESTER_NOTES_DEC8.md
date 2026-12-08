# Tester notes check (Dec 8)

Denis's 34 in-game notes from the Dec 5 playtest (`work/feedback/FEEDBACK.md`), plus the Dec 6
chat notes, checked one by one against the code on Dec 8.

## Fixed

| Note | Where |
|---|---|
| Lightning spirits stay after sealing | 9dc4bb5 |
| No travel buttons on mobile | 9dc4bb5 |
| "Unlock at shrine" text on pedestals is outdated | 9dc4bb5 |
| 200 luck but the zone wall says no (rounding) | 9dc4bb5 |
| Sell All skips Huge/Titanic | 9dc4bb5 |
| Mutated finds look normal at first | 9dc4bb5 |
| Wrong rarity colours while sealing | 9dc4bb5 |
| Bounties pay millions / progression too fast / skill tree too easy / game nearly done without a Mythic / pedestals maxed fast / do upgrades scale with Rebirth | Economy steps 1-7 |
| Luck cap too low but reached too fast / more, pricier luck tiers | Economy steps 3 and 7 (60 ranks gated by Rebirth) |
| Friends: +1% each, 5% max | Economy step 4 |
| Each new pedestal should cost more | Economy step 3 |
| Huge/Titanic never worth equipping | Income x5 / x15 (Dec 5) |
| Event-zone indicator on screen | 91d1bc4 (now shown everywhere, below) |
| **Events active anywhere, not zone-specific** | **Dec 8**: buffs count for everyone in the server wherever they are. Event luck is part of everyone's luck (home rolls too, and the HUD's xN), mutation chance applies to every roll, bonus rolls to every seal, and Spirit Storm lightning to the whole wild. The chip shows the whole time an event runs, and the banner, chat line and shop cards name no zone. The beam and sky still show over the event's own area. Checked in Studio: Blood Moon took luck from x2 to x3 while standing in town. |
| **Selling dupes is weird: sell discovered relics that are very weak** | **Dec 8**: one rule, "Sell weak finds": already in your Codex and Equip Best would not put it on your board (no pedestal left empty). The Backpack button is now "Sell weak". |
| **Auto-sell menu is confusing** | **Dec 8**: one big switch, an "Always keep" rarity ladder, and two switches (mutations, Huge & Titanic). |
| **Fusion "GOAL" pop-ups still showing** | **Dec 8**: the Fusion-era extras (Essence, Attune tickets, Resonance, Mutation Goals) are retired on the server. |
| **Frequency Focus / families don't exist any more** | **Dec 8**: skill removed; the Codex "Unlocks the X Signal Frequency" rewards removed. |
| **Core Luck numbers** | **Dec 8**: the text said x10 every 10 ranks. Live luck is about x1.21 a rank (x10 every 12 ranks, x100,000 at rank 60). |
| **Seal on players' backs looks like a pill** | **Dec 8**: now a small ofuda talisman with a 封 hanko, tier-coloured border and cord, glowing more at higher tiers. |
| **Huge odds: a blue Huge before all the Commons** | **Dec 8, decided (hybrid gate)**: for Common to Epic, a Huge or Titanic can only roll once that tier's whole set is in your Codex, and the find that completes the Common set is your first Huge. From Legendary up, the relic itself must already be in your Codex. A Titanic is a Huge while the tier has no Huge yet. Simulator (`work/diag/hugeLadder.luau hybrid`): each early tier's first Huge lands just after its set (Common 0.3 h, Epic 1.6 h after the set at 1.4 h); day-30 boards still hold 0-5 Huges. `SizeConfig.allowed` / `SizeConfig.gate`, spec "Huge order". |
| **Codex: a dot on the Rewards tab** | **Dec 8**: red count badge on the tab. |
| **Camera zoom-out limit** | **Dec 8**: max zoom 40 studs. |
| **Server / global / rare-roll chat** | **Dec 8, decided (Rare Finds, all servers)**: a read-only "Rare Finds" chat tab. Mythic+ finds, and Huge/Titanic from Epic up, post there in every server ("· another server" for the others). No typed global chat. |
| **Light green wall on unlocked zones** | **Dec 8**: opened gates keep a light green line and a faint green sheet (no collision), which fades out far away and when the camera is right at it. |
| **Explain mutations / make them look worth it** | **Dec 8**: Codex Relics page has a Mutations card (each mutation and its income multiplier, locked ones dimmed until Mutation Resonance). On the board: a glowing rim in the mutation colour, rising wisps and a "GOLDEN x1.5" plate. In the Backpack: a ribbon on the card. |
| **Huge/Titanic: a title on the board** | **Dec 8**: "HUGE x5" / "TITANIC x15" plate under the relic, pulled toward the camera so the model never hides it. Backpack cards get a HUGE / TITANIC tag. |
| **Inventory sorting** | **Dec 8**: Sort button (Best CE / Rarity / Special); floating and favourite relics stay first. |
| **Rebirth count above players** | **Dec 8, decided (over head + shrine sign)**: gold "R7" pill next to the title over every player, and "Name's Shrine · Rebirth 7" on the owner sign. |
| **Q highlight colour for usable things** | **Dec 8**: the pulse outlines things you can use (prompts, cursed shrines) in gold, landmarks in violet. |
| **A weekly gift** | **Dec 8, decided (7-day login calendar)**: DAILY LOGIN row in Gifts. Day 1-7: potions and CE (scaled to your income), day 7 the biggest. Missing a day restarts at day 1. The Gifts button lights up when today's gift is ready. |
| **Pika Pika and Guardian effects too strong** | **Dec 8**: Pika Pika at a quarter size and an eighth of the particles (the Titanic no longer fills the screen); Golden Guardian showcase effects about a third smaller. |
| **Lightning luck visual** | **Dec 8**: a violet storm cloud over your head with gold glints, small gold bolts down to you every second or so, and sparks. No pop-up when it ends. |

## Checked in Studio (Dec 8)

Huge/Golden plates and the mutation rim on a Titanic Pika Pika, the toned-down Pika effect, Backpack
tags/ribbons and Sort, the Lightning cloud, gold vs violet pulse outlines, green opened-gate walls
(luck x100,000), a Mythic find in the Rare Finds tab, the login calendar (day 1 claim), the Codex
badge and Mutations card, the R7 pill, zoom 40. Not testable in Studio: the cross-server half of
Rare Finds (MessagingService), and the day-to-day calendar streak (covered by the spec).

## Still open

Nothing from the Dec 5 notes.
