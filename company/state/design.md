# design — state

_Onboarding 2026-12-20 (fresh start after the move to ~/Developer/jade). Worktree branch `claude/co-design-a0a486`, fast-forwarded 2026-12-21 to origin/android-cloud-features @ 7ddea47. The old `claude/co-design-2c8ffb` is gone; everything on it landed in main (Flow 13/14/15, .src/f15-body.html, design reports under company/reports/design/). Full history of past cycles: company/state/design.md (2026-12-15 version), kept as the archive._

## Mandate
Every flow and screen, every state, every niche case; the Jade look (moss family, Hanken Grotesk, values in `native/ios/JadeApp/Sources/JadeUI/JadePalette.swift`); accessibility (EAA + WCAG 2.2 AA on the spine). Screens come out of the blueprint. Staff: `co-flow-designer`, `co-a11y-reviewer`. I review the flow side of every feature/screen. Android is on hold (D-founder-27): iOS only; Android debt goes to docs/plans/ANDROID_PENDING.md.

## What exists (checked on disk today)
- Journey 1 `stay-in-control-this-cycle`: flows 01–15 (15 = money model, D-founder-26..36 folded in). Pages generated from `.src/<name>-body.html` + `build-all.py` (now finds the repo from its own folder, 6d4bc93, so it runs from the worktree).
- Journey 2 `know-when-it-hits-my-number`: web-era, not re-passed for native.
- `books-roundtrip` (check and correct my books): frame→decisions, D1–D7 waiting on Karan. Not yet design-reviewed.
- `watch-my-safety-net-grow`: frame→build plan exists; not in any past design state. Not yet read.
- Reports: company/reports/design/ (latest 2026-12-14 pilot walk + colours/recap/card-bill).

## Open threads
1. Re-walk the current iOS build (TestFlight 6, e1793e4, or later) against Flow 15 + labels glossary. Last walked 8b99fcb; 5eba99b and D-founder-36 never walked by Design.
2. M7 German-on-screen check (never done).
3. Flow 15 §10 open for Karan: recap tree line wording (built "€X in own transfers."); "Not a loan" order.
4. A11y: 2026-11-03 baseline (30 findings) never got an Engineering slice; Engineering is now redoing the a11y commit on current screens (HANDOFF 2026-12-20). Review it when it lands.
5. Hue proposal outstanding: utilities 8C6623/E0C89D, phone_internet 1A6166/5AD7E0.
6. Flow 13 §9 waits on Security (D-security-14) and Legal (privacy address, 30 days, tax retention).
7. Flow review owed for books-roundtrip and watch-my-safety-net-grow before Engineering builds either.
8. Stale: Android onboarding/TalkBack pass (Android on hold — parked, not deferred).

## Waiting on whom
- Karan (via Founder): D-founder-5, D-design-q1 (Treat ideas at launch), Flow 15 §10 wording, books-roundtrip D1–D7.
- Engineering: the redone a11y commit, to review.

## Next step
Founder 2026-12-20: hold the build walk for the Tuesday cycle unless Karan says sooner; Flow 15 §10 and books-roundtrip D1–D7 are on Founder's Waiting-on-Karan list. Tuesday: walk the current iOS build against Flow 15 in EN + de-AT + largest text (closes 1 and 2), then read watch-my-safety-net-grow and books-roundtrip and give a flow verdict.

## This week (2026-12-21, founder.md objective 2 @ eb37cf3) — run Tue 2026-12-22
1. Walk build 6 (e1793e4) against Flow 15 in EN, de-AT, largest text → one findings list.
2. Flow verdict on books-roundtrip so Karan can answer D1–D7.
3. D-founder-38 (decisions.md:134, 7ddea47): `/journey` in product/journeys/broker-import/, planning only, no build. CSV read on the phone first.
   Settle, each as a decision with a recommendation: (a) holdings only, or history too; (b) deposits already in the bank account, no double count (D-founder-24); (c) re-import adds only new rows, and what happens to hand-typed holdings; (d) currencies, sells, splits, unknown symbols; (e) CSV only first (PDF needs Security + Legal first).
   Code facts from Founder, to re-check: Holding (JadeCore/Portfolio.swift:4) is current position only; addingHoldings (:378) has no dedupe; no portfolio file import.
   Open facts, do not block: broker name, CSV columns (Karan). Made-up data only.
   Before Founder: reviews by Engineering (feasibility, storage), Security (data flow), Legal (no advice). Done = pages + decisions page, committed and pushed, five-line report.
   **2026-12-21 (moved up, decisions.md:135):** all six pages drafted and pushed, claude/co-design-a0a486 @ fad624fc. Decisions D1-D8 + facts F1/F2 sent to Founder marked unreviewed. Reviews requested from Engineering, Security, Legal (asked at 83c6a141).
   DONE 2026-12-21 @ 27f18279: Engineering, Security, Legal all APPROVE IF, every condition in the pages. Waiting on Karan: D1-D8, F1/F2, and whether pass 0 (two live import faults) goes ahead alone. Items 1 and 2 stay on Tuesday.
(watch-my-safety-net-grow review is not in this week's slice: after these, if budget allows.)

## Spend
2026-12-20 onboarding: 0 dispatches.
2026-12-21 broker-import: 0 dispatches, 2 web searches.
