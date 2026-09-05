# Plan v2 — Privacy/local data, UI redesign, broker connections, market data

> Drafted June 15, 2026. Companion to ROADMAP.md. **Plan only — no code changes yet.**
> Five workstreams below. Each has: current state · options · recommendation · effort · open questions.
> Read the "How these interact" box first — three of these pull against each other.

## ✅ Decisions finalised (June 15)
1. **Local data:** go with **Option A** (local-first + consented transient cloud AI). Option C dropped.
2. **Alpha Vantage:** build it, **including the MCP connector** to the AI — fine for now since the only test user is Karan (the 25/day free limit isn't a constraint yet). Revisit a premium key before opening to real users.
3. **Cross-device warning + encrypted backup:** yes, build it.
4. **Broker connections (SnapTrade/Revolut):** **on hold** — not pursuing now.
5. **Usage dashboard (plan v1):** **deferred** — revisit after the above ship, as anonymous, content-free telemetry.
6. **UI redesign:** approved; mockup signed off (bottom nav, page titles, hero numbers, cleaner charts).

### Build order (agreed direction)
UI redesign → Alpha Vantage (REST + MCP) → local-data pivot (Option A) → cross-device warning + encrypted backup → (later) dashboard.

## ⚠️ How these interact (read first)
- **Local-only data vs. the usage dashboard (plan v1):** if data never leaves the device, there's no central database to count usage from. The dashboard must pivot to *anonymous, content-free* telemetry (counts only, never financial data). The two ideas partly conflict — we reconcile them below.
- **Local-only data vs. bank sync:** Enable Banking is server-mediated by design (the private key must stay server-side, and transactions flow through our Edge Function). True "nothing leaves the device" means bank sync becomes the one disclosed exception, or is turned off.
- **Local-only data vs. the AI:** a Claude-quality model runs on Anthropic's servers. To answer questions about the user's data, *something* has to leave the device. The deterministic smarts (categorising, Smart Shop, projections) already run 100% locally and don't need a server at all — only the conversational AI does.

So "local-first" is very achievable for the core; the AI and bank sync are the two server touchpoints, and the plan makes both transient, opt-in, and disclosed.

---

## 1 · Private / local-only data (the big one)

**Current state:** This is "Finly **Cloud**." Everything lives in Supabase Postgres (EU/Frankfurt) with row-level security; the AI Edge Function sends context to Anthropic transiently (not stored by us); bank sync pulls statements through an Edge Function into Supabase. So today *we (the operator) technically can access stored data* via the database — which is exactly what you want to eliminate.

**What "local-only" changes:** move the data layer from Supabase to **on-device storage (IndexedDB)** in the browser/PWA. The operator's servers store nothing. This is a strategic pivot — it touches every `sb.from(...)` call, auth, and the Edge Functions. Effectively a fork: "Finly **Local**."

### Three architecture options

**Option A — Local-first, consented cloud AI (recommended).**
- Data stored on-device in IndexedDB; deterministic features (categorise, dedup, Smart Shop, projections, money tree) run entirely locally — they already do.
- AI: per question, a *minimised* context is sent to Anthropic over TLS, never stored or logged by us, behind an explicit consent toggle and a plain-English "here's what leaves your device" note. Where possible send aggregates/category summaries rather than raw merchant strings.
- Bank sync: opt-in, clearly labelled as server-mediated (a stateless relay — no storage, no logs). Default could be off for privacy-max users.
- Operator never stores financial data. Strongest realistic balance of privacy + features.
- *Trade-off:* data still transits third parties (Anthropic, the bank's API) transiently for those two features.

**Option B — Strict on-device only (max privacy, fewest features).**
- No cloud AI (or a small in-browser model only) and no bank sync. Manual + file + on-device OCR only (all already local). Nothing ever leaves the device.
- *Trade-off:* loses Claude-quality AI and automated bank sync — guts two headline features. In-browser models (WebLLM) are multi-GB downloads and far weaker; not viable for the smart features you want.

**Option C — Local data + "bring your own AI key" (strong privacy for AI).**
- Data local; for AI, the user supplies their own Anthropic key and the browser calls the model directly. We're entirely out of the AI data path; the data goes only to the user's own AI account.
- *Trade-off:* per-user key friction; bank sync still needs a server (JWT signing), so it stays the exception.

**Recommendation:** ship **Option A**, with **Option C** offered later as a "maximum privacy" switch for power users. Keep deterministic smarts fully local in all modes.

### Supporting pieces (Option A)
- **Storage:** IndexedDB (transactions/income can be hundreds of rows — localStorage is too small). A thin data layer so the rest of the app doesn't care where data lives.
- **Optional at-rest encryption:** Web Crypto + a user passphrase, so even local storage is encrypted.
- **Auth:** with no cloud data, Supabase Auth becomes optional. Could drop to a local PIN/passphrase, or keep accounts only for the opt-in cloud features.
- **Privacy page:** rewrite `privacy.html` to state plainly: data lives on your device; the only things that ever leave are (a) the AI context when you ask a question, and (b) bank data when you opt into sync — both transient, neither stored by us.

**Effort: large (multi-day).** This is the foundation; sequence it deliberately. Could run a `?mode=local` build alongside cloud during transition.

**Open questions:**
1. Is transient pass-through to Anthropic for the AI acceptable to you, or do you want Option C (user's own key) from day one?
2. Keep automated bank sync as a disclosed exception, or drop it for manual/OCR only?
3. Do we keep a cloud mode at all, or fully commit to local?

---

## 2 · Cross-device data-loss warning
Straightforward once local-only lands. On a new device / cleared browser, local data is gone.
- A clear one-time notice at setup, plus a persistent line in Settings.
- Mitigation that keeps you out of the data path: **optional encrypted export/import** — the user downloads a backup file they control and can restore on a new device. No server involved.

**Effort: small** (depends on #1 shipping first).

---

## 3 · UI redesign — bottom nav, less "AI look"
**Current state:** tabs render in a strip near the top (`#tabs-row`); heavy uniform glass cards; chatty copy. The feedback ("screams AI") usually comes from sameness: uniform glass everywhere, weak hierarchy, generic spacing.

**Plan (keep current forest/cream/gold palette; change the cues):**
- **Bottom navigation bar:** fixed, ~4–5 icons (Overview · Money · Invest · AI · Settings), matching the reference screenshots. Move the active tab strip out of the top; the top becomes a clean header.
- **Real page titles:** each view gets a proper H1 (e.g. "Transactions", "Investments", "Bitcoin") instead of relying on tab context — as in both reference sets.
- **Stronger hierarchy:** a hero balance block, segmented range chips for charts (1d / 1w / 1m / 1y / All), purposeful card variety instead of one glass treatment everywhere.
- **Better charts:** cleaner axes/labels, gradient area fills, a movable value marker, range selector — modelled on the Bitcoin detail screen you shared.
- **De-AI the copy + texture:** tighten microcopy, reduce blur/glass uniformity, add whitespace and a consistent spacing scale.

**Effort: medium–large** (significant CSS/HTML refactor, but self-contained, frontend-only, no backend). Independent of the privacy work — can ship in parallel. Suggest a small style spec + one screen prototyped for sign-off before refactoring all views.

**Open question:** do you want the redesign before or after the local-data pivot? (They don't conflict; it's about sequencing effort.)

---

## 4 · Connect to Revolut / bank trading accounts (feasibility)
Researched. Honest assessment:

- **Open Banking (Enable Banking / PSD2) does NOT cover investment/brokerage holdings** — it's payment accounts only. So you can't read someone's stock positions through the rails you already use.
- **Revolut:** has a [Business API](https://developer.revolut.com/docs/business/business-api), a [Revolut X **crypto** REST API](https://developer.revolut.com/docs/x-api/revolut-x-crypto-exchange-rest-api) (key maps to the user's account — so personal *crypto* balances are feasible), and **FIX 4.4 trading/market-data APIs** aimed at active/pro traders. There is **no simple public REST API to read a retail user's *stock* (Revolut Invest) holdings**; FIX is heavy and not built for a lightweight read-only PWA.
- **Realistic path — a brokerage aggregator: [SnapTrade](https://snaptrade.com/).** One API to read holdings/balances/orders/transactions across many brokers, and it explicitly covers **Trading 212, DEGIRO and Interactive Brokers** (EU-relevant) — see their [Trading 212 integration](https://snaptrade.com/brokerage-integrations/trading212-api). This is the practical way to "connect a trading account," analogous to how Enable Banking does bank accounts. (US-centric aggregators like Plaid Investments don't help in the EU.)

**Recommendation:** don't chase Revolut's FIX API. If auto-portfolio is a priority, evaluate **SnapTrade** (check exact EU broker coverage, pricing, and read-only scopes). Otherwise the current **manual holdings + live prices (workstream 5)** already delivers most of the value with far less complexity and no extra data-sharing.

**Important privacy interaction:** any brokerage aggregator is server-mediated, like bank sync — it conflicts with strict local-only. Treat it as another opt-in, disclosed exception, or defer it under Option B/C.

**Effort: medium if via SnapTrade** (new connector + Edge Function), pending a coverage/pricing check. **Open question:** is auto-syncing brokerage holdings worth introducing another third-party data processor, given your privacy goals?

---

## 5 · Alpha Vantage for prices/watchlist (+ MCP for the AI)
Researched the [docs](https://www.alphavantage.co/documentation/) and the [MCP server](https://mcp.alphavantage.co/).

**Good fit for the Portfolio + Watchlist features.** Relevant endpoints: `GLOBAL_QUOTE` (latest price), `SYMBOL_SEARCH`, `TIME_SERIES_DAILY` (end-of-day history), `COMPANY_OVERVIEW`, `NEWS_SENTIMENT`, `REALTIME_BULK_QUOTES` (up to 100 symbols, premium).

**The catch — free-tier limits are tiny:** the free key is **25 requests/day and 5/min** as of 2026; premium starts at **$49.99/mo** (no daily cap, 75/min, realtime US quotes). ([rate limits](https://www.macroption.com/alpha-vantage-api-limits/), [premium](https://www.alphavantage.co/premium/)). 25/day is exhausted almost immediately across multiple users on one shared key.

**Two ways to use it:**
- **(Recommended) Direct REST via a cached Edge Function `quotes`.** Hold the AV key server-side (same pattern as the Anthropic key), refresh quotes on tab-open, throttle, and **cache** last values. Use **end-of-day prices (`TIME_SERIES_DAILY`)** for a tracker to minimise calls. Deterministic, predictable, fits the free tier with caching; upgrade to premium / `REALTIME_BULK_QUOTES` if usage grows. Only **public tickers** leave the device — no personal financial data — so this is **privacy-safe even in local-only mode**.
- **(Later/premium) Anthropic MCP connector.** Claude's Messages API can attach a remote MCP server via the `mcp_servers` param (beta header `mcp-client-2025-11-20`), so the AI could autonomously call Alpha Vantage's ~100 tools (indicators, fundamentals, news) during a chat. ([MCP connector docs](https://platform.claude.com/docs/en/agents-and-tools/mcp-connector)). Powerful for the research/AI experience, **but**: one shared free AV key + 25/day makes it impractical at any scale, and it adds token cost. Worth it only with a **premium AV key** and likely gated to a paid Finly tier.

**Recommendation:** start with the **direct, cached REST `quotes` Edge Function** to power live Portfolio values and Watchlist prices (replacing today's manual `current_price`). Keep the **MCP connector as a Phase-2, premium-gated** enhancement once a paid AV key is justified. The AI's existing web-search already handles ad-hoc research in the meantime.

**Effort: small–medium** for the REST `quotes` function + wiring Portfolio/Watchlist to it. MCP connector: small to add, but gated on a paid key + cost review.

---

## Suggested sequencing
1. **UI redesign** (independent, high visible impact, frontend-only) — prototype one screen for sign-off, then refactor.
2. **Alpha Vantage `quotes`** (small, additive, privacy-safe) — live prices for Portfolio/Watchlist.
3. **Local-only data pivot** (foundational, large) — decide Option A vs C first; this reshapes everything else and the v1 dashboard.
4. **Cross-device warning + encrypted backup** (rides on #3).
5. **Broker connections** (SnapTrade evaluation) — only if auto-portfolio justifies another data processor.
6. Revisit the **v1 usage dashboard** as anonymous, content-free telemetry once local-only lands.

## Top decisions to finalise
1. **AI data path:** transient pass-through to Anthropic (Option A) or user-supplies-own-key (Option C)?
2. **Bank sync under local-only:** keep as disclosed exception, or drop?
3. **Redesign timing:** before or after the local pivot?
4. **Brokerage sync:** pursue SnapTrade, or stay manual + Alpha Vantage prices?
5. **Alpha Vantage:** confirm direct-REST-first; defer MCP until a premium key + paid tier exist?
