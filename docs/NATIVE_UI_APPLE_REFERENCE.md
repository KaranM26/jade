# Apple UI reference for the native SwiftUI build

Compiled 2026-08-24 from six sources Karan shared, fetched via the DocC JSON endpoints
(the HTML pages are JS-rendered shells). Every API named below was **verified present in
the installed iPhoneOS 26.5 SDK swiftinterfaces** unless marked otherwise. This is the
native companion to `APPLE_UI_GAP.md` (which audited the web app); it exists so the
SwiftUI build starts from Apple's current guidance, not from a port of the web CSS.

Sources:
- HIG Color (updated 2025-12-16) · HIG Layout (2025-09-09) · HIG Materials (2025-09-09) · HIG Motion (2025-09-09)
- SwiftUI `Color` API reference
- Develop in Swift tutorial "Create an algorithm for badges"

---

## 1 · Color — API surface (SwiftUI `Color`)

- **Custom colors come from asset catalogs**: `Color("name", bundle:)`. This is the native
  replacement for the web CSS tokens — one color set per token, with variants (see §2).
- **Semantic colors SwiftUI exposes natively**: only `.primary`, `.secondary`, `.accentColor`.
  The full iOS dynamic set (tertiary/quaternary labels, the two background hierarchies,
  `separator`, `placeholderText`, `link`, `systemGray2–6`) is UIKit-only — bridge with
  `Color(uiColor: .secondarySystemGroupedBackground)` etc. SwiftUI's `.gray` ≡ `systemGray`;
  there is no SwiftUI `systemGray2–6`.
- **Free wins**: `someColor.gradient` (standard gradient for any color — good for the donut
  and category chips), `mix(with:by:in:)` for programmatic blends (both verified in
  SwiftUICore). HDR: `exposureAdjust(_:)`, `headroom(_:)`, `resolveHDR(in:)` exist but are
  irrelevant to Jade.
- **Deprecated**: the `cgColor` property. Use `resolve(in:)` if a concrete value is ever needed.
- SDK note (repeats the earlier session's finding): `Color`, `glassEffect*`, `mix` etc. live in
  **SwiftUICore**'s swiftinterface; the `SwiftUI` module interface holds the view/scene layer
  (`backgroundExtensionEffect`, `scrollEdgeEffectStyle`, `sidebarAdaptable`, `GlassButtonStyle`).

## 2 · Color — HIG rules that bind Jade

- **Every custom color ships four variants**: light, dark, increased-contrast light,
  increased-contrast dark — *even if the app were single-appearance*, because Liquid Glass
  adapts through them. Asset catalog color sets handle all four; this is the checklist for
  porting Jade's palette (`design/PALETTES.md`).
- **Never hardcode documented system color values** — they fluctuate by release. Use the API.
- **Don't repurpose semantic colors** (no `separator` as text, no `secondaryLabel` as background).
- **Background hierarchy**: Jade's grouped-card UI maps to the *grouped* set
  (`systemGroupedBackground` → `secondarySystemGroupedBackground` → `tertiary…`), primary =
  screen, secondary = card, tertiary = element-within-card. That is the native replacement for
  `--bg` / `--surface` / `--surface-soft`.
- **Color is never the only signal.** Directly hits Jade: P&L red/green must also carry sign,
  arrow, or wording. And the HIG's own example is stocks: **in Chinese-market convention red is
  the positive direction** — with Jade's i18n/locale focus, P&L color mapping should be a
  locale-aware token, not a hardcoded green-up.
- **Liquid Glass + color**: glass has no inherent color; tint only the single primary action
  (prominent button style), keep bar symbols/text monochrome, never tint several controls at once.
- Wide color: export rich assets as Display P3, 16-bit PNG; asset catalog can hold per-gamut
  variants if a P3 pair turns indistinguishable on sRGB.
- If a color picker is ever needed (category colors), use system `ColorPicker`.

## 3 · Layout

- **Content is edge-to-edge; chrome floats above it.** Scrollable layouts run under the tab bar
  and to the display edges. Where content doesn't span the window, `backgroundExtensionEffect()`
  (verified) fakes continuation behind sidebars/inspectors.
- **No opaque bar backgrounds** — the transition between content and control area is the
  *scroll edge effect* (`scrollEdgeEffectStyle(_:for:)` / `scrollEdgeEffectHidden` — both
  verified), not a border or fill. Native equivalent of the §1 fix in APPLE_UI_GAP.md, free
  from system components.
- **Avoid full-width buttons**; inset from screen edges, respect system margins, harmonize with
  the hardware corner radius.
- Safe areas via `SafeAreaRegions`; keep the status bar visible (finance app — no reason to hide).
- **Adaptability**: support Dynamic Type from day one; portrait+landscape where feasible. On
  iPad, windows resize freely — design full-size first and defer the compact layout switch as
  long as possible; check halves/thirds/quadrants. For Jade's five-tab layout on iPad/Mac the
  HIG's answer is the **convertible tab bar** — `.tabViewStyle(.sidebarAdaptable)` (verified) —
  which the native plan (line 69) already eyed.
- Reference geometry: iPhone 16/17 baseline 393×852 pt / 402×874 pt @3x; SE-class floor
  375×667 pt; all current iPhones are compact-width in portrait.

## 4 · Materials

- **Two material families with a hard boundary**: Liquid Glass is *only* for the functional
  layer (bars, controls, floating elements); **standard materials** (`.ultraThin` / `.thin` /
  `.regular` / `.thick`) are for structure *within* the content layer. Never glass in content —
  the web audit's core finding, now a stated HIG rule. Exception: transient interactive elements
  (slider/toggle knobs) adopt glass while manipulated, which the system does automatically.
- **Custom glass sparingly**: `glassEffect(_:in:)` + `GlassEffectContainer`,
  `glassEffectID/Union/Transition` (all in SwiftUICore), button styles `.glass` /
  `.glassProminent`. Reserve for the one or two genuinely floating custom elements
  (e.g. the chat composer); everything else should be a standard component that gets glass free.
- Glass variants: `regular` (blurs + luminosity-adjusts, use for anything with real text) vs
  `clear` (for over media only; add a ~35% dark dimming layer over bright content).
- **On any material use vibrant colors** — `label/secondaryLabel/tertiaryLabel` and
  `fill/secondaryFill/tertiaryFill` — never fixed grays (`systemGray3` on a material is the
  HIG's own bad example). Avoid quaternary vibrancy on thin/ultraThin.
- Thicker material = better text contrast; thinner = more context bleed-through. Pick by
  semantics, not by the color it happens to impart.

## 5 · Motion

- System components animate themselves — **don't add motion to frequent interactions**; custom
  motion is for the few moments that carry meaning (cycle rollover, harvest, badge unlock).
- Feedback animation: brief, precise, gesture-consistent (a view revealed by sliding down
  dismisses by sliding up), always cancellable — never make people wait out an animation.
- **Motion must be optional** (Reduce Motion) and never the only channel — pair with haptics
  (`playing-haptics`) and text. Jade's web build already has the reduced-motion discipline;
  same bar natively.
- SF Symbols 5+ animated symbols are the sanctioned micro-animation tool (nice for the
  refresh-prices and Pulse actions).

## 6 · Badges tutorial (Develop in Swift)

Apple's reference implementation of an achievement system, mapped for
`PLAN_visual_gamification.md` on native:

1. Badge definitions as SwiftData models, **seeded once on first launch**.
2. Award logic runs when an entry lands: check requirements → unlock → **associate the badge
   with the entry that unlocked it** (provenance, like Jade linking a badge to the cycle that
   earned it).
3. Achievements screen shows locked *and* unlocked states (locked = visible goal, not hidden).
4. Custom accessory view surfaces the badge on the earning entry itself.
5. **Streaks** computed from daily activity and shown in two places (achievements + the main
   feed) — the retention mechanic the gamification plan wants for cycle check-ins.

Pattern to steal, not code: Jade's store is JadeStore, not SwiftData, but the shape
(seed catalog → award-on-event with provenance → locked/unlocked gallery → streak surfaced
where the work happens) carries over directly.

---

*Fetch method for future doc drops: `https://developer.apple.com/tutorials/data/` + the path,
`.json` appended — works for /documentation, /design/human-interface-guidelines, and
/tutorials pages alike.*
