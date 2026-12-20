# Jade — notes for Claude Code

Read the top section of `HANDOFF.md` first: current state, deploys, known issues. Decisions are in
`company/decisions.md`.

## What is current

- **iOS (Swift) is the product.** `native/ios/`: `JadeApp` (JadeCore logic + JadeUI), `JadeStore`
  (encrypted store), `JadeDevice` (Xcode app). Tests: `cd native/ios/JadeApp && swift test`
  (Swift Testing; a Stop hook runs them before a turn ends).
- **Web is frozen** (`web/app.html`, since 2026-10-21): the port reference only. No web work unless asked.
- **Android is on hold** (`native/android/`): log every iOS change's Android debt in
  `docs/plans/ANDROID_PENDING.md`.
- **Backend** = Supabase edge functions only (`supabase/functions/*`, Deno). API keys stay server-side.
  CI runs `deno check` on every function.

## Rules that are not obvious from the code

- **Privacy is the product.** Nothing personal leaves the device except the filtered `merchant-dict`
  contribution (names + base category, k-anonymous). No analytics or telemetry, and no widening what
  edge functions receive, without Karan's sign-off.
- **No personal data in the repo**: made-up names and figures in tests, fixtures and notes; no device
  IDs or home paths.
- **Never hardcode "Jade" in a user-facing string**; use the app-name switch (`{app}` token on web).
- **These still say `finly` on purpose. Do not rename them:** `com.karan.finly://` (live bank redirects),
  `app.finly.mobile` (App Store id), `window.FINLY_CONFIG`, `finly_*` storage keys (renaming orphans
  stores), `.finlybackup` (files on people's disks). `ask-finly` is now only a shim over `ask-jade` for older builds (Karan, 2026-12-20; Founder to log).
- **AI actions**: the model emits one fenced json block. A new action needs its handler, a numbered
  entry in the `ask-jade` system prompt, and validation and clamping of every field.
- **Edge functions**: after a change, say which need `supabase functions deploy <name>`. Deploy, set
  secrets or run SQL only when Karan asks for that change. SQL goes in a new
  `db/migrations/migration_YYYY-MM-DD_*.sql`. `.env`: edit config values, never print or change secrets.
- **Git (Karan, 2026-12-19: "all our work to go through git, committed and pushed")**: commit each finished piece and push
  it; nothing is left uncommitted at the end of a session. Never push a branch that predates the 2026-12-15 history
  rewrite (check: `git merge-base --is-ancestor 12cdff5 <branch>` must succeed). Merging into `main` is on Karan's word.

## Before building a feature

Non-trivial features start with the `/journey` skill (frame, journey map, blueprint, build plan) in
`product/journeys/<slug>/`. Anything on the main journey starts from its flow doc in
`product/journeys/stay-in-control-this-cycle/flows/`. Those pages are generated: edit
`.src/<name>-body.html` and run `python3 .src/build-all.py`.

For multi-step work, `/orchestrate <task>` (main session on Opus) hands recon, building and checking to
the `explorer`, `implementer` and `verifier` agents.

## Session end

Update HANDOFF.md's top section without being asked: what changed, deployed vs pending, known issues
touched, next step.
