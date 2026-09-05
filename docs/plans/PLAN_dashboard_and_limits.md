# Plan — Usage Dashboard, AI daily cap, Geo auto-country

> Drafted June 15, 2026. Companion to ROADMAP.md / MASTER_CONTEXT.md.
> Status: **plan only, nothing built yet.** Prio 1 = dashboard.

## Decisions locked in this session
- **Dashboard**: standalone admin page (`dashboard.html`), gated to `modykaran079@gmail.com`.
- **AI cap**: 50 questions per user per **day** (resets at midnight UTC).
- **Geo/IP**: deferred to Phase 2 but specced below.

---

## 1 · Usage dashboard (Prio 1)

**Goal:** answer one question at a glance — *are people actually using Finly?* Signups, how many come back, how far they get into the app.

### How we read everyone's data without breaking RLS
Today every table is row-level-secured: a logged-in user can only read their own rows. An admin dashboard needs aggregates across *all* users. Two ways to do that safely:

- **(Recommended) A `SECURITY DEFINER` SQL function** `admin_usage_stats()` that returns one JSON blob of aggregates. It runs with the definer's rights (so it can see all rows), but its **first line checks the caller's email** against an allowlist and returns `forbidden` otherwise. The browser calls it with the normal anon key + the admin's own login (`sb.rpc('admin_usage_stats')`). No service-role key is ever shipped or stored, RLS stays intact for everyone else.
- *(Alternative)* An edge function holding the service-role key. Also safe (key stays server-side) but adds a new secret to manage. We'll go with the SQL function unless we hit a limit.

### New tracking (minimal)
- Migration: add `last_active_at timestamptz` to `profiles`.
- `app.html` boot updates it, **throttled to once per ~6h** per device (localStorage guard) so we don't write on every page load.
- `auth.users.last_sign_in_at` and `created_at` are read as-is (login recency + signup date).
- The `ai_usage` table from Feature 2 doubles as the "has used AI" signal — no extra logging needed.

### Metrics the function returns
- **Headline KPIs**: total users, onboarded users, new this week, new this month.
- **Active users**: DAU / WAU / MAU (from `last_active_at`).
- **Activation funnel**: signed up → onboarded → has ≥1 transaction → connected a bank → used the AI. This is the real "are they using it" view.
- **Signups over time**: daily for the last 30 days (line chart).
- **Breakdowns**: by country, by goal, by age band.
- **Module adoption**: how many enabled Smart Shop / Savings / Portfolio / Watchlist.
- **Recent signups**: last ~10, minimal info only (first name, country, date, onboarded yes/no).

### `dashboard.html` (the page)
- Standalone file, reuses `config.js` + Supabase Auth. Login screen → if email ≠ allowlist, show "Not authorized" (server enforces too).
- Finly's visual language (glass, forest, Chart.js). KPI cards on top, signups line chart, funnel bars, country bar, recent-signups table, a Reload button.
- Hosted on the same Netlify site (it's login + email gated). It is never linked from the user app.

### Migrations / deploy when we build
1. `migration_…_last_active.sql` — add `last_active_at`.
2. `migration_…_admin_stats.sql` — the `admin_usage_stats()` function + email allowlist.
3. Redeploy `app.html` (adds the throttled `last_active_at` ping) and add `dashboard.html` to the host.
4. **No new secret needed** with the SQL-function approach.

### Effort: ~half a day. The SQL aggregation function is the bulk; the page is mostly Chart.js.

---

## 2 · AI cap — 50 questions per user per day

Must be enforced **server-side** (client-only limits are trivially bypassed). It also gives us the "AI used" signal for the dashboard funnel for free.

### Pieces
- Migration: table `ai_usage(user_id uuid, day date, count int, primary key (user_id, day))`. RLS: a user may **read** their own row; **no direct writes** (writes go through the function below).
- `SECURITY DEFINER` RPC `bump_ai_usage()`: upserts today's row, increments `count`, returns the new value.
- `ask-finly` edge function: call `bump_ai_usage()` **before** calling Anthropic. If the returned count > 50, return HTTP 429 `{error:"daily_limit"}` and skip the (paid) Anthropic call.
- `app.html`: show "N of 50 left today" by the chat box; on a 429, show a friendly "You've reached today's 50-question limit, resets tomorrow" and disable the input.

### Notes
- We count on attempt (before the call), so a failed Anthropic response still counts — acceptable for a cost guard; we can switch to count-on-success later if needed.
- "Per day" = midnight **UTC** for simplicity. Can switch to the user's locale day later.
- Easy to retune the number (it's one constant) or later swap for the planned premium gating (ROADMAP "Later phases #3").

### Effort: ~1–2 hours.

---

## 3 · IP / geolocation auto-country (Phase 2 — specced, not this round)

Two separate ideas got bundled here; they're different:

### (a) Auto-pick the country at onboarding
- **Recommended: IP-based country inference (no permission prompt).** A small edge function reads the caller IP (`x-forwarded-for`), looks up the country via a free geo-IP lookup, and returns an ISO code. The onboarding form pre-selects that country **if it's in our list**, and the user can always override. Seamless, no popup.
- *Alternative: browser Geolocation API* — accurate GPS but triggers a permission prompt and needs reverse-geocoding; overkill when we only need the country. Keep as a fallback, not the default.

### (b) "We're only available in Europe"
- That limit is really about **bank sync coverage (EEA)**, not the whole app — manual tracking, the AI, pantry, savings all work anywhere.
- When geo detects a **non-EEA** country, pre-select it but show a note: *"Automatic bank sync isn't available in your country yet — you can still track everything manually."* This turns the limitation into a clear message instead of a missing feature.

### Privacy / GDPR (must-do before shipping geo)
- An IP address is personal data under GDPR. We infer **coarse country only and do not store the raw IP**.
- Update `privacy.html` to disclose IP-based country detection and its purpose.
- Country always remains user-editable; detection is a convenience default, never locked.

### Effort: ~half a day incl. the privacy copy.

---

## Suggested build order (next session)
1. **Dashboard** (migrations → `admin_usage_stats()` → `dashboard.html`). Ship + verify with your account.
2. **AI 50/day cap** (table + RPC → `ask-finly` → chat UI). Quick win, also feeds the dashboard funnel.
3. **Geo auto-country + privacy update** (Phase 2).

## Open questions for you
1. **Admin allowlist** — just your email, or add a second (e.g. a co-founder)?
2. **AI cap UX** — show the live "N of 50 left" counter, or stay invisible until the limit hits?
3. **Dashboard hosting** — same Netlify site (gated), or keep it local-only and run it from your machine?
4. **Geo lookup provider** — fine to use a free third-party geo-IP API, or keep everything first-party only?
