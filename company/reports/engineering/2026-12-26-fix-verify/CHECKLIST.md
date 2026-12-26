# Checklist: uncommitted fixes on 39cb8cee (Design 2026-12-26 setup check)
Root: ~/Developer/jade/.claude/worktrees/co-security-f72b20/native/ios/JadeApp  (S=Sources, T=Tests)
Each item is pass/fail. Evidence = file:line or command.

## 1 Face ID offer after a door (S/JadeUI/JadeRootView.swift)
1.1 Line ~240 sets lockAfterDoor = (rail != nil) BEFORE the switch; rail nil still calls offeringLock=true directly (~245).
1.2 .task offer (~740) is gated by !lockAfterDoor.
1.3 onChange of [connecting, importingStatement, adding] (~749) only offers once all three are false.
1.4 bank -> import hand-off: connecting=false + importInstead=true (~724); importingStatement set in onDismiss (~721). PASS needs the onChange guard to cover importInstead or the delay to be provably > dismiss time. (Suspect: guard ignores importInstead; 700 ms is a race.)
1.5 Kill with lockAfterDoor true: @State resets false; relaunch .task offers if offerDue. PASS needs offerDue to stay true until the sheet is actually shown/answered.
1.6 No path leaves lockAfterDoor true forever: enumerate exits (sheet never opens, offerDue false, recap non-nil, offering while another sheet open).
1.7 Importer onDone -> offerImportReview may open a sheet while lock offer fires; check overlap.
## 2 Largest text (S/JadeUI/OnboardingFlow.swift)
2.1 title(): .dynamicTypeSize(...accessibility1) + .isHeader trait.
2.2 billRow and Add-a-bill button: ...accessibility2.
2.3 door(): big => VStack icon over text, no chevron; else unchanged.
2.4 Other places that can break words: grep onboarding for fixedSize/lineLimit/frame(width:) in choice cards, field(), sumRow, nudges, menuField; list uncapped ones.
## 3 Payday.rule income 0 (S/JadeCore/Payday.swift:24-)
3.1 Fallback = max of non-excluded kind nil/"income" entries, same as PaydayStart (compare code).
3.2 Test skippingIncomeNoLongerMakesANormalMonthALoss passes AND fails on the old code (mutation M1: revert guard).
3.3 NativeDivergenceTests change (income 0 arrivals): new expectations justified, old expectation was a limitation not a contract; check the JS/web counterpart (web/app.html payday learn) to see whether web used income 0 -> no learning (vector tie?).
3.4 PilotFixesGroup3 25th->27th change justified: with typed income the same data yields 27 (compare adjacent test).
3.5 A small non-salary income (refund with kind nil, transfer kind) must not become the yardstick when a larger salary exists; and when ONLY small amounts exist.
3.6 Mutations: M1 revert to `income > 0` guard; M2 drop `excluded` filter; M3 drop kind filter; M4 min instead of max. Each must turn >=1 test red, else gap.
## 4 Should-fixes
4.1 Widget (JadeWidget.swift:~190): bar + "Spent of" hidden when budget==0, footer kept.
4.2 Settings Budget: "No plan yet" when !hasPlan; hasPlan == income>0; stability/gap pickers write via budgetFields.
4.3 budgetFields writes .null for nil; settingProfileFields stores JSON null (AskActions.swift:791: v.any) -> Profile decodes null as nil. Test settingsChangesHowSteadyAndGap.
4.4 Country / month-start use menuField (whole box, 44pt min height, accessibility label+value).
4.5 plan title "Your plan" when !hasPlan.
4.6 Keyboard toolbar "Done" present, iOS only, clears focus.
4.7 Overview: SetupCard hidden when model.noPayments.
## 5 Small
5.1 cardDoor set for .card, passed as title, reset in onDone and onCancel. Swipe-down dismissal of sheet does NOT reset it (check).
5.2 "Choose a file" .tint(Jade.accent).
5.3 New bill: focus .bill(i) set; bill amount field shows cur sign.
5.4 Picker text centered (choice cards: big ? .leading : .center).
5.5 Check tick accessibilityHidden.
5.6 xcstrings DE: frei verfuegbar x3, "Add balance" -> Kontostand, plurals, "Mein Monat beginnt am", "Wie regelmaessig kommt es?", "Kommt rein, etwa" -- each present in file.
5.7 Every NEW key in the diff has a de value with state translated, and %lld/%@ placeholders match the key. Script: parse xcstrings, diff key set vs HEAD.
5.8 Keys used in new Swift code but missing from the catalog (Done, How steady is it?, Steady, Varies, Very irregular, No, Family, Gap: savings, Add a card statement, Not answered...). Script: extract literals, look up.
5.9 Plural keys: "tracking \(n) holdings" interpolation type is Int -> %lld matches.
## 6 Consistency
6.1 English "Dec 1" date untouched (git diff has no hunk on date formatting).
6.2 ANDROID_PENDING.md not in diff; list what it should gain.
6.3 git diff shows no stray files; no personal data in new tests.
## 7 Suites
7.1 Full `swift test` 754 expected, one suite at a time (individually: PilotFixesGroup3Tests, ShorterSetupTests, CashTests, then full).
