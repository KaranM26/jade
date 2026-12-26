# G3a verify report (git diff HEAD on 3fff005e)
Verdict: PASS with 2 defects to fix before this is called done (both small; neither is a regression).
Source untouched: ImportReview.swift mutated in place for one run, restored, shasum bca9024e... before and after.

DEFECTS (first)
D1 R2 sweep FAIL. German "Deine Bank und dein Kontoauszug zeigen beide %@ bei %@ am %@. Einmal zählen?" puts a short date (DayText.short, OverviewScreen.swift:412) before ".": "am 12. Dez.. Einmal zählen?". Fix: reword so the date is not followed by a full stop (e.g. "... am %@ – einmal zählen?"). All other de values with %@ before "." were checked against their call sites: money, names, counts or long dates only.
D2 R1 excluded-row edge FAIL. A negative row with excluded:true and no excluded kind (probe B, C below) is still counted in inTotal (In.total includes it, back skips it), but History ignores it. Probe B: sheet in=50 out=50, History income=0 spent=50. Probe C: sheet in=50, History 0. Not made worse by this diff (same before), but the brief asked for it. Fix: skip excluded negative rows from In.total or move them to movedTotal.

R1 Finding 11: PASS for the stated rule.
 - Test: ImportReviewTests.swift:62-66 asserts out 86 / in 40 / moved 3600 and Cycle.totals spent/income equal the sheet's out/in. Suite passes.
 - Mutation `i.back = x.back` -> `i.back = 0` (ImportReview.swift:123): FAILS at ImportReviewTests.swift:63 and :66 (log: g3a-verify/mut-back0.log). Restored, shasum identical.
 - Probes (g3a-verify/probe, vs Cycle.totals): A same sender income 100 + refund 30: sheet in=100 out=20, History 100/20, AGREE, no double count. B2 excluded negative row with kind transfer: AGREE (moved=50). D refund only: in=0 out=60, AGREE. B, C: DISAGREE (D2).
 - notCounted sender: filtered out of both totals (ImportReview.swift:53-54), unchanged.
 - Sheet use: ImportReviewSheet.swift:59, 69 (headers), 173-174 (tiles) all read inTotal/outTotal, so all follow. Observation: the "Money in" header now shows 40 while its rows list ZARA 20 and Anna 40 (sum 60); the refund still sits in the money-in list. Decide whether that reads right.
R2 Finding 20: PASS on the listed items, 1 gap.
 - Catalogue de values exact: "z. B. 1200", "%@/Mon.", "%@/Jahr", " (davon %lld Eingänge)", „Ich zahle etwas zurück: eine Karte, einen Kredit oder an jemanden.“, Income -> Einkommen, Still to come -> Kommt noch (the two "Still to come: ..." sentences also say "Kommt noch"), no "Anstupser" or "Noch offen" left in catalogue or sources.
 - Call sites: OverviewCardsUI.swift:209 and SubscriptionsUI.swift:107-108 are now String(localized: "\(x)/mo") and "\(x)/year" = keys "%@/mo", "%@/year". "e.g. 1200" is a TextField LocalizedStringKey (OnboardingFlow.swift:361). The bare Text("/mo") (SubscriptionsUI.swift:78) already had de "/Mon.".
 - Key "Income" uses: Credits.swift:23 (kind label), CorrectionsUI:401 (kind button), SetupAndEntry:148 (type picker next to "Ausgabe"), PlanUI:115 (next to "Ausgabe"), HistoryChartsUI:330, CorrectionsUI:439, MerchantSpend:62 (fallback names). Reads right everywhere; at SetupAndEntry:148 and PlanUI:115 it pairs with "Ausgabe" where "Einnahme" would match better. Cosmetic, your call.
 - Reworded dates: Last updated x2, Company figures, Resets, discovery, bill reminder "Fällig am %3$@: %1$@ (~%2$@)". Positional args intact (all placeholder sets match the English key; script found no mismatch except a pre-existing %1$@ repeated). None put a short date before ".". "Stand: %@." (Voice.swift:58) takes DayText.long, no dot.
 - GAP (finding 20's own example): StatementImportSheet.swift:223 `var s = "\(p.newCount) new"` is a plain String, never localised. German shows "87 new (davon 8 Eingänge)". Not in this diff's scope list but still English in the German app.
R3 Finding 8: PASS on structure, with a stated limit.
 - Source: RecapView.swift:25-32 `timed` includes `!big`; :76-81 big -> ScrollView of cardBody between fixed header (dots, Pause, Skip) and fixed bottom button; :83-97 last -> "Start the new cycle", else big -> "Next" Button, else "Tap to continue". Below accessibility sizes the branch is Spacer / cardBody / Spacer / "Tap to continue", same order as HEAD.
 - Renders (g3a-verify/out, scratch package rv, catalogue compiled to de.lproj, en.lproj empty): Recap-*-ax5-{en,de}.png show Skip only (no Pause), the dots, and a "Next"/"Weiter" button pinned at the bottom; Recap-last-* shows "Start the new cycle"/"Neuen Zyklus starten". Large (RecapBody-notlast-large-en.png): Pause, Skip, "Tap to continue" as before.
 - LIMIT: ImageRenderer draws a ScrollView blank, so I rendered a probe copy of RecapView with the ScrollView swapped for a clipped VStack (RecapBody-*.png) to see the card's words; and macOS ImageRenderer does not scale the custom Jade fonts, so AX5 text is not enlarged. Scrolling and overflow at real AX5 are NOT proven; that needs the simulator or a device. Also unchecked: with the ScrollView over the tap-zone layer, whether a tap on empty scroll space still advances (the code comment says taps become scrolls).
 - Note: at big size there is no visible Back (the left-third tap still exists under the scroll; "Previous" stays as a VoiceOver action).
R4 Face ID sheet: PASS by source. JadeRootView.swift:17 reads dynamicTypeSize; :768-769 detents are [.large] when isAccessibilitySize, else [.medium, .large]. Not run (no simulator).
R5 Full suite: PASS. "Test run with 720 tests in 120 suites passed" (g3a-verify/full.log).

Not done: Android debt. git diff HEAD touches no docs/plans/ANDROID_PENDING.md; CLAUDE.md asks for a line per iOS change.
