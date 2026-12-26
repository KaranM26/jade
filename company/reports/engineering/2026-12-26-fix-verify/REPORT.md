# REPORT: uncommitted fixes on 39cb8cee
Verdict: PASS with 4 findings to fix or accept. Full suite: "Test run with 754 tests in 123 suites passed". No source edited (git status = the same 14 files).
Mutation copy deleted. Not checkable without a simulator: Dynamic Type layout, focus on new bill, Menu hit area, Face ID sheet ordering at runtime.

FINDINGS (priority order)
F1 Weak: lock offer race on the bank -> "import instead" hand-off (JadeRootView.swift:749-757, 721-724). onChange waits a fixed 700 ms and ignores importInstead. If the bank sheet's onDismiss (which sets importingStatement) lands later than 700 ms, the lock is offered between. Fix: add `!importInstead` to both guards.
F2 Weak: the lock offer (700 ms after the door closes) can collide with the import review sheet (offerImportReview, after async convertForeign/autoCategorize, JadeRootView.swift:287,1039). Two sheets, one may be dropped or stacked. Unverified at runtime.
F3 Bug (minor): cardDoor is reset only in onDone/onCancel (JadeRootView.swift:287-288). Swipe-down dismissal of the importer sheet (no interactiveDismissDisabled) leaves it true, so a later plain "Import a statement" is titled "Add a card statement".
F4 Test gap: the new fallback's filters are unpinned. Mutations M2 (drop excluded filter), M3 (drop kind filter), M4 (max -> min) all left every shipped test green. Behaviour is correct (my probe tests, on a copy, passed on the real code and killed M2/M3/M4); add them to PaydayTests.

ITEMS
1 Face ID after door
- 1.1 PASS lockAfterDoor = (rail != nil) at :240; rail nil offers at once (:245).
- 1.2 PASS .task gated by !lockAfterDoor (:740).
- 1.3 PASS onChange offers only when connecting, importingStatement, adding are all false (:749-756).
- 1.4 PARTIAL see F1. importInstead is not consulted.
- 1.5 PASS killed with flag true: @State resets; offerDue = !asked && !enabled && biometrics && data (AppLock.swift:43), asked is set only by declineOffer, so relaunch offers once more. Fine.
- 1.6 PASS no permanent stuck found: every door sheet's close flips its bool, which fires onChange; offerDue false just clears the flag. Residual: if a door sheet never presents, the flag stays true until relaunch (not seen in code).
- 1.7 see F2.
2 Largest text
- 2.1 PASS OnboardingFlow.swift:470-471 title: ...accessibility1 + .isHeader.
- 2.2 PASS :431 billRow ...accessibility2; :~284 Add-a-bill button ...accessibility2.
- 2.3 PASS door(): big => VStack(icon, name, tag), no chevron (:528-545); else HStack with chevron.
- 2.4 NOT FULLY: doorName, choice labels, menuField value, sumRow labels, nudge text have no cap and only wrap at spaces. A German compound (e.g. Kreditkartenabrechnung) can still break at accessibility3+ in doors and choice cards. Not rendered; flag for a Design look.
3 Payday.rule income 0
- 3.1 PASS Payday.swift:27-33 same filter as PaydayStart (:71): non-excluded, kind nil or "income", max amount, floor = base*0.5.
- 3.2 PASS skippingIncomeNoLongerMakesANormalMonthALoss passes; M1 (revert fallback) fails it and payOnThe25th27th27thWithoutIncomeTypedIn.
- 3.3 PASS NativeDivergenceTests PaydayTests:862-863 old expectation (arrivals empty at income 0) was the bug, not a contract. Web has no payday-learning (grep of web/app.html finds none), so no JS vector is affected. M1 fails both new lines.
- 3.4 PASS the 25 -> 27 change: with income typed the same pays give 27 (test above it), so the old 25 was the bug's artefact. No regression hidden.
- 3.5 PASS in probe: small refund (100, kind nil) beside a 3000 salary is not the yardstick and not an arrival; excluded 9000 and kind "transfer" 9000 do not hide the salary. LIMITS (same as PaydayStart, unchanged): a large undecided one-off (9000, kind nil) hides the real salary; a lone small credit (40) is treated as salary.
- 3.6 mutations M1 killed; M2, M3, M4 survived the shipped tests (F4).
4 Should-fixes
- 4.1 PASS JadeWidget.swift:190-195 bar and "Spent of" only when budget > 0; footer kept. Not rendered.
- 4.2 PASS SettingsPagesUI.swift:126 "No plan yet" when !hasPlan; hasPlan = income > 0; both pickers added (:89-101).
- 4.3 PASS budgetFields writes .null for nil (SettingsEdit.swift:76-77); settingProfileFields stores the null (AskActions.swift:791-797, v.any), it does not drop the key; test settingsChangesHowSteadyAndGap reads both back as nil. Passes.
- 4.4 PASS Country and month-start use menuField (OnboardingFlow.swift:494-509): whole box, minHeight 44, label+value for VoiceOver.
- 4.5 PASS title is "Your plan" when !d.hasPlan (:304); key present with de "Dein Plan".
- 4.6 PASS Done keyboard toolbar (:55-58), iOS only; key "Done" -> "Fertig".
- 4.7 PASS OverviewScreen.swift:103 `if let setup, !model.noPayments`.
5 Small
- 5.1 PASS title passed and reset in onDone/onCancel; see F3 for swipe dismissal.
- 5.2 PASS StatementImportSheet.swift:82 .tint(Jade.accent).
- 5.3 PARTIAL currency sign shown (OnboardingFlow.swift:~413); focus = .bill(count-1) set in the same action as the append (:279). Whether focus lands before the row exists needs a simulator; removing a bill above shifts indices (cosmetic).
- 5.4 PASS choice labels centred unless big (:451).
- 5.5 PASS tick accessibilityHidden (:342).
- 5.6 PASS de values in the catalogue: "Add balance" -> Kontostand, "My month starts" -> Mein Monat beginnt am, "How steady is it?" -> Wie regelmäßig kommt es?, "In, about" -> Kommt rein, etwa, three "sicher verfügbar" -> "frei verfügbar"; no "sicher verf" left anywhere. Note "Add balance" is also the button text (SavingsUI.swift:171) and now a bare noun; as you specified.
- 5.7 PASS 8 new keys, all state=translated with matching placeholders: Your plan, Not answered, Monthly gap covered by, No plan yet..., tracking 1 holding, tracking %lld holdings, 1 holding, %lld holdings.
- 5.8 PASS the other new literals (Done, Steady, Varies, Very irregular, No, Family, Gap: savings, Add a card statement, How steady is it?) already exist with de values.
6 Consistency
- 6.1 PASS no date-format hunk in the diff.
- 6.2 ANDROID_PENDING.md is untouched. It should gain: onboarding largest-text caps and door layout; Face ID offer deferred until a setup door closes; Payday.rule income-0 fallback (port to Kotlin Payday + tests); BudgetDraft stability/gap plus "No plan yet" in Settings -> Budget; menu fields for country/month start; keyboard Done; Overview hides SetupCard when no payments; card-door importer title; widget hiding bar when budget 0 (Android widget equivalent); DE strings and holding plurals.
- 6.3 PASS no personal data in the diff (grep for names/home paths: 0 hits).

Files: <scratch>/fix-verify/CHECKLIST.md and this file.
