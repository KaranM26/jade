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

## Done this week (2026-12-21 to 26)
- Broker import journey @ 27f18279: Engineering, Security, Legal all APPROVE IF, conditions folded in.
- Flow 13 Apple step wording (D-security-16) and static deletion page draft EN + DE (D-founder-5) @ 197684f0. Draft only, not published.
- Flow 16: setup in 8 screens and a calmer History, drawing only (D-research-2) @ 56f2316a.
- Build 6 (e1793e4) walked in EN, de-AT and largest text: design-reports/2026-12-26-build6-walk/README.md (26 findings, 10 high).
- books-roundtrip verdict APPROVE IF: design-reports/2026-12-26-books-roundtrip-verdict.md.
Branch claude/co-design-a0a486 pushed at 56f2316a; working tree clean.

## Open threads
1. Add to Flow 15: the state "the statement ends early" (walk finding 2), and the month-start offer (finding 10).
2. Fold the verdict's conditions 1-7 into the books-roundtrip pages after Karan answers D1-D7.
3. Not walked: bank connection, Chats, Find and edit, card-only user, foreign currency, dark mode, VoiceOver by ear.
4. A11y: contrast, tap targets and labels are on the main line since build 6; not re-walked.
5. Hue proposal outstanding: utilities 8C6623/E0C89D, phone_internet 1A6166/5AD7E0.
6. watch-my-safety-net-grow: flow review owed before Engineering builds it.
7. Android parked (D-founder-27).

## Waiting on whom
- Karan (via Founder): Flow 16 S1-S7 and H1-H4; books-roundtrip D1-D7; broker import D1-D8, F1/F2; D-design-q1; Flow 15 section 10 wording.
- Founder: which walk findings Engineering takes (1-5 first).
- Security: export does not guard names starting with = + - @ (LedgerExport.swift).

## Next step
Open thread 1, then re-walk the next build against the findings list.

## Spend
2026-12-20 onboarding: 0 dispatches.
2026-12-21 broker-import: 0 dispatches, 2 web searches.
2026-12-26 walk, Flow 16, verdict: 0 dispatches.
