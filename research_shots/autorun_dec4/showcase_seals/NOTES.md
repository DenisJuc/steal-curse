# Showcase floating seals: options (research only, nothing shipped)

Same Showcase (Simple Stance, level 4, Plot 1), same camera, client-only mock parts.

- **A_current.jpg**: what ships now. Big fabric slips with a white 封, floating high above the
  relic. They catch the orange base light, so they read as orange cards, not paper charms. At
  level 4 a second, bigger ring is added, which crowds the relic.
- **B_none.jpg**: no seals. The relic and its aura are clearer; the Showcase loses a bit of
  "sealed relic" flavour but nothing looks missing.
- **C_intro_slips.jpg** (my pick): the intro's ofuda look. Small cream slips with a red border
  and band and a pale-violet 封, orbiting low and close (radius ~4.3) with a soft violet light.
  It matches the intro seals the player has just seen and stays out of the relic's silhouette.
  Level could show as count (3 → 6) instead of a second big ring.
- **D_wisps.jpg**: pale-violet spirit orbs instead of paper. Soft and on palette, but at level
  4 they get lost in the aura streaks, and they say "spirit" rather than "seal".

Code: `src/server/World/ShowcaseVisuals.luau` (`seals(...)` calls), spin in ShowcaseLOD. C is a
small change there (part size, colour, SurfaceGui text colour, radius/height). Your call.
