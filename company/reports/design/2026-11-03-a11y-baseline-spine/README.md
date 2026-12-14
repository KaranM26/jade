# Accessibility baseline, native spine (Flows 01, 03, 04, 05) — 2026-11-03

Static code review of both native apps against WCAG 2.2 AA (the EAA's technical standard is EN 301 549; I did not fetch it, so whether 2.5.8 below is in scope for the EAA is **not checked**). No build, no simulator, nothing edited.

**What I read.** iOS: `native/ios/JadeApp/Sources/JadeUI/` in the worktree. Android: `native/android/app/src/main/kotlin/app/finly/mobile/` in the worktree. `git diff --stat HEAD android-cloud-features -- native/android` shows only 4 launcher-icon resource files differ, so the Kotlin I read is identical to branch `android-cloud-features` (tip ffc3f2a). Flow specs read: 01, 03, 04, 05 HTML. Charter read; no conflict with the brief (the output path matches the charter's worktree-department rule).

**Headline.** No finding is provably a blocker from code alone, so the table has none; four items are blocker-candidates that only a device test can settle (see "Not checked"). The palette is sound where it was verified: every hero and card pair passes (lowest body pair 4.59:1). The failures are the **onboarding tinted page** (four text pairs under 4.5:1), **Android semantics** (no roles, no selected state, no labels on fields), **small targets** on both platforms, **silent status changes** on both platforms, and **time-boxed content** (auto-advancing beats, a 6.5 s Undo toast on iOS).

Contrast numbers come from `/private/tmp/claude-501/-Users-karanmody-Documents-Finance-finly-cloud--claude-worktrees-co-design-2c8ffb/8e67f3ed-95c0-4866-bf5f-33b2a5d0527d/scratchpad/a11y_contrast.py` (WCAG 2.x relative-luminance formula; re-runnable with `python3 -I`). Hexes are from `JadePalette.swift:16-40` and `JadeTheme.kt:29-40`; the two files hold identical values.

"inferred" = I did not see it in code; I am reasoning from how SwiftUI/Compose/the screen readers behave. Anything marked inferred should be confirmed on a device before it is filed as a bug.

---

## 1. Ranked findings

Severity: **blocker** = an AT user cannot finish a spine task; **serious** = fails a criterion and materially hurts the task; **minor** = fails or degrades, with a workaround. Target-size rows cite WCAG 2.5.8 (24 px minimum, new in 2.2) and the platform bars you set (44 pt / 48 dp).

| # | Sev | WCAG | Plat | file:line | What fails | Fix |
|---|---|---|---|---|---|---|
| 1 | serious | 4.1.3 | iOS+And | iOS `AskSheet.swift:76-87,205-240`; And `AskUI.kt:288-291,307-321` | Flow 05's whole output arrives silently: no accessibility announcement or live region when a reply, the "reading your numbers" state, or the applied-change diff appears (no `UIAccessibility.post`/`AccessibilityNotification` anywhere in `JadeUI`; no `liveRegion` anywhere in the Kotlin). Bubbles also do not say who spoke (user vs Jade) and carry no per-message grouping. | Post `.announcement` (iOS) / `liveRegion = Polite` on a status node (Android) when `inflight` flips and when a message is appended. Group each bubble (`accessibilityElement(.combine)` / `mergeDescendants`) with a label "You said / Jade said". |
| 2 | serious | 4.1.2 | Android | `JadeKit.kt:105-108` (`bounceClick`), used by tab bar `JadeKit.kt:198`, `Choice` `OnboardingScreen.kt:358`, `Pick` `AskUI.kt:300`, `Fold` `OverviewScreen.kt:478`, `FloatingSearch` `JadeKit.kt:212` | Every custom tappable is `clickable(src, null, enabled)` with no `role`. TalkBack will not announce "button"; no custom control exposes state. There is no `Role.` and no `selectable`/`toggleable`/`stateDescription` in the whole Kotlin tree (grep). | Add `role` to `bounceClick` (default `Role.Button`) and a `selected`/`toggleable` overload; use it for tabs (`Role.Tab`, selected), choice cards (`selectable`), folds (`stateDescription` "expanded/collapsed"). |
| 3 | serious | 4.1.2, 1.4.1 | Android | `OnboardingScreen.kt:354-361` (`Choice`); tab bar `JadeKit.kt:199-202` | Selected state is carried by fill colour only (accent fill vs surface; tab: accent vs ink text plus an 8% lens). No check glyph, no selected semantics. A TalkBack user on the multi-select goal step cannot tell what is on. iOS adds a check/circle glyph and `.isSelected` (`OnboardingFlow.swift:601-610`), so this is Android-only. | Add the same check/circle glyph and `selectable(selected=)`. For tabs add `selected` semantics. |
| 4 | serious | 2.2.1 | iOS+And | iOS `OnboardingFlow.swift:233-243` (+`:77`,`:155`); And `OnboardingScreen.kt:153-158`, `BEAT_MS` `:86` | The two story beats ("Nice to meet you", the encrypted-on-this-phone line; the "≈ €X a day" reveal) auto-advance after 3.6 s. The timer is switched off only by Reduce Motion / animator scale 0, not by VoiceOver or TalkBack. Back skips beats (`:224-229` iOS, `:139` Android), so a missed beat cannot be re-read. | Do not auto-advance when VoiceOver/TalkBack is running (`UIAccessibility.isVoiceOverRunning`, `AccessibilityManager.isTouchExplorationEnabled`), or drop the timer and keep the existing "Tap to continue" button. |
| 5 | serious | 2.2.1, 4.1.3 | iOS | `JadeRootView.swift:386-398`, `CorrectionsUI.swift:16-34` | The only Undo for Flow 04's most consequential tap (one tap retags every row of a merchant and writes a rule, `JadeRootView.swift:403-412`) is a toast that disappears after 6.5 s (4 s without Undo), and it is not announced. A VoiceOver user must find and double-tap it inside that window. | Announce the toast; keep it until dismissed when VoiceOver is on, or add a persistent "Undo last change" entry (Android's in-dialog Undo has no timer: `HistoryScreen.kt:176-182`). |
| 6 | serious | 1.4.3 | iOS+And | iOS `OnboardingFlow.swift:75,144,163,589`; And `OnboardingScreen.kt:159,182,306` | Onboarding tints the whole page (`tint` at 13% over `bg`) and then sets small text on it. Failing pairs (body text needs 4.5): station-blue kicker **3.87** light / **2.50** dark; warn kicker light **4.08**; "Tap to continue" (ink3) **3.80** light / **4.41** dark; income-step field label (ink3) **3.90** light / **4.44** dark. Android tint over `c.bg` confirmed at `MainActivity.kt:353,391`. Inputs in the table in section 2. | Use `ink2` for the label/continue text on tinted pages; give the kicker a text colour per chapter that clears 4.5 on the tinted page (e.g. `ink` for the blue chapters), or drop the page tint behind text. |
| 7 | serious | 1.3.1, 3.3.2, 4.1.2 | iOS+And | iOS `OnboardingFlow.swift:320,353,394,396`; And `JadeKit.kt:443-460`, used at `OnboardingScreen.kt:187,203,217-218`, `AskUI.kt:328` | Fields have no accessible name beyond a placeholder. iOS: the income field's name is "e.g. 1200", the fixed-cost amount field's is "0". Android: `BasicTextField` is not associated with its visual label or placeholder (both are sibling `Text`), so TalkBack reads "edit box" and the label as a separate stop. | iOS: give the `TextField` a real title (`TextField("Monthly income", ...)` + prompt) or `.accessibilityLabel`. Android: `semantics { contentDescription = label }` on the field, or build on Material `OutlinedTextField`. |
| 8 | serious | 2.5.8 (and 44 pt) | iOS | `OnboardingFlow.swift:117-118` (back, 28x28 pt); `:402` (remove, ~16 pt glyph); `OverviewScreen.swift:398,430,465` (capsules, 9 pt vertical padding on 14 pt type, ~35 pt, inferred); text buttons `:356,401,433,468,475-476`; `OverviewCardsUI.swift:154,336`; `AskSheet.swift:109-112`; `CorrectionsUI.swift:24,140` | Under 44 pt. "Change" and "Undo" (`:475-476`) sit side by side at 13 pt, so the 24 px spacing exception probably fails too (inferred). | Pad to a 44 pt hit area (`.frame(minHeight: 44)` + `.contentShape`); keep the visual size. |
| 9 | serious | 2.5.8 (and 48 dp), 4.1.2 | Android | `OnboardingScreen.kt:165` (back is a bare "‹" `Text`, ~24 dp wide, **no label**); `OverviewScreen.kt:214` (Import again), `:385` (See all), `:407` ("✕" 14 sp + 4 dp padding); `:478` (Fold row ~28 dp); `JadeKit.kt:381-390` (Segmented 36 dp), `:231` (chips 40 dp), `:419` (ToolIcon 44 dp); `HistoryScreen.kt:183-190` (category row ~40 dp) | Under 48 dp. The Material `Button`/`TextButton` wrappers are fine (Material enforces 48 dp; `JadeKit.kt:120,134`). The back arrow also has no name, so TalkBack reads the glyph. | `Modifier.minimumInteractiveComponentSize()` or `sizeIn(minWidth=48.dp, minHeight=48.dp)` on each; label the back control (`contentDescription = "Back"`, `Role.Button`). |
| 10 | serious | 4.1.3, 3.3.1 | iOS+And | iOS `OnboardingFlow.swift:160,260-264,499`; And `OnboardingScreen.kt:301,314`, `:273` | Onboarding's save-failure message ("Could not save your budget") is plain text below the button, not announced; the button just appears to do nothing for a screen-reader user. The "Building your cycle…" lines change every 1.5 s with no announcement. | Announce the error and move focus to it; announce each building line or replace with one static line + progress. |
| 11 | serious | 3.3.4 | iOS+And | iOS Find & edit `JadeRootView.swift:283-296` (set category, don't count, file as); chat delete `AskSheet.swift:263-265`. And `FindEditScreen.kt:158-181`; chat delete `AskUI.kt:349` | Bulk edits to financial data (up to 500 rows, `CorrectionsUI.swift:222`) commit immediately with only a confirmation line; no Undo and no confirm (the single-merchant path does have Undo). Deleting a saved chat is one tap/swipe, no confirm, no undo. | Reuse the snapshot/`restoring` path the single-merchant fix uses (`JadeRootView.swift:403-412`) for bulk edits; confirm or Undo chat delete. |
| 12 | serious | 1.4.4, 1.4.10 | Android | Fixed heights: `JadeKit.kt:426` (PrimaryButton 54 dp), `:212` (FloatingSearch 54 dp), `:435` (RingButton 50 dp), `:193` (tab bar 72 dp, labels `:202` 11 sp `maxLines=1`), `:247` (PageTitle 34 sp `maxLines=1`); `OnboardingScreen.kt:347` (`Big` 44-72 sp, `maxLines=1`, no shrink), `:306` | Text is `sp` everywhere (pass), but the containers around it are fixed or single-line. At 200% a 17 sp label such as "I'll add data later" becomes 34 sp and needs two lines in a 54 dp box (clipped); tab labels clip at ~70 dp width; the 72 sp first-look budget overflows one line. All inferred from the layout maths; confirm at font scale 2.0. | `heightIn(min=)` instead of `height()`; allow 2 lines on buttons/tabs; use `autoSize` or `softWrap` for `Big`. |
| 13 | serious | 1.4.4, 1.4.10 | iOS+And | iOS `VerdictHero.swift:109-112,130`, `OverviewScreen.swift:230-243` (StatStrip, 3-4 equal columns), `OverviewCardsUI.swift:92-95`; And `VerdictHero.kt:47,62-67` | The hero figure (44 pt/sp) has no `lineLimit`/`minimumScaleFactor`, and the stat strip packs 3-4 money values into equal columns with a fixed `HStack`/`Row`. At 200% a figure like "€1,234" in a ~75 pt column is truncated or broken mid-number (inferred). No `dynamicTypeSize` cap or vertical fallback anywhere in these files. | `ViewThatFits`/`@Environment(\.dynamicTypeSize)` to stack the strip vertically from `.accessibility1`; `minimumScaleFactor` on the 44 pt figure. Android: `FlowRow` or a `Column` fallback at `fontScale > 1.3`. |
| 14 | serious | 1.4.11 | iOS+And | iOS `OnboardingFlow.swift:587-595` (`field`); And `JadeKit.kt:452` (`JadeField`); border at `JadeKit.kt:128` | Text-input boundaries rely on surface vs page: **1.15:1** light, **1.26:1** dark (needs 3:1); no border. Android `OutlinedButton` border is ink3 at 55%: **2.10** light / **2.75** dark. The 1px card hairlines are **1.36 / 1.41** but cards are not controls. | Give fields a 1px `ink3` border (ink3 vs bg is 4.59:1 light) or a darker fill. |
| 15 | minor | 1.3.1, 4.1.2 | Android | `VerdictHero.kt:35-69`, `OverviewScreen.kt:329-356` (PaceCard), `:187-194` | The verdict hero and Pace card are not grouped: TalkBack gets about 9 separate stops (label, "Day 12/30", amount, line, sub, strip cells). Sign/direction is still spoken because the "Over budget" label is its own node. The Pace chart has no node (text carries the same facts, inferred as adequate). iOS groups both (`VerdictHero.swift:136-137`, `OverviewCardsUI.swift:107,137`). | `Modifier.semantics(mergeDescendants = true)` plus a built `contentDescription` as on iOS. |
| 16 | minor | 1.3.1, 3.3.2 | iOS | `VerdictHero.swift:137` | The hero's spoken label omits the `sub` line ("€X left in total" / "of a €X budget"), the "Day x/y" chip and, when stale, the "as of <date>" text. The stale banner above it usually says it, but the hero's own date is lost. | Append `sub` and `asOf` to the label. |
| 17 | minor | 4.1.2 | iOS+And | iOS `OverviewCardsUI.swift:223-233`; And `OverviewScreen.kt:478-484` | Ledger folds expose no expanded/collapsed state (chevron has no label; on iOS the SF Symbol's auto-name "chevron down" may be read, inferred). | `accessibilityValue("expanded")` / `stateDescription`. |
| 18 | minor | 1.3.1 | iOS+And | iOS `HistoryScreen.swift:263` (TxRow); And `OverviewScreen.kt:374` | Direction is spoken only for money in ("+€4.50"); an expense is a bare "€12.30". `Find & edit` shows both signs (`CorrectionsUI.swift:267`, `FindEditScreen.kt:~146`). The Overview "Recent" row also has no hint that a tap changes the category. | Label rows "spent €12.30" / "refund €4.50"; add a hint "Change category". |
| 19 | minor | 2.4.6, 4.1.2 | iOS+And | iOS `CorrectionsUI.swift:133-141`; And `FindEditScreen.kt:185` | In the "Sort them out" / by-merchant lists each row's control reads "Choose" (iOS) or the current category name (Android) with no merchant in its name; the merchant is a sibling element. | Label the control "Choose category for <merchant>" or group the row. |
| 20 | minor | 3.3.4 | iOS+And | iOS `AskSheet.swift:228` (only the latest change is undoable); And `AskUI.kt:315` | The AI applies its action first and then offers Undo, and only for the most recent change; older ones read "Undo no longer available". The Flow 05 doc describes "a diff they approved". | Product call: either confirm before apply for destructive actions or keep an Undo history. Not an a11y-only fix. |
| 21 | minor | 1.4.1 | Android | `HistoryScreen.kt:188` | The current category in the picker is bold + accent colour only; no check, no selected state (iOS: check + `.isSelected`, `CorrectionsUI.swift:64-67`). | Add a check icon and `selectable(selected=)`. |
| 22 | minor | 1.3.1, 2.4.6 | iOS+And | iOS `OverviewCardsUI.swift:152,176`; And `JadeKit.kt:244-248` and section titles (`OverviewScreen.kt:384,446`) | Section titles ("Recent", "Spending") carry no heading trait/semantics (`heading()` appears nowhere in Kotlin; `isHeader` nowhere in the SwiftUI files read). Nav-bar titles on iOS are headers by default. | `.accessibilityAddTraits(.isHeader)` / `semantics { heading() }`. |
| 23 | minor | 1.4.4 | iOS | `OverviewCardsUI.swift:228,324-325,336`, `OverviewScreen.swift:267` | Icons set with `.system(size:)` do not grow with Dynamic Type. Micro-type at 9.5-11 pt (`OverviewCardsUI.swift:66,112`, `HistoryScreen.swift:249`) scales but starts very small. | `.font(.jade(...))` on symbols or `@ScaledMetric`; floor micro-type at 11-12 pt. |
| 24 | minor | 2.3.3 (AAA), 2.2.2 | iOS | `OverviewCardsUI.swift:223` (`withAnimation(.snappy)`), `JadeRootView.swift:257,277,308,328,331` (`.animation(.snappy)` on the banner), `OnboardingFlow.swift:607`, `AskSheet.swift:45` | These small animations do not read `accessibilityReduceMotion`. The named motion layer (`Motion.swift`, hero, rail, onboarding slide/tree) does, and is correct. | Wrap in `reduceMotion ? nil : ...`. |
| 25 | minor | 2.3.3 (AAA) | Android | `Motion.kt:38`, `OnboardingScreen.kt:97` | `motionOff()`/`still` read `ANIMATOR_DURATION_SCALE` once under `remember`, so a change while the app is open is not picked up. Compose's own animations follow the platform scale (inferred). | Read it in a `produceState` or recompute on resume. |
| 26 | minor | 1.4.1 | iOS+And | iOS `VerdictHero.swift:84-89`; And `VerdictHero.kt:28-33` | The hero's "fine" vs "thin" cue is the figure's colour only. In light mode `heroPos` D8EAB0 vs `heroInk` F2ECDD is **1.09:1**, in dark **1.82:1**, so the cue is invisible, and for the thin case no text says "thin". "Over" is carried by the label text, so that case passes. | Add a short text cue to the line for the thin case (the flow already wants a sentence under a floor), or drop the colour cue. |
| 27 | minor | 1.4.12 / advisory | iOS+And | iOS `OverviewScreen.swift:263`; And `OverviewScreen.kt:191` | The "In your accounts" line is `lineLimit(1)`/`maxLines=1`, so at large type the bank names are cut. iOS reads the full list in its label (`OverviewScreen.swift:276`); Android does not. | Allow 2 lines. |
| 28 | minor | 3.1.5 (AAA, advisory) | iOS+And | iOS `OnboardingFlow.swift:437-440`, `CorrectionsUI.swift:74,83,138`, `OverviewScreen.swift:371-401`; Android equivalents | Jargon for a money UI: "Autopilot", "cycle", "Money in is…", "Don't count these", "can't place", "Fix foreign-currency amounts". Footers explain most of them. | Plain-language pass with the copy owner; no code defect. |
| 29 | minor | 2.4.3 | iOS+And | iOS `OnboardingFlow.swift:70,76`; And `OnboardingScreen.kt:176` | Step changes swap the page with no focus move to the new title; where VoiceOver/TalkBack lands afterwards is device behaviour (inferred). | `AccessibilityFocusState` to the title / `UIAccessibility.post(.screenChanged)`; `requestFocus` on the heading. |
| 30 | minor | 1.4.3 | iOS+And | iOS `JadePalette.swift:18-20`; And `JadeTheme.kt:30,36` | Margins are thin: ink3 on the page is **4.59:1** light (needs 4.5), ink3 on the dark card **4.63:1**, dark `negative` on card **4.72:1**. Any hex nudge or Increase Contrast-off rendering could drop them under. No code responds to Increase Contrast (`colorSchemeContrast` appears nowhere). | Keep `verify_native_palette.mjs` as a gate; consider a slightly darker light-mode ink3. |

Positives worth keeping (so they are not regressed): iOS hero is grouped with a spoken label that puts "Over budget" before the figure (`VerdictHero.swift:136-137`); iOS Pace card is grouped with the chart hidden because the text states it (`OverviewCardsUI.swift:107,137`); category slice deltas carry "+"/"−" in text, not colour only (`HistoryScreen.swift:218`); iOS choice cards and category rows set `.isSelected` plus a glyph (`OnboardingFlow.swift:601-610`, `CorrectionsUI.swift:64-67`); the Customise sheet uses labelled up/down buttons instead of drag (`OverviewCardsUI.swift:260-270`); every `Motion.swift` effect is off under Reduce Motion; the Ask change diff persists with Undo (no timer) in the bubble; "Over budget" is a text label not a red number (`VerdictHero.swift:44`, `VerdictHero.kt` via `R.string.hero_over`); Android `AddMenu`/`ToolIcon` icon buttons carry content descriptions (`AddData.kt:70`, `JadeKit.kt:419`); Android Material `Button`/`TextButton` get 48 dp.

---

## 2. Contrast: arithmetic inputs

Ratio = (L1 + 0.05) / (L2 + 0.05), L = relative luminance of sRGB (linearised, 0.2126 R + 0.7152 G + 0.0722 B). Alpha overlays are composited first (shown as the final bg hex). Same hexes on iOS and Android; Android's hero has no light/dark special-casing, iOS `darkHero = true` yields the same colours (`JadePalette.swift:32-40`).

### Palette luminances (the inputs)

| Token | Light hex : L | Dark hex : L |
|---|---|---|
| bg | EFE7D7 : 0.8041 | 242321 : 0.0169 |
| surface | FBF7EF : 0.9326 | 353432 : 0.0344 |
| ink | 2B2A28 : 0.0232 | EDE4D2 : 0.7814 |
| ink2 | 55534E : 0.0867 | C4BAA8 : 0.4968 |
| ink3 | 6A675F : 0.1359 | A59D8E : 0.3407 |
| accent | 45522F : 0.0751 | B7C792 : 0.5299 |
| onAccent | F2ECDD : 0.8409 | 242321 : 0.0169 |
| positive | 4E6233 : 0.1059 | AFC283 : 0.4934 |
| negative | A8321F : 0.1070 | F2804F : 0.3488 |
| warn | 8A5A10 : 0.1275 | D9B98C : 0.5134 |
| hairline | E0D5C0 : 0.6724 | 4C4A47 : 0.0689 |
| hero | 45522F : 0.0751 | E7DCC8 : 0.7235 |
| heroInk | F2ECDD : 0.8409 | 242321 : 0.0169 |
| heroInk2 | D5D8C2 : 0.6715 | 4E4B45 : 0.0708 |
| heroChip | 56653D : 0.1162 | D8CCB5 : 0.6112 |
| heroPos | D8EAB0 : 0.7658 | 3E5226 : 0.0720 |
| heroWarn | FFDFA0 : 0.7657 | 7A4E0C : 0.0961 |
| stationBlue (onboarding) | 2E6E8E : 0.1369 | same |

### Flow 03 (Verdict / Overview) — all pass

| Pair | Need | Light | Dark |
|---|---|---|---|
| Hero label heroInk2 / hero (12 pt) | 4.5 | 5.77 | 6.40 |
| "Day x/y" heroInk / heroChip | 4.5 | 5.36 | 9.89 |
| Figure when fine, heroPos / hero (44 pt, large) | 3 | 6.52 | 6.34 |
| Figure when thin/over, heroInk / hero (44 pt) | 3 | 7.12 | 11.57 |
| Line under figure heroInk2 / hero (13 pt) | 4.5 | 5.77 | 6.40 |
| Stale "as of" heroWarn / hero (13 pt semibold) | 4.5 | 6.52 | 5.29 |
| Strip label heroInk2 / hero (11 pt) | 4.5 | 5.77 | 6.40 |
| Strip value heroInk / hero (14 pt) | 4.5 | 7.12 | 11.57 |
| ink3 / bg (cycle label, 12.5 pt) | 4.5 | **4.59** | 5.84 |
| ink / surface | 4.5 | 13.42 | 9.85 |
| ink2 / surface | 4.5 | 7.19 | 6.48 |
| ink3 / surface (12 pt subtitles, 9.5 pt Pace labels) | 4.5 | 5.29 | **4.63** |
| accent / surface ("See all") | 4.5 | 7.86 | 6.87 |
| positive / surface (income, refunds) | 4.5 | 6.30 | 6.44 |
| negative / surface (deltas, errors) | 4.5 | 6.26 | **4.72** |
| warn / surface | 4.5 | 5.53 | 6.67 |
| onAccent / accent (button labels) | 4.5 | 7.12 | 8.67 |
| accent / bg (text buttons) | 4.5 | 6.83 | 8.67 |
| "guilt-free" chip, positive over positive@14% on surface (10 pt) | 4.5 | 5.16 | 4.82 |
| Pace figure negative / positive on surface (23 pt, large) | 3 | 6.26 / 6.30 | 4.72 / 6.44 |
| Heavy-day / over bar, negative on surface (non-text) | 3 | 6.26 | 4.72 |

### Flow 01 (Onboarding) — failures in bold

Page = `bg` with the chapter tint at 13% (iOS `OnboardingFlow.swift:75`; Android `OnboardingScreen.kt:159` over `c.bg`, `MainActivity.kt:353`).

| Pair (composited bg hex) | Need | Light | Dark |
|---|---|---|---|
| Kicker, warn on warn@13% (L E2D5BD / D: 3C362F) | 4.5 | **4.08** | 6.40 |
| Kicker, stationBlue on blue@13% (L D6D7CE / D: 252D2F) | 4.5 | **3.87** | **2.50** |
| Kicker, positive on positive@13% (L DAD6C2 / D: 36382E) | 4.5 | 4.61 | 6.17 |
| Kicker, accent on accent@13% (L D9D4C1 / D: 373830) | 4.5 | 5.65 | 6.55 |
| "Tap to continue" ink3 on accent@13% | 4.5 | **3.80** | **4.41** |
| Field label ink3 on warn@13% (income steps) | 4.5 | **3.90** | **4.44** |
| Lede ink2 on warn@13% | 4.5 | 5.30 | 6.21 |
| Selected-choice sub-copy, onAccent@82% on accent | 4.5 | 5.41 | 5.76 |
| First-look 72 pt figure, positive on positive@13% (large) | 3 | 4.61 | 6.17 |
| Fixed-cost preview, negative on warn@13% (large) | 3 | 4.61 | 4.53 |
| Import-a-backup accent / bg | 4.5 | 6.83 | 8.67 |
| Field fill surface vs bg (non-text boundary) | 3 | **1.15** | **1.26** |
| Choice card unselected surface vs bg | 3 | **1.15** | **1.26** |
| Android OutlinedButton border ink3@55% vs bg | 3 | **2.10** | **2.75** |

Worked example, the worst case: stationBlue 2E6E8E (L 0.1369) over bg 242321 with 13% blue gives 252D2F (L 0.0248); ratio = (0.1369 + 0.05) / (0.0248 + 0.05) = 2.50.

### Flow 04 and 05 pairs — all pass

Ask user bubble onAccent / accent 7.12 / 8.67; error bubble negative / surface 6.26 / 4.72; search-bar placeholder ink3 / surface (Android) 5.29 / 4.63; caps header ink3 / bg 4.59 / 5.84; Android selected tab label accent on surface+8% ink (EAE7DF / 44423F) 6.80 / 5.53; unselected tab ink / surface 13.42 / 9.85; amount colours as in Flow 03. The disabled Ask/Continue labels (ink3 on a faint track) are exempt as inactive components.

### Category chart fills against the card (non-text, 3:1)

All 16 named categories and the custom/other fill pass in both modes (lowest: gambling light 3.11, shopping light 3.23, other light 3.37, gifting dark 4.11, fixed_costs dark 4.11). The **"Smaller categories"** slice fails: B9B1A2 on FBF7EF **1.99**, 6F6A62 on 353432 **2.32** (`JadePalette.swift:137`, `JadeTheme.kt:84`). That slice is the merged remainder in the History donut, which is off the four spine flows; flagged for the next pass. Categories also always sit beside a text label with the figure, so colour is not the only signal.

---

## 3. Per-flow pass / fail grid

`P` pass (seen in code), `F` fail, `Pt` partial, `?` needs a device. Numbers point to the findings above.

| Check | F01 iOS | F01 And | F03 iOS | F03 And | F04 iOS | F04 And | F05 iOS | F05 And |
|---|---|---|---|---|---|---|---|---|
| 1 Text contrast | F (6) | F (6) | P | P | P | P | P | P |
| 1b Non-text contrast | F (14) | F (14) | P | P | P | P | P | F (14) |
| 2 Dynamic Type / font scale | Pt (13, 23) | F (12, 13) | Pt (13, 23) | F (12, 13) | Pt (23) | Pt (12) | Pt (23) | F (12) |
| 3 Screen reader | F (4, 7, 10) | F (2, 3, 7, 9, 10) | Pt (16, 17, 22) | F (2, 15, 17) | Pt (5, 18, 19) | F (2, 19, 21) | F (1) | F (1, 2, 7) |
| 4 Touch targets | F (8) | F (9) | F (8) | F (9) | F (8) | F (9) | F (8) | F (9) |
| 5 Motion / Reduce Motion | P (24 minor) | P (25 minor) | P | P | P | P | P | P |
| 5b Reduce Transparency | P (no custom materials; system glass `?`) | n/a | P | n/a | P | n/a | P | n/a |
| 6 Colour not sole signal | P | F (3) | Pt (26) | Pt (3, 26) | P | F (21) | P | P |
| 7 Cognitive / irreversible | Pt (28) | Pt (28) | P | P | F (11) | F (11) | Pt (11, 20) | Pt (11, 20) |

Notes on the grid. F01 "Motion" passes because the slide, tree and both beats honour Reduce Motion / animator scale 0. F03 Motion passes (`riseIn`, `drawOn`, `deltaFlash`, `numericText` all gated: `Motion.swift:21-65`, `VerdictHero.swift:115`, `Motion.kt:38-76`). Reduce Transparency: nothing in `JadeUI` uses a `Material` or `glassEffect`; the tab-bar bottom accessory that hosts the Ask bar is system-drawn (`JadeRootView.swift:1083`) and needs a device check; Android has no equivalent setting.

---

## 4. Not checked (needs a device, or out of reach of a static read)

1. **Actual VoiceOver and TalkBack reading order and phrasing.** Whether "€1,234.56" is voiced as an amount in each locale (the app formats with the phone's locale, `AskContext.swift:192-196`, so a German format "1.234,56" under an English voice may misread); how U+2212 "−" in `Money.text` is spoken; whether SF Symbol names (e.g. "chevron down", "questionmark circle") are read inside buttons.
2. **Blocker-candidates to settle on a device:** (a) Android onboarding goal step with TalkBack, can a user tell which cards are on (finding 3); (b) Ask on both platforms, does a screen-reader user find the reply without an announcement (1); (c) iOS Undo toast within 6.5 s with VoiceOver (5); (d) Android back control and the first-look 72 sp figure at font scale 2.0 (9, 12).
3. **Real overflow at 200% and AX5.** Findings 12 and 13 are layout arithmetic; no screenshot at large type was taken. Android 14+ non-linear font scaling reduces growth of large `sp`, which I did not model.
4. **Focus and screen-change behaviour** after onboarding steps, sheet presentation and dismissal, and the keyboard covering the composer (29).
5. **Flow 01 §9, the per-screen "note from Jade" with VoiceOver announcing it and Dynamic Type never truncating it.** I found no implementation in either app (grep for note/coach patterns in `native/`), so it is untestable, not passed. If it has not shipped, that spec line is an open item for the Product Owners.
6. **Off-spine, seen in passing, not assessed:** `SwipeAction` (`JadeKit.kt:354-377`, used in `ModulesScreens.kt:156,203,313,359,400`) is drag-only with no single-pointer alternative (2.5.7, AA in 2.2), and its white label on the dark-mode `negative` is **2.63:1** (6.69 light). `RhythmRail`/`SpentRow` (`OverviewScreen.swift:288`, `OverviewCardsUI.swift:26`) are defined but not placed on Overview, so I did not grade them; the rail's only text alternative is a heavy-day count.
7. **Increase Contrast, Bold Text, Differentiate Without Colour, Button Shapes** (iOS) and high-contrast text (Android): no code reads them (`colorSchemeContrast`, `legibilityWeight`, `differentiateWithoutColor` absent); behaviour with them on needs a device.
8. **Login, bank-consent web view, paywall, widget, Siri/Shortcuts** — outside the spine. Also not checked: language tagging, text spacing (1.4.12), orientation, and whether EN 301 549 v3.2.1 includes WCAG 2.5.8 (a 2.2-only criterion).
9. **Sources.** No outside-world claims beyond WCAG criterion numbers and names, from memory of the WCAG 2.2 text; not re-fetched today. Treat criterion numbers as references to verify against https://www.w3.org/TR/WCAG22/ before they go into a compliance statement. Nothing here is a legal opinion on the EAA; Legal should own that.
