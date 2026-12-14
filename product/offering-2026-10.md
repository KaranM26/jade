# Jade — offering draft (2026-10-27)

Draft for Karan to decide. Every number marked **[you set]** is a proposal, not a decision.
Evidence: `product/research/competitors-2026-10.md` (sources inline there; unverified claims flagged).

## 1. Positioning

**One line**
- EN: *What you can spend until payday — and your data stays on your iPhone.*
- DE: *Was du bis zum Gehalt ausgeben kannst – und deine Daten bleiben auf deinem iPhone.*

Not "nothing leaves your phone": redacted AI calls, the k-anonymous merchant dictionary and bank
sync (Enable Banking) do leave it. The data-flow page (§4) lists each one.

**What we lead with — and what we don't**

| Claim | Use it? | Why |
|---|---|---|
| Payday-to-payday cycle, one verdict number | Yes, as the *job* | Finanzguru, PocketGuard, Revolut Pockets have a version; not unique alone |
| Your data stays on your iPhone, no tracking | Yes, with proof | Outbank claims "local only" too — we win on *proof* (data-flow page, privacy label) |
| An assistant that does things, on a private base | **Yes — the USP** | No DACH app has a chat that acts; Copilot does but is cloud + US-only |
| No commissions, nothing sold to you | Yes, explicitly | Finanzguru earns on insurance/contracts it brokers |
| Austria first | Yes | Finanzguru/finanzblick are DE-centred; AT has George, Outbank, bank apps |
| "Pays for itself" / ROI | **Never** | Flow 08: close to a return promise next to investing |

## 2. Market order

1. **Austria** — store listing in Austrian German first; screenshots with Erste/George,
   Raiffeisen, BAWAG, Bank Austria rows; payday and 14 salaries handled (see the verdict pass).
2. **Germany** — second; here free bank sync is the norm (finanzblick, Finanzguru), so the free
   tier must stand on **statement import** and the switcher presets.

## 3. Tiers

Bank sync stays paid (decided 2026-10-27: Enable Banking's year-one ramp is €500 per month
including 1,000 accounts (€6,000/yr), i.e. €0.50/account/month; free connections are not affordable;
corrected 2026-11-05 from "€0.50/account/year", quote PDF slide 13).

| | Free | Plus | Max |
|---|---|---|---|
| Verdict, pace, recap, streak, lapse/return | ✓ | ✓ | ✓ |
| Statement import (CSV/XLSX + switcher presets; PDF via AI) | ✓ (AI parse 1/month) | 30/month | 30/month |
| Receipts, manual, categorisation, corrections | ✓ | ✓ | ✓ |
| Plan, Subscriptions, Savings, Debts, Smart Shop | ✓ | ✓ | ✓ |
| Ask Jade | 5/month | 300/month | 300/month |
| Bank sync | — | up to 3 banks | up to 5 banks |
| Portfolio (local), Pulse cards | — | ✓ | ✓ |
| Live prices, charts, Jade's read, Discover, price alerts | — | — | ✓ |
| **Price** | €0 | **[you set]** | **[you set]** |

Limits above are what `supabase/functions/_shared/entitlements.ts` enforces today.

**Price anchors** (DACH, 2026, from the research)
- Outbank €3.99/mo · €39.99/yr (local-first, sync, no AI)
- Finanzguru Plus €0.99/week ≈ €4.29/mo (cloud, commissions; finanzguru.de FAQ, checked 2026-11-04) · finanzblick free
- MoneyMoney €79.99 one-off (Mac) · PocketGuard $149.99 lifetime
- YNAB $109/yr · Copilot $95/yr (US)

**Proposal [you set]**
- **Plus**: €3.49/mo or **€34.99/yr** — under Outbank, and it includes bank sync + AI.
- **Plus lifetime**: **€89 one-off**, *excluding* bank sync after year one? — **fork**: bank sync
  has a per-account yearly cost, so a lifetime that includes sync is an open-ended liability.
  Options: (a) lifetime = everything but sync; (b) lifetime + €X/yr sync add-on; (c) no lifetime.
- **Max**: €6.99/mo or **€59.99/yr** — subscription only (cloud AI and market data cost monthly).
- Yearly first in the paywall; no ROI copy; a `'limit'` denial never shows a price.

## 4. Trust, made checkable

- **"Where your data goes"** page in Settings and linked from onboarding: every off-device path,
  what it carries, when it runs (bank, parse-statement redacted, receipt items on tap, categorize,
  ask-finly, stock-read's 4 position fields, merchant-dict names+category, FX `?from=EUR`).
- **App Privacy label**: aim for the narrowest honest label; AI text is processed, not stored
  — confirm the exact categories against the edge functions before submission.
- Store copy says *no ads, no tracking, no commissions*.

## 5. Growth with zero telemetry

- In-app review prompt (`SKStoreReviewController`) after a recap with the cycle closed under.
- Pitch the privacy angle to iphone-ticker / iFun / t3n ("Finanzguru alternative" pieces exist).
- TestFlight cohort in Vienna first; ask for the mid-cycle moment in their words.

## Decisions for Karan

1. Plus and Max prices (and whether monthly is offered at all).
2. Lifetime: (a) / (b) / (c) above.
3. Whether Austrian German is a separate store localisation or the German listing leans AT.
