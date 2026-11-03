# engineering — state

_Onboarded 2026-11-02. Last cycle 2026-11-03: app icon B · Canopy light shipped on the branch @ 6a9dbb2 (report: engineering-reports/2026-11-03-icon-canopy-light/)._

## Mandate (departments.md)
What gets built and how: architecture, scope, iOS/Android parity, code quality, releases; decides radar proposals. Standing: parity at zero gaps, burn down HANDOFF issues, one scoped change per cycle (`implementer` → `verifier`), release-readiness list. Budget: 300K tokens/cycle, 4 dispatches, `explorer` (Haiku) before any Sonnet worker. Never deploy, merge to main, or touch data flow without Security + Karan.

## Where the code stands (read 2026-11-02)
- **iOS:** parity 53/57 rows done (584/632 web functions). Open: A9 paywall and H6 widgets/Siri (both need paid Apple enrolment), F1 Ask partial, I1 icon set to do. H3 dropped.
- **Android:** feature queue, login gate and design pass committed on `android-cloud-features` @ 0dec81d. **Two commits ahead of `main`, unmerged, waiting for Karan's look.** Left: A9 Play Billing, F2 on-device AI (Karan's calls). Onboarding, recap, Ask and the stock sheet have not had a screen-by-screen design pass. New server paths (`parse-receipt`, `merchant-dict`, `cycle_check`, `discover`) have never run against the real server.
- **co/base only (not on main):** ask-finly evals + `prompt.ts` split (96ff7e6). The evals have never run against the API.
- **Undeployed:** `market` function (Karan deploys).

## Wrong / stale numbers flagged
1. `PARITY_web_to_native.md` says "Android: every row is still to do". That is false: the Android column was never filled in. **Parity cannot be measured at zero gaps until it is** (edit `parity_map.json`, regenerate).
2. HANDOFF's 2026-11-02 Android entries say "UNCOMMITTED". They are committed (d7d6c86, 0dec81d).
3. `docs/NATIVE_NEXT_STEPS.md` (a mandate source) is the Capacitor-era setup guide and is stale for native. Archive or rewrite it.
4. `PLAN_android_port.md` status tables are superseded by its own "2026-11-02 (night)" line.

## Open threads (waiting on whom)
- Resolved 2026-11-02 (Founder, no hook change): state goes to side-session-notes/…/engineering-state.md, reports to …/engineering-reports/; Founder syncs.
- Karan: look at the Android design pass, then merge `android-cloud-features`; A9/F2 decisions; deploy `market`.
- Security: run the ask-finly evals (Haiku 5.5 vs Sonnet 5.5) before any routing change.
- iOS bug candidate: the receipt-date regex fixed on Android (`12.10.` + space + `2026`) is unchanged on iOS. Unknown whether Vision spaces dates.
- Vector files are stale against `Demo.swift` (AAPL/NVDA quote currency; "goal" vs "goals unset").

## Next step (first real cycle)
1. `co-parity-auditor` fills the Android column of `parity_map.json` from the code (Haiku, read-only), giving one true parity number.
2. `explorer` checks the iOS receipt-date regex against a spaced date. If it fails, `implementer` + `verifier` fix it with a pinned vector.
3. Docs hygiene: mark NATIVE_NEXT_STEPS stale, correct the HANDOFF "uncommitted" lines.
