# Engineering · 2026-11-04 · Design's five serious a11y items (native iOS + Android)

**Commit:** `claude/co-engineering-7c0ed6@be5908d`. 16 files, native only. Not merged, not pushed. **Rollback:** `6a9dbb2`.
**Spec:** design-reports/2026-11-03-a11y-baseline-spine/README.md, rows 1-9 and 21. That report is in the notes folder, not on branch co-design-2c8ffb.

| # | Item | iOS | Android |
|---|---|---|---|
| 1 | Ask announced (4.1.3) | `AccessibilityNotification.Announcement` for the wait and the reply, including change lines; bubble = one element, "You said:" / "<app> said:", Undo as a custom action | polite live region for the wait and the reply; bubble words and change lines are one node, **Undo stays its own stop** (fixed after verifier concern 3). Gap: the live region does not include the change lines |
| 2 | Roles + selected (4.1.2, 1.4.1) | already had glyph + isSelected | `bounceClick(role = Button)`, new `bounceSelect`; tabs `Role.Tab`, Choice Checkbox/Radio + check glyph, Segmented, History picker check + selected, Fold expanded/collapsed |
| 3 | Onboarding contrast (1.4.3) | ink3 → ink2 on the tinted page; `kickerInk` | same rule, `kickerInk` |
| 4 | Time limits (2.2.1) | beats do not auto-advance while VoiceOver runs; undo banner stays and is announced, with a Dismiss action | beats do not auto-advance with touch exploration on (live listener); the 8 s notice stays and gets tap-to-dismiss |
| 5 | Names + targets (1.3.1, 3.3.2, 2.5.8) | every onboarding and Ask field labelled; `target44` on the listed controls; the two stacked WelcomeBack buttons use a real 44 pt frame, so they no longer overlap | JadeField spoken name (`name` > label > placeholder; fixed-cost name says "Name", not "What"); back labelled + 48 dp; `minimumInteractiveComponentSize` on the listed controls |

**Evidence**
- `swift test`: 550/550. The timing test failed once under parallel load; it passes alone in 0.9 s.
- xcodebuild: pass. Gradle `:core:test :app:assembleDebug`: pass (rerun after the follow-up fixes).
- Fresh simulator, rendered contrast from pixels (`pxcontrast.py`): label 5.17:1, kicker 5.65:1, matching the computed values. The beat still auto-advances with VoiceOver off (no regression).
  - Shots: `ios-onboarding-name.png`, `ios-beat-then-goals.png`.
- Throwaway emulator, demo data: `android-demo-overview-uiautomator.xml` (`a11ydump.py`). "See all" is now class Button.
- `verifier.md`: PASS with concerns. Concerns 2, 3 and 5 are fixed above (build-verified, not re-run by the verifier).

**Not verified / open**
- Nothing was run with VoiceOver or TalkBack on. The simulator has no VoiceOver, and the emulator image was not set up for TalkBack. Device check needed: announcements, the banner staying, field names reading the typed value (verifier concern 4), Checkbox saying "selected" rather than "checked".
- Android "See all" reports 29 dp tall: its parent row caps the height, so `minimumInteractiveComponentSize` only widens it. Compose's hit test likely still expands touches to 48 dp (inferred). The fix is to lift the row's height.
- iOS `target44` uses negative padding and may let text overflow neighbours at very large Dynamic Type (verifier concern 1, inferred).
- Android live region lacks the change lines (verifier concern 6).
- Off-scope, found in passing:
  - The iOS welcome badge still draws the old slate-green leaf, not Canopy light.
  - The Android login buttons expose no role. They are clickable Views, outside this slice.
