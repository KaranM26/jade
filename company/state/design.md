# design — state

_Onboarded 2026-11-02 · UX/UI Lead (Opus) · worktree branch `claude/co-design-2c8ffb` (clean, at 96ff7e6)._

## Mandate (from departments.md)
Every flow and screen, every state, every niche case; the Jade look; accessibility.
Screens come out of the blueprint, never in. Staff: `co-flow-designer`, `co-a11y-reviewer`.
Standing: `/journey` before Engineering builds; review each new screen against its flow doc on
BOTH platforms (simulator + emulator screenshots); EAA + WCAG 2.2 AA pass on the spine.
I review the flow side of every feature/screen (org.md cross-review table).

## What exists (sources read)
- **Journey 1, stay in control this cycle:** all 4 phases + `flows/` 01–12 (native passes,
  latest Flow 12 receipt lines 2026-10-29). CLAUDE.md says "eleven" flows; there are twelve.
- **Journey 2, know when it hits my number** (price alerts): frame→build plan, drafted
  2026-08-25 against web code. Not re-passed for native.
- **The look (decided 2026-10-28):** moss family, one theme, no picker. Light: plaster
  #EFE7D7 page, deep moss #45522F hero+buttons. Dark: #242321 page, Warm Plaster hero, pale
  moss #B7C792 buttons. Hanken Grotesk. No peach/pink. Source of values:
  `native/ios/JadeApp/Sources/JadeUI/JadePalette.swift`. Contrast gate ≥4.5:1 on every text pair.
- **Android premium pass:** built across every screen from `JadeKit.kt` pieces. Memory says
  "uncommitted" but it IS committed (0dec81d). Onboarding and recap compiled but never seen
  on screen. Awaiting Karan's verdict.
- `docs/APPLE_UI_GAP.md` is a WEB report (2026-08); §1–4, 7, 8 fixed in `web/app.html`. Web is
  frozen, so its value now is only the principles (glass on chrome only, scroll edge, nested
  radii, reduced transparency) to check natively.
- `product/research/mobbin-patterns.html` is folded into journey 1 Phase 2.

## Open threads
1. No native a11y baseline: Dynamic Type / font scale, VoiceOver/TalkBack labels, reduced
   motion & transparency, 44pt/48dp targets on the spine. EAA is in force.
2. Android onboarding never looked at on screen. Recap seen 2026-11-03 (demo); in demo it covers the home arrival.
3. Flow docs vs built screens: no side-by-side iOS/Android screenshot review yet.
4. Journey 2 still web-era.
5. Android icon has no `<monochrome>` layer (themed icons on Android 13+); silhouette drafted in the icon report.

## Done 2026-11-03
- D-design-1 gradient icon: 4 options + comparison sheet, `design-reports/2026-11-03-gradient-icon/`. Recommend C (Plaster leaf), A fallback. Found: today's icon already has a faint slate gradient (#5A7264→#3F5147), not moss.
- D-design-2 Android home motion: parity holds (rise-in, figure roll+flash, chart draw-on, fold). The emulator's animator scale 0 hid it. `design-reports/2026-11-03-android-home-motion/`.

## Waiting on whom
- Karan: verdict on the Android premium pass; pick of icon A/B/C/D/keep; yes/no on the Android monochrome layer (via Founder).
- Founder: syncs this file from the shared notes folder on each report.

## Next step
First cycle: (a) `co-a11y-reviewer`: WCAG 2.2 AA / EAA baseline of the spine (flows 01, 03,
04, 05) on iOS + Android, report to the shared notes `design-reports/`; (b) screenshot review of Android
onboarding + recap against Flows 01 and 06, both platforms.

## Spend
2026-11-03 cycle: 0 staff dispatches (done by the lead); one emulator session, no Gradle.
