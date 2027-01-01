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
- 2026-12-26: Karan approved Flow 16 (S1-S7, H1-H4) and broker import D1-D8 (decisions.md:141-142). Both marked decided on their pages; branch pushed.
- Engineering's Apple step (873cf8d) read against Flow 13: copy matches, OK. Not seen on a device.

- Flow 16 History (74dc9867) reviewed on screen: APPROVE IF 4 fixes, design-reports/2026-12-26-flow16-history-review/README.md. Re-check those at the largest text when fixed; setup part still to review.

- 3389cbf9 checked on screen: History approved; fix group 1 APPROVE IF A1-A3 (date on Plan and History, double full stop, shorter widget notes). design-reports/2026-12-26-group1-and-history-recheck/README.md. Next: re-check A1-A3, group 2 messages, then setup.

- Fix group 3 wording (walk 6, 10, 12, 20) answered to Engineering, approved with changes. Not seen on screen. Next: one on-screen check after group 3 (A1-A3, B1-B4, group 2 messages, 6, 8, 10, 12), then setup.

- 366482e8 checked on screen: groups 1 and 2 approved; group 3 APPROVE IF 3 fixes (renamed bank account counted twice, recap card opens scrolled, VoiceOver date). design-reports/2026-12-26-groups-1-3-check/README.md. Next: re-check those, then the Flow 16 setup part.

- c306d037 (group 3 fixes) and a509dc56 (groups 4-5): strings and widget code read, not seen on screen. Two lock-screen widget gaps sent (no date; '1 Tage'). Next: with the first Flow 16 setup part, re-check on screen the 7 fixes, the small ones, groups 4-5.

- 39cb8cee (setup, group 3 fixes, groups 4-5) checked on screen: group 3 and 4 approved; setup APPROVE IF 3 fixes (door opens before Face ID, largest text, early pay missed when income is skipped). design-reports/2026-12-26-setup-check/README.md. Next: re-check those 3, then History H1-H4. Lock-screen widgets need a real phone.

- 6dd978da re-checked: setup APPROVED. Five small points left (Face ID before import review, widget day figure when dated, 3 German word breaks, Done over Continue, importer titles). 967fa3ef: all fixed but one, the card door label at the largest text (capped at accessibility2 in 48d0d3ae; lowered to accessibility1 in 0f87a6a4, whole on a 375 pt iPhone SE). Setup review closed. History H1-H4 was already approved at 3fff005e; nothing waiting there.

- 2026-12-30, objective 2 DONE: unseen parts of 0f87a6a4 walked (dark, English setup, bank door to the sign-in form, manual door, small widget). 5 dark findings, 10 others (A-J), 1 for Legal. Worst: A bill Done key dead, B income Done key blank, C Free to spend ignores typed bills. design-reports/2026-12-30-unseen-parts-walk/README.md. Simulator off, Engineering told.
- Found by reading: watch-my-safety-net-grow is already BUILT (2026-11-07), so open thread 6 is out of date; the pay-day card (walk finding 10) is built and only missing from Flow 15.

## Open threads
1. Add the month-start offer (walk finding 10) to Flow 15; "statement ends early" is in §2 since 2026-12-26. Pilot fixes approved, decisions.md:143.
2. Fold the verdict's conditions 1-7 into the books-roundtrip pages after Karan answers D1-D7.
3. Not walked: bank connection past sign-in, Chats with answers, card-only user, foreign currency, VoiceOver by ear, lock-screen widgets.
4. A11y: contrast, tap targets and labels are on the main line since build 6; not re-walked.
5. Hue proposal outstanding: utilities 8C6623/E0C89D, phone_internet 1A6166/5AD7E0.
6. watch-my-safety-net-grow: already built (2026-11-07); the flow review is an after-check.
7. Android parked (D-founder-27).

## Waiting on whom
- Karan (via Founder): books-roundtrip D1-D7; broker import F1/F2 and D9; D-design-q1; Flow 15 section 10 wording.
- Founder: which walk findings Engineering takes (1-5 first).
- Security: export does not guard names starting with = + - @ (LedgerExport.swift).

## Next step
28e99d04 rechecked 2026-12-30 (design-reports/2026-12-30-typed-bills-recheck/): all ten fixes pass, C APPROVED. A, B, C and dark 1-5 are closed for Design. Two small leftovers with Engineering (tap area on Overview's lines, Undo spacing), no recheck needed. Waiting on Karan: D-design-3 (older faults in the "take a moment" sheet, plus: pause when an item takes Free to spend below zero). Simulator is off.

## Spend
2026-12-20 onboarding: 0 dispatches.
2026-12-21 broker-import: 0 dispatches, 2 web searches.
2026-12-26 walk, Flow 16, verdict: 0 dispatches.
2026-12-30 walk: 0 dispatches.

## 2026-12-31: photograph every screen (decisions.md lines 147, 148): DONE
206 pictures in 12 journeys + variants, product/app-screens/README.md on claude/co-design-a0a486, from Engineering 18d912f2. Report, contradictions and the inventory: design-reports/2026-12-31-app-screens/. Simulator off. Karan, 2026-12-31, in the Design session: "Outside review first". No fault goes to Engineering until the outside review is back. NEXT: compare that review with the 52 faults on the page, then one ranked list for Karan. Do not share the branch outside until the old demo name is replaced in its app files. Still waiting on Karan: "take a moment" faults.
