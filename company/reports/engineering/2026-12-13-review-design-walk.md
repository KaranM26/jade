# Engineering cross-review: Design's launch-readiness walk (sizes and fix lines)

_2026-12-13 · reviewed against the iOS core copied from the main checkout (`~/Library/Caches/jade-ios-src-engineering`) · **Verdict: APPROVE IF** the size and wording changes below are made_

## The two new blockers: both confirmed
- **B3 confirmed.** `Cycle.totals` sums `amount` with no currency check. Converting rows (`normalizingCurrencies`, FX.swift:121-150) sets `currency` to the base currency on every row it converts. So "currency isn't the base currency" is a safe test for "no rate yet", and it won't catch converted rows. **Size S only if** there is one shared "counted" test that every sum uses: `Cycle.totals`, plus the places that add rows up themselves (Recap's by-category, Pace, History, and the merchant and insight lists). Otherwise the parts stop adding up to the whole. Fixing one site at a time is M.
- **B7 confirmed.** `OverviewScreen(… onImportAgain: { replacing = true })` (JadeRootView.swift:913), and `replacing` presents `ImportFlow(origin: .replacing)` (:645-647), which is the replace-everything restore. Onboarding's `onImport` (:222) opens the same flow, so its "import" door is also a restore, not a statement import (relevant to E5). Size S stands.

## Sizes I'd change
| # | Design | Engineering | Why |
|---|---|---|---|
| B5 | M | **M, top of the range** | There is no function to delete or edit a single transaction (only `deleting(purchase:)` for receipts). Edit and delete must handle debt-linked rows (they move a debt balance), split receipt rows (`receipt_id`) and bank rows (re-sync must not bring a deleted one back, so it needs a "deleted" mark keyed on `external_id`). |
| B6 | S with B5 | S with B5, **plus a new write** | `settingCategory(rows:)` (Corrections.swift:178) writes a merchant rule for every row it touches. "Just this one" needs a write with no rule, or the next import re-files the whole merchant. |
| B10 | M | M, **with a caveat** | Saldo is in `neverAmount` on purpose. Checking needs the opening balance (first Saldo minus first amount) and must cope with files sorted newest-first. It works only for files that have a balance column. Don't promise it for bank sync in the same slice. |
| E1 | S | **M** | "Sort them out" and "Check what came in" are built on different models (unplaced-by-merchant vs. import groups). Opening one filtered to this cycle means making the review work on the stored rows, not on an import. |
| E3 | S | **M, needs Security** | New built-in categories (Housing, Insurance) touch `Categories.builtIn`, the keyword map, colours, every language file, Android, and **the `merchant-dict` contribution path, which sends base category keys off the phone**. Changing what that path sends needs Security's review (charter). Reordering the menu alone is S. |
| E4 | S | S, **with a note** | Two-line names are S. But the "full name" on the payment sheet is at most 80 characters, because the import truncates (my E3), and currency conversion cuts names further to about 77. A full name needs the truncation removed. |
| E12 | S | S for the button, **M for the audit** | The audit of every helper that takes a String covers more than ConnectBankFlow. |

## Fix lines: technically right?
- **B1:** right. "Match, then count the payment and add the fixed cost back" counts it once. But name matching alone pairs only 2 of 3 in the fixture ("Handy (A1)" ≠ "A1 Telekom"), so it also needs a one-tap "this is my Handy" link where the match fails. M stands.
- **B2:** right. Note that the AI sorting step already excludes some transfers today (Categorize.swift:160-168). The deterministic rule must run before it, so the result doesn't depend on sign-in or AI consent.
- **B9:** right. The count reaches `onDone(n)` and is dropped. The from–to dates come from the preview rows.
- **P3:** right. `isCardBill` can run on the preview row. The preview Row has no `excluded` field yet, so add one (S).
- **E8:** right that fixing B3 removes the false caution mode. The caution card's "what pushed it over" is a separate S.
- **E10, E11:** not Engineering's call. They go to Security and Legal, as Design says.
- **P6:** I can't size it from code. Measure it on a phone first.

## Everything else
The rest of the S/M sizes I agree with as written: B2, B4, B8, B9, B11, E2, E5, E6, E7, E9, E13, E14 and P1–P5.

## Order I'd build in (the sizes, not the ranking)
1. **S, one day of work together:** B7, B3 (shared counted test), B2, B9 and E3 from my report (the re-import doubling).
2. **M:** B1. It changes the hero number, so Karan decides it together with D-engineering-7.
3. **M:** B5 + B6, as one payment sheet, with Design's flow first.
