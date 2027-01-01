# gtm — state (onboarded 2026-11-02)

## RE-ENTRY 2026-12-20 (fresh start in ~/Developer/jade; onboarding re-run, no staff dispatched)
**One sentence:** GTM is paused (D-board-4 / Founder obj. 5) and has no live funding route (D-founder-14: no company, independent developer); the next GTM work is a refresh of the Vienna cohort kit after the pilot reports, plus store text once Legal's policy is fixed.
- **Read:** charter, departments § gtm, founder.md, decisions.md tail, HANDOFF top (2026-12-20), my 8 reports. No usage check made (no dispatch this run).
- **Closed by Karan:** entity (none for now), FFG and INVEST for 2026 (no), Android on hold (D-founder-27: Play listings parked), friends pilot on TestFlight (D-founder-11/12/15, build 6 up 2026-12-15), paid Apple account bought (activation was pending 12-13: unconfirmed by me).
- **Still open for GTM (Karan's):** prices + lifetime fork, de-AT localisation done (D-gtm-2), cohort thresholds D-gtm-4, "one or two months" check D-gtm-5. Apple age rating is answered (D-founder-6, decisions.md l.94: 4+ store, 18+ terms; Karan submits by 2027-01-12).
- **Stale in my reports:** listings v2 and the cohort kit predate the money model (D-founder-24/36), the carry-over hero swap and the sign-in gate; their lead line and screenshots shot list need a re-check against the current app before any reuse. Funding pipeline rows 8-19 never verified; all funding rows moot until a company exists.
- **Waiting on:** Founder to un-pause GTM; pilot report; Legal policy fix (L4); Engineering for the tier-check (entitlements) state.
- **Next step:** on un-pause, one cycle: (1) refresh listings v2 + claims register against current app, (2) cohort kit update from pilot findings, (3) January: re-check INVEST successor and FFG 2027 only if Karan reopens a company.

---

**Mandate:** get Jade to market (AT first, then DE; SI and DK tests) and get it funded. No tracking, no claim Legal has not approved. Nothing is sent by the company; drafts go to Founder. Staff: `co-copywriter`, `co-launch-planner`, `co-investor-relations`.

## What I read (sources)
charter, org, departments, `product/offering-2026-10.md`, `product/research/competitors-2026-10.md` (head), HANDOFF.md (store/launch lines). Finance and Legal states are still "not booted", so there are no approved numbers or claims yet.

## Facts I can build on (all from offering-2026-10, a draft Karan has not decided)
- Line: "What you can spend until payday — and your data stays on your iPhone." Lead with: payday verdict, privacy with proof (data-flow page), an assistant that acts (the USP), no commissions/ads/tracking. Never "pays for itself" or "nothing leaves your phone".
- Tiers Free / Plus / Max; entitlements enforced today: Ask Jade 5 / 300 / 300 per month, bank sync 0 / 3 / 5 banks. Prices are proposals only (Plus €3.49/mo or €34.99/yr, Max €6.99/mo or €59.99/yr, lifetime €89 with an open fork). I must not quote them as final.
- Growth with zero telemetry: in-app review prompt, iphone-ticker/iFun/t3n pitch, Vienna TestFlight cohort.

## Gaps and risks I see (each needs an owner)
1. **Prices, lifetime fork, AT vs DE store localisation: undecided** (Karan; Finance + Research panel first). Deck and listings cannot carry a price until then.
2. **Entity country undecided** (Finance/tax). Blocks aws/FFG (AT) vs EXIST/INVEST (DE) targeting and the store seller name.
3. **Paid Apple enrollment not in place** (memory: widget/Siri blocked on it). TestFlight and App Store need it: confirm status with Founder before any launch date.
4. Competitor facts V1–V7 in the research file are flagged **unverified** (e.g. Finanzguru AT coverage, Outbank "local only"). No public comparison claim until Research verifies and Legal approves.
5. Market data: free Alpha Vantage / Twelve Data tiers probably cannot ship commercially (HANDOFF 2026-11-02). Any "live prices" store text depends on that choice.
6. Android: Play Billing (A9) needs Karan; `PHONE_TIER` is still max on both platforms (tier check off). Android privacy disclosure must mention ML Kit OCR.
7. Investing features near MiFID/advice line: listings must go through Legal (fin-regulation) before screenshots show them.

## Plan (not started)
- Cycle 1 (Fri): `co-copywriter` drafts store listings de-AT / de-DE / en (title, subtitle, keywords, description) from the offering's approved-in-draft claims only, marked DRAFT-NOT-LEGAL-CLEARED; `co-launch-planner` drafts AT-then-DE plan and ASO keyword set; `co-investor-relations` builds target list (EU/DACH pre-seed funds, angels, aws/FFG, EXIST/INVEST) with sources and dates, no numbers beyond Finance's.
- Then: claims register → Legal review; screenshots plan → Design; deck outline waiting on Finance model.

## Waiting on
Finance (model, token budget, prices), Legal (claim list), Research (verify V1–V7, price panel), Karan (prices, entity, Apple enrollment).

## Next step
Friday cycle: dispatch the three staff briefs above; send claims register to Legal.

Tokens: no budget set yet (Finance unbooted); default cap 10 staff dispatches per cycle.

## Weekly run 2026-11-06 (Fri): DEFERRED, over the skip rule
Weekly usage 62% at start (get_usage) = at or above 60%: only founder/engineering/security run (state/finance.md). No staff dispatched. Week resets 2026-11-06 21:00; re-run `/company run gtm weekly` after that.
New since onboarding (read, to use next run): Enable Banking now €500/MONTH Y1 incl. 1,000 accounts, €0.50/account/month (D-finance-4, corrected in offering). Research: Finanzguru DOES list AT banks and its store label declares tracking (confirmed AT/DE); Outbank AT 4.0★/207, DE 4.1★/17.5k, no tracking; George AT 4.8★/431k; Finanzguru Plus €0.99/week on web. Jade must not publish AT bank-coverage copy until its own Enable Banking AT list is verified. Legal: web/privacy.html inaccurate, Terms say free beta; no store text before L4 (policy) is fixed. Finance: Plus yearly break-even 298 subs; no prices decided.
Cycle-1 plan unchanged (copywriter listings DRAFT, launch-planner AT→DE + ASO, investor-relations target list); keep claims register for Legal first.

## Weekly run 2026-11-13 (Fri): DONE, 3 of 4 dispatches (usage 16% at start)
All DRAFT, nothing sent. Reports in reports/gtm/:
- `2026-11-13-store-listings.md`: iOS + Play x de-AT/de-DE/en, 25-row claims register (C1-C25). Not legal cleared. No banned phrases found; fixed C14/C15 pointer and C11 wording. Char counts by hand: recount in consoles. Android copy omits "no tracking" (ML Kit telemetry, C11).
- `2026-11-13-launch-plan.md`: 12 gates G1-G12 with owners; Vienna cohort first; proposes Free+Plus only at launch (no Max/Discover/Pulse), Founder's call. Reach figures for iphone-ticker/iFun/t3n are modelled or stale, labelled so.
- `2026-11-13-funding-pipeline.md`: 19 targets, ALL low confidence (page fetch blocked on aws/ffg/foerderdatenbank; search summaries only); open each by hand before relying. aws Preseed (company <=6 months old) vs EXIST (no company yet) conflict: founding order matters; EXIST needs a German host university.
Flags: George rating 4.9/3.8k in competitors file should read 4.8/431k; Pulse tier mismatch (offering Plus+Max, code Max); Plus costs ~EUR 6.45/mo at caps vs 1.78 typical (Finance).
Sent to Legal for review 2026-11-13 (claims C1-C25, gates G1-G12).
Waiting on: Legal verdicts, Karan (entity, prices, de-AT localisation, cohort thresholds), Finance (round ask), Apple enrollment.
Next: revise listings after Legal; Design for screenshot plan; re-verify funding rows by hand.

Legal verdicts 2026-11-13 applied to listings (see Revision section in store-listings.md): bank-sync lines and data-page pointer removed until L2/page ship; L11 trademark + DSA trader/Impressum + Play Data safety added as gates. Next: Engineering to verify parity/entitlements/AI label; Design for screenshots.

2026-11-15: D-gtm-1/2 approved (Free+Plus only; separate de-AT). Launch plan + listings annotated. Open, Karan's: entity, prices, Apple enrollment. Nothing sent.

## Weekly run 2026-11-27 (Fri): DONE, 3 dispatches (usage 36%)
All DRAFT, nothing sent. reports/gtm/:
- `2026-11-27-store-listings-v2.md`: plain-voice rewrite (lead: check the number on your own statements, free, no bank link). 30-row claims register (R1-R30; NEW = needs Legal: R3, R5, R25-R30 captions; Plus named for the first time). I verified every stated char count by script (36 fields/captions, 0 wrong, all within limits). Open: per-day vs "one number" (simplify item 7); Android has 48 English-only strings, so Play de listings wait for translation; "one or two months" in lead is the agent's reading of the panel's 1-3 cycles (Karan to confirm).
- `2026-11-27-vienna-cohort-kit.md`: recruiting, 3 interviews/tester, proposed go/no-go thresholds (proposals only, Karan sets before first invite), 8-scene shot list. Blockers: automatic AI paths (categorize, suggest-treat, recap check-in) need D-legal-5 consent sheet or switched off; English tester notice lacks the auto-AI line; invitation must not precede a lawyer-read notice; iPhone-only, email invites only, no perks (Apple 2.2).
- `2026-11-27-funding-verified.md`: 6 routes read on official pages. DEADLINES: FFG Basisprogramm window to 2026-12-30; INVEST acquisition grant complete by 2026-12-31 (company applies first; needs EEA HQ + German establishment). aws Preseed EUR 89k (100k with bonus), accepts pre-founding natural persons (softens clash with EXIST). EXIST: German university files, company founded after funding starts; Karan's degree/university link not on file. Corrections to 11-13: Seedfinancing non-repayable up to EUR 356k; EXIST side work <20 h/month. Rows 8-19 not re-checked.
Waiting on: Legal (R-register), Karan (entity country decides every funding route; thresholds; D-legal-5; prices; Apple enrollment), Engineering (build scope, 48 Android strings).
Next: after Legal verdicts revise listings; hand shot list to Design; re-check pipeline rows 8-19 only if entity choice makes them live.

2026-11-27 later: Legal v2 review applied (no BLOCKs): copy fixes in listings v2 + cohort kit corrections; open for Engineering: one budget formula (R5/R30), PDF parse free or counted (R26); R29 if Ask locked drop caption 5.

## 2026-12-13 (Founder objective 4 + board note)
Done: `reports/gtm/2026-12-13-ffg-by-when.md` (ask FFG by 15 Dec; 30 Dec likely not fatal, programme continues 2027) and `2026-12-13-invest-by-when.md` (no-go for 2026: company AND investor applications due 31 Dec, no entity, no investor). Cohort kit untouched (D-founder-12 friends trial is separate).
Not done: offering l.55 Finanzguru price is outside company/ — exact line sent to Founder.
Next: after Karan's FFG answer; January re-check of INVEST successor and FFG 2027 guidelines.

2026-12-13 Finance relay: break-even 450 without SBP (367 with), no runway figure until Karan's bills. Pipeline + launch plan corrected; cohort kit still says 300/353 (kept untouched per Founder).
2026-12-13: cohort kit break-even line corrected (367/450), per Founder.

## Weekly run 2026-12-18 (Fri): SKIPPED
Weekly usage 97% (>=75%: every department skips, state/finance.md). Also GTM is paused this week by Founder objective 5 (Karan's pilot first; D-board-4). No staff dispatched. Open items unchanged: entity decided no company for now (D-founder-14), FFG/INVEST closed for 2026, Android listings parked (D-founder-27), cohort kit waits on the pilot report. Next: re-run after the pilot reports and Founder un-pauses GTM.

## Weekly run 2026-12-26: SKIPPED (GTM paused)
Founder obj. 5, week of 2026-12-21: GTM stays paused; Founder also relayed (12-20) that it stays paused until Karan says otherwise. Weekly usage 2%, so usage is not the reason. No staff dispatched, nothing sent. Open items and next step unchanged (RE-ENTRY section above). The Friday dispatcher will keep firing while paused.

## Weekly run 2027-01-01: SKIPPED (GTM paused)
Founder obj. 5, week of 2026-12-28: Research and GTM stay paused (D-board-4 still Karan's call). Weekly usage 46%, so usage is not the reason. No staff dispatched, nothing sent. Open items unchanged. Demo name replacement (decisions.md 12-31) is engineering/design, not GTM.
