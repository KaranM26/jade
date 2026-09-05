# Jade

Cycle-based personal finance with built-in intelligence. **Local-first**: your
financial data lives in an encrypted blob on your own device and never leaves it.
Supabase provides login and a set of edge functions that hold the API keys —
it does *not* store your transactions.

> Working on this? Read **`HANDOFF.md`** first (authoritative current state) and
> **`CLAUDE.md`** (conventions). This file is orientation only.

## Layout

```
web/       everything that ships to a browser or into the native app
           app.html · index.html (login) · landing.html (marketing, unlinked)
           privacy.html · terms.html · config.js · sw.js · manifest · icons/
supabase/  functions/ — the entire backend (Deno edge functions)
db/        schema.sql + migrations/ — legacy; the app no longer uses these tables
docs/      DEPLOY_CHECKLIST · NATIVE_SETUP · NATIVE_NEXT_STEPS · plans/
design/    figma/ · mockups/ · screenshots/
product/   journeys/ — journey maps, blueprints, build plans, per-flow specs
           research/ — competitive pattern research
www/       build output of `npm run copy`. Generated, git-ignored, never edited.
ios/       Capacitor native project
```

The whole app is `web/app.html` — two inline `<script>` blocks, no framework,
no build step. `npm run copy` just assembles `www/` from `web/`.

## Run it

```bash
npm install
npm run serve      # http://localhost:5173 — add ?demo=1 for canned data, no backend
npm run device     # copy + cap sync + open Xcode
```

`web/config.js` holds the Supabase URL + publishable key. Both are safe in the
browser; the Anthropic and Enable Banking keys live server-side in edge functions
and never reach the client.

## Deploy

Three independent tracks — see `docs/DEPLOY_CHECKLIST.md` for the full version.

| Track | How |
|---|---|
| Frontend | `npm run copy`, then drag **`www/`** to Netlify Drop. Never drag the repo root — it contains internal docs. |
| Backend | `supabase functions deploy <name>` per changed function |
| Native | `npm run device`, then build in Xcode |

Database migrations in `db/migrations/` are legacy and run by hand in the
Supabase SQL editor. The app is local-first; those tables are dormant.

## Security model

Passwords are hashed and managed by Supabase Auth. Financial data is encrypted
on-device with a key derived from a random device secret (Keychain-backed on
iOS) — there is no passphrase and no backdoor, so a lost device store is not
recoverable without a backup file. The only data that ever leaves the device is
the k-anonymous merchant-name contribution to the shared category dictionary,
and whatever you explicitly send to the AI. No analytics, no telemetry.
