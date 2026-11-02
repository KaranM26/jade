# Jade — notes for Claude Code

Read `HANDOFF.md` first — it is the authoritative current-state document (architecture, edge functions, deploy steps, known issues, product decisions).

## Repo layout (reorganised 2026-07-29)

```
web/      everything that ships: app.html, index.html, landing.html, privacy/terms.html,
          config.js, sw.js, manifest.webmanifest, serve.json, icons/
supabase/ edge functions (Deno) — the entire backend
db/       schema.sql + migrations/ (legacy, run by hand; the app is local-first)
native/   ios/ (Swift) and android/ (Kotlin + Compose): plan in docs/plans/PLAN_android_port.md
docs/     DEPLOY_CHECKLIST, NATIVE_*, ROADMAP_coaching + plans/ (PLAN_*.md)
design/   figma/ (.fig sources), mockups/, screenshots/ (ignored)
product/  journeys/ — journey maps, service blueprints, build plans (/journey skill)
company/  Jade Co. — the AI company (/company skill): charter, org, state per department,
          reports, decisions. Departments are sessions; staff are .claude/agents/co-*.md
www/      BUILD OUTPUT of `npm run copy` — never edit, never commit
archive/  outdated snapshots, git-ignored
```

Historic HANDOFF entries say `app.html`; that file is now `web/app.html`. The old
paths in the log are left as written — they are a record of what was true then.

## The name (renamed 2026-07-30)

The product and the assistant are both **Jade**. `window.APP_NAME` in `web/config.js` is the
single switch for client UI; every i18n string uses an `{app}` token — **never hardcode "Jade"
in a string.** These identifiers deliberately still say `finly` and must not be "tidied":

| Identifier | Why it stays |
|---|---|
| `com.karan.finly://` | carries live bank-consent redirects |
| `app.finly.mobile` (appId) | changing it is a new App Store app |
| `window.FINLY_CONFIG` | functional, not a name |
| `finly_*` localStorage keys | renaming orphans every user's encrypted store |
| `ask-finly` function name | it is a URL |
| `.finlybackup` extension | backups already exist on people's disks |

## Quick facts

- The entire app is `web/app.html` (two inline `<script>` blocks). No build step, no framework. `web/index.html` is login; `web/landing.html` is unlinked marketing.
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
- `archive/app.backup-pre-redesign.html` is an outdated pre-git snapshot — never restore or "helpfully" diff-merge it.

## After changing edge functions

Remind the user to redeploy (`supabase functions deploy <name>`); they run deploys themselves. SQL changes go in a new `db/migrations/migration_YYYY-MM-DD_*.sql` file, run manually in the Supabase SQL editor.

## Before building a feature

Non-trivial features go through the `/journey` skill first — frame, journey map,
service blueprint, then the build plan — written to `product/journeys/<slug>/`.
The screen list is an output of the blueprint, not an input to it.

The primary journey is complete: `product/journeys/stay-in-control-this-cycle/` holds all
four phases plus `flows/` — eleven per-flow build specs — and `product/research/` holds the
competitive pattern research folded into Phase 2. **Anything on the spine should start from
the matching flow doc.** Pages are generated: edit `.src/<name>-body.html` and run
`python3 .src/build-all.py`, never the built HTML.

## Orchestration mode (optional)

For a session where Opus 5.5 makes the calls and Sonnet 5.5 / Haiku 5.5 do the work: put the
main session on Opus (`/model opus`) and run `/orchestrate <task>`. The
orchestrator frames the task, delegates recon to the `explorer` agent, writes a
tight spec, hands it to the `implementer` agent, then has the `verifier` agent
build the checklist/repro-script FIRST and run it before anything is called done.
Workers are pinned in `.claude/agents/`: `explorer` on Haiku 5.5 (read-only recon),
`implementer` and `verifier` on Sonnet 5.5. Skip this for
small changes — it is overhead you only want on multi-step work.

## Session end

Before wrapping up (or on /wrap), update HANDOFF.md's current-state section: what changed, what is deployed vs pending, known issues touched, next step. Do this without being asked.
