# Fix groups 1 to 3: checked on screen

Design · 2026-12-26 · `claude/co-engineering-7d1f90@366482e8`, two fresh installs, iOS Simulator, German (Austria), normal and largest text. Made-up statements: one up to 25 Dec, one that stops on 12 Dec.

- **Group 1: APPROVED.** One leftover at the largest text (4).
- **Group 2: APPROVED.**
- **Group 3: APPROVE IF 1 to 3 are fixed.**

## Fix before group 3 is done

| # | What happens | Fix | Shot |
|---|---|---|---|
| 1 | **A renamed bank account can be counted twice.** I typed a balance and changed the name to "Bankkonto George". Savings then still says "Dein Kontostand ist noch nicht dabei." and offers "Kontostand hinzufügen" again. The app recognises the entry by its exact name (`SavingsUI.swift`, `bankLabel`), so changing the app's language should break it too (read in the code, not tried). | Mark the entry as a bank balance when it is saved, not by its name | 11 |
| 2 | **Largest text: a recap card can open already scrolled down.** After scrolling card 2, card 3 opened with its title and number out of view. | Start each card at the top, for example `.id(i)` on the ScrollView | 18 |
| 3 | **VoiceOver reads Overview's number without its date.** The screen says "Stand 12. Dez."; the spoken label leaves it out (`LedgerHero.swift`, `accessibilityLabel`). Plan does read it. | Add the date to the label | 01 |

## Should fix

| # | What happens | Fix | Shot |
|---|---|---|---|
| 4 | B4 is not fixed in the shop sheet: "Ausgegeb / en". The fix went into the list page instead. | Stack the two tiles at the largest text (`HistoryChartsUI.swift:321`) | 21 |
| 5 | Largest text: the recap headline is cut, "Miete &…" | Two lines for words; one line only for amounts | 17 |
| 6 | Savings writes "€1,500 von €6,000" in German, which reads as one euro fifty | Same number format as the rest (`SavingsUI.swift:82`, `grouped`) | 11 |
| 7 | English on Savings: "Monthly (€)", "Return %/yr", "5Y" | „Monatlich (€)“, „Rendite % pro Jahr“, „5 J.“ | 09 |

## Small

- The balance sheet is titled "Weiteres Erspartes hinzufügen". From "Add balance" it should say "Add balance" · „Kontostand hinzufügen“. Shot 10.
- "Beim 1. bleiben" is about 20 pt high to tap; it needs 44 pt. "Am 27. beginnen" is 40 pt. Shot 01.
- Review sheet: the €89,90 "Geld zurück" row is listed under money in but is not in its total. Add a line as for own transfers: "Lowers your spending, not money in" · „Senkt deine Ausgaben, keine Einnahme“. Shot 08.
- "Andere Datei auswählen" is iOS blue, not the app's green. Shots 12, 13.

## Engineering's question: portfolio known, bank not

Hide the tree, its percent and the "safety net €0 of €6.000" line there too, until a bank balance or other savings are known. The verifier is right that it is the same false zero, and my spec missed it.

## What passed

| Item | Result |
|---|---|
| A1 dates | Plan and History say "Stand 12. Dez."; the daily average is hidden |
| A2 double full stop | Gone |
| B1, B2, B3 | Dates on their own line; no cut labels under Compare; "wenn dein Gehalt da ist" on two lines |
| 10 Month start | With no income typed, start on the 1st and pay on the 27th or 28th: the question shows, also when the statement stops early. After "Am 27. beginnen", −€1.578 became €3.978 and −€1.726 became €3.830 |
| 6 No balance | No total, no "Bank €0", no tree. Save needs an amount |
| 12 Plan | One total, "BIS 26. DEZ.", "noch 1 Tag", no weekly figure |
| 11 Review totals | €15.194,84 in and €7.647,06 out, the History figures from the walk |
| 8 Recap | Scrolls, Skip and Next stay in place, no timer seen (except 2 and 5) |
| Face ID sheet | Full height, both buttons reachable |
| 20 German | "91 neu (davon 8 Eingänge)", "z. B. 1200", "Einkommen", "Hinweise einschalten" |
| Group 2 messages | Broker file (largest text) and damaged Excel (normal text) refused with the agreed text; "Abbrechen" stays in reach |

Not checked: widget notes on a home screen, Savings with only a portfolio, Refresh with a connected bank, "Beim 1. bleiben" and whether it stays away, the Excel message at the largest text, English, dark mode, VoiceOver by ear, a real phone.
