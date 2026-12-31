# Jade: app spec and status

_31 December 2026. Describes the iPhone app on branch `claude/co-engineering-7d1f90` (commit 18d912f2), which is newer than `main` and
`android-cloud-features`. Short version: [APP_BRIEF.md](APP_BRIEF.md). Screens: [app-screens/](app-screens/README.md)._

**Status words.** **Built**: in the app. **Branch**: built and tested, not merged. **Not live**: server part finished,
not deployed. **Planned**: designed, no code. **Open**: needs a decision.

## 1. The money rules

Source of truth: [Flow 15](journeys/stay-in-control-this-cycle/flows/15-money-model.html). Code: `JadeCore/MoneyModel.swift`.

- **Cycle:** payday to payday. The first one starts at the last payday before setup.
- **Every payment is one of three kinds:** *in*, *out* or *moved*. Moved covers transfers between your own accounts, loans
  passing through and rental deposits. It is shown, but not counted.
- **Net this month = money in − bills − everyday.** The same sum is meant to be used on every screen; the names
  still differ (§5).
- **Bills or everyday** is set per category, and the user can move a category.
- **Money back** (a refund, a friend repaying) lowers the category it was for. It is not income.
- **Bills still to come** are bills typed in setup, or paid last month, that have not appeared yet.
- **Free to spend = net this month − bills still to come − savings goal.** Shown only when there is a savings goal.
- **Where you stand = current balance + owed to you − you owe.** Shown only when balances are known.
- There is no budget, so the app should never say "over budget". Smart Shop and Subscriptions still show budget
  percentages (§5).

## 2. Structure

Bottom bar: **Overview · Money · Invest · Chats · Settings**. *Money* holds History, Plan, Shop, Subscriptions, Savings and
Loans. *Invest* holds Portfolio and Watchlist. Everything except Overview, History, Chats and Settings is a module the
user switches on. A group appears only when two or more of its screens are on; otherwise the screen gets its own tab.

## 3. Features by user journey

| Journey | What it does | Status |
|---|---|---|
| **1 First run** | Sign-in. Setup in 8 steps: welcome, about you, goal, money in, bills, plan, reminders, how to add your money | Branch |
| | A demo with made-up data | Built |
| **2 Bring in money data** | Connect a bank (Enable Banking), after an explanation of what happens to the data | Built; server fix **not live** |
| | Import a statement (CSV and Excel read on the phone; PDF read by AI) | Built |
| | Scan a receipt and split it by category | Built |
| | Type a payment or income by hand | Built |
| **3 Check where I stand** | Overview: net this month, where you stand, free to spend, cards the user can reorder | Built |
| | Bills still to come: say whether a bill is paid, skip it, or pick the payment | Branch |
| | "Take a moment" before a large planned expense; treat ideas | Built, known faults (§5) |
| | Home and lock-screen widgets, Siri and shortcuts | Built; the newest version is unchecked, and Siri by voice is unproven |
| **4 Review and correct** | "Check what came in" after an import; change one payment or everything from a shop; Find & edit; own categories | Built |
| **5 History** | One cycle: chart of where it went, money in and out, payments; more charts one tap away; search | Branch |
| **6 Plan and modules** | Plan: weekly amount, income coming, planned expenses | Built |
| | Subscriptions, Savings (with a tree that grows), Loans, Smart Shop (pantry and shopping list) | Built |
| **7 Ask Jade** | Questions by text or voice, saved chats, a log of changes. Only the latest change can be undone, and only until the app closes | Built |
| | Can: re-sort a shop, say what a money-in row is, change profile and salary timing, clean subscriptions, switch modules on, add pantry items, holdings and watchlist entries | Built |
| **8 Month end and return** | A recap story each cycle; warnings when data is old or bank access runs out | Built |
| **9 Investing** | Portfolio, watchlist, stock page, price alerts, AI read of a stock, Discover. Tracking only, never advice | Built, Max only; hidden at launch |
| | Import a broker's file | Planned |
| **10 Pay** | Free / Plus / Max limits enforced on the server | Built |
| | Paywall and App Store purchase | Designed (Flow 09); not on the phone yet |
| **11 Settings and privacy** | Profile, budget, categories, modules, notifications, look and language, Face ID lock | Built |
| | Encrypted backup with a passphrase, CSV download, AI permissions | Built |
| | Delete account in the app | Built; ending bank access and the Apple login on deletion is **not live** |

## 4. What changed in December 2026

- The money rules were rebuilt as a ledger (section 1). Loans and deposits no longer count as income or spending.
- Setup went from 15 screens to 8, and History became calmer.
- One name per idea across the app, in English and German.
- Accessibility pass: largest text size, contrast and VoiceOver labels.
- Typed bills are held back from Free to spend until paid, with the new Bills still to come screen.
- Setup keypad and dark-mode fixes.
- History opens on the chart, then the figures and payments, with "More charts" always last.

## 5. What is pending

The full decision list is in `company/state/founder.md` under "Waiting on Karan".

**Finished, waiting for a go-ahead**
- Server privacy fix for bank connections. It also ends the bank's permission when you disconnect.
- Full test of the app and server branches together, then the merge.
- Ending the Apple login on account deletion (also needs an Apple key).

**Known faults.** Taking the pictures turned up 52, listed in full on the
[screens page](app-screens/README.md#faults-seen-while-taking-the-pictures). The seven serious ones, none fixed yet:
1. "Import a backup" on the first setup screen does nothing.
2. What is left differs by screen: €548 on Overview, €298 in Plan (only Plan subtracts planned costs), €873 on the widget.
3. Rent paid once a month sets off an overspending warning.
4. After weeks without new data, the app still judges the user's spending.
5. At the largest text size the portfolio value breaks across two lines.
6. The bank page says the server holds nothing financial, but it also keeps bank connections.
7. The privacy policy says data is stored in a browser.

Known before that:
- "Take a moment": wrong day count, a hard-to-read button in dark mode, text cut at the largest size, and it does not
  pause when a purchase takes Free to spend below zero.
- Setup hint text is too faint in light mode.
- Subscriptions shows "0 % of budget" when there is none.
- Someone who only types payments is told their data is from an "import".
- Some widget notes and titles are cut in German or at the largest text; one Settings line is English in German.
- The bank sign-in step has no heading, back button or way to create an account.
- Bills still to come: a part payment of more than half counts as paid in full, and a failed save shows no message.
- The in-app privacy page is out of date.

**Not checked by anyone:** the newest widget and Siri text, a half-paid bill, the "short of your savings goal" line,
rent settling by itself, VoiceOver by ear.

**Launch blockers**
- The app must read the real plan (every phone currently behaves as Max), with Max hidden.
- Paywall, purchase and prices.
- Privacy page, terms, operator details and a lawyer's review.
- The bank-data contract. The provider's monthly minimum (€500 in year one) is why bank sync is a paid feature.
- Market-data licence, or that tool switched off in Ask.
- Automatic backups for the server's account data.

**Planned or open:** broker file import (designed), checking your books against the bank balance (designed), several
currencies across the whole app (not designed), Android (on hold; the list is in `docs/plans/ANDROID_PENDING.md`).

## 6. Plan limits today

Enforced on the server (`supabase/functions/_shared/entitlements.ts`). Testers are counted but never stopped.

| | Free | Plus | Max |
|---|---|---|---|
| Ask Jade | 5 a month | 300 a month | 300 a month |
| AI statement reading (PDF) | 1 a month | 30 a month | 30 a month |
| AI receipt reading | 4 a month | 60 a month | 60 a month |
| AI sorting | 2 a month | 60 a month | 60 a month |
| Banks | none | 3 | 5 |
| Live prices, stock reads, Discover | none | none | yes |

## 7. Data and privacy

The store is encrypted on the phone. There is no server copy of payments, so a lost phone without a backup means lost data.

**What leaves the phone, and when**

| What | To whom | When |
|---|---|---|
| Login | Supabase | Signing in |
| Plan, AI usage counts, bank connection and account IDs | Supabase | Using those features |
| Bank data | Enable Banking, through our server, back to the phone | Connecting or syncing a bank |
| A question with a summary, recent chat messages and recent grocery purchases; people's names are masked | Anthropic, through our server | Asking Jade, after permission |
| Statement PDFs, receipts, shop names to sort | Anthropic, through our server | Using those features, after permission |
| Unknown shop names, looked up in our shared shop list | Our server | Automatically when signed in |
| A short money summary, for treat ideas | Anthropic, through our server | After permission |
| Shop name and base category, added to that list | Our server | Only if the user agreed to share; published only once enough people sent the same shop |
| Stock symbols and price lookups | Market-data services, through our server | Investing features |
| A few facts about one holding, for the AI read | Anthropic, through our server | On tap, after permission |
| Currency codes, for exchange rates | An exchange-rate service | When a payment is in another currency |

There are no analytics or telemetry, so the app cannot measure its own success from usage data.

## 8. How it is built

- `native/ios/JadeApp`: `JadeCore` (logic) and `JadeUI` (SwiftUI). `JadeStore`: encrypted store. `JadeDevice`: Xcode app.
- `supabase/functions`: login-gated edge functions (Deno) that hold the API keys.
- 787 Swift tests on the app branch, as reported by its last full run.
- Decisions: `company/decisions.md`. Flows: `product/journeys/stay-in-control-this-cycle/flows/`.
