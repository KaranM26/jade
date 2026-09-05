# Prompt for Claude Code — monetisation scaffolding (tiers, metering, paywall)

Copy everything below the line into Claude Code. Read CLAUDE.md and HANDOFF.md first. This is **Phase 1**: full entitlement + metering + paywall system, testable end-to-end WITHOUT App Store billing (tiers assigned via table rows). Phase 2 (RevenueCat/StoreKit purchase flow) is a separate later prompt — design nothing that blocks it.

---

## Tiers (product truth — encode centrally, once)

| | **Free "Track"** | **Plus "Autopilot"** €3.99/mo · €41.99/yr | **Max "Grow"** €6.99/mo · €71.99/yr |
|---|---|---|---|
| Manual entry, CSV/receipt import (on-device OCR) | ✓ | ✓ | ✓ |
| Crowd dictionary + keyword/MCC categorisation | ✓ unlimited | ✓ | ✓ |
| Cycles, charts, donut, tree, harvest, treats, debt, plan | ✓ | ✓ | ✓ |
| Encrypted backup/export | ✓ ALWAYS — never gate | ✓ | ✓ |
| AI chat (`ask-finly`) | 5 msgs/mo | fair-use unlimited (soft cap 300/mo) | same as Plus |
| Statement parse (`parse-statement`) | 1/mo | unlimited (soft cap 30/mo) | same |
| AI categorisation (`categorize`) | 2 runs/mo | unlimited (soft cap 60/mo) | same |
| Receipt line items (`parse-receipt`) | 4/mo | unlimited (soft cap 60/mo) | same |
| Cycle check | 1/week | daily | daily |
| Treat engine (`suggest-treat`) | ✓ (it's cheap + it's the brand) | ✓ | ✓ |
| Bank auto-sync (`bank`) | ✗ | up to 3 banks | up to 5 banks |
| Manual portfolio table | ✗ (module hidden) | ✓ | ✓ |
| Live quotes (`quotes`) | ✗ | ✗ | ✓ |
| Pulse (`analyze-portfolio`) | ✗ | ✗ | 4 runs/mo |
| Watchlist thesis-checks | ✗ | ✗ | ✓ |

Soft caps exist only to stop abuse/runaway cost; hitting one shows a kind "heavy month! resets on the 1st" message, never an upsell.

## Architecture principle

The client is local-first and untrusted — **all enforcement lives server-side in the edge functions**, which are already the only server touchpoints for every paid feature. The client only *renders* entitlement state (locks, meters, paywall), never decides it. `merchant-dict` stays ungated (free users feed the dictionary — that's the moat).

## 1. Tables (new `migration_YYYY-MM-DD_entitlements.sql`)

- `entitlements(user_id uuid pk, tier text check in ('free','plus','max'), source text check in ('iap','stripe','comp','trial'), expires_at timestamptz null, updated_at)`. No row = free. `source='comp'` = complimentary (the master/test account) — treated exactly like paid, never expires unless expires_at set.
- `usage_counters(user_id, metric text, period text, count int, primary key(user_id,metric,period))` — period = `YYYY-MM` (or `YYYY-WW` for weekly metrics).
- RLS enabled, ZERO policies (service-role only, same pattern as merchant-dict).

## 2. Shared gate helper (`supabase/functions/_shared/entitlements.ts`)

`gate(db, userId, feature)` → resolves tier (with **3-day grace** past expires_at, then downgrade to free), looks up the feature's limit for that tier from ONE central `LIMITS` map (mirror of the table above), increments `usage_counters` atomically, and returns `{ok}` or `{ok:false, reason:'upgrade'|'limit', tier, remaining, resets}`. Functions return HTTP 200 with `{error:'gate', gate:{...}}` on denial (not 4xx — supabase-js error handling there is lossy; the client checks `data.gate`).
Also export `getEntitlement(db,userId)` returning `{tier, usage:{metric:remaining}}` for the client UI.

## 3. Wire into each function

- `ask-finly`: metric `chat` (the inline Cycle check sends `kind:'cycle_check'` in the body → separate metric `cycle_check`, limits 1/week free · 1/day paid).
- `parse-statement` → `parse`; `categorize` → `categorize`; `parse-receipt` → `receipt`.
- `analyze-portfolio` → tier max + metric `pulse` (4/mo).
- `quotes` → tier max, no metric.
- `bank`: ops `connect`/`finalize` → tier plus/max; **connection cap enforced server-side** via a new `bank_sessions(user_id, session_id, account_uids text[], created_at)` row written at finalize (the local `bank_connections` table is invisible to the server — this server-side ledger is the countable truth). `connect` refuses when distinct active sessions ≥ cap (3 plus / 5 max). op `fetch_tx`/`balances` → tier plus/max (data already flows only for connected accounts).
- `suggest-treat`, `merchant-dict`: ungated (leave as-is).
- DEMO mode never reaches these functions (client shims) — demo shows everything unlocked.

## 4. New tiny edge function `entitlement`

GET-style op returning `getEntitlement` — called by the client on boot and after any gate denial, cached in memory + localStorage (1h TTL). Never trusted for enforcement, only for UI.

## 5. Client (app.html)

- `ENT` global from the `entitlement` function; `entTier()`, `entRemaining(metric)` helpers; DEMO → `{tier:'max'}`.
- **Paywall modal** (`openPaywall(feature)`): tier matrix (the table above, compact), current tier highlighted, per-feature headline ("Bank sync is part of Autopilot"), price buttons that in Phase 1 show "Coming soon — TestFlight builds get Plus free" (Phase 2 replaces with StoreKit purchase). Kind tone per CDS-ish content rules: no shame, no fake urgency.
- **Gate handling**: every `sb.functions.invoke` call site checks `data.gate` — `reason:'upgrade'` → `openPaywall(feature)`; `reason:'limit'` → inline "X resets on {date}" message (chat gets it as an AI-bubble-style system note; import flows as `importStatus`).
- **Locks in UI**: bank pane (Free: connect button → paywall), Invest tab (Free: module hidden from Tabs & modules with a lock note; Plus: table visible, "Refresh prices"/Pulse buttons show lock → paywall), Cycle check button shows "1/week" hint on Free.
- **Meters**: subtle "5 left this month" caption under the chat input on Free only. No meters for paid soft caps.
- Settings → new "Plan" card: current tier, usage this month, "Manage subscription" (Phase 1: shows tier source; comp shows "Founder account").

## 6. Master account (the user's own)

Seed SQL in the migration file (commented, with a placeholder uuid): `insert into entitlements(user_id,tier,source) values ('<USER_UUID>','max','comp');` — the user runs it with his auth uid (visible in Supabase auth dashboard). Comp = full Max, no counters… actually DO count comp usage in `usage_counters` (so he sees real meter behaviour) but never deny. Add `FOUNDER_BYPASS` nowhere else — no client-side backdoors, no env-var user lists.

## 7. Verify

- Unit-test the gate helper logic (limits, period rollover, grace, comp).
- Manual matrix: free row (no entitlement) → chat denies on 6th message with paywall; plus row → bank connect allowed, quotes denied; max row → pulse denies on 5th run/mo; comp row → everything allowed, counters still increment.
- Demo untouched. Deploy list: ALL gated functions + new `entitlement` + run the migration. Update HANDOFF per session-end convention.

## Phase 2 (later, separate prompt — do not build now)

RevenueCat SDK in the Capacitor shell → webhook edge function (`revenuecat-webhook`, `--no-verify-jwt` + signature check) upserting `entitlements` with `source:'iap'`; paywall buttons call StoreKit; App Store products: `finly.plus.monthly/annual`, `finly.max.monthly/annual` + 14-day Max intro trial. Stripe web checkout can join later via the same table.
