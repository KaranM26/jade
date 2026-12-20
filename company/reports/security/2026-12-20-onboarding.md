# Security onboarding — 2026-12-20 (fresh start in ~/Developer/jade)

## Verified today (reproducible)
- Branch claude/co-security-d64bd1 = main (ebd408f), clean; 12cdff5 is an ancestor (post-rewrite history OK).
- `deno check --node-modules-dir=none` on all 16 functions/index.ts: **16/16 ok** (the Nov "Deno never run" risk is closed; plain `deno check` without the flag fails on a local npm-resolution quirk, CI uses the flag).
- ask-finly evals offline tests (`node --test *.test.mjs`): 6/6 pass.
- delete-account fake-backed tests (`sh supabase/functions/delete-account/test/run.sh`): 8/8 PASS (guard, order, revoke-fail, table-fail, no id in logs).
- Secret scan of tracked files: only `sk-ant-...` placeholders in docs/comments; no keys, no .env tracked.

## Landed since last cycle (per HANDOFF/decisions)
- Router, Haiku-first, input caps, clamps, FK-cascade DRAFT migration, delete-account function: all in main (61b820e etc.). Nothing deployed by me.
- D-founder-16 approves building account deletion. D-security-15 approved: merchant-dict share/keep-out lists.

## Needs Karan's hands (all approved, not verified done)
1. Deploy status unknown for: ask-finly (router/caps/clamps), categorize (account_holder removal), merchant-dict (D-security-15 lists). Can't check from here without a deploy-list call; Karan to confirm.
2. D-security-9 routed eval `--model routed --repeat 5` (~$0.20), still unrun.
3. D-security-12 migration: step 1 orphan counts, then step 2. NOT run.
4. delete-account deploy: `supabase functions deploy delete-account`.

## Flags
- **Approval gap:** delete-account index.ts calls Enable Banking `DELETE /sessions/{id}`; the endpoint is unverified and D-security-14 (revoke EB sessions, webhook ignore 23503) is "not approved" per decisions 2026-12-14, while D-founder-16 says it "covers" the function. Ask Founder to record whether D-founder-16 includes the EB revoke before deploy. The code treats failure/404 safely (never blocks deletion).
- Privacy: no widening of edge-function inputs found in this pass; not a full audit.
- Still open: AV key in URL (rotation/header auth), Pulse minimisation, Apple token revoke needs SIWA design (Sign in with Apple now built, D-founder-18, so revisit: account deletion must revoke the Apple token or App Review may reject), research mode on Haiku untested.

## Next step
Audit D-founder-18 sign-in (Apple/Google) for token handling and the delete-account/Apple-revoke link; then Flow 13 UI review once Engineering builds it.
