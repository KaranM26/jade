# G3a verify checklist (git diff HEAD on 3fff005e)
R1 Finding 11 (ImportReview.swift:32-34,53-54,105-124; ImportReviewTests.swift:62-66)
 1.1 Test asserts out 86 / in 40 / moved 3600 and sheet == Cycle.totals (spent, income). cmd: swift test --filter ImportReviewTests
 1.2 Mutate `back` to 0 (ImportReview.swift:124 `i.back = x.back` -> 0) -> payments() test FAILS.
 1.3 No double count: sender with income + money back: inTotal = incomes only, outTotal reduced by back only once (probe).
 1.4 Excluded (moved) negative row: not in back (line 114) and probe vs Cycle.totals -> sheet == History?
 1.5 Sender marked notCounted: neither total changes (filter on notCounted in both).
 1.6 ImportReviewSheet.swift:59,69,173,174 use inTotal/outTotal; header vs listed rows consistency noted.
R2 Finding 20 (German, HEAD catalogue + OverviewCardsUI:209, SubscriptionsUI:107-108)
 2.1 Catalogue de values exact: "z. B. 1200", "%@/Mon.", "%@/Jahr", " (davon %lld Eingänge)", paying-off line, Einkommen, Kommt noch, Hinweise.
 2.2 Source call sites of "%@/mo", "%@/year", "e.g. 1200", " (%lld ...Eingänge)" match the keys (interpolation -> %@).
 2.3 Key "Income" used where; "Einkommen" reads right at every use.
 2.4 No "Anstupser" left anywhere (catalogue + sources).
 2.5 Reworded date strings: positional args intact (%1$@/%2$lld/%3$@ present exactly once as in en), no "%@." after a date placeholder in any de value.
 2.6 "Noch offen" / "Kommt noch" no longer both used for the same thing.
R3 Finding 8 (RecapView.swift:25-32,76-111)
 3.1 timed includes !big. 3.2 big -> ScrollView body, header + bottom button outside it. 3.3 "Next" button replaces "Tap to continue" only when big && !last; last keeps "Start the new cycle".
 3.4 !big path identical to HEAD (diff of structure: Spacer/cardBody/Spacer, Tap to continue). 3.5 Renders .accessibility5 and .large, EN and DE, longest card.
R4 JadeRootView.swift:768 detents [.large] iff isAccessibilitySize else [.medium,.large].
R5 Full suite passes (720 expected).
