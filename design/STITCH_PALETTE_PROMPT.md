# Stitch prompt — Jade colour + liquid-glass test board

Paste everything below into Stitch. It is self-contained: no reference to our
repo, and every value is the real one from the app. The goal is a board you can
recolour quickly, screenshot, and hand back to me.

---

Design a **mobile app colour test board**, 390 x 844, for a personal-finance app
called Jade. Do not invent a new visual language — render exactly the system
described here so I can judge colour combinations.

## The token system

Every colour in the app comes from ten palette tokens. Render each token as a
labelled swatch AND show it doing its real job in the components below.

- `bg` — the page behind everything
- `hero-bg` — a soft wash used only on the top summary card
- `hero-brd` — the hairline on that card
- `forest` — the accent at TEXT strength (must stay legible on `bg`)
- `forest-2` — the accent for icons, active states, chart lines
- `forest-3` — the lightest accent, used for gradient ends and ambient washes
- `indigo-soft` — a pale tint of the accent, used for chips and icon backgrounds
- `pop` — a companion accent used ONLY for emotional moments (a reward, a treat)
- `pop-soft` — pale tint of pop
- `pop-deep` — pop at text strength, used on `pop-soft`

Three colours never change with the palette, because meaning must not:
`pos` #1E9E57 (good / income), `neg` #A63D2A (over / expense),
`warn` #8D6623 (caution). Text: `ink` #1C1C28, `ink-2` #585869, `ink-3` #8E8E9E.

## The five palettes to render (light and dark)

**Jade is the default** — render it first and treat it as the app's identity.

  JADE / light: bg=#F4F2ED, hero-bg=#DFE3DA, hero-brd=#CDD4C7, forest=#3F5147, forest-2=#5A7264, forest-3=#7E9587, indigo-soft=#E8EBE3, pop=#7AC6DD, pop-soft=#DCEEF4, pop-deep=#1F5A6B
  JADE / dark: bg=#0F0F18, hero-bg=#1B1B30, hero-brd=rgba(255,255,255,.05), forest=#A8C4B4, forest-2=#8CAE9B, forest-3=#7E9587, indigo-soft=rgba(140,174,155,.14), pop=#8FD3E6, pop-soft=rgba(122,198,221,.18), pop-deep=#B4E4F0
  INDIGO / light: bg=#F7F7F8, hero-bg=#E9EAFB, hero-brd=#DBDDF8, forest=#4F46E5, forest-2=#6366F1, forest-3=#818CF8, indigo-soft=#EEEFFD, pop=#E9A13B, pop-soft=#FDEBD3, pop-deep=#995E19
  INDIGO / dark: bg=#0F0F18, hero-bg=#1B1B30, hero-brd=rgba(255,255,255,.05), forest=#A5B4FC, forest-2=#818CF8, forest-3=#6366F1, indigo-soft=rgba(129,140,248,.14), pop=#F0B45C, pop-soft=rgba(233,161,59,.18), pop-deep=#F5C67E
  SKY / light: bg=#F3F6FB, hero-bg=#D8E8FB, hero-brd=#CBDDF4, forest=#3B63B8, forest-2=#4E7DE0, forest-3=#7DA2EA, indigo-soft=#EAF1FC, pop=#E88BB4, pop-soft=#F6D9E5, pop-deep=#9F4470
  SKY / dark: bg=#0F0F18, hero-bg=#1B1B30, hero-brd=rgba(255,255,255,.05), forest=#A9C4F5, forest-2=#89ABEE, forest-3=#6E93DE, indigo-soft=rgba(137,171,238,.14), pop=#F0A5C6, pop-soft=rgba(232,139,180,.18), pop-deep=#F5BDD5
  TERRA / light: bg=#F8F2EC, hero-bg=#F7DFCC, hero-brd=#EDD1BC, forest=#9E5638, forest-2=#C4704F, forest-3=#D6906F, indigo-soft=#F6EADF, pop=#9DBB8E, pop-soft=#DEE8D8, pop-deep=#4F6647
  TERRA / dark: bg=#0F0F18, hero-bg=#1B1B30, hero-brd=rgba(255,255,255,.05), forest=#E5A585, forest-2=#DA8F6B, forest-3=#C4704F, indigo-soft=rgba(218,143,107,.14), pop=#B3CCA4, pop-soft=rgba(157,187,142,.18), pop-deep=#C9DDBC
  NEON / light: bg=#FBF2F9, hero-bg=#FBD5EF, hero-brd=#F3C0E4, forest=#9D1B7E, forest-2=#C41E96, forest-3=#E355B8, indigo-soft=#FCE7F6, pop=#8FD400, pop-soft=#E8F7C9, pop-deep=#4A6E00
  NEON / dark: bg=#0F0F18, hero-bg=#1B1B30, hero-brd=rgba(255,255,255,.05), forest=#F0A6DA, forest-2=#E87FC7, forest-3=#DE5FB4, indigo-soft=rgba(232,127,199,.14), pop=#B6E85C, pop-soft=rgba(143,212,0,.18), pop-deep=#CDF08A
Dark mode keeps the same surfaces for every palette — page #0F0F18,
card #1A1A29, ink #E8E8F2 — and only re-tints the accent and pop tokens.

## Components to lay out

1. **Swatch grid** — all ten tokens, each with its hex and its role, per palette.
2. **Contrast strip** — `forest` on `bg`, `forest-2` on white, `pop-deep` on
   `pop-soft`, `ink` on `bg`. Print the ratio next to each. 4.5 is the bar.
3. **Hero card** — `hero-bg` fill, `hero-brd` hairline, 16px radius, containing:
   a small caption in `ink-2`, a large €3,680 figure in `ink` (DM Sans 800,
   -1.6px tracking), a sub-line in `ink-2`, and a four-cell stat strip divided by
   hairlines (caption in `ink-3` above a value in `ink`).
4. **List card** — white card, 16px radius, four rows: a rounded-square icon tile
   filled `indigo-soft` with a `forest-2` glyph, a name in `ink`, a date in
   `ink-3`, an amount in `neg`.
5. **Buttons** — three tiers, same height and radius: primary (solid `forest`,
   white label), secondary (soft fill, 1px `hero-brd`, `ink-2` label), tertiary
   (no fill, `ink-3` label). NO dashed borders anywhere.
6. **Tone cards** — five small cards showing the mood system: good (`pos` tint),
   warn (`warn` tint), bad (`neg` tint), info (`indigo-soft`), pop (`pop-soft`).
   Each is a pale fill with a matching icon and a one-line message.
7. **Chart block** — a 30-bar daily-spend rail in `forest-2` with one bar in
   `neg`, and a line chart with a `forest-2` line over a faded fill.

## The liquid-glass mode — render this as a SECOND board

Same components, but on a glass surface system. It is four rules:

1. **There is always a field behind the glass.** The page is never flat. Paint a
   soft diagonal wash: `linear-gradient(168deg, forest-3 at 30% opacity → hero-bg
   at 70% → pop at 22%)` over `bg`, plus four very large, very soft radial blobs
   (forest-2 ~42%, pop ~34%, forest-3 ~40%) bleeding off the edges. Low frequency
   — no visible banding, no hard shapes.
2. **The rim is the effect, not the transparency.** Each card is only slightly
   lighter than the field. What makes it read as glass is a 1px rim that is
   BRIGHTER than the fill — brightest along the top edge, fading to nothing by
   the bottom corners — plus a soft shadow directly under that same top edge.
   Get the rim-to-fill contrast right and the overall lightness barely matters.
3. **The fill is a gradient, not a tint.** 150° diagonal, white at ~62% opacity
   top-left falling to ~28% bottom-right (light mode); ~11% → ~3% on dark. A flat
   alpha reads as plastic; the tilt reads as a surface catching light.
4. **Selection inverts.** A selected card stops being glass and becomes a solid
   `ink` panel with `bg`-coloured text. No accent ring, no tick.

Also render, in glass: a floating capsule tab bar (translucent, bright top rim,
real drop shadow so it floats), and a bottom sheet with a 36px grab handle,
a bright top rim, and rounded top corners only.

## What I want back

Two boards — solid and glass — repeated for each palette, so I can compare
combinations side by side. Keep the layout identical between them; only the
surface system and the palette change.
