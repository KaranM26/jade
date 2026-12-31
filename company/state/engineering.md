# engineering — state

_Updated 2026-12-30 (Design walk fixes A, B, dark 1-5 pushed; C core committed, screens in progress). Earlier sections below are history._

## Now (2026-12-31)
- History opens on the chart: f727f436 (pushed). Picker → Where it went → figures → payments → More charts (always last; old saved default reads as new). 787 tests, iOS build OK, verifier PASS WITH NITS, seen on my sim (old layout seeded; dark + largest text). Sim shut down for Design.
- Demo name replaced: 18d912f2 (pushed, own commit). Made-up "Milo Anselm Varnholt" (Anselm, not Jonas: Jonas is on the masking name lists). 787 tests, iOS build OK with both commits.
- Nit open for Design: Customise History arrows that would move a chart above a section do nothing (row snaps back), not disabled.
- Still waiting on Karan: the combined Eng + Security check; D-engineering-13, D-security-17.

## Now (2026-12-30)
Pushed on claude/co-engineering-7d1f90 (all past 12cdff5):
- 5c9f715e Concierge removed, speed test best of 3
- ed5953ad A+B setup keypad Done
- 182f3be6 dark 1-5; 6d2c1cd1 Design's recheck fixes (ListInk gone; Find & edit dark bar is a safeAreaInset)
- 32b799fe + 595d5fef C typed bills held back (core + screens); 28e99d04 Design's 10 check fixes (spec @ 4c2157ab). Suite 783/783, iOS build OK, verifier blocker (swallowed else) fixed and pinned.
DONE: Design APPROVED C at 28e99d04; leftovers in 755a8446 (no recheck needed). Report sent to Founder. Branch clean.
Next: on Karan's word, run the combined Eng+Sec check (throwaway tmp/combined-eng-sec), then remove it unpushed.
Blocked on Karan: the combined Eng+Sec suite and build (he stopped it). Throwaway tmp/combined-eng-sec is unpushed, to be removed after.
Left from the verifier: Plan rule 8 also pairs last-cycle bills (spec reading); a sheet write failure is silent.
Sim Eng-keypad is shut down.

## Mandate
What gets built and how: architecture, scope, iOS/Android parity, code quality, releases; decides radar proposals (adopt/trial/assess/hold). Standing: parity at zero gaps, burn down HANDOFF known issues, one scoped change per cycle (`implementer` → `verifier`), release-readiness list. Never deploy, merge to main, or change data flow without Security + Karan. Android ON HOLD (D-founder-27): iOS only; Android debt → docs/plans/ANDROID_PENDING.md.

## Where I work
- Worktree `.claude/worktrees/co-security-f72b20`, branch `claude/co-engineering-7d1f90` @ 873cf8d (was b40c674) (after the 2026-12-21 rewrite; post-rewrite check passes). Repo is out of iCloud now: git works here directly, no rsync cache needed.
- Naming is crossed: this "co-security" worktree holds the engineering branch, and `co-engineering-6b5b42` holds `claude/co-security-d64bd1`. Harmless; do not "fix" by renaming under a live session.
- Write state/reports to the notes folder (D-engineering-1), Founder syncs. Copy ONLY report/checklist/logs/PNGs there, never verifier build/render/.build dirs; grep for /Users/ home paths first (2026-12-21: 815 MB of build output went into the repo through the sync).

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

- 10:10 dispatcher: 54306e6 suite green 668/668 (corpus labels mapped through the bills split; demo guard before keychain in createEmpty/adopt). Security APPROVED 54306e6; its two follow-ups done in the next commit (guard inside secret(), biting DemoTests check).

- Merged by Founder on Karan's "Merge and push": all four commits in android-cloud-features (merge now 044470c after Karan's 12-21 history rewrite to drop build output). This branch = b40c674, force-pushed by Founder; my commits keep their SHAs. NEVER push/merge old 353f30a, 66fe3fd, 61a72f7, 9dfcc4a, 5d28104 (still reachable locally only via refs/original/*).

- 12-21 review for Design: broker-import (D-founder-38, planning) APPROVE IF C1–C5 (engineering-reports/2026-12-21-review-broker-import.md). Probe confirmed StatementImport files broker buys as spending and sells as income. If Karan lifts the freeze, pass 0 (S–M) is mine.

## Next step
1. ledger_ref.py → Plan / Recap / pace vectors; retire the 18 D-founder-24 skips.
2. Flow 13 screens after Security's delete-account (D-security-16: revokes never block deletion).
3. Not done from Security's note: a device-keychain test (JadeDevice/JadeTests, needs the simulator) asserting no key is made in demo; KeychainSessionStore save/refresh have no own demo guard (unreachable in demo today).


## 2026-12-26 — D-security-16 Apple step (iPhone) + Legal change 4 — DONE, pushed 873cf8d
- Apple-login users get one Apple sheet after the confirm dialog; code sent as apple_authorization_code, never stored/logged; cancel/failure deletes without it; 400-with-code retries once without (live v1 safe). Design notice + done-screen Settings line, EN+DE. Legal change 4 applied.
- Verifier: PASS WITH CONCERNS (report engineering-reports/2026-12-26-apple-revoke-verify/). Fixed concern 1 (controller held strongly) and 2 (iOS 26 deprecation). Open, non-blocking: Delete tapped before the session read returns skips the sheet; "Try again" shows a fresh sheet (UX walk).
- Tests: full suite 675/117, only fiveThousandLinesAreFast failed (load avg up to 159); alone it passes at 1192 ms. Deletion tests 10/10. iOS sim build succeeded, no warnings in the changed files.
- Not verified: the real Apple sheet on a device; German Settings row name "Mit Apple anmelden".
- Server half: Security d306eeca (claude/co-security-d64bd1) needs `supabase functions deploy delete-account` + APPLE_* secrets, on Karan's word only.
- Rollback: b40c674.

## NEXT: Flow 16 (D-research-2 S1-S7, H1-H4): History commit first, then setup. Agree build/simulator turns with Design first.

### Device check list (needs a real iPhone; not the simulator)
- Apple sheet at deletion, real Sign in with Apple account (873cf8d).
- German Settings row name "Mit Apple anmelden" on an iPhone set to German (Design asked 12-26).
Design OK'd 873cf8d by code + strings (12-26). For setup: include Legal's approved line under the ways to add data (walk finding 16). Flow 16 decided at claude/co-design-a0a486@aafbd931: it wins over Flows 01/05/15.

## Queue (Founder 12-26; authority decisions.md "2026-12-26 · Pilot fixes", f92fbb14)
1. Flow 16 History: built, 681/681, verifier running → commit, push, Design reviews on screen.
2. Pilot fixes, small commits by group, verifier per group; report after groups 1 and 2, then at end:
   G1 walk 2, 4, 1, 3 · G2 broker files saved wrongly + damaged-Excel crash (D9) · G3 walk 10, 6, 11, 12, 20, then 8 + Face ID sheet ·
   G4 "a day" ignoring bills to come (widget/Siri/insight), "usual" averaging empty months, budget wording widget/Siri, extra-pay sheet old budget, dead chartsIncludeFixed/VerdictHero · G5 CSV export formula guard (reversible for roundtrip import).
   Design choices → ask Design. D-security-17 OUT.
3. Flow 16 setup (S1-S7) + Legal's line under the doors (walk 16).

### G1 spec agreed with Design 12-26 (Flow 15 §2 @ ee3ef70a)
- Early-end trigger: newest IMPORTED payment (source import) ≥3 days before today, only if imported rows exist in this or last cycle; hand-typed only = never; bank rule unchanged.
- Then: pace card → "Your payments go up to 12 Dec. Add newer ones to see your pace." + Import; from day 15 the stale banner alone (no card). All "this month" alerts quiet (tight, comfortable, category on pace, income low). Hero real number, dated "as of" (same 3-day trigger; check Siri heroAsOf + widget).
- Still to come: keep, still subtracted from free to spend; bills with usual day after last payment ≤ today get 2nd line "may have been paid after 12 Dec" / „vielleicht nach dem 12. Dez. bezahlt“; no per-bill note in hero sentence.
- F1: Money in = actual; expected pay its own line; no payments at all → no sum, only doors (no €0 hero). Expected payday in missing days → "may have come in after 12 Dec" / „vielleicht nach dem 12. Dez. eingegangen“.
- F3: no "getting tight" until a payment exists; quiet while pay still expected.
- F4: review block left margin = rows.
- Tests: import 2d (none), 3d (shows), 14d (card), 15d (banner, no card); typed today + import 12 Dec (shows); typed only (never); income typed, no payments (no alert, no sum).

### Design 12-26 follow-ups (do after G1 verifier)
History 74dc9867 = APPROVE IF (design-reports/2026-12-26-flow16-history-review/README.md):
 must: (1) HistoryScreen "Day %@ of %@" + ", closed" localised; (2) AX: donut total above ring; (3) AX: month rows in/out on separate lines; (4) By-shop arrows 44x44.
 should (5-9): names at largest text, month labels + legend under charts, current-month dates on picker, doubled title on chart pages, mixed date styles.
G1 additions: hide History "€X less than usual" + green deltas when statement ends early (dataEnd);
 Plan while pay expected: weekly amount → "after your pay arrives"/„wenn dein Gehalt da ist“ (normal ink); hide "nothing free" badge, "spread across" line, Free-to-spend cell; keep Left over/Planned/Still to come/Savings.
 Voice/Ask wording: DE "…Bisher sind €X rausgegangen. Der Zyklus läuft noch N Tage." + 1-day form; if ended: "As of 12 Dec, nothing had come in yet this cycle." / „Stand 12. Dez.: In diesem Zyklus ist noch nichts eingegangen.“ (date the gone-out too); "nothing" only if money in == 0, else "Your pay isn't in yet. €Y has come in and €X has gone out so far, with N days to go." / „Dein Gehalt ist noch nicht da. Bisher sind €Y eingegangen und €X rausgegangen. Der Zyklus läuft noch N Tage.“
 No still-to-come list (Flow 15 §5 later).
### G2 copy agreed with Design 12-26
- Broker refusal: "This looks like a file from your broker. The statement import reads bank and card statements, so nothing was saved." / „Das sieht nach einer Datei von deinem Broker aus. Der Import liest Konto- und Kartenauszüge, daher wurde nichts gespeichert.“ No button.
  Detection: securities sign (ISIN column, or Stück/Shares) PLUS buy/sell rows or a price per share. "Type"/"Typ"/"Quantity" alone never refuse. Tests: made-up Revolut-style (Type col) and PayPal-style (Type + Quantity) files must still import; the review's German + English broker files refused.
- Excel refusal: "This Excel file could not be read. It may be damaged or too large. Nothing was saved. Download it again, or export it as CSV and import that." / „Diese Excel-Datei konnte nicht gelesen werden. Sie ist vielleicht beschädigt oder zu groß. Es wurde nichts gespeichert. Lade sie noch einmal herunter oder exportiere sie als CSV und importiere diese.“
- Both wrap at largest text; close button reachable.

### 12-26 G1 status
- Verifier round 1 FAIL on R1 (widget/Plan figures before pay), plus treat guard, untested ended guard, 31st clamp. All fixed, plus Design's additions (Plan "after your pay arrives", History usual hidden when ended, BeforePay.sentence with refund + dated + 1-day forms).
- Suite 704/704 (suite6.log), iOS build OK (ios-build7). Mutations: treat guard and ended alert guard each fail their test.
- Verifier round 2 running. Still uncommitted; rollback = 74dc9867.
- Next: commit+push G1 → History fixes 1-4 (+5-9) → tell Design → G2 (copy agreed).
- Note for Design: their branch @6278fe55 has a stray folder "product/journeys/stay-in-control-this-cycle/~/Documents/Finance/finly-cloud/…" (a home path in the repo).

### 12-26 progress
- G1 pushed 63ebe802; History review fixes 3389cbf9 (Design simulator-checking both, no iOS builds until they say done); G2 pushed 55fab460. Reported G1 and G2 to Founder.
- Next: G3 (walk findings 10, 6, 11, 12, 20, then 8 + Face ID sheet at largest text), G4, G5; then Flow 16 setup.
- Open with Design: stray "~/Documents" folder (Design asking Karan; leave it alone).
- STOPPED 12-26 (usage limit). Tree clean at 55fab460. G3 not started in code. Next: finding 11 (ImportReview.Model inTotal/outTotal: money-back ins (kind.isMoneyBack / negative tx rows) should lower outTotal, not add to inTotal, matching History/D-founder-29), then 20 (German as the walk report suggests), then 10/6/12 once Design answers the copy question (sent, queued), then 8 + Face ID sheet.
- 12-26 later: Design recheck A1-A3/B1-B4 pushed 3fff005e (History APPROVED; G1 approve-if now met, awaiting Design's look). G3 part 1 (11, 20, 8, Face ID sheet) built, uncommitted, verifier running (g3a-verify). Waiting on Design's copy for 10, 6, 12.

### G3 spec from Design 12-26 (10, 6, 12, 20 extras)
10 Month start: EN "Your pay lands around the 27th. Start your month then?" / "Start on the 27th" / "Keep the 1st"; DE „Dein Gehalt kommt meist um den 27. herum. Soll dein Monat dann beginnen?“ / „Am 27. beginnen“ / „Beim 1. bleiben“.
 Once per detected day (±3 = same day answered). Ask only if the current cycleRule start doesn't already put pay at the start (Payday.rule shifts up to 5 days early). Circular day distance across month end. Only salary-like income (Payday.minShare), ≥2 different months; no ask with two separate pay days. Suggest a day putting each pay at the start of its month. Test pays 25/27/27 with and without income typed. Card above "needs a category", one at a time.
6 No balance: "Add your bank balance to see all your money." / "Add balance" (DE „Füge deinen Kontostand hinzu, um dein ganzes Geld zu sehen.“ / „Kontostand hinzufügen“). Known = exists (real €0 shows). Nothing known: hide total, Bank €0 cell, "accounts + portfolio…" line, tree, percent, safety-net line. Portfolio/other known but no bank balance: keep total, hide Bank cell, add "Your bank balance is not included yet." / „Dein Kontostand ist noch nicht dabei.“ + button. No bank connected: button opens other-savings sheet prefilled "Bank account"/„Bankkonto“; Save requires an amount (0 typed ok); note under it "If you connect this bank later, remove this amount, or it counts twice." / „Wenn du diese Bank später verbindest, entferne diesen Betrag, sonst zählt er doppelt.“ Bank connected without balance: button "Refresh" (existing DE).
12 Under 7 days: label "YOUR PLAN: FREE TO SPEND UNTIL 27 DEC" / „DEIN PLAN: FREI VERFÜGBAR BIS 27. DEZ.“ (cycle's last day), number = p.safe, drop weeks line and Free-to-spend cell; "as of" under number when ended; "1 day left" / „noch 1 Tag“ singular.
20 extras: "%lld new" → „%lld neu“ (localise StatementImportSheet summary); "Income" meaning any money in → new key → „Einnahme“ at SetupAndEntry ~148 switch and PlanUI ~115 fallback; AskModel.gateNote months → DayText.short. Company figures DE: „Stand der Unternehmenszahlen: %@ – neue kommen, sobald unser Datenanbieter es zulässt.“ Still-to-come: „Kommt noch“ both.
After G3: one iOS build, tell Design the Mac is free for its full check.
- G4 chartsIncludeFixed (Founder 12-26): iOS only; leave supabase/functions/ask-finly alone (moved to ask-jade on claude/co-security-d64bd1). App answers politely to set_charts_include_fixed until the prompt change is live. OWED BY SECURITY: remove action 8 + guard entry + evals act-fixed/act-fixed-de + grade.mjs in ask-jade; deploy on Karan's word.

## 12-26 later
- G3 committed + pushed 366482e8 (verifier 2 rounds; suite 730; iOS build OK). Design told Mac is free; I run NO iOS build until Design says its run is done. Founder reported.
- G4+G5 built, uncommitted (suite 739): per-day keeps bills still to come back (Ledger.dueTotal/afterBills; widget blob stillToCome; Siri; insight); "budget" wording out of widget/Siri; usual skips empty cycles (needs 2); dead: extra-pay card+sheet, chartsIncludeFixed (AI action kept, polite), VerdictHero, emphasis; CSV guard ' prefix reversible (LedgerExport.guarded/unguarded). Verifier g45 running. Widget file needs an Xcode build after Design's run.
- Next: commit G4/5 after verifier; iOS build when Design frees the Mac; final pilot-fixes report to Founder; then Flow 16 shorter setup.
- 12-26 PILOT FIXES DONE: G4/5 a509dc56, Design recheck fixes c306d037 (verifier PASS, 743, iOS build OK). Final report sent to Founder (asked: Plan.pause per-day ignores bills, left as is). Design re-checks c306d037 with the first setup part.
- NEXT: Flow 16 shorter setup S1-S7 (spec extracted from origin/claude/co-design-a0a486 flows/16-shorter-setup-and-history.html; 15 → 8 screens: welcome, about you (+month start), goals, money in (income+stability+gap), money out (bills+save), your plan (summary, modules line, saves setup), reminders, doors last). Store stability/gap on phone only; savings goal → invest_goal.
- 12-26: widget lock-screen dates 89b04158. Shorter setup BUILT, uncommitted (suite 752, iOS build OK): 8 steps in OnboardingFlow, Draft.save→invest_goal, income_stability/income_gap stored, irregular → undated expected pay, Rail.card→statement importer, Legal's door line, tabs "Change" sheet. ShorterSetupTests (9). Verifier running (setup-verify). Then commit, tell Design (it re-checks c306d037 + G4/5 + setup together).
- Open for Design: Settings doesn't show/edit stability or gap (spec says changes in Settings; only plan figures there today). DE translations I wrote for strings the spec didn't give (listed in the commit).
- 12-26: SHORTER SETUP committed 39cb8cee (verifier PASS; 752; iOS OK). Design + Founder told. Waiting: Design's on-screen run (setup + c306d037 + a509dc56 + 89b04158). Open: Settings for stability/gap (Design), privacy-paths page (Legal), Plan.pause per-day (Founder).
- NEXT: act on Design's findings; queue otherwise empty for Engineering (Flow 16 History already done 74dc9867).
- 12-26: Design: G3 + G4 APPROVED; setup APPROVE IF 1-3. All 3 must-fixes + should-fixes 4-9 + smalls built, uncommitted (754 tests, iOS OK); verifier running (fix-verify). Not done: English month-first dates (tied to History JS vectors) — tell Design. Then: commit, ANDROID_PENDING row, send Design the commit (it re-checks 1-3 + changes only).
- 12-26: Design fixes committed 6dd978da (verifier pass, F1/F3/F4 fixed; 754; iOS OK). Sent to Design. Open: F2 lock vs import-review sheet (needs sim), English dates (Design call).
- 12-26: Design APPROVED setup at 6dd978da. Its 5 small points + English day-first dates built, uncommitted (754, iOS OK); verifier running (small-verify). History H1-H4 already done (74dc9867, approved 3fff005e) — tell Design. Then commit, Android row, send Design, Founder report.
- 12-26: small points committed 967fa3ef; sent to Design + Founder. Engineering queue empty; waiting on Design's look and Founder (Plan.pause bills question).
- 12-26: card door cap 48d0d3ae, AX5 shot in engineering-reports/2026-12-26-card-door. Design: setup fully approved. Queue empty.
- 12-26: card door cap accessibility1 0f87a6a4, SE 375pt shot. Setup done. Queue empty.
- 12-29 weekly: no new objectives/decisions; approved queue empty (D-eng-11/12 done 12-21; setup + pilot fixes done). Cycle: delete dead Concierge (post-Flow-16) + timing test best-of-3 (same 1500 ms bar). Uncommitted; suite green except timing under load avg 157 (another session's sim C603FB08). Static verifier running (weekly-verify). Waiting on Karan: D-engineering-13 (Plan.pause bills), D-security-17.
