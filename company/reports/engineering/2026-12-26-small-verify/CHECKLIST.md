# Checklist (pass/fail assertions) — uncommitted diff on 6dd978da
Root: ~/Developer/jade/.claude/worktrees/co-security-f72b20/native/ios

1. Face ID after import review (JadeApp/Sources/JadeUI/JadeRootView.swift)
 1a. :749 array and :754 guard both include checkingImport.
 1b. Review open (checkingImport true) => onChange guard returns (open.contains(true)); delayed Task re-checks !checkingImport.
 1c. Review closes => onChange fires with all false => lock offered after 700 ms.
 1d. No review ever opens => importingStatement/connecting/adding closing alone still reaches the offer.
 1e. Ordering: can the 700 ms timer fire BEFORE offerImportReview() sets checkingImport (onDone runs convertForeign + autoCategorize first, :287)?
2. Widget (JadeDevice/JadeWidget/JadeWidget.swift)
 2a. :187 (.systemMedium) and :202 (default) pass daily && asOfDay == nil.
 2b. asOfDay def (WidgetSummary.swift:64) non-nil exactly when dated.
 2c. No other "a day" Text outside hero() for system families.
3. Soft hyphens
 3a. Only 3 de values changed in Localizable.xcstrings; removing U+00AD gives the old value.
 3b. File is valid JSON; no duplicate keys.
 3c. Every use site of the 3 keys (grep) is display-only.
 3d. SwiftUI Text honours U+00AD: SDK docs search.
4. Setup Continue hidden when focus != nil (OnboardingFlow.swift:123)
 4a. Every way focus is set/cleared (grep focus) ; a way out exists on every step with a field.
 4b. Hardware-keyboard case: keyboard toolbar "Done" absent?
5. Importer titles
 5a. "Card statement" and "Statement" keys used only at JadeRootView:286 and StatementImportSheet:53.
 5b. Old keys "Add a card statement" / "Import a statement" still used elsewhere (not orphaned).
6. Day-first dates
 6a. AskContext.periodLabel (:125) = dm – dm in both languages; period (:127) untouched.
 6b. Every caller listed with right/wrong judgement; HistoryCharts split on "–" still works.
 6c. Tests: mutate periodLabel back to month-first on a COPY; HistoryTests and HistoryChartsTests must fail.
 6d. Nothing sent to AI / exported uses periodLabel.
 6e. Actual English output: "Sept" or "Sep"? (DayText.short en table, L10n.swift:27).
7. Full suite: swift test, 754 expected.
