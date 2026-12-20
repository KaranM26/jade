# engineering — state

_Updated 2026-12-13 (launch readiness). 11-22 D-founder-9 logic review. Earlier cycles: 11-03 icon @ 6a9dbb2; 11-04 a11y @ be5908d; 11-15 crash fix @ 5043352; 11-16 parity @ 3722028, See-all @ d1f1321 (compile-only). Reports in engineering-reports/._

## Mandate (departments.md)
What gets built and how: architecture, scope, iOS/Android parity, code quality, releases; decides radar proposals. Standing: parity at zero gaps, burn down HANDOFF issues, one scoped change per cycle (`implementer` → `verifier`), release-readiness list. Budget (finance.md): 600K lead context at close, 10 dispatches. Never deploy, merge to main, or touch data flow without Security + Karan.

## 12-14 money model (D-founder-24/25, Founder builds overnight in main)
- Oracle: company/reports/engineering/2026-12-13-launch-readiness-logic/harness/run-v2.sh <src> → expected-output-v2.txt (target left 3977.56). Spec: company/reports/engineering/2026-12-14-money-model-functions-spec.md (merchant-dict needs Security). Build done (Founder, uncommitted, 619 tests): oracle v2 ALL PASS. Next spec: company/reports/engineering/2026-12-14-everyday-plan-spec.md (everydayPlan vs Ledger.everyday for pace/nudges/Plan/Recap/History/Treat; vectors via ledger_ref.py → ledger-v1.json). Waiting: Karan on plannedBills fallback (last cycle's bills vs 0). Android not started.

## Earlier (12-13, D-founder-21 launch readiness, FEATURE FREEZE)
- Fixture: engineering-reports/2026-12-13-pilot-fixture/ (CSV 87 rows + .finlybackup, pass `jade-pilot-2026`; `zsh harness/run.sh`). Sent to Design.
- Logic: engineering-reports/2026-12-13-launch-readiness-logic/README.md (`zsh harness/run.sh`). Blockers: E1 fixed costs counted twice (left 299 vs 1266), E2 savings transfer out counted (€300/cycle), E3 re-import doubles names >80 chars. Then E4-E6 wrong category / forgotten decision.
- WAIT: no fixes until Karan picks from the combined list. Founder builds in the main checkout; I spec + verify. Design walk cross-reviewed: APPROVE IF (engineering-reports/2026-12-13-review-design-walk.md; B3, B7 confirmed; E1, E3 S→M; B5 top of M). Reports also copied to company/reports/engineering/ (Founder asked).
- Work from ~/Library/Caches/jade-ios-src-engineering (rsync of main native/ios), never git in main checkout (iCloud hang), never Founder's sim 4480A498 or Karan's phone.

## Last cycle (11-22, D-founder-9, report only)
- engineering-reports/2026-11-22-logic-simplicity/README.md: 317 rules, 38 confirmed discrepancies, top 10. Repro: `zsh repro/run.sh <native>`.
- Waiting on Karan: D-engineering-4 (bug batch: typed amounts, crashes, reminders, Renew), -5 (no-number simplifications), -6..-10 (one yes/no per number change). Still open: -2 (parse cap), -3 (tier blocker).
- **5043352 (Ask crash fix) is not in the main checkout; the app built there still crashes.**
- Build order once approved: bugs, then 2, 8, 4, 6, 7, 10, 3, 5, 1, 9. X12 Renew needs Security on the connection cap. Branch is behind the main checkout: re-base before building.
- Flow 13 waits for Security's function. Client rules: only a Settings tap opens S1 and only S2 sends; refresh the session on retry, a bare 401 is never "deleted". Flow @ b6b92b0.
- Tooling: `explorer` cannot write report files; use co-parity-auditor for inventories. Context compacted 11-23 (~110K).

## Launch checklist (release readiness)
- [ ] **BLOCKER (D-engineering-3): both apps hard-code tier "max" and never read the entitlement** (Modules.swift:70, Onboarding.kt:23). Fix via Flow 09 slice.
- [ ] Scope is **Free + Plus only** (D-gtm-1): no Max, Discover or Pulse at launch. Verify that every Max-only surface (Discover, Pulse, live quotes, market charts, stock read) is unreachable in release builds on both platforms; today they hide behind tier "max" plus DEBUG launch flags.
- [ ] Discover held until a lawyer clears it (D-legal-3); no Max prices on free market-data keys (D-legal-2).
- [ ] **Apply to the Apple Small Business Program** (Finance 11-12). Karan applies: it is an account action.
- [ ] Plus statement cap set to 5/mo, PDF/AI only (D-finance-5), once Founder confirms; Karan deploys.
- [ ] In-app delete account on iOS + Android (D-security-13 / D-legal-4) before public launch: needs Design flow → Security function → Engineering screens.
- [ ] Design's a11y blocker-candidates checked on a device (VoiceOver/TalkBack), from the 11-04 slice.
- [ ] App Store / Play listing icon (512 px) re-exported from Canopy light.

## Open threads (waiting on whom)
- Karan: merge `android-cloud-features` and this branch; deploys (`market`, ask-finly caps, the parse cap).
- Security: the delete-account function (then I build Flow 13). Design: the iOS welcome badge still uses the old slate leaf.
- Known gaps from 11-04: Android "See all" is 29 dp tall; the Android live region omits change lines.
- Parity now measured: Android 41/12/2/1/1 (done/partial/blocked/dropped/todo). Stale doc: NATIVE_NEXT_STEPS is Capacitor-era.
- Known gap: Android 'See all' fix @ d1f1321 not re-measured on a device.

## Next step
- 12-13: D-legal-5 approved; Founder built Flow 14 on iOS in the main checkout (uncommitted; reports/founder/2026-12-13-ai-consent-ios/CHECKLIST.md). iOS bundle id is now app.jade.mobile (D-founder-13). **Android Flow 14 is mine next, but only when Founder hands it over** (it builds on uncommitted main-checkout work). Use 2026-11-23-weekly no-tap list as input.
Flow 13 screens as soon as Security's function lands (pending-intent flag; Android Settings placement only); else fill the Android parity column (`co-parity-auditor`).

## 2026-12-14 Android money-model core — DONE (commit 5411dad, branch claude/co-engineering-android-money)
- Worktree outside iCloud: ~/Library/Caches/jade-eng-android (sparse: native/android, native/ios/JadeApp, native/ios/JadeStore), based on checkpoint 2f88bde.
- Differential: company/reports/engineering/2026-12-14-android-money-differential/run.sh (Swift, writes ~/Library/Caches/jade-android/fixtures/money_swift.json) + MoneyDifferentialTest.kt. 0 differences; mutation check bites (32).
- Kotlin ties use swiftOrder (NFC scalar) to match Swift String <. Core tests 269/0 fail, 8 skipped (old diff fixtures gone).
- Oracle v2 on latest iOS: all PASS.
- Open on Android: app Settings still shows chartsIncludeFixed switch (UI pass); Ask passes literal "Jade" (pre-existing pattern); category hints never ported; secondary-screen rule waits on Karan.
- 2026-12-14 D-founder-26 ported (commit after 5411dad on the same branch): loans money in, no hidden repayments, movedOut/In, repair on launch, relabels. Differential 0 diffs; mutation 590. Tests 275/0. Gate needs ANDROID_HOME=~/Library/Android/sdk. Android has no ledger hero / import-review UI yet.
- 2026-12-14 D-founder-27: ANDROID ON HOLD. Branch parked at 4f68dce, clean, not merged/pushed. Engineering = iOS only; every iOS change Android needs → docs/plans/ANDROID_PENDING.md (already lists all my open Android items). Next: the secondary-screen rule on iOS when Karan picks, plus its ANDROID_PENDING line.
- 2026-12-14 weekly: D-founder-28 oracle V5 (oracle-v3.swift/run-v3.sh/expected-output-v3.txt) ALL PASS on Founder's 10:01 build; mutation bites. Next: when Founder calls D-28 final, rerun v2+v3, then ledger-v1.json. Android parked (D-27). Report: company/reports/engineering/2026-12-14-weekly.md
- 2026-12-14: D-28 final (Founder built, 630/630). Oracle v3 6/6 PASS = expected. Proposed D-engineering-11 (ledger-v1.json shared vectors from independent ledger_ref.py, M, after launch-readiness fixes) — waiting on Karan via Founder. No building on my branch for D-28.
- 2026-12-14: ledger-v1.json ON HOLD until a D-engineering-11 line appears in company/decisions.md (Founder's earlier go-ahead withdrawn). No D-28 work open.
- 2026-12-14 13:45 setup stress (D-founder-30) DONE: company/reports/engineering/2026-12-14-setup-stress/ — 9 FAIL, R1 first_cycle_from orphans days, R2 Recap closes uncovered cycle as loss. Rec: Alt A + coverage line. Founder fixes. D-engineering-11 (ledger-v1.json) next, approved.
- 2026-12-14: setup stress re-run on Founder's R2 fix: 36 PASS / 0 FAIL confirmed independently (one check fewer because the uncovered first cycle is no longer closed). Next: D-engineering-11 ledger-v1.json, at own pace.
