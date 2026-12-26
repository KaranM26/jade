# G3b verify checklist (uncommitted group 3 on 3fff005e)
Spec: engineering-state.md "### G3 spec from Design 12-26 (10, 6, 12, 20 extras)"
D1 German duplicate-payment: value ends "(am %3$@). Einmal zählen?", args %1$@ %2$@ %3$@ in order, no short date before a stop (catalogue + OverviewScreen.swift:412 call site).
D2 ImportReview: moved negative rows -> movedTotal, not inTotal; test movedRefundRow passes; probes B, C from g3a agree with History (probe g3b-verify/probe).
20x "%lld new" -> "%lld neu" (StatementImportSheet.swift:225); "Money in (item)" key de "Einnahme" used at SetupAndEntry picker + PlanUI fallback; en must still read "Income" (key has no en value: check); AskModel.gateNote uses DayText.short; company-figures de = „Stand der Unternehmenszahlen: %@ – neue kommen, sobald unser Datenanbieter es zulässt.“; "Kommt noch" in both Still-to-come.
10 Month start (Payday.swift PaydayStart.suggestion; OverviewScreen PaydayCard/PaydayAskStore; JadeRootView wiring)
 10.1 Copy EN/DE exact vs spec (3 strings x2). 10.2 pays 25/27/27 with and without income typed (tests). 10.3 probes: early, late, 13th salary, bonus month, December early pay, February/31st pay, cycleDay 31, paydayLearn=false, two pay days, non-income kinds, one month only.
 10.4 walk case: start on 1st, pay 27th: after "Start on the 27th" the current cycle holds the 27th pay, no false loss (Cycle.totals old vs new rule).
 10.5 Answers: ±3 same day; Reset clears (eraseEverything). 10.6 Card vs stale banner: OverviewScreen condition vs review/reconcile.
6 Savings (SavingsUI.swift bankKnown/otherKnown/addBalance/ExtraEditor)
 6.1 nothing known: no total, Bank cell, "accounts + portfolio" line, tree, percent, safety-net line; only prompt + button. 6.2 portfolio only: total kept, Bank cell hidden, "not included yet" + button. 6.3 bank known: unchanged. 6.4 real €0 balance counts as known. 6.5 no bank: sheet prefilled "Bank account", Save needs amount (typed 0 ok), footer note. 6.6 bank connected w/o balance: "Refresh". 6.7 typed "Bank account" extra hides the line: judge (Bank cell shows? double Refresh?).
12 Plan (Plan.swift showsTotal, PlanUI.swift:71-110): <7 days label "...UNTIL <end>", number = p.safe, no weeks line, no Free-to-spend cell, "as of" when ended, "1 day left"; >=7 unchanged; payExpected branch unchanged.
Renders: EN+DE real catalogue, .accessibility5 + .large: Savings hero x3 states, PaydayCard, Plan hero <7 days.
Android: ANDROID_PENDING row accurate.
Suite: all pass (730 seen).
