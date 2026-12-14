# Verifier: a11y serious-five (uncommitted diff, worktree co-engineering-7c0ed6) - 2026-11-04

Method: static only (no Gradle, xcodebuild, simulator). Diff saved to the session scratchpad; contrast recomputed by script
(/private/tmp/claude-501/-Users-karanmody-Documents-Finance-finly-cloud--claude-worktrees-co-engineering-7c0ed6/85b6bc89-3b14-4378-9fb6-c38488e22cca/scratchpad/contrast.py, run with python3 -I from native/).
Paths below are relative to native/. K = android/app/src/main/kotlin/app/finly/mobile, I = ios/JadeApp/Sources/JadeUI.

## Overall: PASS WITH CONCERNS. No FAIL found statically. Nothing was compiled, so "it builds" is NOT verified.

## FAIL
None.

## CONCERN (ranked)
C1 iOS target44 negative padding (I/A11y.swift:17-19). Layout height = max(natural,44) - 2*v. When the natural height exceeds 44-2v
   (Dynamic Type above default: 13 pt text with v=13 is fine at ~16 pt natural, not at ~24 pt) the drawn content is larger than the
   layout box, so it overlaps its neighbours by up to v pt each side. Inferred from SwiftUI layout rules, not run.
C2 iOS stacked hit areas overlap: WelcomeBackCard, I/OverviewScreen.swift:358 and :361, VStack spacing 8, both v=13. Hit areas overlap ~18 pt
   (gap 8 < 2x13); SwiftUI gives the overlap to the later sibling, so "Show the old numbers anyway" keeps ~26 pt, not 44 (only when onFresh exists).
   "Show the old numbers" also reaches ~5 pt into the capsule above (:354). Inferred.
C3 Android Bubble merge hides Undo (K/AskUI.kt:318-320, Undo at :326). Row has semantics(mergeDescendants=true){contentDescription=who+text+diff lines}.
   The Undo TextButton is merged into that node (no separate focus stop; its onClick becomes the bubble's). The spoken description does not contain
   the word "Undo" or the "Reverted / Undo no longer available" line. Whether TalkBack reads text as well as contentDescription: INFERRED, I could not confirm.
   iOS handles this properly with a named custom action (I/AskSheet.swift:250). Suggest an explicit customActions entry or leave Undo un-merged.
C4 Android contentDescription on BasicTextField (K/JadeKit.kt:463). Compose puts it on the same semantics node as the editable text
   (the modifier chain is on the one text-field layout node). What TalkBack then says for the typed value is INFERRED, not confirmed: Compose
   hands the platform node both a contentDescription and the field text; TalkBack for edit fields normally speaks the text, but some versions
   speak the contentDescription instead. No Compose sources in the gradle cache to check. Needs a device test: type "abc", swipe away and back.
C5 Android field names are still the placeholder for two fields (K/JadeKit.kt:463 uses label ?: placeholder; K/OnboardingScreen.kt:233-234):
   fixed-cost name field is named "What", amount "Amount". iOS names them "Name"/"Amount". "What" is a weak name. Name field "First name" and
   Ask "Search or ask <app>" are acceptable. Same string on every fixed-cost row on both platforms (no row index).
C6 Android Ask announcement omits applied-change diff lines (K/AskUI.kt:221-222 sends reply text only). iOS appends them (I/AskSheet.swift:70-72). Parity gap.
C7 Android Role.Checkbox with selectable (K/OnboardingScreen.kt:370, K/JadeKit.kt:116): sets selected, not a toggle state, so TalkBack likely says "selected",
   not "checked" (inferred). Spec asks for selected state, so acceptable; toggleable would be more exact.
C8 Layout shifts (cosmetic): iOS back button 28 to 44 pt grows the header (I/OnboardingFlow.swift:127); Android back row 40 to 48 dp and the ‹ text is now 48 dp wide
   (K/OnboardingScreen.kt:180-181). iOS elsewhere uses the negative-padding trick to avoid this.
C9 Over-reach (small, defensible): iOS target44 also applied to SummaryCard buttons, SearchResults "Clear", Bubble "Undo" (not in rows #8/#9);
   Android: tapping the notice now dismisses it for sighted users too (K/MainActivity.kt:413); `bounceClick` now defaults to Role.Button for every caller (K/JadeKit.kt:109);
   iOS aiNote text colour no longer differs between placeholder note and AI note (I/OnboardingFlow.swift, line ~480). I also saw no `heading` roles etc. (not in scope).
C10 VoiceOver toggled mid-banner / mid-beat is not handled (checked once at start: I/JadeRootView.swift:393, I/OnboardingFlow.swift:246). Edge case only.
    Under VO the banner stays until Undo, the "Dismiss" custom action (I/JadeRootView.swift:390) or the next banner; it cannot be swiped away. Dismiss is reachable
    because BannerView is one combined element (I/CorrectionsUI.swift:57), so the action attaches to it. Not a "never goes away" bug.
C11 Not verified: compile. Kotlin imports/signatures read as correct (size, Role, selectable, Icon, getValue/setValue all present; duplicate identical imports are warnings);
    Swift uses AccessibilityNotification (iOS 17+; package floor is 26.1, ios/JadeApp/Package.swift:22). A11y.swift is picked up by the SwiftPM target (no pbxproj entry needed).

## Checklist

### Item 1 Ask replies announced; bubbles grouped
- PASS iOS announce reply: I/AskSheet.swift:69-73 (A11y.announce at I/A11y.swift:12 = AccessibilityNotification.Announcement); wait state :68.
- PASS Android Polite live region: K/AskUI.kt:221-223 (LiveRegionMode.Polite on a 1 dp node, content = "reading" while inflight else reply).
- PASS grouping: iOS I/AskSheet.swift:248-250 ("You said: %@" / "%@ said: %@" with Brand.name); Android K/AskUI.kt:318-320 (as_said_you / as_said_app with app_name).
- CONCERN C3, C6.

### Item 2 Android roles + selected state + non-colour cue
- PASS role on all bounceClick users: K/JadeKit.kt:109 (default Role.Button). New bounceSelect K/JadeKit.kt:116 (selectable).
- PASS tab bar Role.Tab + selected: K/JadeKit.kt:209. Segmented RadioButton: K/JadeKit.kt ~398-401. Pick/FloatingSearch Button: K/AskUI.kt:~309, K/JadeKit.kt:~226.
- PASS onboarding Choice: role + selected + CheckCircle/RadioButtonUnchecked glyph, K/OnboardingScreen.kt:370-380; multi (goals :214, modules :276) = Checkbox.
- PASS History category picker: K/HistoryScreen.kt:189 (RadioButton, selected) + Check icon :195.
- PASS Fold expanded/collapsed: K/OverviewScreen.kt:483-484 with new strings a11y_expanded/collapsed.
- CONCERN C7.

### Item 3 Onboarding contrast
- Hexes: JadePalette.swift:16-26 and JadeTheme.kt:29-40 compared by the script; all six used tokens identical across platforms.
- PASS ink2 on the 13% tinted page (composited, rounded to 8-bit as Design did), min 5.17 (light accent page 5.172); others 5.26-7.31. Matches spec "at least 5.17".
- PASS chapter colours, recomputed: light positive 4.61, light accent 5.65, dark warn 6.40, dark positive 6.17, dark accent 6.55 (all exact match). Without 8-bit rounding the values come out 0.01-0.02 lower (4.60 / 5.64 / 6.38 / 6.19 / 6.53): rounding explains Design's figures; both >= 4.5.
- Spec failing pairs, same script: light warn 4.08, light stationBlue 3.87, dark stationBlue 2.50 -> fixed to ink2 = 5.30 / 5.29 / 7.31.
- PASS helper matches spec: iOS I/OnboardingFlow.swift:94-100 (warn: dark = warn, light = ink2; blue steps connect/concierge/modules = ink2; else tint). Android K/OnboardingScreen.kt:99 (blue -> ink2 both modes; warn && !dark -> ink2; else tint). Step-to-tint map matches (I:84-91, K:133-138).
- PASS small ink3 -> ink2: iOS I/OnboardingFlow.swift:171 (Tap to continue), ~419, ~463, ~515, ~566, 600; Android K/OnboardingScreen.kt (fixed_none, ob_look_title, ob_build_note, ob_tap_on); no ink3 text remains on Android's onboarding page. iOS leftovers: :178 disabled button (exempt), :413/:494/:613/:637 icons (non-text).

### Item 4 No auto-advance / banner / notice
- PASS iOS beats: I/OnboardingFlow.swift:246 (guard !reduceMotion, !A11y.voiceOver -> bar full, tap continues; "Tap to continue" still shown).
- PASS Android beats: K/OnboardingScreen.kt:124-127 (listener), :169-172 (still || touchExp -> no timer).
- PASS iOS banner: no timer I/JadeRootView.swift:393; announced :403; dismissible :390. (C10)
- PASS Android notice stays: K/MainActivity.kt:412; tap dismisses, labelled with R.string.dismiss :413.

### Item 5 Field names, targets, back label
- PASS iOS fields (all six): name :329, income :363, fixed name/amount :405/:411, concierge :464, Ask I/AskSheet.swift:113.
- PASS Android: JadeField names from label else placeholder (K/JadeKit.kt:463); visual Texts cleared (:470, :472) so no double read. CONCERN C4, C5.
- clearAndSetSemantics check: only the label and placeholder Texts of JadeField, both duplicated into the field's contentDescription. Nothing else hidden. Case label != null and placeholder "0": the "0" hint is no longer spoken; acceptable.
- PASS iOS targets: back :127 (44), remove :413, capsules/text buttons OverviewScreen.swift:354,358,361,402,403,435,436,471,472,480,481; OverviewCardsUI.swift:154,336; AskSheet.swift:120; CorrectionsUI.swift:24,140. Change/Undo 24 pt apart (:479). CONCERN C1, C2.
- PASS Android targets: back K/OnboardingScreen.kt:181, Import again K/OverviewScreen.kt:219, See all :390, close :412, Fold :484, Segmented (48 dp row, K/JadeKit.kt ~391-401), chips :242, ToolIcon :436, category row K/HistoryScreen.kt:190. Android uses real layout growth (minimumInteractiveComponentSize), so no overlap.
- PASS Android back labelled: K/OnboardingScreen.kt:179,181 (bk_back, Role.Button).

### Rules
- PASS xcstrings valid JSON (1500 keys). 5 keys added, 0 removed, 0 changed: "Name", "Anything else on your mind?", "You said: %@", "%@ said: %@", ", Undo available" - every one has a "de" unit, state translated. Every other literal the diff uses already exists with "de" (checked by script, incl. "Search or ask %@", "Dismiss", "Amount", "Monthly income (%@)").
- PASS Android strings.xml both files well-formed, no duplicate names; new names as_said_you, as_said_app, a11y_expanded, a11y_collapsed present in values/ and values-de/; reused bk_back, dismiss, close, as_reading exist in both. (51 older base-only names are pre-existing, not from this diff.)
- PASS no hardcoded "Jade" in any added line (grep); app name via Brand.name / %1$s with app_name.
- PASS no new dependencies: no build.gradle.kts, libs.versions.toml, Package.swift in the diff.
- PASS no files outside native/ios and native/android; no web/ changes (git status/diff --stat).
- Parity: all five items on both platforms. Justified differences: row 3 is Android-only (selected cue), iOS already had it; iOS banner vs Android notice are different widgets. Unjustified: C5 (labels), C6 (diff lines), C3 (Undo).
