# Day-one jobs, final list (Research, 2026-12-13, D-founder-21)

IDs J1-J12 are unchanged from the brief so Design's walk still lines up. J0, J13 and J14 are new.
"Must" = the pilot does not go out until it passes. "Should" = ranked, but does not hold the pilot.
The musts are my judgement from the sources at the end, not from user data.

| ID | Job (the person's words) | Level | Passes when | Change from draft |
|---|---|---|---|---|
| J0 | "Decide whether I trust this with my money data" | must | Before the first import or connect, I can read what stays on the phone, what is sent and to whom, and say no without losing the app | **new** (both price panels named trust as the gate; synthetic, so a hypothesis) |
| J1 | "Get my money in" (bank or statement file) | must | One sitting; I see what was imported, how many rows, from which date to which; importing again adds nothing twice; a wrong file says why | bad-file case added |
| J2 | "See what came in and what went out" | must | Every amount reads as in or out without relying on colour; salary is income; own-account transfers count in neither; a refund or a friend paying me back reduces the spend instead of raising income; cash withdrawals are visible as cash | refunds, paybacks, cash added |
| J3 | "Check it understood my payments" | must | Grouped by merchant; I can open the payments behind each; names readable in full; unsure ones are easy to find; I confirm or change in a few taps | unsure ones added |
| J4 | "Fix a wrong one" | must | From any payment or merchant; I can choose this one only or all from that merchant; it sticks on the next import; I can undo | one-or-all added |
| J5 | "Use my own category" | must: create, pick. should: rename, delete | Create it at the moment I need it; deleting one loses no payments | split must/should |
| J6 | "Find that payment" | must | By merchant or amount; date by scrolling months is enough; I can open it | amount and date search relaxed |
| J7 | "Correct the record" | must: edit, exclude, delete, add by hand. should: split | Each from the payment itself; totals move as I expect; a delete asks or can be undone | split is should |
| J8 | "Know what I can still spend" | must | One number on the first screen; I can open how it was worked out, in words I can follow, including money set aside and bills still coming; it says so when it lacks data | bills still coming, thin data added |
| J9 | "See where my money went" | must | By category with the payments behind each total; parts add to the whole to the cent; I can look at last month | last month added |
| J10 | "Tell it my income, payday and budget" | must | Found in Settings; 13th/14th salary or irregular income does not break the number; changes show everywhere | 14 salaries added (AT) |
| J11 | "Get help when something looks wrong" | should | A way to fix it myself from where I saw it (covered by J4/J7); Ask Jade answers from my numbers | demoted: the fix path is the must, the assistant is not |
| J12 | "Leave" | must: delete everything, sign out. should: export/backup | Delete says what goes and works; sign out keeps or removes data as it says | split |
| J13 | "Trust that the numbers match my bank" | must | After an import I can compare a balance or a month's total with my bank and it matches, or the app shows why not | **new** |
| J14 | "Come back a few days later" | must | New payments arrive (refresh or a new file) without doubles; my fixes are still there; an ended bank access says so and offers reconnect | **new** (a pilot lasts longer than one day) |

**Pass conditions for every job (not separate jobs):** German and English complete on that path,
Austrian formats (dd.mm., 1.234,56 €); nothing cut off at large text size; empty, loading, error
and offline states say what to do; the app never shows a confident number it cannot back.

## Not day one (do not let these hold the pilot)
Widgets, Siri, stories/recap, savings tree, investing, debts, voice, contract or subscription
management, several-person sharing, transfers or payments (Jade is read-only), Android parity.

## Checked against other apps
What I could confirm; where a source is third-party or a search summary, treat it as a lead.
- Finanzguru: changing a category from the payment, with an offer to change the others from the same
  payee (third-party guide, [diefinanzarena.de](https://www.diefinanzarena.de/blog/finanzguru-anleitung)) → J4 one-or-all.
  Reviewers complain that cash withdrawals cannot be categorised (`product/research/competitors-2026-10.md`) → J2.
- George (AT): groups unsorted payments by sender/receiver and walks you through making rules
  ([Sparkasse help](https://www.sparkasse.at/de/george-help/george/zusatzfunktionen/finanz-manager/finanz-manager-assistent)) → J3. Jade should be at least this good: it is the pilot user's bank app.
- YNAB: imported payments are approved; transfers are linked so they are not counted twice; file
  imports arrive unsorted ([approving](https://support.ynab.com/en_us/approving-and-matching-transactions-a-guide-ByYNZaQ1i.md),
  [transfers](https://support.ynab.com/en_us/transfer-transactions-a-guide-HJOsZz4Jj.md),
  [file import](https://support.ynab.com/en_us/file-based-import-a-guide-Bkj4Sszyo.md)) → J1, J2, J3.
- Copilot: rules apply to past and future payments and its help warns they cannot be undone
  ([name rules](https://intercom.help/copilotmoney/en/articles/3971270-creating-name-rules)) → J4 keeps undo.
- MoneyMoney: nothing confirmed this cycle. None of these apps was tried by hand.

## Bank data in the pilot
Friends connect their **real** bank: the production Enable Banking app, with Karan sitting with each one
(D-founder-17, which overrides D-founder-15's sandbox). So J2, J3, J9, J13 and J14 are tested on real
payments. A statement file is the second rail. One open check: Legal's register says restricted
production covers linking your own accounts only
(`company/reports/legal/2026-11-12-partner-terms-register.md`), so a friend's connect may be refused;
if it is, use the file and write that down.
