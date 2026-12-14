# security — state (2026-11-27, weekly)

Mandate: encrypted store, keys, auth, edge functions, prompt injection, Ask Jade quality and cost. Staff: co-security-reviewer, co-ai-evals.

## Done (all on branch co-security-router @ 49f1eac, nothing deployed by me)
- Haiku first for every Ask question; Sonnet for research and as the one-shot settle() redo (D-security-7/8). Route word in JADE_USAGE.
- D-security-10 input caps (64 KB body, <=20 text-only history, 3000 max_tokens, free tier trims instead of continuing); D-security-11 clamps (iOS + Android holdings bounds, empty fixed_expenses never wipes); D-legal-1 categorize stops reading account_holder. Offline tests green; Android AskTest 32 pass.
- Draft FK-cascade migration (D-security-12): db/migrations/migration_2026-11-13_account_delete_cascade.sql. NOT run.
- Reviews: Flow 13 (delete account), iOS/Android Reconnect cap rule + code check (2026-11-24). Founder's Reconnect fixes (card matching, forgetSession after renewal) checked by reading: nothing wrong.
- Ship patch: security-reports/security-all-vs-1e9a8a0.patch (18 files, +346/-58).

## Waiting on Karan (all already approved in decisions.md; only his hands remain)
- D-security-9: run `--model routed --repeat 5` (~$0.20): ANTHROPIC_API_KEY="$(security find-generic-password -s jade-anthropic -w)" from my worktree.
- Ship: apply patch in main, run JS tests, commit, `supabase functions deploy ask-finly` and `categorize`.
- D-security-12: run migration step 1 (orphan counts), then step 2.

## Waiting on others
- D-security-13: delete-account function needs Design's flow first, then I build; Engineering builds screens.
- D-security-14 (proposed, not yet approved): revenuecat-webhook ignore Postgres 23503; delete-account function revokes Enable Banking sessions (endpoint unverified).
- D-security-11 confirm-before-apply UI for update_profile/fixed_expenses: Design + Engineering.

## Open risks
- Deno type-check of index.ts/categorize never run (no Deno here). Research mode on Haiku untested. AV key in URL: rotation / header-auth unverified. Pulse minimisation. Apple token revoke needs SIWA design.
- Repo is on iCloud: git and main-checkout reads time out intermittently.

## Next
- Nothing to build until Karan runs D-security-9 or Design delivers Flow 13. Then build delete-account.
