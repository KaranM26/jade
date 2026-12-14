# Android — on hold, and what it owes iOS

**Status: ON HOLD since 2026-12-14 (D-founder-27).** Karan: "Let's hold on for android for the time being. Keep the decision log so we know what is pending for android."

No Android work until Karan lifts the hold. Every iOS decision or change that Android will need goes on this list the same day it lands on iOS. Keep it to: the date, the decision id, what Android needs, and where the iOS reference is.

## Where Android stands when the hold starts

- **Branch:** `claude/co-engineering-android-money`, in `~/Library/Caches/jade-eng-android`. Not merged, not pushed.
  - `5411dad`: money-model core (D-founder-24/25).
  - `4f68dce`: no hidden money (D-founder-26).
- **Core logic matches iOS:** 0 differences in the Swift-vs-Kotlin comparison; 275 core tests pass.
  - Harness: `company/reports/engineering/2026-12-14-android-money-differential/run.sh`
- **The older parity gate** (web → native) is still `docs/plans/PARITY_web_to_native.md`.

## Pending for Android (oldest first)

| Date | Decision | What Android needs | iOS reference |
|---|---|---|---|
| 2026-12-14 | D-founder-24/25 | **Ledger hero on Overview:** left over = in − bills − everyday; Money in / Bills / Everyday; still to come; free to spend. Android still shows the old budget card. | `JadeUI/LedgerHero.swift`, `OverviewScreen.hero` |
| 2026-12-14 | D-founder-26 | **"Moved" line on the hero** (moved out / moved in). Android's core already has `movedOut`/`movedIn`. | `LedgerHero.movedLine` |
| 2026-12-14 | D-founder-24 | **History "Money in and out":** in bar + stacked bills/everyday bar, one statement line per cycle; cycle detail in / out / left over. | `HistoryChartsUI.IncomeVsSpendingSection`, `HistoryScreen` |
| 2026-12-14 | D-founder-24 | **Settings:** remove the "Include fixed costs in charts" switch; usual bills relabelled as the plan; the Bills / Everyday picker per category. | `SettingsPagesUI`, `CategoriesUI` |
| 2026-12-14 | D-founder-24 | **New category colours** (light + dark, as Design tuned them). | `JadeUI/JadePalette.swift` categoryColors |
| 2026-12-13 | D-founder-19/20 | **"Check what came in" import review**, with Ask on it and the `set_credit_kind` action; labels use Moved / Money out. Android has no such screen. | `JadeUI/ImportReviewSheet.swift` |
| 2026-12-14 | D-founder-24 | **Ask Jade per-category hints** (never ported), and the AI context on the ledger. | `AskContext.swift` hints + `build` |
| 2026-12-14 | — | **Ask passes the literal "Jade"**: read the app name setting instead. | Brand.name pattern |
| 2026-12-14 | D-founder-28 | **Secondary screens on the ledger:** pace = everyday vs the usual by now (no line without history); alert = `Ledger.isShort`, quiet before pay; Insights left over / short lines, no caution mode, no even-pace line; Treat surplus = projected left over; Recap = month statement (`CycleRecord.moneyIn/bills/everyday`); Plan from left over − planned − savings; History, widget and the Ask opener compare with money in. | `Insights.swift`, `Nudges.swift`, `Recap.swift`, `Plan.swift`, `AskActions.swift` (empty state), `LedgerSecondaryTests` |
| 2026-12-14 | D-security-15 | **Shared merchant list:** `contributable` withholds only other, cash, household, bills, health, housing, debt_repayments, credit_card (utilities, phone_internet, insurance, fun, transport now shared). | `Crowd.swift`, `DebtsCrowdTests.sharedKeysMatchTheServer` |
| 2026-12-14 | Karan (tree) | **Recap harvest from money moved to own accounts:** `CycleRecord.movedToSavings` (moved out, card bills excluded, minus moved back); coins per €50. | `Recap.swift` close + harvest |
| 2026-12-14 | D-founder-29 | **Money back:** Refund and Paid back are one choice. The pickers use `CreditKind.choices` (Income, Money back, Own transfer, Loan); storage still writes refund for a known shop and repaid for anyone else, so names stay masked. The category is the shop's, else the payment the money was paid back for. | `Credits.swift` (label, choices, asChoice, category, settingCreditKind), `Categorize` sentence |
| 2026-12-14 | B7 | **"Import again" on the stale banner** opens the statement importer (bank: Sync now), never Restore backup. | `OverviewScreen` StaleBanner, `JadeRootView` onImportAgain |
| 2026-12-14 | D-founder-31 | **First cycle from the last pay day**, not setup day: `Payday.rule(profile:)` no longer sets `firstFrom`; the income-low insight skips the cycle containing `first_cycle_from`. | `Payday.swift`, `Insights.swift` |
| 2026-12-14 | R2 (setup stress) | **Recap does not close a cycle whose pay came before the data starts:** no money in that cycle, money in elsewhere, data starting after its start, so no record yet. | `Recap.close` |
| 2026-12-14 | D-founder-33 | **E10** sharing shop names is off until the user says yes, asked once after the first category fix (`sharesMerchantsAsked`). **B3** rows still in another currency are left out of totals; the hero says "1 payment in XAF not counted yet". **B8** account copy. Design re-walk: no per-day in the track insight; Plan's strip shows Still to come and Savings apart, empty cells hidden. | `Crowd.swift`, `Cycle.swift`, `Budget.swift`, `MoneyModel.swift`, `LedgerHero`, `PlanUI`, `Plan.swift`, `Insights.swift` |
| 2026-12-14 | D-founder-33 fixes | **B5/B6** tapping a payment opens a payment sheet: full name, date, signed amount; "All from here / Just this one" for category and moved; Delete with Undo (not for debt-linked, receipt-split or counted-once rows). Deleted payments are remembered in top-level `deleted_payments` (id, date, amount, merchant, external_id) and skipped by bank sync and statement import. **B9/E2** review shows "N payments · first – last · M money in"; its totals leave moved money out and say how much. **E9** decided own transfers neutral, not amber. **E4/P2** names on two lines, − on money out everywhere. **E6** pace card "Usual by day N". **E12** "Continue to your bank" and Ask's "Do" localised. **E7/M8** hero strip one cell per line at accessibility sizes, amounts never wrap; review tiles/headers stack; Face ID offer scrolls; column pickers become a list page. | `PaymentEdit.swift`, `BankSync.swift`, `StatementImport.swift`, `ImportReview.swift`, `CorrectionsUI`, `JadeRootView`, `ImportReviewSheet`, `HistoryScreen`, `OverviewScreen`, `LedgerHero`, `OverviewCardsUI`, `AppLockUI`, `StatementImportSheet`, `ConnectBankFlow` |
| 2026-12-14 | Setup loading beat | Under the beat line, an animated "…" (SF Symbol variable colour, moss) while the beat plays, replaced by a green check when "See it" turns on; still under Reduce Motion. | `OnboardingFlow` `.building` |
| 2026-12-14 | Bulk select on Check what came in | "Select" in the toolbar: tick merchants (or "Select all" per group), one bottom button sets a category for all ticked (or "Moved to my own account"); writes merchant rules, a moved merchant counts again; one banner, one Undo restores categories, moved state and the review list. | `ImportReviewSheet`, `JadeRootView.pickMany/moveMany`, `JadeDB.settingCategory(merchants:)` / `undoingBulk` / `settingMoved` |
| 2026-12-14 | Bulk select for money in | Same select mode ticks senders too (Select all when there are 2+); the menu has a "Money in: N" section of kinds next to "Money out: N" categories, each applies to its own side and leaves the other ticked; kinds are remembered; Undo restores the store as it was. | `ImportReviewSheet.pickInRow`, `JadeRootView.kindMany`, `JadeDB.settingCreditKind(senders:)` |
| 2026-12-14 | Payment sheet stays open | "Just this one" / Moved on one payment keeps its sheet open and refreshes the row in place; the Undo banner shows inside the sheet. | `JadeRootView.pickOne/moveOne/refreshPicking` |
| 2026-12-14 | Share question never closes a sheet | The one-time "Help other Jade users?" question is asked inside whichever sheet is open; the root copy waits while any sheet is up (it was pushing Check what came in / Find & edit closed). | `JadeRootView` `ShareAsk(enabled:)` |
| 2026-12-14 | Swipe to select | Find & edit and Check what came in use the system list selection: drag down the circles (or two fingers) to tick many; ticks in moss. Compose needs its own drag-select. | `ImportReviewSheet` `List(selection:)` + editMode, `CorrectionsUI` `.tint` |
| 2026-12-14 | Design pilot walk | **M1** setup gets an "Import a statement" door. **M3** setup shows a month, never a per-day figure; a reason no longer sets a silent savings goal. **M4** Plan's free to spend also leaves out bills still to come. **M5** the review's moved tag reads "Moved" with a menu ("Count it as spending"); Undo sets the state it saw (`settingMerchantExcluded`). **M6** no suggested weekly allowance. **M7** "No" localised. | `OnboardingFlow`, `Onboarding.swift`, `Plan.swift`, `ImportReviewSheet`, `Corrections.swift`, `Insights.swift` |
| 2026-12-14 | D-founder-32 | **Pay days 1–31** (31 = "Last day of the month") in setup and Settings; `CycleRule.nominal` clamps to the month's last day instead of rolling over. A savings goal above money in: Settings warns, and `Ledger.isShort` compares with €0. Setup's summary shows a usual cycle's day share. | `Cycle.swift`, `MoneyModel.swift`, `OnboardingFlow`, `SettingsPagesUI`, `SettingsEdit` |
| 2026-12-13 | D-founder-19/20 | **Voice input for Ask** and the Ask-box keyboard-suggestion fix. | `JadeUI/VoiceInput.swift`, `AskSheet` |

## Pending for Android only after Karan decides on iOS

Add these as each one is decided and built on iOS:
- **Credit card** under Bills or Everyday.
- **Card-bill UI** from Flow 15 (card statement door, "which card", the bill-row note).
