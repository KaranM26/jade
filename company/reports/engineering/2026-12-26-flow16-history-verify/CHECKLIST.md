# Flow 16 History: checklist (written before running)
Root: native/ios/JadeApp
R1 Pace.swift: HistoryCardKey case order = cycle,whereItGoes,transactions,incomeVsSpending,overTime,compare,byMerchant; rawValues unchanged (git diff shows no String raw edits); HistoryCardsStore.save is called only from HistoryScreen onChange(of: cards); saved layout test passes.
R2 HistoryScreen .transactions: prefix(History.firstPayments=10), button only if rows.count > 10; showAllPayments reset in onChange(of: offset); search path untouched.
R3 Each chart = NavigationLink under "More charts"; incomeVsSpending/compare gated on >= 2 cycles with data; HistoryChartPage owns periodBucket/merchantPick sheets.
R4 History.shops uses CycleBounds.offset, same filters as Cycle.totals; MerchantMonthSection steps offset, disabled at cyclesShown-1 and 0; test sum == Money out / Money in.
R5 Mutation A (drop own-currency filter) and B (drop counted-category filter) in History.shops: Flow16HistoryTests must fail each; restore.
R6 onDoor four doors == SetupChecklist closures; "Nothing spent yet / No spending in this cycle" line still present.
R7 SliceRow, IncomeVsSpending rows, SpendingOverTime total stack at accessibility sizes; axisAmount uses Money.num; axisMarkCount 3 at a11y; render PNGs.
R8 Every new string has de in Localizable.xcstrings; no hard-coded "Jade"; ANDROID_PENDING row matches the code.
R9 swift test full: pass.
