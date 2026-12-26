# Design recheck fixes: checklist (written before checks). Base 55fab460 + uncommitted diff.
A1a Plan.Result.asOf = DataEnd.through(...)?.iso (Plan.swift); PlanUI hero prints "as of %@" (DayText.short) when set; test planIsDatedWhenTheStatementEndsEarly (ended 12 Dec -> "2026-12-12", 24 Dec -> nil). Mutation: drop asOf assignment -> test fails.
A1b History cycle section: "as of %@" only when offset == 0 and DataEnd != nil (HistoryScreen.swift). Catalogue "as of %@" de "Stand %@".
A1c SpendingOverTime: "Averaging EUR X a day/month" line hidden while DataEnd != nil (HistoryChartsUI.swift ~33). Note it reads .today() not an injected day.
A2  DE pace string = "Bis %@ sind deine Zahlungen da. Füge neuere hinzu, um dein Tempo zu sehen." Scan: every DE value where a short-date argument (DayText.short / dm / fmtDate / shortDay, German months end in "." for Jän/Feb/Apr/Aug/Sep/Okt/Nov/Dez) is followed by "." -> list; "Stand"/as-of lines; widget "Bis %@ kein Gehalt eingegangen."
A3  Widget keys: "Add your payments in %@." / "Your pay isn't in yet." / "No pay in yet as of %@." with Design's exact DE; old keys gone from both catalogues; note() caps text at xxxLarge (JadeWidget.swift).
B1  HistoryScreen picker label at accessibility sizes: "Current" or start day, full range on its own Text line below.
B2  CompareSection .chartXAxis hidden at accessibility sizes.
B3  PlanUI "after your pay arrives" is size 20.
B4  MerchantMonthSection: at accessibility sizes segments "Spent"/"Received"; the two figures as separate Texts below; keys exist with de.
Sm  LedgerHero soFarLine = "More went out than came in so far." de "Bisher ist mehr rausgegangen als eingegangen."; old key gone.
Ren Renders (cs package, AX5 + large, EN + DE with the app's catalogue compiled to de.lproj if possible) -> PNGs.
Tst Full swift test.
