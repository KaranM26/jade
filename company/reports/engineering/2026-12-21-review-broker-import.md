# Engineering review · broker-import journey (D-founder-38, planning only)

Design branch claude/co-design-a0a486 @ 83c6a141. Read against engineering branch b40c674. **Verdict: APPROVE IF** (conditions C1–C5).

## 1. `broker_ops` table: right
- The store is one JSON object; `StoreWrite.apply` edits the whole object, so older builds keep a table they don't know. Backup (`Backup.portable`) seals the whole plaintext: `broker_ops` is in it with no code change. Old stores have no key; `table(o, "broker_ops")` reads `[]`.
- **C1:** add `broker_ops` to `SettingsEdit.resetTables` (holdings are already there; leaving the lines behind would rebuild holdings someone reset). Add it to the empty-store shape and the demo store as an empty table. Derived holdings carry `source = import_id` so a recompute never touches typed holdings (D3).
- Undo: the import is one write, so the banner undo restores the snapshot taken before it. A later "remove this import" deletes by `import_id` (pass 2).
- Android (on hold) debt: check that the Kotlin store write keeps unknown tables, or an Android restore drops `broker_ops`.

## 2. Unknown current price: pass 0 is the right place, size S–M
- Today `current_price` is a required Double; a missing one reads as 0 through `Savings.num`. Readers that multiply `qty × currentPrice`: Portfolio.swift:42 (per holding), :211 (sector weights), :234 (series), Pulse.swift:41 and :113, PriceTargets.swift:278, StockDetail.swift:88, PortfolioUI (7), AskActions:212. **No widget reads holdings** (widgets are blocked on App Groups anyway).
- **C2:** do not make `currentPrice` Optional (about 25 call sites). Add `priceKnown` (false when `current_price` is absent or null) and one `Holding.value: Double?`. Every reader above uses `value`; totals skip `nil` and count them (D6's "left out, saying so"). `AskActions:212` (Ask's add-holding falls back to the buy price) needs the same rule.

## 3. Buys in another currency: store the cost in the account currency
- `Holding` has one `currency` for both prices (`currencySrc == "listing"` marks a listing currency).
- **C3:** when the file gives only the account-currency amount (Betrag in EUR for a USD listing), store the average cost in the account currency with a new `cost_currency`, and never convert it back into the listing currency. Value and gain show only when the price's currency equals `cost_currency` or a rate is known (`ctx.convert` exists). Otherwise "Paid €X", as D4/D6 say. Keep `price` and `currency` per line in `broker_ops` so this can be redone later.

## 4. Marking a past bank payment as an own transfer: `settingExcluded(rows:)` is the wrong call
- It writes an "always moved" merchant rule whenever the picked rows are ALL of that merchant's rows (Corrections.swift:212–215). Someone's first deposit to a broker is the only row for that merchant, so it **would teach the rule**. With some rows picked, it teaches none.
- **C4:** use `settingPaymentExcluded(id:_:)` per matched row (PaymentEdit.swift:40, "Just this one": no rule learned or cleared). If D2 later wants "always for this broker", that is a separate explicit choice.

## 5. StatementImport accepts a broker file: TRUE, and worse than the claim
Probe with two made-up CSVs (German semicolon file; English BUY/SELL file), `csv → detect → preview → commit`, on an empty store:
- German file: the buy (−333.20) is saved as **spending, category other**. The sell (97.00) and the dividend (1.23) are saved as **income**. The deposit and the fee rows (empty name column) count as "unreadable" and are dropped silently.
- English file: the merchant column becomes the Type column. "BUY" (380.20, **USD**) is spending; "DEPOSIT" 1000.00 and "SELL" 195.00 are **income**.
- So a sell raises "money in" and every buy is an expense. **C5:** pass 0's broker-file check must run before `preview`, keyed on headers (ISIN, Stück/Quantity/Shares, Kauf/Verkauf/BUY/SELL, Typ/Type). Use the made-up files above as its test.

## 6. Size and iOS view
| Pass | Size | Note |
|---|---|---|
| 0 Safety | S–M (~1 day) | broker check S; unknown price M (C2 sites); XLSX hardening S–M depending on the crash Security found |
| 1 Spine | L (2–3 days) | one layout; `BrokerLedger` in Decimal, pinned by vectors from an independent reference (the ledger_ref.py method); preview sheet; one-write save + undo |
| 2 Overlaps | M | deposit matcher (exactly one candidate), newer file, remove by import_id |
| 3 Detail | M | lines per holding, listing choice, splits; German and the largest text size |
- iOS (my view; the iOS PO signs off before pass 1, not dispatched for this quick answer): `.fileImporter` for CSV/XLSX is standard HIG. Nothing leaves the phone, so the privacy label is unchanged. Not showing profit on a sale (D4) keeps it away from advice and tax. Portfolio is locked on Free, and the import must sit behind the same gate. Prices: respect the 25 requests/day quotes limit (refresh only on tap), as the plan says.
- Android: debt line only, plus the store-write check under C1.

## Per decision
- D1 agree (with C1). D2 agree, implemented per row (C4). D3 agree. D4 agree; currency per C3. D5 agree, only because the XLSX fix also closes an existing crash. D6 agree; implementation per C2. D7, D8 agree.
