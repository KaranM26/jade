# PLAN — Investment API × AI insight (the "finly Finance" research surface)

_Drafted 2026-07-22. **DECISIONS LOCKED (Karan, 2026-07-22):** (1) **Build for the premium AV key** — he buys it in August; code should assume premium throughput but STILL cache server-side (good practice, low latency) and degrade gracefully on the free tier until then. (2) Discovery = **educational framing with balanced pros AND cons**, explicitly "not a suggestion, just information the user acts on at their own risk." (3) Build **P1 (data + charts) this session**; AI reading = P2, discovery = P3._

## Vision (Karan, 2026-07-22)

Not a quick-bite Overview nudge. A **Yahoo/Apple-Finance-style research surface** living in the
Invest tab (Portfolio + Watchlist):

- Real market **data per stock** — price, day change, **fundamentals (EPS, P/E, market cap, div yield,
  52-week range, sector)**.
- A **3-month price line chart per stock** (sparkline in the row + a full chart in a stock-detail view).
- The **AI as analyst**: it *reads* the numbers for the user — "an EPS of 6.1 means…", "this P/E is high
  vs its sector because…" — plain-language, education-first.
- **Watchlist-driven discovery**: surface related instruments "to watch" based on what's already on the
  watchlist.

Engine decision (Karan): **reuse the heavy Pulse engine** (`analyze-portfolio`: Sonnet 5 + Alpha Vantage
MCP + web search) rather than a new cheap model. Gating decision (Karan): **Grow/Max only** — consistent
with today (Portfolio module + Pulse are already paid).

---

## ⚠️ Two hard constraints to decide FIRST

### 1. Alpha Vantage rate limits vs the data appetite

Free AV tier = **25 requests/day, 5/min**. This feature wants, per symbol:
- `TIME_SERIES_DAILY` (compact, ~100 daily closes ≈ 5 months) → the 3-month chart — **1 req/symbol**
- `OVERVIEW` (fundamentals: EPS, P/E, etc.) → **1 req/symbol**

A realistic portfolio (8 holdings) + watchlist (5) = 13 symbols × 2 = **26 requests for ONE full load** —
already over the entire free daily cap, for a single user. Today we dodge this because `quotes` only does
one `GLOBAL_QUOTE` per symbol on a manual button press.

**Options:**
- **(a) Server-side daily cache** (recommended). New `market_cache` table keyed by `symbol`: daily series
  refreshes at most once/day (data only changes after market close); `OVERVIEW` refreshes ~weekly (changes
  quarterly). Cache is **shared across all users** → the Nth Max user tracking VWCE costs 0 AV calls.
  Plus **lazy loading**: fetch a symbol's chart+fundamentals only when its detail view is opened, not the
  whole portfolio up front. With this, the free tier is realistically fine at low user counts.
- **(b) Premium AV key** (~$50/mo, 75 req/min). Removes the constraint outright but is a recurring cost;
  only worth it once (a) is proven insufficient.

→ **Recommendation: build (a) now; keep (b) as the scale lever.** Caching is needed regardless.

### 2. "Recommend shares to watch" vs the app's hard no-advice guardrail

Every AI surface in Finly carries a **strict rule**: _"education only. Never tell the user to buy, sell,
hold, or rebalance into a specific security."_ The watchlist footnote already reads _"a reading list, not a
recommendation."_ In the EU/Austria, **recommending specific securities can constitute regulated investment
advice (MiFID II).**

"Suggest shares to watch" sits right on that line. There's a defensible middle path, but it needs your
explicit call on how far to push:

- **Conservative (recommended):** framed as **educational discovery**, never a call to action. "Instruments
  in the same theme/sector as things you already track, for your own research" — the AI explains *why they're
  related*, never *why to buy*, every card carries the not-advice label. Stays inside the existing guardrail.
- **Aggressive:** explicit "consider watching X" suggestions. Higher product value, but this is the one that
  could be read as advice. I would not ship this without you accepting that risk knowingly (and probably a
  lawyer's eye before App Store review).

→ **Recommendation: conservative framing.** Same user value (discovery), keeps the guardrail intact.

---

## Architecture

### A. Data layer — new `market` edge function (or extend `quotes`)

Ops, all **Max-gated** (tier check like `quotes`), all **public symbols only leave the device** (same
privacy posture as today — no holdings, amounts, or budget context in this path):

- `history(symbols[])` → `{sym: [{d,close}...~90]}` from `TIME_SERIES_DAILY` (compact). Server-side
  `market_cache` (1-day TTL).
- `fundamentals(symbols[])` → `{sym:{eps,pe,mktcap,divYield,wk52hi,wk52lo,sector,name,...}}` from
  `OVERVIEW`. Cache ~7-day TTL.
- `market_cache` table: RLS-locked, zero policies, service-role only (like `merchant_dictionary`). New
  `migration_YYYY-MM-DD_market_cache.sql`.

### B. Client — the research surface (`app.html`)

- **Sparkline per row** (holdings + watchlist): tiny Chart.js line of the 90-day series, coloured by
  window direction. Chart.js 4.4.1 is already loaded globally. Needs a chart registry (like `HCHARTS`)
  destroyed on re-render — handoff explicitly tracks "no chart-instance leaks."
- **Stock detail view** (tap a holding/watchlist row): full 3-month line chart + a **stat grid** (price,
  day %, EPS, P/E, mkt cap, 52-wk range, div yield, sector) + an **AI reading** block.
- Lazy-fetch on detail open; skeleton while loading; graceful degrade if AV returns nothing (the row/stat
  just hides, price still shows from `quotes`). Fully localised (EN/DE), `esc()` on every symbol/name.

> **P2 UPDATE (2026-07-23):** shipped as an **on-demand per-stock read** (new `stock-read` Haiku fn), NOT the Pulse-report approach below. Reason: on-device testing showed a watchlist item with no holdings can never reach a Pulse-derived read. On-demand works for any tapped stock. The Pulse-report `fundamentals_read` field was still added (harmless) but the sheet no longer depends on it.

### C. AI analyst — extend the Pulse report (`analyze-portfolio`)

Reuse the existing agentic engine. Enrich the report schema so the client has per-stock prose to render in
the detail view + the discovery list:

- Per holding: add a `fundamentals_read` string — plain-language reading of EPS/P/E/etc. ("what these mean
  for a retail saver"), on top of today's `note`.
- New `discover[]`: `[{symbol,name,why}]` — conservative, education-framed related instruments (see decision
  #2). Guardrail line added to the system prompt; client clamps/`esc()`s every field like `runAIActions`.
- Keep it inside the existing 4/mo Max Pulse meter (no new cost surface), German directive already present.

## Phasing

1. **P1 — Data + charts (no new AI):** `market` fn + cache + migration; sparklines on rows; stock-detail
   view with the stat grid and full chart. This alone makes it feel like a finance app. Ships value without
   touching the AI/compliance surface.
2. **P2 — AI reading:** extend `analyze-portfolio` with `fundamentals_read`; render in the detail view.
3. **P3 — Discovery:** the watchlist-driven `discover[]` list (only after decision #2 is settled).

> **P3 SHIPPED (2026-07-23):** built as a **standalone on-demand `discover` edge fn** (new), NOT a field inside the Pulse report as sketched in section C. Same reason as the P2 pivot: a watchlist-only user with no holdings can never trigger Pulse, so discovery had to be its own on-demand call. Sonnet 5, no tools (accurate tickers, no live numbers needed). Returns `[{symbol,name,category,why,pros[],cons[]}]` — balanced pros AND cons, conservative educational framing (decision #2). Max-only, metered soft cap `discover` = 20/mo. UI: a "Discover" section under the watchlist with a CTA button, tappable cards (→ openStockDetail for chart + read), not-advice footnote. **Privacy:** only public watchlist tickers + names leave the device (no holdings, amounts, notes). Client excludes symbols already on the watchlist; server double-filters. EN+DE, no em dashes. Verified headless (12/12).

## Open decisions for Karan

1. **Data strategy:** server-side daily cache on the free AV tier (recommended) vs premium AV key now?
2. **Discovery framing:** conservative educational-discovery (recommended) vs explicit suggestions?
3. **Scope for this session:** start at P1 (data + charts) and land the finance-app feel first? (recommended)

## Deploy notes (when built)

- `supabase functions deploy market` (new) + `analyze-portfolio` (changed prompt).
- `migration_YYYY-MM-DD_market_cache.sql` — run once in SQL editor.
- Both `makeLocalSb` and `makeDemoSb` need canned `market`/history data to keep demo working.
- Client changes ride `npm run device`.
