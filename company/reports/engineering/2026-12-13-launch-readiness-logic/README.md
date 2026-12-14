# Launch readiness: the logic a screen walk can't see (D-founder-21, Engineering step 2)

_2026-12-13 · iOS core as it is in the main checkout today (a read-only rsync to `~/Library/Caches/jade-ios-src-engineering`) · pilot fixture `../2026-12-13-pilot-fixture/`_

**Answer.** The import and cycle maths are sound: parts add up to the whole to the cent, cycle dates are right, and a category fix sticks. **Three things give a pilot user wrong numbers about money:**
1. Fixed costs are counted twice, which makes "left to spend" read **€299 instead of €1,266** in the fixture today.
2. Transfers to your own savings count as spending: €300 a cycle.
3. Re-importing a statement doubles every long PayPal row.

**E1 and E2 are only partly caught, and only by the cloud AI step.** After an import, a signed-in user with AI consent gets an automatic categorise call, which can exclude a bill it judges "fixed" and a row it judges a "transfer" (`Categorize.swift:78-80, 160-168`). Without sign-in, with Flow 14's "Not now", or when the model answers wrong, the numbers stay wrong. Even when the AI step runs, it never checks a fixed cost filed outside "bills" (the Monatskarte is "transport"). The core budget number must not depend on an optional cloud answer. Four smaller findings put money in the wrong category or forget a decision. Nothing here has been fixed. Founder builds the fixes after Karan picks.

**Check it yourself** (about 30 s, nothing outside a temp folder is touched):
```
zsh "<this folder>/harness/run.sh"
```
The output must match `harness/expected-output.txt` line for line. Every probe line ends PASS, FAIL or INFO, with the numbers.

## Findings, worst first

| # | Job | What happens (probe) | Size (fix sketch) |
|---|---|---|---|
| E1 | J8, J9 | **Fixed costs count twice.** Onboarding's fixed costs (Miete 890, Handy 25.90, Monatskarte 51) come out of the budget (`Budget.swift` ccBudget). The same payments, imported or bank-synced, then count as spending again (`Cycle.swift` totals). Nothing matches a payment to a fixed cost; the only name match is for debt-linked rows (`Debts.swift:152-160`). The fixture is short **€966.90 every cycle**: on 13.12 Overview says **€299.06 left, €19.94 a day**, and the correct figure is **€1,265.96, €84.40 a day** (L10, L10b). Every pilot user who enters rent in onboarding and then imports or connects their bank gets this unless the AI step catches it, and that step only looks at rows filed as "bills" (`billToCheck`). The demo seed has fixed costs but no rent rows, which is why it was never seen. | **M.** Either (a) match each fixed cost to its payment (name + amount within 10%, the way Plan settles planned bills, C38) and leave the match out of spent, or (b) stop subtracting fixed costs once real payments arrive. That is a Karan/Design call and overlaps D-engineering-7. Name-only matching would catch 2 of these 3 (L10): "Handy (A1)" does not match "A1 Telekom". |
| E2 | J2 | **Money to your own savings counts as spending.** `Umbuchung auf Sparkonto … Lena Huber` is filed under "other", counted, €300 a cycle, 16% of the fixture's spending (L2b, L3). The transfer words and the holder-name check only run on money in (`Credits.swift` guess). The €200 coming back is excluded correctly (L2c), so one side of the same transfer counts and the other does not. | **S.** Run the same transfer words and holder-name check on money out, and exclude the row as an own transfer. When the phone is not sure, ask in the import review. |
| E3 | J1 | **Re-importing the same file doubles rows with names over 80 characters.** `commit` stores `merchant.prefix(80)` (`StatementImport.swift:504`), but the duplicate check builds its key from the full text in the file. Here that is 5 of 87 rows, every PayPal row, and 80 → 85 transactions after a second import (L1, L1b). Cutting the name at 80 also loses the end of long texts for good ("long names cut off" is partly storage, not only layout). | **S.** Cut the file's name the same way before building the key, or stop cutting at 80. An existing store has no long names to repair. |
| E4 | J9 | **A refund nets "other", not the shop's category.** The Zalando refund (`… Rueckzahlung ZALANDO SE Retoure`) has a different merchant key from the purchase (`… Ihr Einkauf bei ZALANDO SE`), so `Credits.category(.refund)` finds no shop and uses "other" (L2e). Shopping is overstated by €89.90 that cycle and "other" runs negative. | **M.** Match the refund to a recent purchase of the same amount (±1%) from a sender that shares the shop word, or ask in the review. |
| E5 | J9 | **"Paid back" nets the wrong category.** A friend's €24 share of a pizza (Pizzeria Riva €68.40, 11.09) nets **groceries**, because the rule takes the most recent payment of at least that amount in the last 30 days (Spar €31.85, 13.09) (L6a). | **S/M.** Show the candidate payments in the review and let the user pick, defaulting to the largest eating-out or shared-looking one. Design's call. |
| E6 | J4 | **A "Paid back" decision is remembered for the exact text only.** After marking `Jakob Steiner Pizza Freitag Anteil` as paid back, the same friend's `Jakob Steiner Kino Anteil` comes in undecided again (L6b). The rule key is the whole payment text (`Corrections.key`), not the person. | **M.** Key person rules on the sender's name. That needs a name/reference split, which this CSV has no column for. |
| E7 | J2 | Undecided money in **counts as income until someone decides**. The friend's €24 makes cycle 1's income €3,204 (L3[3], L2f). This is intended (the import review asks), but it means an unreviewed import overstates income. | Info |
| E8 | J8 | The budget uses the profile's income (€3,180) in the month the Weihnachtsremuneration arrives (€5,630 in) (L4c). The ExtraPay card is meant to cover that; **check on screen** what it offers. | Info (Design walk) |
| E9 | J1 | The import preview shows the card bill under "other" before the import is saved. It is excluded correctly afterwards (L2a). | Polish |
| E10 | J12 | The "spreadsheet" export can't be imported back: it writes expenses as positive numbers, so the importer reads 86 of 87 rows as money in (L9b). It is labelled for reading, not restore, but a user may try it. | Polish (or say so in the export footer) |

## What passed (no action)
- Card bills excluded after import, 4/4 (L2a).
- Salary counted as decided income, 4/4, so the D-founder-19 fix holds (L2d). Bank interest counts as income.
- The transfer back from savings is excluded (L2c).
- In every cycle the parts add up to the whole to the cent, and no counted row falls outside a category (L3).
- The early payday (Friday 27.11 for the 28th) starts the cycle correctly, and cycles meet with no gap or overlap (L4a, L4b).
- A category fix sticks: Billa till texts K1, K2 and K3 group as one merchant, and next month's PayPal and Billa land where the user put them (L5a, L5c, L5d).
- Deleting a custom category moves its rows to "other" and keeps every euro (L7).
- Excluding one payment lowers the cycle by exactly its amount and does not write a "never count this shop" rule (L8a, L8b).
- The backup reopens byte-identical (L9).

## Not covered (said plainly)
- **Bank re-sync** was read, not run. `BankSync.plan` dedupes by the bank's own transaction id first (`BankSync.swift:68-84`), so re-syncing the same bank rows is safe. A statement imported over bank rows relies on Flow 12's twin matching, which I did not exercise here.
- Search (J6), receipt splits (J7), Ask Jade (J11), sign-out and delete (J12) are UI or network paths; Design's walk covers them.
- **Android was not run.** Per the brief, its gaps are parity debt.
- The fixture is one person's pattern. Different banks put the name in different columns, and this CSV has one name column.
- Verifier: `verifier.md`. E3 and E2 CONFIRMED; E1 PARTLY, because of the AI-only path above. I have not run the AI path (it is a network call).
