# W0 palette and style review (2026-10-21)

Before any look is ported, this is what `web/app.html` actually defines, uses and fails.
**Nothing has been changed.** Every number below can be re-run:

```
node scratchpad/audit_styles.mjs            # inventory: tokens, classes, colour literals, mode layers
node scratchpad/verify_palette_matrix.mjs   # contrast, 5 palettes × light/dark, rendered in headless Chrome
```

## What is there

| Layer | Size |
|---|---|
| Stylesheet | 986 rules, 162 KB (lines 21–2269) |
| Tokens (`--x`) | 103 |
| Palettes | 5 (jade default, amber, dusk, rouge, orchid) × light/dark = 10 combinations; palette blocks are only 8 rules, 4 KB |
| Dark mode | 41 rules, 11.9 KB |
| Liquid glass (opt-in `data-surface="glass"`) | 27 rules, 6.9 KB, plus its own 9 tokens (`--lg-*`, `--bar-blur`) |
| Classes | 546 |

The palette system itself is lean: a palette overrides about 15 tokens. The bloat is around it.

## Cut list A: dead, zero visual change

| What | Count | Evidence |
|---|---|---|
| Classes no markup or JS emits | **46** | the 45 in the audit's DEAD list, plus `.view-enter` (checked by hand: the audit marks it "dynamic" only because some `view-` prefix exists; `.skel` was hand-checked too). Largest groups: the old cycle card (`.cycle-*`, 13 rules), the old hero (`.hero-amount/-label/-sub/-top/-metrics`, `.hm-*`), `.week-budget-*`, `.savings-card/.sav-*`, `.cmp-*`, `.split-*`, `.chat-sugg`, `.ai-answer/.ai-note` |
| Tokens defined, never read | 2 | `--grn-soft`, `--mauve-soft` |
| Override hooks no palette sets any more | 10 | `--field-a…d`, `--hero-panel`, `--hero-panel-ink`, `--hero-solid`, `--hero-veil`: left over from retired palettes (Ember…). They always resolve to their fallback, so inline the fallback. `--c` lives in a dead class. `--r-pill` is never defined (always `99px`): define it. |

`--sec-1…8` look unused to a text search but are read as `cssVar('--sec-'+(i+1))`. **Keep.**

## Cut list B: retired indigo still on live selectors (visible change)

36 hardcoded uses of the old indigo (`#6366F1`, `#4338CA`, `rgba(99,102,241,…)`, `rgba(55,48,163,…)`, `rgba(129,140,248,…)`). **31 of them are on live selectors**, so they ignore the palette:

- **Dark mode: the chat user bubble and `.ai-cta` are solid indigo gradients on every palette** (`.chat-msg.user`, `.ai-cta`).
- Text selection, input focus ring, the primary button's shadow, `.tag-manual`, `.import-tab.active`, `.drop-zone`, `.budget-preview`, `.pantry-add-btn`, `.shop-*`, `.tree-prog`, `.chat-send`, the dark `.cycle-badge` and `.hero` borders.

Fix: each becomes `color-mix(in srgb, var(--forest-2) N%, transparent)` (or `var(--forest-2)`), so it follows the palette.

## Contrast: 53 of 210 cells fail

Rendered, with `color-mix()` and alpha resolved by Chrome. Bars: text 4.5, chart marks 3.0, hero figures 7.0, hero-vs-page 1.3.

| Pair | Light | Dark | Uses | Proposed fix |
|---|---|---|---|---|
| `--ink-3` text on card / page | **3.23 / 2.88–3.00** | **3.20–3.45 / 3.80–3.83** | **183** text uses | light `#6A6E7B` (5.09 / 4.55), dark `#8A8AA0` (≥4.73 on every surface) |
| **White label on the primary button** | passes | **jade 2.43→1.87**, others 3.5→4.1 | every `.btn-primary` | new `--on-accent`: white in light, `--bg` ink in dark (4.55–10.2 on all five) |
| `--gold` text | **3.18** | 7.3+ | 13 | merge into `--warn` (`#8D6623`, 5.18): they are nearly the same colour |
| `--walnut-2` text | **3.23** | passes | 7 | it IS `--ink-3` in light: merge into `--ink-3` |
| `--pop-deep` on `--pop-soft` | passes | **3.81–3.90** (all but jade) | pop tag | lift dark `--pop-deep` per palette (5 values) |
| `--forest-2` on `--indigo-soft` | **3.85–4.33** | **3.74–3.79** (all but jade) | info tone, active chip | mostly icons, so the 3.0 bar is met. Only fix if it carries text. |

The screenshot proof for the button is the demo's Add income dialog in dark Jade, where "Add" is barely visible. Everything else that has a bar passes: ink, ink-2, pos/neg/warn alone and as pills, hero figures, hero separation (1.30–1.36), chart marks.

## Decisions for Karan

1. **Cut list A on the web:** delete it now. It is safe: no visual change, checked by a render before and after.
2. **Cut list B and the contrast fixes on the web:** these change pixels (dark chat bubbles take the palette colour; tertiary text gets darker; the dark button label goes dark). Do them on the web first, so web and native start from the same values?
3. **Liquid glass:** keep the web toggle, or cut it (27 rules, 9 tokens)? Natively it is moot either way: iOS 26 has system Liquid Glass and Android has Material surfaces, so **I propose the native apps use the system material, not a port of the web's emulation.**
4. **All five palettes natively,** or launch with fewer?
5. **The native token set below.**

## Proposed native token set: 38, down from 103

Same names on iOS (`JadeTheme`) and Android (`JadeColors`), defined per palette × light/dark and checked against the same matrix.

| Group | Tokens | From web |
|---|---|---|
| Ground (4) | `bg`, `surface`, `heroBg`, `separator` | `--bg`, `--surface`, `--hero-bg`, `--hairline` |
| Ink (4) | `ink`, `ink2`, `ink3`, `heroInk` | fixed `--ink-3`; `--walnut-2` merged in |
| Accent (5, per palette) | `accent`, `accentText`, `accentMark`, `accentSoft`, **`onAccent`** (new) | `--forest`, `--forest-2`, `--forest-3`, `--indigo-soft` |
| Pop (3) | `pop`, `popSoft`, `popInk` | `--pop*` |
| Semantic (6) | `pos`, `neg`, `warn` + `…Soft` each | `--gold` merged into `warn` |
| Chart (10) | `chart1…8`, `chartEtf`, `chartUnclassified` | `--sec-*` (keep the CVD slot order) |
| Track (1) | `track` | `--track` |
| Shape (5) | `radiusLg/Md/Sm/Xs`, `radiusPill` | `--r-*` |

**Not ported** (the platform owns these): `--glass-*`, `--lg-*`, `--bar-*` (system materials and bars); `--e0…e3` (system shadows); `--chip-bg`, `--neu-in*`, `--emboss` (the neumorphic chip, which has no native idiom); `--amb*` (ambient blobs); `--ts`/`--ts-d` (Dynamic Type / font scale); `--spring`/`--snap` (system springs); `--cream` (it means *card* in light but *page* in dark, so it is ambiguous; use `surface` or `bg`); `--mauve`, `--grn` (an old accent family, 2 and 7 JS uses: map to `accent`/`pos`); `--tone-*` (derived per use).
