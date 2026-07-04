# Finly Cloud — Setup Guide

The cloud version of Finly. Same design and features as the local prototype, but your data lives in a secure, EU-hosted Postgres database instead of inside an HTML file.

**Security model in one paragraph:** passwords are hashed and managed by Supabase Auth; every table has row-level security, meaning the database itself refuses to return rows that don't belong to the logged-in user — even if the app code had a bug; the only key shipped to the browser is the "anon" key, which grants nothing without a valid login; the Anthropic API key for Ask Finly AI lives in a server-side Edge Function and never reaches the browser; receipts are OCR'd locally in the browser and never uploaded.

## Files

| File | Purpose |
|---|---|
| `schema.sql` | Database tables + row-level security. Run once in Supabase. |
| `config.js` | Your Supabase project URL + anon key. **Edit this.** |
| `index.html` | Landing page with real signup/login. |
| `app.html` | The app, reading/writing Supabase. |
| `migrate.html` | One-time import of Karan's prototype data. Delete after use. |
| `supabase/functions/ask-finly/index.ts` | Edge Function holding the AI key server-side. |

## Setup (~20 minutes, all free tier)

### 1. Create the Supabase project
1. Go to [supabase.com](https://supabase.com) → New project.
2. **Region: choose Frankfurt (eu-central-1)** — keeps data in the EU.
3. Pick a strong database password (store it in a password manager; you rarely need it again).

### 2. Create the database
1. Dashboard → **SQL Editor** → New query.
2. Paste the entire contents of `schema.sql` → Run. You should see "Success".

### 3. Configure the frontend
1. Dashboard → **Settings → API**.
2. Copy **Project URL** and **anon public** key into `config.js`.

### 4. (Optional) Email confirmation
Dashboard → **Authentication → Providers → Email**. For personal use you can turn OFF "Confirm email" so signup logs you in instantly. Leave it ON if others will sign up.

### 5. Deploy the AI Edge Function
Requires the [Supabase CLI](https://supabase.com/docs/guides/cli) (`brew install supabase/tap/supabase`):
```bash
cd finly-cloud
supabase login
supabase link --project-ref YOUR-PROJECT-REF
supabase secrets set ANTHROPIC_API_KEY=sk-ant-your-key
supabase functions deploy ask-finly
```
Skip this step if you don't want Ask Finly AI yet — everything else works without it (the built-in insights are local logic).

### 6. Host the frontend
Any static host works. Easiest two:
- **Netlify Drop**: drag the `finly-cloud` folder onto [app.netlify.com/drop](https://app.netlify.com/drop) → done, HTTPS URL instantly.
- **Vercel/Cloudflare Pages**: connect a Git repo containing these files.

(Local testing also works: just open `index.html` in a browser after step 3 — Supabase accepts requests from any origin by default.)

### 7. Migrate your data
1. Open your hosted `index.html` → Create account (your real email + a strong password).
2. Open `migrate.html` → "Import everything" (148 transactions, 8 income entries, 7 pantry items, budget profile).
3. Open `app.html` — everything's there. **Delete `migrate.html` from the host afterwards** (it contains your transaction history in plain text).

## Install on iPhone (PWA)
Once hosted (step 6), open the site in **Safari** on your iPhone → tap **Share → Add to Home Screen**. Finly installs with its own leaf icon and launches full-screen like a native app (standalone mode, forest-green status bar, notch-safe header). No App Store needed.

Files involved: `manifest.webmanifest`, `icons/`, `sw.js` (minimal service worker — network-first on purpose, financial data should always be fresh). A true App Store `.ipa` would be a later step via Capacitor + Xcode + Apple Developer account (€99/yr).

## Costs
Supabase free tier: 500 MB database, 50k monthly active users — years of headroom for this. Netlify/Vercel free tier: more than enough. Anthropic API: pay per question asked (~€0.01–0.03 each).

## Differences vs the local prototype
- Real signup/login (no hardcoded credentials, no demo users).
- Rent/gym/phone are now editable per-user in Settings (first login walks you through setup).
- Transactions can be deleted from the category drill-down.
- Cycles are computed from your actual transactions — no hardcoded cycle data anywhere.
- Theme preference is the only thing still in localStorage (harmless).
