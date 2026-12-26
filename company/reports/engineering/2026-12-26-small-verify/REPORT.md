# REPORT — verdict: SHIP WITH 2 FOLLOW-UPS (1 likely race, 1 possible dead-end); suite green 754/754

FAIL / RISK first
- 1e RACE (static analysis, not run): StatementImport onDone (JadeRootView.swift:287) sets importingStatement=false, THEN runs convertForeign + autoCategorize (on-device/cloud, can exceed 700 ms) and only then offerImportReview(). The onChange at :749 fires on the importingStatement change, sleeps 700 ms, sees checkingImport still false and offers the lock first. The review then tries to present while LockOptInSheet is up. The fix covers "review already open", not "review about to open". Same shape for bank.onStoreChanged (:734).
- 4 POSSIBLE DEAD-END (static, not run): Continue is hidden while focus != nil (OnboardingFlow.swift:123). Name TextField (:223) has no onSubmit/submitLabel, so Return keeps focus. The only clearers are the keyboard-toolbar Done (:57), scroll-dismiss (:115) and the field disappearing. With a hardware keyboard (Simulator default, iPad, BT keyboard) the software keyboard and its toolbar Done do not show; the page is minHeight = screen so it may not scroll => name field focused, no Continue, no Done. Back (bars) still works. Whether @FocusState clears on scroll-dismiss: I believe so (SwiftUI follows first responder) but could not run it. Also bill-row amount field (:415) has no .focused, so the keyboard Done does not dismiss it (Continue stays visible there, so not stuck) and removing a focused bill row (:420) may leave focus = .bill(i) pointing at the next row: unverified.
- 6e WRONG LABEL IN BRIEF: English output is "1 Sept – 30 Sept", not "1 Sep – 30 Sep". DayText.short en table has "Sept" (L10n.swift:27); German is "1. Sep. – 30. Sep.". Fine if "Sept" was intended; flagging the number/label mismatch.

Items
1a PASS array :749 and guard :754 both contain checkingImport.
1b PASS open.contains(true) returns early; Task re-checks !checkingImport.
1c PASS review closes (Later/Confirm/swipe) => binding false => onChange => 700 ms => offer.
1d PASS importingStatement/connecting/adding closing alone triggers the offer; checkingImport is not required.
1e FAIL (race above).
2a PASS :187 (.systemMedium) and :202 (default) pass `daily && s.asOfDay(today:) == nil`; hero() is the only "a day" outside the rect lock widget, which already prefers asOf (:182).
2b PASS WidgetSummary.swift:64 non-nil if dataAsOf or stale. Not run in a widget (no simulator).
3a PASS python diff of de values: exactly 3 changed, each equals old value once U+00AD removed (Kreditkarten­abrechnung, Rech­nungen, unregel­mäßig).
3b PASS JSON valid; 1879 -> 1881 keys (the two new); no duplicates.
3c PASS no harm found. "Add a card statement": OnboardingFlow.swift:352 door Text only. "Very irregular": SettingsPagesUI.swift:94 Text and OnboardingFlow.swift:268 picker label (selection is the tag "irregular"). "Subscriptions and bills...": OnboardingFlow.swift:568, Text only (.situation used only at :248). No search, comparison, widget or AI use. VoiceOver: unknown (not tested).
3d UNKNOWN. Searched the iPhoneOS SDK headers: NSLayoutManager/NSParagraphStyle mention hyphenation but nothing says SwiftUI Text honours U+00AD. Needs a device look; worst case it is an invisible character.
4  see RISK above.
5a PASS "Card statement" only at JadeRootView.swift:286; "Statement" only at StatementImportSheet.swift:53; both new keys, de Karte / Auszug.
5b PASS "Import a statement" (still used in 8 places) and "Add a card statement" (door :352) are not orphaned.
6a PASS AskContext.swift:125 now dm – dm in both languages; period() at :127 untouched.
6b PASS callers: SettingsPagesUI.swift:147 "Current cycle: ..." display, day-first right. HistoryCharts.swift:156 split on "–" => "1 Sept" column label (chart axis/rows), right; no month name contains an en dash. History.swift:26 Summary.period -> HistoryScreen.swift:56 DrillSheet header, right. History.swift:58 shops bucket short/label -> PeriodSheet title and id (HistoryChartsUI:144, :343), right (id stays unique per cycle).
6c PASS (not vacuous). On a copy (scratchpad/mut) I put English back to month-first: HistoryTests.swift:76 failed and HistoryChartsTests.swift:69 failed for all 8 scenarios. Caveats: the expected side uses DayText.short, so month spelling is not independently pinned; no German periodLabel test exists (none before either); the tests assume English locale.
6d PASS no AI/export caller: periodLabel appears only in the 4 call sites above; AI path uses AskContext.period.
7  PASS `swift test`: "Test run with 754 tests in 123 suites passed" (<scratch>/spm-verify). Source tree not edited; mutation was on <scratch>/mut.

Suggested fixes (implementer's call): for 1e, hold lockAfterDoor until offerImportReview has run (call the offer from the import Task's end, or guard on a "import still processing" flag). For 4, add .submitLabel(.done) + .onSubmit { focus = nil } to the name field.
