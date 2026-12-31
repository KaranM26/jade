# Jade: app brief

_31 December 2026. For someone (or an AI model) seeing the app for the first time. Details: [APP_SPEC.md](APP_SPEC.md). Screens by user journey: [app-screens/](app-screens/README.md)._

## In one paragraph

Jade is an iPhone app that shows what is happening with your money from one payday to the next. It reads your bank
statement, bank account, receipts or typed entries, and keeps a plain ledger: money in, bills, everyday spending, and
what is left. The data stays encrypted on the phone. You can ask Jade questions, and it can make changes for you.

## Who it is for

A salaried person in Austria or Germany, paid once a month, with a current account and a few fixed bills. They have no
system beyond checking the banking app. They are not in crisis and do not want a spreadsheet. (An assumption: the
interviews and surveys so far are synthetic, plus a handful of friends testing.)

**The job:** "I want to know if I can spend this, without doing the maths, and get to payday without a nasty surprise."

**The two moments:** payday, when money feels plentiful; and the tight moment at the till or in week three. One screen
has to serve both.

## What makes it different

1. **Payday to payday**, not calendar months.
2. **Private by design.** No ads, analytics or commissions. Data leaves the phone only for the features listed in the
   spec, and AI features ask first.
3. **An assistant that acts.** Ask Jade can sort shops or add to the pantry, and the latest change can be
   undone until the app is closed.
4. **A ledger, not a budget.** What you typed in setup is a plan. It never changes what actually happened.
   (Smart Shop and Subscriptions still show leftover budget percentages; that is a known fault.)

## Where it stands

| | |
|---|---|
| Platform | iPhone (Swift). Android is on hold and the web version is frozen. |
| Users | The founder and a few friends, through TestFlight. Not in the App Store. No revenue. |
| Languages | English and German |
| Plans at launch | Free and Plus. Max (live prices, price alerts, stock reads) stays hidden until it is sold. Testers have Max, and some screens still mention it. |
| Price | Not decided. Plus at €4.99 a month is being considered. |
| Markets | Austria first, then Germany; Slovenia and Denmark as tests |

## What has to happen before launch

1. Release the finished server fix for bank connections (tested in simulation, not live).
2. Merge the two finished code branches after one full test together.
3. Make the app read the real plan. Every phone currently behaves as Max.
4. Replace the privacy page and terms; a lawyer must review the public version.
5. Finish payments (paywall and App Store purchase), and set prices.
6. Settle the bank-data contract and the operator's legal details.

## What we want an outside view on

- Is it clear within ten seconds what Jade is and what the big number means?
- Can someone answer "can I spend €40?" from the first screen?
- Are there too many screens, names or ideas? What would you remove?
- Does first-time setup ask for the right things in the right order?
- Do the numbers on different screens feel as if they agree?
- Would you trust it with your bank? What would make you hesitate?
- Does the investing part belong in this app?
- What would you fix first before showing it to strangers?

Look at the pictures first. The faults we already know are listed at the end of the
[screens page](app-screens/README.md#faults-seen-while-taking-the-pictures); tell us what is missing from that list.

Please separate what you saw in the screenshots from what you assume.
