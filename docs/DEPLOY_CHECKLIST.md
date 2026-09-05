# Jade — Deploy checklist

Everything built this session, organised by the three **independent** tracks. Only track 1 costs Netlify credits.

---

## ⚠️ 2026-07-30 · the rename deploy — do this before anything else

The app was renamed **Finly → Jade**. The client is done; five functions are edited and **not deployed**.
Until they land, the UI says Jade while the assistant introduces itself as Finly.

```bash
supabase functions deploy ask-finly                      # "You are Jade…" — chat, cycle check, onboarding concierge
supabase functions deploy analyze-portfolio              # "You are Jade's portfolio review agent…" — Pulse
supabase functions deploy stock-read                     # "You are Jade's stock explainer…" — per-stock read
supabase functions deploy discover                       # "You are Jade's discovery helper…" — watchlist discovery
supabase functions deploy bank-callback --no-verify-jwt  # user-visible bridge page: "Return to Jade" — MUST stay public
```

Then the client:
```bash
npm run copy      # rebuild www/ from web/
npm run serve     # check localhost:5173, then app.html?demo=1
npm run device    # copy + cap sync + Xcode — needed for the iOS label and the Face ID prompt
```
The iOS home-screen label and Face ID string changed, so the app must be **reinstalled**, not just reloaded.

**Not urgent:** the other eleven functions were touched only in header comments. They can ride the next
functional change. Note that `_shared/entitlements.ts` and `_shared/country_kb/*` are bundled into every
function that imports them, so any later paid-function deploy picks those up automatically.

**Verify after deploying:** ask the assistant "what are you called?" in English and again in German —
it must answer *Jade* both times. That string comes from the model, not the client, so it is the only
real test that the deploy landed.

---

## TL;DR
1. **Netlify (frontend)** — one push. All the visual + local-first + new features live here.
2. **Supabase functions (backend)** — CLI deploys, **zero Netlify cost**, do whenever.
3. **Native app** — separate, on your Mac, later (`NATIVE_SETUP.md`).

---

## 0. Before you deploy
- `web/config.js` still has your correct Supabase **URL + anon key** (unchanged this session).
- Sanity-check the UI first with **no backend needed**: `npm run serve`, then open `/app.html?demo=1`.

## 1. Netlify — one frontend deploy
**Source of truth:** everything shippable lives in `web/`. **Deploy the built folder, not the repo.**
```bash
npm run copy      # rebuilds www/ from web/ — the exact set of public files
```
- Drag **`www/`** onto **app.netlify.com/drop**.
- ⚠️ **Do not drag the repo root.** It contains `HANDOFF.md`, `docs/plans/*`, `db/migrations/*` and the `.fig` design sources — dragging the root publishes all of them to a public URL. `www/` contains only the HTML/JS/icons.
- `www/` is generated and git-ignored; `npm run copy` rebuilds it from scratch every time, so it can never drift from `web/`.
- **Do this once** — a production deploy is ~15 credits, and everything below is already baked into these files.

**In this one deploy:** indigo re-skin + Tenor/DM fonts, bottom nav, Settings-as-a-page, local-first **encrypted** storage + passphrase lock + once-per-session unlock + (inert) biometric hooks, encrypted backup, Debt tab, Plan tab + upcoming items, journey onboarding, monthly check-in, per-row import de-dup + EU amount parsing, money tree, theme palettes, expanded country list, Alpha Vantage price buttons, demo mode.

## 2. Supabase functions — CLI, no Netlify cost
Run from the `finly-cloud` folder (needs the Supabase CLI + `supabase link`):
```bash
supabase functions deploy ask-finly   # Sonnet 4.6 + cash-flow planning + Alpha Vantage MCP
supabase functions deploy quotes      # live prices for Portfolio / Watchlist
supabase functions deploy bank        # deeper history pull + MCC + credit-card labelling
supabase functions deploy categorize  # AI merchant categorisation + transfer/card-payment detection (Sonnet 5)
supabase functions deploy parse-statement  # NEW: reads PDF/image statements into transactions (Sonnet 5)
supabase functions deploy bank-callback --no-verify-jwt  # native bank redirect bridge (must be public)
```
Set the Alpha Vantage key (free — powers the `quotes` function and the AI's market tools). Get a key at alphavantage.co/support/#api-key, then run it on its own line with no trailing comment:
```bash
supabase secrets set ALPHAVANTAGE_API_KEY="your-free-key"
```
Already set, no action: `ANTHROPIC_API_KEY`, `ENABLEBANKING_APP_ID`, `ENABLEBANKING_PRIVATE_KEY`.

If you skip the AV key, nothing breaks — `quotes` returns "not configured" and the price buttons just say they couldn't fetch; the AI's MCP simply isn't attached. Everything else works.

### ⚠️ No database migrations needed
The app is now **local-first**: all financial data lives encrypted on the device, so the Supabase Postgres tables (`profiles`, `transactions`, `bank_connections`, …) are **no longer used by the app**. Skip every `migration_*.sql` — they're legacy. Supabase is now only your **login** + the **3 edge functions**. (Leave the old tables; they're dormant and harmless.)

## 3. Native app — separate track (your Mac)
Not part of this deploy. Follow `NATIVE_SETUP.md` when you want Face ID / App Store. Costs zero Netlify credits.

---

## After deploying — quick test
- Open the live site → **sign in** (you stay logged in after this).
- **First load shows "Set your passphrase"** — that's expected. It's a fresh on-device store, so your *old cloud data won't appear* (we chose start-fresh-locally; the cloud tables are dormant). Add/import data fresh, or "Restore from a backup file" if you have one.
- Walk through: Overview numbers, **Plan** → "safe to spend / week", **Debt** tab, add an expense, import a statement (per-row de-dup), **Finly AI** (should reason over debt + cash flow — that's Sonnet), **Portfolio → Refresh prices** (after `quotes` + AV key), theme + light/dark.
- Passphrase feel: **reload → no re-prompt**; fully close & reopen → asks once.

## Rollback
- **Netlify** keeps previous deploys — one click to revert the frontend.
- **Edge functions** — redeploy the previous version if needed.

## Credits note
One Netlify production deploy ≈ 15 credits. It's all batched, so it's a single push. The Supabase function deploys and the native build cost **no** Netlify credits.
