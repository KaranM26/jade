# a11y re-application: verification report (2026-12-21)
Verdict: PASS WITH CONCERNS

| Check | Result | Evidence |
|---|---|---|
| A swift test | PASS (env noise only) | swifttest-full.txt: 666 tests / 115 suites, 9 issues = 8 in CategoriseCorpusTests (A,B,C,D x2) + 1 in DemoTests:156 (StoreError .keychain(-25320) in sandbox; JadeCore keychain, untouched by this UI-only diff; not re-run on a clean baseline). fiveThousandLinesAreFast PASSED (1028 ms). |
| B contrast | PASS | contrast.txt / contrast.py (palette read from JadePalette.swift). All kickerInk and ink2 >= 4.5 in all 8 chapter x mode cells. Lowest: positive light 4.60 (kicker, untouched), accent ink2 light 5.16. |
| C render | PARTIAL | PNGs below. No clipping/overlap seen at default size. AX5 NOT verifiable on macOS (all default vs AX5 PNGs byte-identical; Hanken custom font does not scale in ImageRenderer on macOS). Dark PNGs are light-palette colours (Jade.dyn is UIKit-only) so they check layout only. OnboardingFlow.step is private @State: fixed-costs step unreachable; welcome rendered (body empty in ImageRenderer) + a labelled REPLICA of the fixed row. TextFields render as placeholders in ImageRenderer. |
| D static | PASS | No hard-coded "Jade" in added lines (all via Brand.name). Every new String(localized:)/accessibilityLabel/Text literal has a "de" entry (24 literals checked; the one script MISS "Monthly income (%@))" was a regex artefact, real key present: "Monatliches Einkommen (%@)"). xcstrings valid JSON (1786 keys, +50/-0 lines, 5 new keys). |

## B detail (bg + 13% tint)
light warn       bg#E2D5BD  kicker ink2 5.29  ink2 5.29   (warn-as-text 4.07 -> comment's 4.08 holds, rounding)
light stationBlue bg#D6D7CE kicker ink2 5.30  ink2 5.30   (blue-as-text 3.88 vs comment 3.87, rounding)
light positive   bg#DAD6C2  kicker positive 4.60  ink2 5.25
light accent     bg#D9D4C1  kicker accent 5.64    ink2 5.16
dark warn        bg#3C362F  kicker warn 6.38  ink2 6.19
dark stationBlue bg#252D2F  kicker ink2 7.33  (blue-as-text 2.50, matches comment)  ink2 7.33
dark positive    bg#36382E  kicker positive 6.19  ink2 6.23
dark accent      bg#373830  kicker accent 6.53  ink2 6.15
Comment numbers still hold (+-0.01). Comment says ink2 ">= 5.17": true for the cells it uses (5.29/5.30); accent-tint ink2 is 5.16 but accent kicker does not use ink2.
Remaining ink3 in OnboardingFlow: disabled button label (191, exempt), xmark/lock/chevron icons (non-text, ~3.8:1 vs 3:1 needed). No small ink3 text left on the tinted page.

## Concerns (not failures)
1. git index: AskSheet, JadeRootView, OnboardingFlow are still unmerged (UU, stages 1/2/3 in `git ls-files -u`); no conflict markers in the files. Needs `git add` of those three before commit.
2. DemoTests keychain failure not proven pre-existing (could not run baseline without stash/worktree). Expected sandbox noise.
3. target44 negative padding: hit area beyond layout bounds, and AX5 / on-device hit-testing, are NOT verified here (needs simulator). Overlap by geometry: ExtraPay .added buttons have 24 pt spacing; ReviewCard/ExtraPay offer pill uses v=4.5 on ~36 pt pill, no neighbour within 4.5 pt vertically.
4. OnboardingFlow back button now 44x44 (was 28x28): layout grows 16 pt in the bars/header row; not seen rendered.

## PNGs (all in /private/tmp/claude-501/s/582382986268/scratchpad/a11y-verify/)
extrapay-offer|extrapay-added|review|banner|onboarding|fixedrow-replica  -{light,dark}-{default,AX5}.png
Harness: render/Tests/RenderTests/RenderTests.swift (scratch only, source untouched).
