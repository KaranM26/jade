# engineering — state

_Updated 2026-11-23 (weekly). 11-22 D-founder-9 logic review. Earlier cycles: 11-03 icon @ 6a9dbb2; 11-04 a11y @ be5908d; 11-15 crash fix @ 5043352; 11-16 parity @ 3722028, See-all @ d1f1321 (compile-only). Reports in engineering-reports/._

## Mandate (departments.md)
What gets built and how: architecture, scope, iOS/Android parity, code quality, releases; decides radar proposals. Standing: parity at zero gaps, burn down HANDOFF issues, one scoped change per cycle (`implementer` → `verifier`), release-readiness list. Budget (finance.md): 600K lead context at close, 10 dispatches. Never deploy, merge to main, or touch data flow without Security + Karan.

## This cycle (11-23 weekly, no build)
- Nothing approved since 11-22, so no build. Report: engineering-reports/2026-11-23-weekly/README.md: AI calls that fire without a tap (recap check-in, categorize, suggest-treat, chat re-send), prep for D-legal-5 / Flow 14. Android has no on-device fallback for categorize or treat.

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
