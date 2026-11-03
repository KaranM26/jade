# security — state (2026-11-02, rewritten at close)

Mandate: encrypted store, keys, auth, edge functions, prompt injection, Ask Jade quality and cost. Staff: co-security-reviewer, co-ai-evals.

## Done
- D-security-2/3 shipped by Karan: prompt fix + guard, commit 1e9a8a0, ask-finly deployed.
- D-security-5/6/7/8 built, NOT deployed: branch co-security-router @ 4422fdd. Haiku first for every question (cycle_check included, D-security-8), Sonnet for research-worded questions and as one-shot settle() redo. Offline tests 32/13/48/11; verifier 5/5. Patch: security-reports/haiku-first-vs-1e9a8a0.patch.
- Reports: security-reports/ (routing v1-v3, regrade.mjs).

## Waiting on
- Karan: `--model routed --repeat 5` (~$0.15, from my worktree), bar 115/115; then ship steps (apply patch, 4 tests, commit, deploy, smoke, Dashboard logs route=haiku).

## Next cycle
1. Add eval cases for cycle_check (end-of-cycle summary + recap check-in, JadeRootView.swift:645-660 and :734) so Haiku on that path is measured.
2. Deno type-check of index.ts never done (no Deno here).
3. Still untested: history-poisoning, oversized input, German actions, research on Haiku.
4. First reviewer pass on ask-finly input bounds / gate() metering / native action validation (first-look findings 1,2,5).
