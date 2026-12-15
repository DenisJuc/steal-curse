# Ethereal concept prompts, Dec 14 (draft for Denis)

The 8 Ethereal relics (added in c6a26c7) are the only relics with no model yet: `assets/RelicModels`
has 100 files for 108 relics. These are the ChatGPT image prompts for their 2D concepts, the first
step of the pipeline that worked in Nov/Dec (see the model rules below). **No credits spent; nothing
generated.**

## Status Dec 15 (Denis approved)

Concepts in `work/models/concepts_ethereal/` (sheet `research_shots/ethereal_concepts_v2.png`):
Greatsword `DragonSlayer_v2`, `Behelit_necklace` (full chain loop), `DeathNote_title` (title on the
cover), `KanekisMask`, `KyokaSuigetsu`, `TotsukaBlade_v2` (sword with a gourd hilt, from Denis's
reference pics), `Rinnegan_eye` (an eye with lids), and two new ones:

- **Pochita** (`Pochita.png`) takes the Philosopher's Stone slot (id `PhilosophersStone` kept): the
  stone read as any red gem. Alphonse's helmet was tried and rejected.
- **Frieren's Staff** (`FrierenStaff.png`, id `FrierenStaff`) is a 9th Ethereal. Its long shaft is
  the riskiest shape for Tripo.

9 models x 40 = 360 credits at H3.0 (cap 400).

## Built Dec 15

All 9 made in Tripo (H3.0, image to 3D, 360 credits: 3000 -> 2640, no paid redos), prepped to 9k
triangles in `work/models/tripo/out5`, palette-fitted (`fit_palette.py --cap 0.6`), uploaded to
`assets/RelicModels/<Id>.rbxmx`. Studio shelf: `research_shots/ethereal_models_studio.png`.

- **Death Note**: Tripo smeared the middle of the title on all 3 tries (the free retries). Kept the
  first retry and stamped the concept's title onto the front-cover texels in 3D (cover-plane
  projection, scripts in `work/models/tripo/deathnote_title/`: front faces = normal -Y, title box from Tripo's own
  title texels). The untouched Tripo map is `out5/DeathNote_basecolor_tripo.png`.
- **Rinnegan**: hue 287 -> 269 (magenta to violet) before the palette fit.
- **Behelit**: cap 0.6 turned the crimson egg pink; re-fitted with `--cap 0.65 --value 0.72`.
- **Display turns** (`RelicModels.DisplayTurn`): the Greatsword, Kyoka Suigetsu and Totsuka get the
  sword tilt; Frieren's Staff stood up head-down, so it is flipped and tilted (`{0, 0, 145}`).
  Pochita faces the front as it is.
- No per-relic VFX pick yet: they keep the Ethereal tier aura.

## Plan and credits

1. Concepts in ChatGPT (built-in browser, no Tripo credits). Denis approves them, **2 tests first**
   (Dragon Slayer, the easiest; Behelit, an odd shape), then the other 6. GPT 6.3 checked these
   prompts against the anime designs on Dec 14 and its corrections are in.
2. Tripo image-to-3D, **H3.0 = 40 credits each** (Tripo defaults to "H3.5 Preview" at 70: switch to
   H3.0 before each Generate; a page navigation resets it). Use the 3 free retries before paying for
   a new generation.
   - 2 tests: 80 credits. Full set: 8 x 40 = **320 credits**. Cap: 320 + 2 paid redos = 400, no more
     without asking.
3. Per model: `work/models/tripo/grab.py` (download, SHA1 dedupe), shift pink hues to violet, then
   `tools/models/fit_palette.py` on the basecolor PNG, then Blender prep
   (`tools/models/blender/prep_tripo_glb.py`), then
   `python -I tools/models/upload_model.py <model.glb> <RelicId>`, which writes
   `assets/RelicModels/<RelicId>.rbxmx` (`work/models/tripo/process.ps1` runs the Blender prep and
   the upload together).
4. Check each one in the test Studio on a pedestal and in the reveal card. Then `RelicVfxPicks.None`
   loses the Ethereal ids that get a VFX pick.

What Denis needs to do: log in to Tripo in Chrome (Claude in Chrome drives it, because only its
`file_upload` can feed the image input). Allow multiple downloads for studio.tripo3d.ai. Say how many
credits are on the account.

## Rules in every prompt

- Recognisable as the anime item at a glance. Roblox toon style: chunky simple shapes, bright clean
  colours, toon shading, no realistic texture.
- One object, three-quarter view, plain light-grey background.
- No glass or see-through parts (Tripo blurs them), no text or logos, no thin or hanging parts.
- Ethereal sits just below Celestial: give these more detail and polish than a Mythic.

## Ethereal (8)

### Death Note (DeathNote)

**Ref** Light's notebook in *Death Note*.
**Recognisable by** A plain black hardcover notebook with the title in white gothic letters.
**Design flag** The title is the whole identity, but generated text comes out garbled, so the
concept keeps the cover plain black (GPT 6.3: an invented frame makes it look like a generic
spellbook). Add the real "DEATH NOTE" lettering afterwards as an exact texture in Studio: that is
the one planned exception to "no text".

```text
Create one closed Death Note, a plain black hardcover notebook, slightly thick, with soft rounded corners and a matte black cover with no decoration. Leave the upper half of the cover clean and flat. Show the edge of cream pages on the side and a black spine. Use clean Roblox toon shading with a soft white rim light so the black reads clearly. Center the whole notebook in a three-quarter view, standing slightly tilted, on a plain light-grey background. No text, letters, logos, pen, glass, thin or hanging parts.
```

### Kaneki's Mask (KanekisMask)

**Ref** Ken Kaneki's ghoul mask in *Tokyo Ghoul*.
**Recognisable by** A black leather muzzle mask: the wearer's left eye open, a black patch over the
right eye, and a zipper mouth with two rows of teeth and red gums.
**Tripo risk** Highest geometry risk of the 8 (asymmetric shape).

```text
Create one Kaneki ghoul mask from Tokyo Ghoul, a black leather mask shaped to a face, with an asymmetric muzzle that juts forward over the mouth. Leave the wearer's left eye open (on the viewer's right) as a round opening, and cover the wearer's right eye with a domed black eye patch fused to the mask. On the muzzle paint two rows of chunky white teeth with exposed red gums, framed by a silver zipper painted flat along the mouth. Fuse two short, thick black straps to the sides. Use bold Roblox toon shading with clean highlights. Center the mask in a face-forward three-quarter view on a plain light-grey background. No face or head behind it, no blood, glass, thin or hanging straps, text, or logos.
```

### Philosopher's Stone (PhilosophersStone)

**Ref** The red stone in *Fullmetal Alchemist: Brotherhood*.
**Recognisable by** A small, deep-red, glowing stone.
**Design flag** One object only (GPT 6.3: a carved disc invents detail and garbles runes). It will
still be hard to tell apart from any red gem; the Blood VFX and the name carry it.

```text
Create one Philosopher's Stone from Fullmetal Alchemist, a single chunky, irregular blood-red stone with a few broad, uneven faceted planes and a warm inner glow painted in brighter red toward the centre. Keep it opaque and solid, slightly rough and organic rather than a neat jewel cut. Use clean Roblox toon shading with one glossy painted highlight. Center the stone in three-quarter view on a plain light-grey background. No stand, liquid, glass, floating pieces, thin parts, text, or logos.
```

### Kyoka Suigetsu (KyokaSuigetsu)

**Ref** Sosuke Aizen's zanpakuto in *Bleach* (sealed katana form).
**Recognisable by** A gold hexagonal guard, green diamond-pattern wrapping on the grip, and a gold
end cap (GPT 6.3, high confidence; check one reference image while making the concept).

```text
Create one sealed Kyoka Suigetsu, Sosuke Aizen's katana from Bleach, unsheathed, with a long, gently curved steel blade and a bright edge highlight. Give it a flat metallic-gold hexagonal tsuba guard, a grip wrapped in green with a painted diamond pattern, and a gold end cap on the pommel. Keep the proportions chunky enough to read at game scale. Use clean Roblox toon shading. Center the whole sword diagonally in three-quarter view on a plain light-grey background. No scabbard, hands, glass, thin or hanging attachments, text, or logos.
```

### Totsuka Blade (TotsukaBlade)

**Ref** Itachi Uchiha's Totsuka Sword (Susanoo) in *Naruto Shippuden*.
**Recognisable by** A fiery spirit blade pouring out of a sake gourd, in Susanoo's red-orange.
**Design flag** In the anime the blade is fiery and see-through, which Tripo can't do, so it is a
solid, stylised flame-shaped blade. The exact gourd shade is uncertain.

```text
Create one Totsuka Blade from Naruto, a small round sake gourd with a short, thick neck, and rising straight out of its mouth a long, solid, stylised spirit sword shaped like a tall wavy flame that tapers to a point. Colour the blade and the gourd in Susanoo's glowing red-orange, with brighter painted bands along the blade's edges and darker red in its curves. Keep the blade one solid opaque shape joined firmly to the gourd. Use bold Roblox toon shading. Center the gourd and blade together upright in three-quarter view on a plain light-grey background. No cord, hands, liquid drops, smoke, glass, thin or hanging parts, text, or logos.
```

### Behelit (Behelit)

**Dec 14 (Denis):** worn as a necklace pendant (iron cap, chunky cord loop), not the bare egg.

**Ref** The Crimson Behelit in *Berserk*.
**Recognisable by** A red egg-shaped stone with a human face whose eyes, nose and mouth are in the
wrong places.

```text
Create one Behelit from Berserk, a smooth egg-shaped stone in deep crimson red. Sculpt raised, fleshy-looking human features onto its surface, scrambled into the wrong places: one closed eyelid near the top, the other closed eye low on the side, a protruding nose turned sideways, and thick closed lips tilted near the bottom. Keep every feature bold and raised enough to read at game scale, in the same red with darker shading around them. Use clean Roblox toon shading with a glossy painted highlight. Center the egg upright in three-quarter view on a plain light-grey background. No blood, glass, thin or hanging parts, text, or logos.
```

### Rinnegan (Rinnegan)

**Ref** The Rinnegan eye in *Naruto*.
**Recognisable by** The whole visible eye is pale lavender, covered in black concentric ripple rings
around a small pupil.
**Tripo risk** Highest texture risk: if the rings warp, paint them on as a texture afterwards.

```text
Create one Rinnegan orb from Naruto, a single solid sphere coloured pale lavender-purple all over its front. Draw five evenly spaced black concentric rings across the whole front face around a small black pupil in the centre, like ripples on water, with no white of the eye. Fade the lavender slightly darker toward the back of the sphere. Keep the orb opaque. Use clean Roblox toon shading with a soft white highlight. Center it face-forward in three-quarter view on a plain light-grey background. No stand, eyelids, face, blood, glass, thin or hanging parts, text, or logos.
```

### Guts's Greatsword (DragonSlayer)

**Dec 14 (Denis):** concept v2 (`work/models/concepts_ethereal/DragonSlayer_v2.png`, the long blade) is
kept; it reads as the greatsword Guts used before the Eclipse, so the relic is named Guts's Greatsword
(id unchanged). The original Dragon Slayer prompt is below for reference.

**Ref** Guts's sword in *Berserk*.
**Recognisable by** A massive, angular iron slab with a triangular point, a dark central field and
broad bright edges, plus a long wrapped grip.

```text
Create one Dragon Slayer from Berserk, an enormous straight sword whose blade is a massive, angular, very thick dark iron slab, wide all the way down and ending in a short triangular point. Paint a dark gunmetal central field running the length of the blade with broad, bright silver bevelled edges on both sides, and a few chunky nicks. Give it a short, thick iron crossguard and a long grip wrapped in dark brown leather with a round pommel. Use bold Roblox toon shading. Center the whole sword diagonally in three-quarter view on a plain light-grey background. No blood, hands, armour, glass, thin or hanging parts, text, or logos.
```
