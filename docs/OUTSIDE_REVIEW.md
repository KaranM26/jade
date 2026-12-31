# Reviewing Jade from outside this setup

A one-page guide for an independent reviewer (another person or another AI tool).

## What Jade is

Jade is a local-first personal finance app. Every user's data lives **encrypted on their own phone**.
The backend is Supabase edge functions only (`supabase/functions/*`, Deno). They call the bank API
(Enable Banking), the Claude API and market data. They store no payments. They do hold the plan, AI usage counts, and bank connection and account IDs.

There is **no user data in this repo**, by design. The only money data here is made-up: demo data
(`native/ios/JadeApp/Sources/JadeCore/Demo.swift`) and test fixtures ("Lena Huber" and so on).

## Read these first

1. `product/APP_BRIEF.md`: what the app is, who it is for, and the questions we want answered.
2. `product/APP_SPEC.md`: money rules, features by journey, what is done and what is pending.
3. `product/app-screens/README.md`: the screens, arranged by user journey (made-up data).

The newest app code is on branch `claude/co-engineering-7d1f90`, not yet on `main`.

## Which code is current

| Part | Where | Status |
|---|---|---|
| **iOS app (Swift)** | `native/ios/` (`JadeApp` = JadeCore logic + JadeUI, `JadeStore` = encrypted store, `JadeDevice` = Xcode app) | **The product.** Everything new is built here. |
| Web app | `web/app.html` | **Frozen since 2026-10-21.** Kept only as the reference the Swift port was checked against; it lags iOS. |
| Android (Kotlin) | `native/android/` | **On hold** since 2026-12-14. Behind iOS; what it owes is in `docs/plans/ANDROID_PENDING.md`. |
| Edge functions | `supabase/functions/` | Live |

Start with `HANDOFF.md` (current state, top section) and `CLAUDE.md` (conventions). Product
decisions are in `company/decisions.md`. How money is counted is in Flow 15
(`product/journeys/stay-in-control-this-cycle/flows/15-money-model.html`). The user-facing names
are in `docs/plans/PLAN_labels_glossary.md`.

## What runs on Windows

| Want to | On Windows? | How |
|---|---|---|
| Read and analyse all code | Yes | — |
| Run the **iOS app** | **No** | Needs macOS + Xcode. |
| Run the **iOS logic tests** (783 on the newest branch, Swift Testing) | **No** | JadeCore imports Apple-only frameworks (CryptoKit, Security, NaturalLanguage, CoreGraphics, Compression), so it does not compile with Swift for Windows. The tests need a Mac: `cd native/ios/JadeApp && swift test`. |
| Run the web demo | Yes | `npm run serve` (needs a bash shell such as Git Bash or WSL, because `copy` uses `cp`), then open `http://localhost:5173/app.html?demo=1`. It shows the **frozen web build**, not today's iOS behaviour. |
| Run or read the edge functions | Yes | Deno. Calling them needs the project's secrets, which are **not** in the repo. |
| Run Android | Yes | Android Studio (`native/android`). On hold and behind iOS. |

## Points worth checking

- **The money model** (`JadeCore/MoneyModel.swift`, `OverviewModel.swift`, `Debts.swift`, `DebtRows.swift`): a payment is
  counted (income, bills, everyday) or not counted (own transfer, loan, rental deposit). The hero is this month's net;
  "Where you stand" = current balance + owed to you − you owe.
- **What leaves the phone**: AI calls (`JadeCore/AskContext.swift`, `Pseudonymise.swift`) mask people's names; the only
  shared data is the k-anonymous merchant dictionary (`supabase/functions/merchant-dict`).
- **Store encryption and backups**: `native/ios/JadeStore`.
- **Edge-function auth, rate limits and prompt-injection guards**: `supabase/functions/_shared`, `ask-finly`.

## Not in the repo

User data, API keys and secrets, the App Store and TestFlight setup, and the git-ignored `archive/` and `www/`.
