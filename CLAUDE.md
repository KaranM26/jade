# Finly — notes for Claude Code

Read `HANDOFF.md` first — it is the authoritative current-state document (architecture, edge functions, deploy steps, known issues, product decisions).

## Quick facts

- The entire app is `app.html` (~4,300 lines, two inline `<script>` blocks). No build step, no framework. `index.html` is login/landing.
- Local-first: user data lives in an encrypted localStorage blob behind a supabase-js-shaped shim (`makeLocalSb`). **Only `eq` and `in` are real query filters — never use any other operator in an update/delete.** Demo mode (`app.html?demo=1`) uses `makeDemoSb` with canned data and canned AI responses; keep both shims in sync when adding tables or functions.
- Backend = Supabase edge functions only (`supabase/functions/*`, Deno). API keys stay server-side. New local "tables" need: `emptyDB()`, the boot `Promise.all`, and (if demo-visible) the demo DB.
- Test in browser via `npm run serve` + `?demo=1`. Native: `npm install && npx cap sync ios && npm run device`.

## Conventions

- Vanilla JS, compact style (minimal whitespace, single-letter locals are common). Match it.
- All user-facing money strings use `CUR` + `.toFixed()`. Dates are ISO strings compared lexically — never mix `Date` objects into stored dates. `todayStr` is currently UTC-derived (known bug #7 in HANDOFF).
- `esc()` for anything reaching HTML (it escapes quotes — attribute injection matters here: merchant names are third-party data). For inline `onclick('...')` args, JS-escape BEFORE `esc()`.
- Categorisation flows through `classify()` (rules → crowd dictionary → custom → keywords via word-boundary `kwMatch` → MCC). Don't add plain-substring keyword matching back.
- Privacy is the product: nothing personal ever leaves the device except via the filtered `merchant-dict` contribution path (names + base category only, k-anonymous). Do not add analytics/telemetry or widen what edge functions receive without explicit sign-off.
- AI actions: the model emits one fenced json block, executed by `runAIActions()`. New actions need: the handler there, a numbered entry in the `ask-finly` system prompt, and guardrails (validate/clamp every field).
- `app.backup-pre-redesign.html` is an outdated pre-git snapshot — never restore or "helpfully" diff-merge it.

## After changing edge functions

Remind the user to redeploy (`supabase functions deploy <name>`); they run deploys themselves. SQL changes go in a new `migration_YYYY-MM-DD_*.sql` file, run manually in the Supabase SQL editor.

## Session end

Before wrapping up (or on /wrap), update HANDOFF.md's current-state section: what changed, what is deployed vs pending, known issues touched, next step. Do this without being asked.
