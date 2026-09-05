# Finly Roadmap — coaching & cash-flow

> Drafted June 15, 2026. The throughline: **Finly understands your situation and coaches you through it.**
> Deterministic code does the numbers; the AI does narrative, planning, and coaching. Everything local-first and encrypted.

## Phase A — Know what you owe + a smarter assistant  ✓ DONE
- **Debt tab** (optional module): track money you owe (e.g. to family) as a real balance — original amount, what's left, record repayments, add when they lend more. Lives in the encrypted on-device store; no migration.
- **Assistant upgraded to Sonnet 4.6** (from Haiku) for multi-constraint budgeting/cash-flow reasoning. Requires `supabase functions deploy ask-finly`.
- **Debts fed into the AI context**, and the system prompt nudged so that when you ask "plan my month / what should my weekly spending be," it does proper cash-flow reasoning (income floor − fixed − planned + incoming, set against your debt and goals).

## Phase B — Plan the month (cash-flow + curated setup)  ✓ DONE
- **Upcoming items:** log expected one-off income (13th salary, tax refund, money coming from your sister) and planned expenses (a trip to Zadar) with dates → a forward view of the month's cash flow, not just past spending.
- **"Plan my month" AI:** given your income floor, fixed costs, upcoming in/out, debt and the trip, it proposes weekly allowances and a sensible repayment amount. The maths is deterministic; the AI explains it and adapts when you push back.
- **Curated journey onboarding:** a short interview — *how much do you earn and how steady is it? fixed costs? the one thing you want help with? are you covering a gap with borrowed money?* — that picks a budgeting method, starting numbers, and which modules to switch on. Low/variable income → a "stability-first" preset (budget to your floor, Smart Shop + Subscriptions on, Debt tracker on, investing off until you're consistently in budget).

## Phase C — Monthly sanity check  ✓ DONE (on-open check-in; native local-notification later)
- **On-open monthly check-in** (local-first, fires once per new month): reviews the previous cycle — came in over/under, biggest *movable* category, subscription creep, how irregular income landed, progress on the debt — and adds a short AI narrative with **one** concrete thing to try. Tone is supportive, never shaming.
- Native later: the same check-in can fire as an on-device local notification on the 1st (web can't).

## Phase D — Live market data
- **Alpha Vantage** via a cached server-side `quotes` function for live Portfolio/Watchlist prices (privacy-safe — only public tickers leave the device).
- **Alpha Vantage MCP** connected to the Sonnet assistant for research; gated, and waiting on a premium AV key before real users (free tier is 25 req/day).

## Phase E — Native app
- **Capacitor** wrapper → App Store / Play Store. The encryption *model* is unchanged (your data, your key, on your device); the *mechanism* upgrades: key stored in iOS Keychain / Android Keystore (hardware-backed Secure Enclave / StrongBox), unlocked with Face ID / fingerprint, with the passphrase as recovery. Move the encrypted blob from `localStorage` to native-backed storage for durability.

## Standing principles
- Numbers come from deterministic code; the AI coaches, plans, and explains — it never invents figures.
- Local-first and encrypted; the server only handles login + the AI and bank features, transiently.
- Track and educate, never give regulated financial/investment advice.
- Supportive tone throughout — irregular income and a tight month are hard, not a failure.

## Open decisions (for Phase B+)
1. Structured "upcoming items" data model vs. just letting you describe upcoming events to the AI in chat.
2. Whether debt nets into your net-worth figure on the Savings tab, or stays a separate liability view.
3. When to move Alpha Vantage to a premium key (before opening to real users).
