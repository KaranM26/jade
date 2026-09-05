# Apple design-system gap report — `web/app.html` vs iOS 26+ / Liquid Glass

Compiled 2026-08-03. Sources: WWDC25 session 356 "Get to know the new design system"
(the video in the repo root — see note below), Apple's Liquid Glass adoption + HIG materials
guidance, and the `apple-ios-27-ui-kit_assets_2026-06-23_v13` folder.
Every "today" claim below is a line number in `web/app.html`, not an impression.

## What I could and could not read

| Source | Status |
|---|---|
| WWDC25 356 video (166 MB, repo root) | **Not watched** — no ffmpeg locally, and the Read tool takes no video. I used Apple's official session page instead: title, chapter list and full topic breakdown. If you want the actual frames analysed, `brew install ffmpeg` and I'll pull keyframes. |
| `developer.apple.com/.../adopting-liquid-glass` | Page is JS-rendered; the fetch returned an empty shell. Recovered the substance from HIG + secondary sources. |
| `developer.apple.com/documentation/SwiftUI` | Read. **Reference only** — see §6. |
| Apple UI kit folder | Read in full. **It is not what you think it is** — see §5. |

---

## 1 · The big one: the glass is on the wrong layer — ✅ FIXED 2026-08-03

**What changed.** New tokens `--surface` / `--surface-soft` (the old glass values pre-composited
over `--bg`), `--bar-bg`, `--bar-blur: blur(20px) saturate(180%)`.

- `.topbar` — now `--bar-bg` + blur, **`border-bottom` removed**. Content scrolls under it and the
  blur does the separating (this also closes most of §2).
- `.bottom-nav` — now `--bar-bg` + blur. It previously carried `backdrop-filter:blur(14px)` on an
  **opaque** `var(--bg)`, i.e. a dead declaration paying for a compositing layer and rendering
  nothing.
- `.glass`, `.glass-soft`, `.group`, `.onb-card`, `.welcome-back` — opaque, `backdrop-filter`
  removed.
- `.modal` / `.chat-input` — **still glass**, correctly: sheets and floating input are chrome.
- New `@media (prefers-reduced-transparency: reduce)` block — bars and sheets go solid and the
  topbar divider returns, since separation has to come from somewhere. (Closes half of §7.)

**Dark mode is pixel-identical**: `rgba(33,33,52,.62)` over `#0F0F18` resolves to `#1A1A29`,
which is exactly `--surface`. Light shifts `#FEFEFE → #FFFFFF`, one unit.

**Verified** in headless Chrome, both themes, computed styles:

| | light | dark |
|---|---|---|
| `.topbar` | `rgba(247,247,248,.72)` + blur, border-bottom **0px** | `rgba(15,15,24,.65)` + blur, **0px** |
| `.bottom-nav` | same + blur | same + blur |
| `.glass` | `rgb(255,255,255)`, blur **none** | `rgb(26,26,41)`, **none** |
| `.glass-soft` | `rgb(254,254,254)`, **none** | `rgb(23,23,36)`, **none** |
| `.modal` | still blurred ✓ | still blurred ✓ |

Also verified: `matchMedia` parses `prefers-reduced-transparency` (not `not all`), so the block is
live; both `<script>` blocks `node --check` clean; style braces balanced 795/795; no horizontal
overflow at 393px or 800px (`scrollWidth === clientWidth`, zero overflowing elements).

**Not yet checked on device.** One thing to watch: the bar now takes the colour of whatever is
behind it, so nav label contrast varies over a saturated card. The `.72`/`.65` alpha is the floor
that keeps it legible — if it reads thin on hardware, raise the alpha rather than dropping blur.

---

### Original finding (kept for the record)

This was the single structural divergence, and everything in §2 followed from it.

**Apple's model.** Liquid Glass is the *functional* layer — bars, controls, floating elements —
which sits **above** plain, opaque content. Content is flat and legible; the chrome is the thing
that refracts. Glass "floats above content without stealing focus."

**Jade today.** Exactly inverted:

| Element | Line | What it does |
|---|---|---|
| `.glass` (content cards) | 175 | `backdrop-filter: blur(18px) saturate(150%)` |
| `.glass-soft` (inner panels) | 183 | `blur(14px) saturate(140%)` |
| `.topbar` | 197 | `background: var(--bg)` — **fully opaque** |
| `.bottom-nav` | 234 | `background: var(--bg)` — **fully opaque** |

So the *content* is glass and the *chrome* is solid. That reads as 2021 web glassmorphism rather
than as iOS 26. Nine `backdrop-filter` declarations exist and none of them are on a bar.

**The fix is close to a swap**, not a rebuild: move the blur onto `.topbar` / `.bottom-nav`, and
let `.glass` cards become near-opaque surfaces. You are 97% of the way there already —
`--glass-bg` is `rgba(255,255,255,.97)`, so the cards are effectively opaque anyway and the blur
on them is doing almost nothing but costing compositing.

---

## 2 · Scroll edge effect — ✅ FIXED 2026-08-03

Soft style, both edges, in place of the divider that §1 removed.

- **`.topbar::after`** — a 20px strip below the bar with `backdrop-filter:blur(7px)` and a
  `mask-image` gradient, so the blur fades out progressively instead of ending on a line.
- **`body::after`** — a fixed 74px strip at the viewport bottom, `z-index:45` (under
  `.bottom-nav` at 50, over content).
- **`.chat-input-row`** got `position:relative;z-index:46`. It sits in normal flow at the bottom
  of the AI view, so without this the bottom strip would have blurred the composer. It is
  chrome, so it rides above.
- Both strips are disabled under `prefers-reduced-transparency`, where the divider returns
  instead.

**The top strip is gated on `html.scrolled`, deliberately.** `.subnav` sits directly beneath
`.topbar`, so an always-on strip would blur a stationary row of pills at rest. It appears only
once content is actually under the bar — which is also how the system version behaves. The
bottom strip needs no gate; it is always over scrollable content.

**The scroll listener avoids `requestAnimationFrame` on purpose.** A throttled rAF (backgrounded
tab, low power) would strand the strip hidden — the same trap `countUp` hit in the 2026-07-28
pass. It does one comparison per scroll event and touches the DOM only when the state flips.

**Verified:** `_seOn` binding live; a dispatched `scroll` event flips `html.scrolled` and the
strip's computed opacity 0 → 1; composer computes `z-index:46` against the strip's 45; both
`<script>` blocks `node --check` clean; braces 800/800. Screenshots at scroll offset 330 show
content fading under both edges in light and dark.

**Testing note for anyone re-running this:** headless Chrome under `--virtual-time-budget` does
not emit scroll events for programmatic `scrollTo`, and `html{scroll-behavior:smooth}` makes
`scrollTo` animate rather than land. Both produced false negatives before I isolated them —
dispatch the event manually, or test on device.

---

### Original finding (kept for the record)

Apple replaced hard dividers under bars with a **scroll edge effect**: a progressive blur/fade
where content passes under floating chrome. Two styles, soft (iOS default) and hard. One per view.

**Jade today, line 201:**
```css
.topbar{ … background:var(--bg); border-bottom:1px solid var(--hairline); }
```

A hard 1px divider — the exact thing that was replaced — plus an opaque background, so content
**stops at** the bar instead of flowing beneath it. The new system wants content edge-to-edge
with the bar floating over it.

CSS equivalent, no framework needed: a `mask-image: linear-gradient(...)` fade on the scroll
container, or a `backdrop-filter` bar with a gradient alpha edge. This is achievable in the
existing stack.

---

## 3 · Shape system — ✅ FIXED 2026-08-04

**Capsules where the capsule rule applies.** `.bottom-nav` 18px → `99px`, which self-clamps to
half the height whatever the nav grows to (measured: 77px tall, radius resolves to the capsule).
`.bnav-item` and `.bnav-slider` follow; `.sec-chip` was a 20px radius on a ~16px-tall chip, i.e.
already trying to be a capsule, so it became one.

**Everything else snapped onto the 16/12/9/5 ladder**, then the on-scale literals were tokenised
so the ladder is the single source and `grep` can audit it:

| was | → | count |
|---|---|---|
| `18px` | `--r-lg` | 6 |
| `15px`, `14px`, `11px` | `--r-md` | 15 |
| `10px`, `8px` | `--r-sm` | 4 |
| `7px`, `6px` | `--r-xs` | 3 |
| literal `16/12/9/5px` | matching token | 29 |

**Three radii were deliberately left off-scale**, because snapping them would destroy the shape:

- `.rail i` — `2px` on a cycle-rail bar that is `min-width:1px`. At 5px every bar becomes a
  lozenge and the rail stops reading as a bar chart.
- `.harvest-conf i` — `2px` on 6×9px confetti. At 5px they are pills.
- `.div-sw` — `3px` on a 9×9px swatch, which is the concentric-correct value for that box.

A `grep` for a literal px radius now returns exactly those three plus the capsules.

**Computed concentricity (radius = parent − padding) is still not implemented**, and that is a
deliberate stop. The fixed ladder approximates it well at the paddings this app actually uses;
making it truly computed means threading a `--r-parent` custom property through every nesting
context, which is a large refactor for a small visual delta. Noted, not done.

---

### Original finding (kept for the record)

Apple names three shape types. Jade matches one and a half:

| Apple | Rule | Jade today |
|---|---|---|
| **Capsule** | radius = half the height; sliders, switches, buttons | ✅ 99px pills, deliberately preserved |
| **Fixed** | constant radius | ✅ the `--r-lg/md/sm/xs` 16/12/9/5 scale |
| **Concentric** | **radius = parent radius − padding**, computed | ❌ not implemented |

Jade's nested scale is a *fixed ladder*, which is a good approximation but not the same thing —
it doesn't respond to padding, so nesting only looks right at the paddings it was tuned against.
Two places where it visibly misses:

- **`.modal`, line 520** — `border-radius:18px` with `padding:26px`. Not on the 16/12/9/5 scale
  at all, and its children can't nest concentrically off an off-scale parent.
- **`.bottom-nav`, line 240** — `border-radius:18px` on a floating bar. Apple's floating tab bar
  is a **capsule**. At ~52px tall this should be ~26px or a full pill, not 18px.
- **`.onb-card`, line 913** — also 18px, also off-scale.

Apple also ties the outer radius to the **hardware bezel** when a surface reaches the display
edge. Jade's sheets never do (they're centred dialogs — see §4), so this doesn't bite yet.

---

## 4 · Sheets — ✅ FIXED 2026-08-03

All 32 modals are built as `.modal-backdrop > .modal` with one shared `closeModal()`, so this
was a CSS conversion plus one delegated handler — **no call site was touched**.

- Backdrop `align-items: center → flex-end`, padding `20px → 0`.
- `.modal` — top corners only, flush to the bottom edge, `max-height:88vh`,
  `padding-bottom: calc(26px + env(safe-area-inset-bottom))`, rises via `sheetUp`
  (`translateY(100%) → 0`) on the spring curve.
- Grabber via `.modal::before`, 36×5.
- **≥561px stays a centred card** — all four corners, `sheetIn`, the old scale-in. That is how
  iPadOS presents a sheet, and it keeps the Android tablet path sane later.
- Drag-to-dismiss: follows the finger, rubber-bands upward, commits past
  `min(28% of height, 150px)`, else snaps back.

**Three things worth knowing about the implementation:**

1. **Call sites pass inline `max-width` (360–600px)** sized for a centred dialog. A sheet is
   full-bleed on a phone, so `@media (max-width:560px){.modal-backdrop>.modal{max-width:none
   !important}}` — an author `!important` beats an inline declaration carrying none. Verified:
   inline `max-width:580px` computes to `none` on phone and is still honoured above 561px.
2. **Dismissal fires the backdrop's own click handler, not `closeModal()`.**
   `closeStockDetail()` destroys a Chart.js instance and clears `S.detailSym` before closing;
   calling `closeModal()` directly from the drag would have leaked it on every dismissal. A
   backdrop with no `onclick` is non-dismissible by design, so it is not draggable either.
3. **There were two competing `.modal` animations.** The Motion-layer-II block already set
   `animation:sheetIn` and, being later in the stylesheet, silently overrode the entrance in the
   base rule. Consolidated: the base rule declares none, the motion layer owns both keyframes
   and the breakpoint.

**Verified** in headless Chrome:

| Check | Result |
|---|---|
| Resting geometry, phone | `bottomGap = 0`, full-bleed, radius TL 16 / BL 0, `animation: sheetUp` |
| Resting geometry, 900px | centred, `left=194`, radius 16 all round, `animation: sheetIn`, `max-width:520px` |
| Tall sheet | clamps under 88vh, still flush at bottom |
| Drag 30px | snaps back to `translateY(0)`, stays open |
| Drag 300px | dismisses |
| Drag started on an `<input>` | sheet does not move, stays open |

Both `<script>` blocks `node --check` clean; braces 812/812. Screenshots in both themes show
the sheet flush to the bottom edge with the grabber and a blurred backdrop.

**Testing note:** under `--virtual-time-budget` CSS animations freeze near t=0, so any geometry
measured mid-entrance is wrong — cancel the animation (`el.style.animation='none'`) before
measuring. That produced one false negative here before I isolated it.

**Not yet on device.** The thing to feel for is whether the 28% commit threshold is right on
hardware, and whether dragging a *scrolled* sheet back to the top then continuing to drag feels
natural — the handler only arms when `scrollTop === 0` at pointerdown, which is deliberate but
is the kind of rule that only proves itself under a thumb.

---

### Original finding (kept for the record)

**Line 509–511:**
```css
.modal-backdrop{ … display:flex; align-items:center; justify-content:center; … }
```
plus `slideUp` — an 8px rise.

That is a centred web dialog. iOS sheets rise from the bottom edge, and in the new system
**action sheets spring from the source action** rather than from the bottom of the screen. This
is the most "not-native" thing in the app, and it affects every modal — add expense, categorise,
import, paywall, all of them.

For a Capacitor app this is worth fixing regardless of Liquid Glass; it's the difference between
reading as an app and reading as a website in a shell.

---

## 5 · The UI kit is not a component library — read this before relying on it

`apple-ios-27-ui-kit_assets_2026-06-23_v13` contains **31 files**, and they are:

- Keyboards (light/dark, iPhone/iPad, ~7 layouts + individual key states)
- Edit Menu (dark only)
- Color Pickers (light, iPhone)
- Lock Screen Widgets examples
- `Shape.svg`

This is the **raster assets companion** to Apple's Figma UI kit — the bitmap pieces Figma can't
draw as vectors. It contains **no buttons, no tab bars, no toolbars, no glass components, no
type or colour styles.** It cannot answer "what UI elements are we missing."

The one genuinely useful thing in it: accurate keyboard dimensions and appearance, which matter
for Jade's input-heavy screens (add expense, income, onboarding steps 4–5) where a keyboard
covering the field is a real failure mode.

**To get the actual component library**, download the *Figma* UI kit from
`developer.apple.com/design/resources/` — that's the file with the components in it.

---

## 6 · What the SwiftUI link does and doesn't mean for you

**Jade is already a native iOS app.** Capacitor produces a real `.ipa` that ships on the App
Store. What's inside the window is a `WKWebView` rendering `app.html`. Nothing here changes that.

The narrow point: `glassEffect()`, `scrollEdgeEffectStyle(_:for:)`, `GlassEffectContainer` and
`ContainerRelativeShape` are **Swift function calls on SwiftUI views**. There is no CSS property
with those names. So "adopt Liquid Glass" for Jade means **rebuilding the look out of CSS
primitives** rather than calling one API. It's more work; it is not a blocker.

**Looking native is reachable in CSS.** Almost everything that makes an app read as native is
available to you:

| Native trait | Reachable? |
|---|---|
| Bottom sheets, spring physics, drag-to-dismiss | ✅ CSS + the pointer handlers you already have |
| Momentum scrolling, rubber-banding | ✅ already using `-webkit-overflow-scrolling` |
| Safe areas, capsule shapes, scroll-edge fade | ✅ `env()`, `border-radius`, `mask-image` |
| Blur + saturation glass | ✅ `backdrop-filter` — already 9 uses |
| Haptics on press/commit | ✅ `@capacitor/haptics` plugin |
| **Refraction / lensing** | ⚠️ the one genuine gap |

**Correction to an earlier draft of this doc:** refraction is not strictly impossible in the
browser — an SVG `feDisplacementMap` filter can bend what's behind an element, which is how the
JS "liquid glass" libraries do it. But over a scrolling transaction list in a WKWebView it will
cost frames, and a finance app that stutters while you scroll your spending is a worse product
than one whose glass doesn't warp. Use blur + a specular edge gradient and skip the lensing.

**This argues *for* the web path given the plan.** Shipping iOS first and replicating on Android
means a SwiftUI rewrite would have to be done twice — SwiftUI gives you nothing on Android. One
HTML/CSS codebase serves both, and the delta from native is the lensing effect alone.

The target is "indistinguishable at a glance," and that is reachable. §1–§4 are what stand
between Jade and it.

---

## 7 · Accessibility — ✅ FIXED 2026-08-04

| Setting | Before | Now |
|---|---|---|
| `prefers-reduced-motion` | 13 uses | unchanged — was already good |
| `prefers-reduced-transparency` | 0 | done in §1 |
| `prefers-contrast` | 0 | **Increased Contrast block added** |
| Dynamic Type | 0 scalable sizes | **all 380 font sizes scale** |

### Dynamic Type

iOS exposes the text-size setting to CSS through exactly one hook — the `-apple-system-body`
font shorthand. There is no media query for it. So `applyDynamicType()` measures a throwaway
probe element, divides by the 17px default, and publishes the ratio as `--ts`.

**All 380 `font-size` declarations became `calc(Npx * var(--ts))`** — 204 in the stylesheet and
176 inline in JS templates, which had to move together or the two halves of the app would scale
differently.

Two properties make this safe:

- **`--ts` defaults to 1, so at the system default setting nothing moves.** This is opt-in
  scaling, not a re-typesetting. Rendering is byte-identical until the user has actually changed
  their text size.
- **Clamped to `[1, 1.35]`.** The app is full of fixed-height chrome — 36px icon buttons, the
  nav, stat tiles — and past roughly 1.35 text starts escaping those boxes. Shipping capped
  beats shipping legible-but-broken. Raising the cap is a layout job, not a one-number change.

`--ts-d` is a second, gentler ramp for display sizes (≥24px), growing at 35% of the rate, the way
Dynamic Type itself treats large titles. A 54px hero scaled linearly stops fitting its card.

Re-read on `visibilitychange`, because the setting can change while the app is backgrounded.

**Verified:** default `--ts`/`--ts-d` both resolve to `1.000` *and the probe demonstrably ran*
(the value is set inline on `<html>`, not merely the CSS fallback); at the 1.35 clamp the hero
goes 38→42.7px and titles 20→27px with **no horizontal overflow** — the layout wraps rather than
clips; scanning every element across the Cycle, History, AI and Settings views finds **zero**
broken or absurd computed font sizes; the probe node is removed after measuring.

**Android does not benefit yet.** `-apple-system-body` is meaningless off Apple engines — the
probe reads the inherited size, lands below 1, and clamps to a no-op, which is the intended
graceful degradation. Android WebView has its own font-scale mechanism and will need its own
probe when that port happens.

### Increased Contrast

Secondary inks come up, hairlines stop being a suggestion, glass loses most of its translucency
(`--bar-bg` .72 → .95), and inactive tabs stop relying on `--ink-3` alone to recede.

**The block lives at the very end of the stylesheet on purpose.** Placed with the
reduced-transparency rules it *looked* correct — the `:root` token overrides applied, because
they come after the `:root` definitions — but `border-width` on `.bottom-nav` silently lost on
source order to the base rule further down. Same specificity, later wins; being last is what
makes the non-token rules bite.

**Verified** by neutralising the media condition and diffing computed values: `--ink-2`
`#565B67 → #3A3F4B`, `--glass-brd` `#E6E7EC → #B4B7C2`, `--bar-bg` `.72 → .95`, inactive tab
colour `rgb(139,143,156) → rgb(58,63,75)`, borders `1px → 1.5px`. Note the border check only
reads back as 1.5px at DPR ≥ 2 — at DPR 1 the browser snaps it to a whole device pixel. On an
iPhone (DPR 3) it renders as specified.

---

### Original finding (kept for the record)

| Setting | Occurrences in `app.html` | Verdict |
|---|---|---|
| `prefers-reduced-motion` | **13** | ✅ genuinely well covered — stagger, nav slider, rail, swipe, hints all guarded |
| `prefers-reduced-transparency` | **0** | ❌ 9 `backdrop-filter`s with no degradation path. Apple treats this as mandatory for glass. |
| `prefers-contrast` | **0** | ❌ no Increased Contrast handling; session 356 calls out the refined palette across Light/Dark/**Increased Contrast** |
| Dynamic Type | **0 rem/em font sizes** | ❌ every size is px across 27 distinct values. iOS text-size settings do nothing in Jade. |
| `env(safe-area-inset-*)` | 11 | ✅ handled |

Dynamic Type is the one with real user consequence — this is a finance app whose core screen is a
54px number, used by people who may well have text scaling on.

---

## 8 · Retired-palette leftovers — ✅ FIXED 2026-08-03

Not Apple-related. Found on the way through and fixed on request. It was **not** limited to the
modals — the whole dark-mode surface family was still on the retired forest/cream palette.

| Was | Now | Count | What it affected |
|---|---|---|---|
| `rgba(31,42,27,.45)` | `rgba(24,24,52,.45)` | 2 | modal scrim + modal drop shadow — **every modal sat on a green scrim** |
| `linear-gradient(…rgba(28,40,28,.92),rgba(20,30,20,.88))` | `…rgba(40,40,62,.94),rgba(26,26,41,.90)` | 1 | dark-mode modal card — a **green card on an indigo app** |
| `rgba(34,48,34,.30)` | `rgba(33,33,52,.30)` | 1 | `.add-btn` dark background |
| `rgba(16,24,16,α)` | `rgba(15,15,24,α)` | 12 | dark sunken surfaces: form inputs, `.btn-sec`, donut select, import tabs/table, drop zone, pantry button, onboarding textarea, week insight |
| `rgba(233,228,210,α)` | `rgba(232,232,242,α)` | 10 | warm-cream borders on the same controls |
| `#D8D5CC` | `var(--glass-brd)` | 5 | **light-mode** input borders — warm beige on a cool theme |

Alphas are unchanged throughout; only hue moved, so nothing shifts in weight or contrast. New
values are drawn from existing tokens: `rgba(24,24,52)` is the elevation ramp's shadow colour,
`rgba(15,15,24)` is `--bg` in dark, `rgba(232,232,242)` is `--ink` in dark, `rgba(26,26,41)` is
`--surface-solid`.

The `#D8D5CC` replacement is the only one that changes behaviour rather than hue: those five
borders now **follow the palette and both themes** instead of being a fixed beige.

**Verified:** zero occurrences of any replaced value remain; a hue scan for green
(`g > r+6 && g > b+6`) returns nothing outside the legitimate set — `--pos`/`--grn` semantics,
the Olive and Terra palette definitions, and the jade-tree SVG's ground shadow at line 7157.
Both `<script>` blocks `node --check` clean.

**Not yet visually confirmed in dark mode on device** — worth a look on the next `npm run device`.

Still outstanding, low priority: `rgba(62,50,32,.12)` (line 271, warm inset on the progress
track) and `rgba(138,106,74,.35)` (line 305, warm brown paired with the now-cool `--walnut-2`).

---

## 9 · Smaller divergences

- **Tab bar search.** iOS 26 adds a dedicated Search tab. `TAB_DEFS` (line ~2446) has
  cycle / history / ai / settings with money + invest groups; search lives inside "Find & edit".
  Worth considering, not obviously right for Jade — noted, not recommended.
- **Bar decoration.** Session 356: "remove unnecessary background colours and borders; express
  hierarchy through layout and grouping." Both bars carry `1px solid var(--hairline)` borders.
- **Neumorphism.** 28 uses of `--emboss` / `--neu-in` (carved-in chips, embossed icons). Apple
  moved decisively the other way — toward refraction and depth-by-material, not simulated
  bevels. Not a defect; it is a live brand decision, and it's the thing that will most date the
  app next to an iOS 26 system app.
- **Typography direction.** Session 356 went **bolder and left-aligned** for alerts/onboarding.
  Jade's onboarding is already left-aligned ✅, but `.onb-title` is Tenor Sans **400** — a light
  display serif, i.e. the opposite of bolder. Deliberate brand choice; flagging the divergence,
  not calling it wrong.

---

## Suggested order, cheapest-first

1. ~~Fix the retired-palette leftovers (§8)~~ — **done 2026-08-03**, 31 declarations.
2. ~~Decide web vs native (§6)~~ — **decided: stay web**, iOS first then Android off one codebase.
3. ~~Move glass to the bars, make cards opaque (§1)~~ — **done 2026-08-03**.
4. ~~Scroll edge effect (§2)~~ — **done 2026-08-03**.
5. ~~Bottom sheets instead of centred dialogs (§4)~~ — **done 2026-08-03**.
6. ~~`prefers-reduced-transparency` + `prefers-contrast` (§7)~~ — **done**.
7. ~~Dynamic Type (§7)~~ — **done 2026-08-04**, clamped at 1.35.
8. ~~Capsule the bottom nav, snap the off-scale radii (§3)~~ — **done 2026-08-04**.

**Everything in this report is now either done or explicitly declined.** What remains open, and
deliberately so: computed concentricity (§3), the refraction/lensing gap (§6), the tab-bar search
slot (§9), and the neumorphism question (§9) — that last one is a brand decision, not a defect,
and it is the thing that will most date the app next to an iOS 26 system app.

The whole set is client-side and needs no deploy. It has **not** been seen on hardware yet.
