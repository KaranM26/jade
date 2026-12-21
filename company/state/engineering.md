# engineering — state

_Updated 2026-12-21 (weekly cycle; onboarding 12-20 after the move to ~/Developer/jade). Previous state (to 12-14) is in company/state/engineering.md; read it for history._

## Mandate
What gets built and how: architecture, scope, iOS/Android parity, code quality, releases; decides radar proposals (adopt/trial/assess/hold). Standing: parity at zero gaps, burn down HANDOFF known issues, one scoped change per cycle (`implementer` → `verifier`), release-readiness list. Never deploy, merge to main, or change data flow without Security + Karan. Android ON HOLD (D-founder-27): iOS only; Android debt → docs/plans/ANDROID_PENDING.md.

## Where I work
- Worktree `.claude/worktrees/co-security-f72b20`, branch `claude/co-engineering-7d1f90` @ ebd408f (= main 20db0b9 + HANDOFF wrap; post-rewrite check passes). Repo is out of iCloud now: git works here directly, no rsync cache needed.
- Naming is crossed: this "co-security" worktree holds the engineering branch, and `co-engineering-6b5b42` holds `claude/co-security-d64bd1`. Harmless; do not "fix" by renaming under a live session.
- Write state/reports to the notes folder (D-engineering-1), Founder syncs.

## Open threads
1. **HANDOFF next step: redo the a11y commit on current screens** from local tag `old/a11y-ios-android` (be5908d, 16 files, Design's five serious items; iOS + Android). `old/android-48dp` (d1f1321) is Android-only. Pre-rewrite tags: read/cherry-pick by hand, never push them.
   Conflict to resolve: HANDOFF says redo both, D-founder-27 says no Android work. My plan: iOS half now; Android half + 48 dp logged in ANDROID_PENDING (not listed there today) unless Karan says otherwise.
2. D-engineering-11 (ledger-v1.json shared vectors from independent ledger_ref.py) approved 12-14, not started. Tests only.
3. Known test noise: 4 CategoriseCorpusTests fail in-repo (need scratchpad/categorise/); `fiveThousandLinesAreFast` flakes under load. Candidate scoped fix: skip corpus tests when fixture absent; loosen/isolate the timing test.
4. Still open from before (waiting on Karan): D-engineering-2 (parse cap 30→5), -3 tier blocker (tier hard-coded "max"), -6..-10. Launch checklist in company/state/engineering.md unchanged.
5. Not deployed: ask-finly, categorize, merchant-dict changes (Karan redeploys).

## Decided 2026-12-20 (decisions.md, commit 518a9eb)
- D-engineering-12 (line 131): iOS a11y redo now; Android half + 48 dp → ANDROID_PENDING.md. Settles open thread 1.
- D-security-16 (line 132): delete-account also revokes the Enable Banking session (EB endpoint checked against EB docs first; a failed revoke never blocks deletion) and the Sign in with Apple token. For Flow 13 screens: deletion must work even when a revoke fails. Deploy on Karan's word.

## Cycle 2026-12-21 (weekly, objective #1) — DONE
- 6792909 iOS a11y redo (D-eng-12) and 18f402f ledger-v1.json + 2 Ledger.of fixes (D-eng-11), both pushed. Report: engineering-reports/2026-12-21-weekly.md.
- Open from it: AX5 and VoiceOver not seen on a device; the 18 web-vector skips still skips; DemoTests keychain -25320 (new, unexplained).

## Next step
1. Test noise (objective's "if time"): corpus tests skip without fixture; investigate DemoTests -25320.
2. ledger_ref.py → Plan / Recap / pace vectors; retire the D-founder-24 skips.
3. Flow 13 screens after Security's delete-account (D-security-16: revokes never block deletion).
