# G1 verification checklist (written before any check was run)
Worktree: .../worktrees/co-security-f72b20, branch claude/co-engineering-7d1f90. Paths below are under native/ios/JadeApp/Sources unless noted.

## R1 expected pay is not money in
1.1 MoneyModel.swift: `moneyIn: t.income` (no plan substitution); `expectedIn` set only when `expected`. Assert: grep.
1.2 ledger-v1.json pay_not_arrived: money_in 0, expected_in 2000, is_short false. Assert: jq.
1.3 LedgerHero: no "Expected in" stat label; expectedLine "Expected: about €X around the Nth (your plan)"; planLine hidden while inIsExpected.
1.4 Voice.safeToSpend with inIsExpected: "Nothing has come in yet..." (test beforePayArrives).
1.5 Ask opener (AskActions.swift ~750): inIsExpected branch, no "more than came in".
1.6 Plan.calc (Plan.swift:52,74): read how base/safe/budget behave when moneyIn = 0 and pay expected. Assert: negative safe/perWeek not shown as "short" before payday, or LIST it.
1.7 Insights: left-over insight silent when inIsExpected; Insights.swift:246 guard.
1.8 Nudges: l.isShort false when inIsExpected (MoneyModel isShort); NotificationsUI.
1.9 Widget: WidgetPublisher remaining = m.remaining, budget = moneyIn. Assert what widget shows before payday (negative "over"?), LIST if misleading.
1.10 Recap/CycleSummary: grep for any use of Ledger/moneyIn/inIsExpected.
1.11 Hero before payday WITH payments but no pay: Net this month negative. LIST as misleading figure if so.
1.12 noPayments -> EmptyMonthCard, hero not drawn (OverviewScreen.swift ~126).
1.13 grep inIsExpected|moneyIn|leftOver|remaining across Sources + JadeDevice: every hit classified.

## R2 DataEnd
2.1 DataEnd.days == 3; filter source == "import"; banks empty; imported rows in [last cycle start, today]; newest >= 3 days old. (Verdict.swift ~238)
2.2 Typed rows never move it (test aCoffeeTypedToday..., handTypedOnlyNeverSees...).
2.3 heroAsOf = stale ? since : dataEnd (OverviewModel) -> Voice "as of", widget dataAsOf, widget shows DayText.short.
2.4 paceStopped = dataEnd != nil && freshness != stale; pace nil when dataEnd; DataEndCard shown when paceStopped; day 15 -> stale banner only (test fourteen/fifteen).
2.5 Rail: days between dataEnd and today are .future; today stays .today.
2.6 Insights quiet: short/tight/comfortable (ended), catHigh (ended loop), incomeLow/salaryPending (!ended). Verify each of the five.
2.7 Nudges edge quiet (NotificationsUI), Ask opener (AskActions).
2.8 mayHavePaid: bill's last day in [through+1, today] this or next month; `rolled` clamps short months. payMayHaveCome: pay expected and cycle start after dataEnd.
2.9 mayHavePaid has no screen on iOS (grep usage in JadeUI).
2.10 Boundaries by running: 2d none, 3d shows, 14d card, 15d banner no card.

## R3 insights: none until a transaction exists, none while pay expected (Insights.swift:~115).
## R4 ImportReviewSheet summary leading inset 20 (ImportReviewSheet.swift:~181) equals the row inset of the list.
## R5 vectors: python3 -I scratchpad/gen_ledger_vectors.py -> diff against committed fixture; mutations a/b/c each fail PilotFixesGroup1Tests/other, then restored, shasum equal.
## R6 Strings: every new String(localized:) / Text literal has de value in Localizable.xcstrings; positional args (%1$@ etc) match; no literal "Jade" in new strings; ANDROID_PENDING row accurate; test data fake.
## R7 full swift test with --scratch-path <scratch>/spm-verify.
