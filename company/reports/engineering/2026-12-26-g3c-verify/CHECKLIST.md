# g3c checklist (pass/fail assertions)
1a Extra.kind persisted: Savings.swift settingSavingsExtras writes "kind"; extras() reads it (Savings.swift:~107,302)
1b Old rows without kind load (kind nil, isBank false) -> test + read code
1c Editor keeps kind: SavingsUI ExtraEditor Save does `var e = extra` (SavingsUI.swift:~521) and onDone replaces by id
1d Backup/restore carries mark (kind lives in store JSON); Reset clears savings_extras entirely (SettingsEdit.swift:88)
1e Test aTypedBankBalanceKeepsItsMarkWhenRenamed passes
2  RecapView `.id(i)` on the big-text ScrollView
3  LedgerHero a11y label has "as of" + DE "Stand %@" exists
4  PeriodSheet stacks tiles when dynamicTypeSize.isAccessibilitySize
5  Recap headline lineLimit 2 iff letters
6  grouped() == Money.num: de locale -> "1.500", minus sign kept
7  xcstrings keys equal the strings code produces (Monthly (%@), Return %/yr, %lldY, Lowers your spending..., as of %@)
8  ExtraEditor title / PaydayCard 44pt / review row / tint
9  safetyNet gating: hidden for holdings-only; shown with bank or any extra; grew/shrank/growKey intact
10 Full suite
