# Pilot fixture — 2026-12-13 (D-founder-21, Engineering step 1)

A fictional Austrian current account, so the launch-readiness walk does not run on toy data. Holder **Lena Huber**
(a made-up name: no real person or account). Every IBAN and card number is fake.

| File | What it is |
|---|---|
| `pilot-statement.csv` | 87 bookings, 28.08.2026 – 12.12.2026: the **first-import** test (J1, J3) |
| `jade-pilot-fixture.finlybackup` | The same 87 rows already imported, plus a profile (Lena Huber, AT, EUR, income €3,180, cycle day 28, fixed Miete 890 / Handy 25.90 / Monatskarte 51): the **"a few months in"** test (J2, J4–J10). Passphrase **`jade-pilot-2026`** (a test value) |
| `harness/` | `make_csv.py` (makes the CSV), `main.swift` (imports it through the app's own `StatementImport` → `commit` → `Backup.portable`), `run.sh` (rebuilds and checks both), `expected-output.txt` |

## What's in it
- **Cycles:** payday on the 28th. There are three full cycles (28.08–27.09, 28.09–27.10, 28.10–26.11) and the current one from **27.11**. The November salary arrives on Friday 27.11 because the 28th is a Saturday, which tests the early-payday rule. November pays €5,630 because it includes the Weihnachtsremuneration (Austria pays 14 salaries a year).
- **Salary** text carries the holder's name: `Lohn/Gehalt 11/2026 Lena Huber ALPENTECH SOFTWARE GMBH`.
- **Rent**, A1 phone and Wiener Linien Monatskarte (fixed costs). The subscriptions are Spotify and Netflix.
- **Groceries:** Billa, Billa Plus, Spar and Hofer, with branch numbers and till times (`BILLA DANKT 6113 WIEN 1100 K1 18:02` / `… K3 09:47`), plus dm.
- **Long, ugly bank text** from PayPal/Zalando (125 characters) and Amazon EU, with an order number that changes each time.
- **Card bill:** `Kreditkartenabrechnung Mastercard …` once a cycle. It should be excluded, because the card's purchases are the spending.
- **Savings transfers:** €300 out to savings every cycle (`Umbuchung auf Sparkonto … Lena Huber`) and €200 back in once (24.10).
- **One-offs:** a Zalando refund (`Rueckzahlung … Retoure`, €89.90, 09.10), a friend paying back part of a pizza bill (`Jakob Steiner Pizza Freitag Anteil`, €24, 16.09), €100 cash at a machine every cycle, two London card payments booked in EUR with the GBP amount in the text, and bank interest (`Habenzinsen`, €0.84).
- **Format:** a generic Austrian-bank layout, not a byte copy of any bank's export. The columns are `Buchungsdatum;Valutadatum;Empfänger/Auftraggeber;Betrag;Währung;Saldo`, separated by `;`, with amounts written `1.234,56`, CRLF line endings and UTF-8.

## How to load it (your own simulator clone, signed Debug build, per the brief)
**CSV, first import.** Copy it to a path without spaces first:
```
cp "<this folder>/pilot-statement.csv" ~/Library/Caches/pilot-statement.csv
```
On a fresh store, either:
- launch with `-JadeNoLogin YES -JadeImportFile ~/Library/Caches/pilot-statement.csv` (DEBUG builds only; opens the importer on that file), or
- drag the file onto the Simulator window (it lands in Files) and use **Settings → Your data → Import a bank statement**.

**Backup, a few months in.** Drag `jade-pilot-fixture.finlybackup` onto the Simulator window, then choose **Restore from a backup** (on the first-run import screen, or in Settings → Your data) and enter `jade-pilot-2026`.

**Proof it loads:** `harness/expected-output.txt` shows the backup reopening through `DeviceStore.decode` (the call that `ImportScreen.swift:237` uses on restore): 80 transactions, 7 incomes, holder Lena Huber, cycle day 28. I have **not** opened it on a simulator screen. If the restore fails on screen, that is a finding.

**Rebuild and check:** `zsh harness/run.sh` (needs `~/Library/Caches/jade-ios-src-engineering`, an rsync of `native/ios`, about 25 s).

## What the app's own import code does with it (full list: ../2026-12-13-launch-readiness-logic/README.md) (from `expected-output.txt`, current main-checkout code)
These are already findings for the logic report. Please don't treat them as fixture mistakes:
1. **Re-importing the same file doubles 5 rows**, all of them PayPal. `commit` stores names cut to 80 characters (`StatementImport.swift:504`), but the duplicate check compares the full name in the file.
2. **The €300 a cycle to savings counts as spending under "other".** Only the money coming back in is seen as an own transfer.
3. ~~The card bill counts as spending~~ **Corrected:** the card bill IS excluded once the import is saved (`applyingCardBills`, in `afterInsert`). The import preview still shows it under "other" before you tap Import, which may confuse people. My first note was read from the preview, and it was wrong.
4. **The Zalando refund nets "other", not "shopping"**, so shopping stays overstated by €89.90.
5. **The friend's €24 comes in as undecided income** (`income?`) until the user picks "Paid back".
6. **TFL London lands in "other"**, while Pret lands in eating out.
7. **Salary is income, decided** (the D-founder-19 fix holds), and so is the interest.
