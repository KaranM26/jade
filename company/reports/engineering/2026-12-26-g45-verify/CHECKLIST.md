# Checklist, pilot fixes groups 4+5 (written before running anything)
Worktree: .../worktrees/co-security-f72b20, base 366482e8, uncommitted.
1. Per-day: every `/ Double(max(...left,1))` in Sources uses afterBills (grep); remaining per-day sites in Plan, Recap, Nudges, Ask context, Onboarding classified.
1b. Bills eat everything: Overview perDay <0 (model), widget `daily` false when perDay<=0, Siri uses "still to come" line, Insights daily not shown negative.
1c. Hero figure unchanged: LedgerHero/ledger.leftOver untouched (git diff of those lines).
2. grep both xcstrings for "budget" reachable from widget/Siri; new strings have de values; placeholder order (%1$@ etc.); no German sentence ending "%@." after a short date.
3. ExtraPayCard/Sheet/extraCard unreachable in HEAD (extraCard=nil always); no remaining refs; ExtraPay core, cycle_extras still used by Plan/Recap.
4. History.usual: mutation (revert filter) fails anEmptyMonthIsNotAveragedIn; NativeDivergence test diff honest (history 3 months; same assertions).
5a. Stored profile with charts_include_fixed:true loads and survives backup/restore round trip (probe test).
5b. SettingsEdit.budgetFields has no charts_include_fixed; but does settingProfileFields preserve an existing stored key?
5c. Numbers changing for a switch-on user (Nudges, onboarding preview, Notifications): viewBudget -> ccBudget.
5d. HeroVector blended equivalence: viewBudget != ccBudget iff chartsIncludeFixed && ... compare via vector data.
5e. set_charts_include_fixed parse case still works, reply is "Nothing to change"; apply doesn't mutate.
6. CSV: probe guarded/unguarded over adversarial strings (CRLF, combining marks after =, leading ', unicode lookalikes, BOM, empty); every text column guarded; numbers with '-' not guarded; CSV quoting with \r; summary section unchanged.
7. Mutation per item: revert afterBills -> tests fail; revert Voice wording; revert History filter; revert guard; revert SettingsEdit key.
8. ANDROID_PENDING row matches diff.
9. Widget file read-through: compile-level check by reading; list what only Xcode confirms.
10. Full `swift test` at end, count vs 739.
