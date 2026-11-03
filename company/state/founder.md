# founder — state

_Booted 2026-11-02 22:07 (checkpoint co/pre-20261102-2207-boot)._

## Onboarding reports

- board ✓ 2026-11-02: first meeting 2026-12-01 14:00; open questions carried: incorporation country, funding the €500 bank-sync minimum pre-revenue, whether no-tracking GTM finds users.
- radar ✓: watch list written, last sweep never.
- finance ✓: budget (now 75% per D-finance-3; was ≤25%) of Karan's weekly Pro limit (39% used at boot); staff dispatches per cycle: eng 4, research 3, board 3, radar 1, founder 0, others 2; skip cycle if weekly ≥70%. Founder records weekly % at Mon checkpoint and Fri brief.
- security ✓ (state synced from worktree): 6 unverified first-look findings; first: ask-finly has no visible size cap on question/context/history.
- gtm ✓: needs prices, entity country, paid Apple enrollment status; Friday: listings, launch plan, fund/grant list.
- legal ✓: **web/privacy.html materially inaccurate** (server-side bank_sessions/entitlements/merchant_votes; omits RevenueCat, Twelve Data, Alpaca, Alpha Vantage, ML Kit, 5 AI paths; wrong on receipts). Terms still "free beta". LAWYER list L1–L9 (L1 entity, L2 Enable Banking AISP cover, L3 Max advice line, L4 policy+RoPA+DPIA).
- research ✓: state written; no panel yet.
- engineering ✓ (state via notes folder): iOS parity 53/57; Android work committed on android-cloud-features @0dec81d, 2 ahead of main, awaiting Karan's look; `market` undeployed; evals never run. Wrong docs: PARITY "Android: every row still to do" (column never filled), HANDOFF calls Android "uncommitted", docs/NATIVE_NEXT_STEPS.md stale Capacitor guide.
- design ✓ (state via notes folder): journey 1 has 12 flows (CLAUDE.md says 11); journey 2 still web-era; no native a11y/EAA baseline; Android onboarding + recap never seen on screen.
- D-engineering-1 (worktree write path) settled by Founder 2026-11-02: no hook change; worktree depts write to the shared notes folder, `company/bin/sync-worktrees.sh` copies in.

## This week's objectives (max 5)

## Waiting on Karan

| Id | Question | Recommendation | From | Report |
|---|---|---|---|---|
| D-security-9 | Run routed check on 4422fdd (`--model routed --repeat 5`, ~$0.15, from security worktree; bar 115/115), then ship via patch haiku-first-vs-1e9a8a0.patch | Yes (Karan: "Later") | security | reports/security/haiku-first-vs-1e9a8a0.patch |

- evals --repeat 5 done 2026-11-02 21:51: haiku 109/115 $0.030, sonnet 108/115 $0.433; act-holdings fails on BOTH (h 3/5, s 2/5); sonnet over 140 words on on-track 4/5. Report: supabase/functions/ask-finly/evals/results/2026-11-02T21-51-01-both.md. Sent to security.

- D-security-2 built: claude/co-security-610642 @ d093e55 (prompt.ts, guard.ts, index.ts, guard.test.mjs). Founder re-ran offline: grader 32 ✓, guard 13 ✓. Android parity confirmed (Ask.kt:276-277). Escalation dormant until a Haiku route exists. Deno type-check NOT run. Paid proof runs DONE 2026-11-02: act-holdings --repeat 10 both 10/10 ($0.065); full --repeat 5: haiku 113/115 (was 109), sonnet 111/115 (was 108), $0.455; zero action failures; remaining misses are word length only (sonnet on-track 3/5, per-day 1/5; haiku no-data 2/5 over 160, new). **Issue:** `verifier` agent stalled in a worktree session; watch on next use.

## Next step
