# Check and correct my books: flow verdict

Design · 2026-12-26 · pages in `product/journeys/books-roundtrip/`

**Verdict: APPROVE IF** the conditions below go into the pages before Engineering builds. The flow is sound: the bank side never moves, every change is shown before it is made, and it can be undone.

**For Karan: yes to all seven recommendations.**

| | Question | Recommendation |
|---|---|---|
| D1 | How far may AI go? | No AI now: the file comes back as a list of changes, all on the phone. Later, maybe, let AI see the check's sums and up to 40 shop names. Never the whole file |
| D2 | A secret signature in the file? | No. The export's id must already be on this phone, and you approve every change |
| D3 | Show the changes, or replace everything? | Show the changes, four fields only |
| D4 | A file this phone did not export? | Refuse it and say why |
| D5 | Rows added or deleted in the file? | Ignore them, and list them |
| D6 | Should a fix in the file teach Jade for next month? | Ask per shop, off by default |
| D7 | Keep the record of exports in backups? | Yes, so a file still works after moving phones |

## Conditions

1. **"Not counted" must say why.** D-founder-26 removed "Don't count", so a row the person takes out of the totals must be an own transfer, a loan or a deposit.
2. **List exactly which words may be typed** in the `counted_as` column, in English and German. Today it has about ten values and the pages do not say which are allowed.
3. **Use the one kind "Money back"** (D-founder-29).
4. **Final wording comes from Design** in both languages, for the export note and Check my books, which are still marked ASSUMPTION. Proposed names for the three sums: "Money in − money out", "Moved", "Change in your accounts".
5. **"Adds up" is not shown by colour alone**: a word and an icon too.
6. **Largest amounts first** in each group.
7. **Say what a fix teaches.** A fix in the app teaches a rule by default and a fix in the file does not (D6). One line at the switch must say so.
8. **Check my books can ship alone.** It is worth having without the file import. Both wait for the freeze to end (D-founder-21).

## For Security

The export does not guard shop names that start with `=`, `+`, `-` or `@` (`q()` in `LedgerExport.swift`). A spreadsheet may run such a name as a formula. Found by reading the code, not tried.
