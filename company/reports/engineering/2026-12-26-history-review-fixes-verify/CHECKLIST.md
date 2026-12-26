# History review fixes: checklist (written before any check)
Diff base: HEAD 63ebe802; files HistoryScreen.swift, HistoryChartsUI.swift, Jade/Localizable.xcstrings. Evidence = PNGs in this folder (ImageRenderer, 390 pt wide, @large and @accessibility5, EN and DE), plus full `swift test`.
1  HistoryScreen.swift:190: "Day" value = String(localized: "\(passed) of \(total)") -> key "%lld of %lld", de "%1$lld von %2$lld"; closed value -> key "%@, closed", de "%@, abgeschlossen". Assert: keys exist with those exact de values; interpolation types match (Int, String). Render both lines in DE.
2  WhereItGoesDonut: at isAccessibilitySize the total is a VStack row above the ring and chartBackground is empty. Assert PNG ax5: total not under ring.
3  Month rows (IncomeVsSpendingSection ~180): at big, "in %@" and "out %@" separate Texts; catalog "in %@"->"rein %@", "out %@"->"raus %@". Assert PNG ax5 EN+DE: no cut text. Note @large still uses the one-line "in X · out Y" (German stays English there? check).
4  MerchantMonthSection chevrons: .frame(width:44,height:44).contentShape(Rectangle()). Assert grep + PNG chevron box.
5  TxRow, Row, shop row at ax5: VStack with name fixedSize vertical, lineLimit nil; amount below. Assert PNGs.
6  Money in/out chart: chartXAxis hidden at ax5; legend VStack; padding top 12 above chart and bottom 12 under picker (SpendingOverTime). Assert PNG.
7  Cycle picker label: "Current, %@" de "Aktuell, %@"; other cycles = range. Assert strings + render.
8  No section `header:` repeating page title on chart pages (Spending over time, Money in and out, Compare categories, By shop). Assert grep; list headers left on screen.
9  Shop/period sheets use DayText.short (Row date). Report any "Oct 28"-style label still visible (HistoryCharts labels c.label, m.label, col.label).
10 Positional args and German on every new string; no hard-coded "Jade".
11 Full `swift test` passes.
