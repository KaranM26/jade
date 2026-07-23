# Prompt for Claude Code — palette v2 fix: stop the glass system diluting the tints

Copy everything below the line into Claude Code. Read CLAUDE.md and HANDOFF.md first. Client-only (app.html). Context: palettes v2 (PLAN_palettes.md) shipped with correct hex values, but on device every tint renders ~3× weaker than spec and palettes look near-identical. Root cause: tinted surfaces are being composited under/over translucent glass layers and the ambient background blobs, which wash them toward white. The hexes are targets for RENDERED pixels, not for CSS values buried in a translucency stack.

## Fixes (light mode)

1. **Hero = opaque flat fill.** The Overview hero (`.accent-hero`) must render its palette wash (indigo `#E9EAFB`, olive `#EFEDDC`, sky `#E3EDFB`, terra `#F5E3D7`) as a SOLID background — no white glass overlay on top, no backdrop blur, no alpha. Add the matching 0.5-1px border per palette (`#DBDDF8` / `#E2DFC8` / `#D3E1F5` / `#EDD5C4`) so the hero has definition against the page. Inner white sub-cards (Earned/Spent) stay white and opaque.
2. **Ambient blobs re-tinted per palette or removed.** The four `--amb*` radial gradients on `body` still carry old palette hues (a rose blob is visibly leaking on the sky palette). Either derive all four from the active palette's hero hue at low alpha, or set them to transparent in light mode for all palettes. No cross-palette leftovers may remain — grep every `--amb` definition.
3. **Page background solid.** `--bg` per palette exactly as specced (`#F7F5F0` / `#F6F1E7` / `#F3F6FB` / `#F8F2EC`), no gradient dilution.
4. **Cards stay glass but read white:** raise light-mode `--glass-bg` / `--glass-bg-soft` opacity so cards render ≥ 96% white over any palette page (sample and check). Inputs stay opaque white.
5. **Soft accent chips opaque.** Quick-tile circles, icon chips, and pills that use accent-soft must use the solid soft hexes (e.g. indigo `#EEEFFD`), not accent-at-alpha — alpha versions vanish on tinted pages. Icons inside them use the DEEP accent so they pop.

## Verification — assert rendered pixels, not CSS

Previous session verified CSS values; that missed this bug entirely. This time, verify what the screen shows: in headless Chromium at iPhone width, for EACH palette take a screenshot and pixel-sample (a) the hero centre, (b) the page background, (c) a card background. Assert each sampled colour is within ΔE ≈ 5 (or ±8 per RGB channel) of the spec hex. Print the sampled values in a table in the session log. Also assert the four palettes are pairwise distinguishable at the hero (min channel distance between any two heroes ≥ 15).

Dark mode: unchanged; just confirm no light-mode opacity change leaked into `[data-theme="dark"]`.

Update HANDOFF.md per session-end convention.
