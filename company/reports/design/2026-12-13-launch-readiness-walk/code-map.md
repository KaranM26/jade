# Code anchors for the walk

The paths below sit under `~/Library/Caches/jade-ios-src-design/JadeApp/Sources/`, an rsync of the main checkout taken at 21:43 on 2026-12-13. An explorer agent produced the map. I re-checked the starred (★) lines myself against the tree on disk.

| Claim | Anchor |
|---|---|
| The release login gate comes before onboarding; `-JadeNoLogin` is DEBUG only | JadeUI/JadeRootView.swift:215-219; LoginUI.swift:82-85 |
| The account copy contradicts the gate | AccountUI.swift:38 |
| "Help other Jade users" is on by default | JadeRootView.swift:1068-1072 (`sharesMerchants ?? true`) |
| The bank trust copy says "straight back to this device" | ConnectBankFlow.swift:101 vs BankAPI.swift:64-95 |
| "Continue to your bank" is not localized | ConnectBankFlow.swift:60, 265-270 |
| Onboarding offers only the bank and by-hand doors | ★ OnboardingFlow.swift:431-437 |
| The import count is discarded and no date range is shown | JadeRootView.swift:271; StatementImportSheet.swift:218-223, 297 |
| The duplicate key is date, amount and merchant | Classifier.swift:503-507; the 80-character cut is at StatementImport.swift:504 (Engineering E3) |
| Credit guess order, with the fallback being income, unsure | Credits.swift:61-80 |
| Two triage screens | ★ ImportReviewSheet.swift; CorrectionsUI.swift:105/172; trigger in Corrections.swift:43 |
| Corrections apply to the whole merchant only | CorrectionsUI.swift:74; Corrections.swift:124-129 |
| There is no edit or delete for a single transaction | none found in JadeCore (StoreWrite.swift, Corrections.swift) |
| Category delete has no undo | CategoriesUI.swift:48-50, 138-152 |
| Bulk Find & edit has no undo | JadeRootView.swift:352-357 |
| The hero is not tappable | VerdictHero.swift (no Button or gesture); formula at OverviewModel.swift:54; Budget.swift:25,30 |
| Totals add raw amounts with no currency check | ★ JadeCore/Cycle.swift:119-128; FX.swift:17-22 has no XAF |
| "Import again" opens the replace-all restore | ★ OverviewScreen.swift:107-110 → JadeRootView.swift:913 `replacing = true` → ImportScreen |
| The Saldo column is ignored | StatementImport.swift:281 `neverAmount` |
| Extra pay (13th/14th salary) | ExtraPay.swift:32-61 |
| Long names are cut to one line | HistoryScreen.swift:250; CorrectionsUI.swift:274, 376; StatementImportSheet.swift:165; HistoryChartsUI.swift:364 |
| German catalog | 1,577 of 1,577 translatable keys have `de` (Localizable.xcstrings) |
