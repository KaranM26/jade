# design — state

_Last cycle: weekly 2026-12-15 (Flow 15 caught up to D-founder-26..36 + labels glossary). Branch `claude/co-design-2c8ffb` at 644c1ad (company/state/design.md stays uncommitted on purpose)._

## Mandate (from departments.md)
Every flow and screen, every state, every niche case; the Jade look; accessibility.
Screens come out of the blueprint, never in. Staff: `co-flow-designer`, `co-a11y-reviewer`.
Standing: `/journey` before Engineering builds; review each new screen against its flow doc on
BOTH platforms (simulator + emulator screenshots); EAA + WCAG 2.2 AA pass on the spine.
I review the flow side of every feature/screen (org.md cross-review table).

## What exists (sources read)
- **Journey 1, stay in control this cycle:** all 4 phases + `flows/` 01–12 (native passes,
  latest Flow 12 receipt lines 2026-10-29). CLAUDE.md says "eleven" flows; there are twelve.
- **Journey 2, know when it hits my number** (price alerts): frame→build plan, drafted
  2026-08-25 against web code. Not re-passed for native.
- **The look (decided 2026-10-28):** moss family, one theme, no picker. Light: plaster
  #EFE7D7 page, deep moss #45522F hero+buttons. Dark: #242321 page, Warm Plaster hero, pale
  moss #B7C792 buttons. Hanken Grotesk. No peach/pink. Source of values:
  `native/ios/JadeApp/Sources/JadeUI/JadePalette.swift`. Contrast gate ≥4.5:1 on every text pair.
- **Android premium pass:** built across every screen from `JadeKit.kt` pieces. Memory says
  "uncommitted" but it IS committed (0dec81d). Onboarding and recap compiled but never seen
  on screen. Awaiting Karan's verdict.
- `docs/APPLE_UI_GAP.md` is a WEB report (2026-08); §1–4, 7, 8 fixed in `web/app.html`. Web is
  frozen, so its value now is only the principles (glass on chrome only, scroll edge, nested
  radii, reduced transparency) to check natively.
- `product/research/mobbin-patterns.html` is folded into journey 1 Phase 2.

## 2026-12-14
- **Pilot walk of iOS 22ff616**: `design-reports/2026-12-14-pilot-walk/` (Founder copied it to company/reports/design/). M1–M8 MUST.
- **Re-walk of 8b99fcb** (same README, "Re-walk" section, shots r01–r15): M1, M2, M3 setup, M5, M6 PASS. Per-day on Overview and "Savings −€14" on Plan FAIL; Founder fixed both in 5eba99b (not re-walked). Plan's weekly hero stays (D-founder-28). LATER: after Undo the moved row drops out of the review list; "Own transfer" (in) vs "Moved" (out). M7 not re-checked.
- **Karan's answers in docs, commit 2ca0612**: (a) Household & personal care is one category. (b) Credit card is Everyday by default. (c) Recap tree line "€X moved to your own accounts." / „€X auf deine eigenen Konten verschoben.“ — wording accepted, DE is mine (Copywriter may check). (d) Legal's setup line approved and placed in Flow 15 §3 step 4, linking the draft policy (2026-11-19 draft); Flow 02 points there. `all-flows/index.html` copied from 2571e22, so expect a conflict with android-cloud-features.
- Hue proposal outstanding: utilities 8C6623/E0C89D, phone_internet 1A6166/5AD7E0.
- **Next:** re-walk 5eba99b (per-day gone, Plan cells) if Founder asks; M7 DE check.

## 2026-12-15 · weekly
- Objective 2 (colours, recap copy, card-bill fit) was already done 2026-12-14; this cycle brought Flow 15 up to Karan's decisions instead.
- **Commit 644c1ad:** Flow 15 now has D-founder-26 (no Don't count), 28 (other screens, new §8b), 29 (Money back), 31/32 (first cycle from last pay day, pay day 1–31/last, goal > income warns), 35/36 (loans + rental deposits not counted, per payment; hero "Net this month" + "Where you stand"; carry-over withdrawn), and the names from docs/plans/PLAN_labels_glossary.md (built a13a5c1). Also the built Flow 02 page left out of 2ca0612. Checked against a13a5c1's strings, not walked.
- Open for Karan (in Flow 15 §10): recap tree line predates "Own transfer"; proposal "€X in own transfers to your other accounts." "Not a loan": offer counted first.
- Engineering 2026-12-15: recap line already "€X in own transfers." (Recap.swift:186), doc follows it (Karan may pick longer). "Not a loan" order put to Karan. Toast JadeRootView.swift:383 localised by Engineering (uncommitted). Flow 15 branch not merged; Karan decides tonight.
- (was) For Engineering: JadeRootView.swift:383 toast "Own transfer"/"Counted again" is a plain String, not localized (stays English in DE).
- Spend: 0 dispatches.
- **Next:** re-walk the current iOS build (a13a5c1 or later) against Flow 15 if Founder asks; M7 DE check.

## Open threads
1. A11y baseline of the spine DONE 2026-11-03 (static, `design-reports/2026-11-03-a11y-baseline-spine/`):
   30 findings, 0 provable blockers, 4 blocker-candidates needing a device. Fixes are Engineering's; not yet routed into a slice.
2. Android onboarding never looked at on screen. Recap seen 2026-11-03 (demo); in demo it covers the home arrival.
3. Flow docs vs built screens: no side-by-side iOS/Android screenshot review yet.
4. Journey 2 still web-era.
5. Icon: Karan picked B · Canopy light + monochrome layer (D-design-1/3); shipped e00d9e9 on `android-cloud-features`; Design review APPROVE.

## Done 2026-11-03
- D-design-1 gradient icon: 4 options + comparison sheet, `design-reports/2026-11-03-gradient-icon/`. Recommend C (Plaster leaf), A fallback. Found: today's icon already has a faint slate gradient (#5A7264→#3F5147), not moss.
- D-design-2 Android home motion: parity holds (rise-in, figure roll+flash, chart draw-on, fold). The emulator's animator scale 0 hid it. `design-reports/2026-11-03-android-home-motion/`.

## Done 2026-11-03 weekly
- Shipped icon review: APPROVE. iOS PNGs pixel-identical to the masters; Android vectors match by value; inside the safe zone; monochrome present. `design-reports/2026-11-03-icon-shipped-review/`.
- co-a11y-reviewer baseline, judged: 3 claims spot-checked in source, all hold (OnboardingScreen.kt:165 unlabelled ‹; JadeRootView.swift:392 6.5 s toast; #2E6E8E L=0.137).

## Done 2026-11-15 · task: delete-account flow (D-security-13)
- Flow 13 `product/journeys/stay-in-control-this-cycle/flows/13-delete-account.html` (source `.src/f13-body.html`), on branch `claude/co-design-2c8ffb`. Built with a copy of build-all.py pointed at the worktree (the real one hardcodes ROOT = main checkout: run it from main only after merge).
- Design calls: erase-this-phone preselected, keep as the informed option; no typed DELETE (Security to APPROVE/BLOCK); pending-intent flag so a crash after the server ok finishes the erase.
- Found: bank `forget_session` deletes only our row; Enable Banking consent is NOT revoked today (bank/index.ts:92-94), so the copy ships the "remove it at your bank" variant until revocation is built.
- Settled: store key is per device on both (Engineering, d3e06c4), so keep stays. Security final APPROVE of Flow 13 as written @ b6b92b0 (no typed DELETE; Settings-only reach; bare 401 never success; server order revoke→votes→deleteUser).
- Open: Play web deletion URL (GTM/Legal); Legal on EB revocation; RevenueCat webhook orphan-row fix (Security, needs Karan's go); Apple token revoke after enrolment.

## Done 2026-11-17 weekly
- Flow 09 §10 native launch slice, Free + Plus only (D-engineering-3, design first): tier read with a 3-day offline cache (differs from Engineering's free-when-offline), comp Max = Plus while maxSold=false, surface table per plan, two-plan paywall with store prices, gate.unsold, lapsed Plus read-only. Commit 3b54ce8. Found: WatchlistUI.swift:80 promises "chart and read" on every plan.
- Flow 14 AI consent, DRAFT (D-legal-5 pending Karan), by co-flow-designer, judged: 3 claims spot-checked, all hold; "anonymous" only as a prohibition. Branch claude/co-design-2c8ffb.
- VoiceOver checklist for Karan's iPhone (11 steps) to verify Engineering's a11y fixes be5908d: design-reports/2026-11-17-voiceover-check/.

## Done 2026-11-24 weekly
- Cross-review of Research's screen simplicity report (D-founder-8): APPROVE with 1 BLOCK + 3 conditions. design-reports/2026-11-24-research-simplicity-review/. Found: ConsentBanner/StaleBanner comments say "no bank rail" but native bank connection exists, so item 3 is a Reconnect button, not copy. Item 7 (one unit) is drift from agreed Flow 03, not a new decision.
- StoryPace review (D-founder-7): APPROVE IF (1) building step not held under VoiceOver/TalkBack/Reduce Motion, (2) recap card position spoken. design-reports/2026-11-24-storypace-review/. VoiceOver checklist updated to 12 steps for the new timings.
- New rule from Karan (2026-11-22, memory jade-must-feel-easy): plain money words over metaphor; timed screens reader-paced with pause. Applied in the review.

## Done 2026-12-13 · objective 3: finish Flow 13
- Flow 13 §9: the Play web deletion page (for D-founder-5): one static page, EN+DE, no script; two ways (in app; email the privacy address from the sign-in address); cancel the subscription first; deleted/kept lists word for word from S1; operator path by email (reply-to-confirm, then an operator variant of delete-account, which does NOT exist yet: Security, under D-security-14). Source: Play Help 13327111, read 2026-12-13 (form or email OK; must work uninstalled; no fixed deadline).
- §7 updated: privacy-policy line added (Legal's publish gate: same lists, anchor link, reply period; tax-record retention open, Annex A5).
- Flow 14 S4: Ask field stays usable for on-phone search (Founder's iOS build); recorded as settled.
- Open for others: Karan D-founder-5 + D-security-14; Legal: privacy address/operator name (L7), the 30-day period, tax retention.

## Done 2026-12-13 · launch-readiness walk (D-founder-21)
- Walked J0–J14 on current iOS code (own sim "Jade design" C603FB08, ~/Library/Caches/jade-ios-src-design, -JadeNoLogin): seed+FX demo, then Engineering's 87-row fixture CSV; EN, de-AT, largest text. design-reports/2026-12-13-launch-readiness-walk/ (README ranked list, code-map.md, shots/ 21 PNGs).
- Verdicts: 3 pass (J6, J10 weak; J12 code), 8 partial, 4 fail (J0 account gate, J7 no edit/delete, J8 hero opaque + FX raw sum, J13 no bank match).
- New from the walk: B3 no-rate FX summed as euros (Cycle.swift:119-128); B7 stale "Import again" opens replace-all restore; E7 large text splits hero numbers; E12 "Continue to your bank" English in DE.
- ImportReviewSheet review: APPROVE IF (period on totals, payment sheet, "My own account" choice, sender-named salary group, flow doc first).
- Out for review: Engineering (sizes), Research (ranking). Not done: backup restore (E1 unseen), offline, VoiceOver, re-import.

## Done 2026-12-14 · money-model flow docs (D-founder-24/25)
- New Flow 15 `flows/15-money-model.html` (.src/f15-body.html): model spec (in/out/moved, bills vs everyday per category + new standard set + DE labels, month sum, plan line, card rule incl. matching + partial/differing totals, setup→plan only) and changes to F2/F5/F6/F7/F11/F12 with states (empty, first month, no salary, card user, DE, largest text) + done-when checks.
- Supersede callouts added to flows 01, 03, 04, 06, 10; flows index row 15. Branch claude/co-design-2c8ffb.
- Design readings to confirm with Karan/Founder: Credit card = system category in Bills; ExtraPay card goes (13th salary is just money in); refunds unmatched net the guessed category with "?"; investGoal migrates into plan savings.
- Build vs readings (Founder 2026-12-14): ExtraPay gone ✓, investGoal→plan savings ✓; Credit card built as Everyday (Design said Bills) — Karan decides; refund "?" not built. Design advised: secondary surfaces ledger-vs-ledger, recap opens on month statement.
- Open: Security (merchant-dict key mapping), Legal (B13 line), Copywriter (AT labels).
- Launch walk: Engineering + Research cross-reviews both APPROVE IF, folded into the walk README.

## Done 2026-12-14 · weekly slice (colours, recap copy, card bill)
- design-reports/2026-12-14-weekly-colours-recap-cardbill/README.md: dark shades (housing A2B8D8, fun F27FB8, credit_card 8E959C; legacy gambling/gaming clash), recap EN/DE copy, card rule vs applyingCardBills (C1–C3 double-count blockers). Sent to Founder; Karan decides set (Personal care missing), card group, savings tree.

## Waiting on whom
- Karan: verdict on the Android premium pass (still open).
- Engineering: builds S0–S4 after Security's delete-account function lands; that function waits on Karan (D-security-14, via Founder).
- Founder: whether a11y fixes get an Engineering slice (recommend the top-5 serious items, ranked list in the report).

## Next step
(a) StoryPace: APPROVE after re-check 2026-11-24 (both fixes in). Open only: checklist step 13 on a phone.
(b) If Karan picks item 8 (D-research-2): revise Flow 01 to ~8 steps, after StoryPace lands.
(c) On Karan's yes to D-engineering-3: route Flow 09 §10 for review. Flow 14 is built on iOS.
(e) Flow 13 §9: on Security's/Legal's replies, fold in; nothing else open on Design's side.
(d) Emulator TalkBack pass, after the onboarding/recap rework settles (deferred four cycles; reason: those screens are being rebuilt).

## Spend
2026-11-03 onboarding+asks: 0 dispatches. 2026-11-03 weekly: 1 of 5 dispatches (co-a11y-reviewer, ~230K tokens); weekly all-models 51% at cycle start.
2026-11-17 weekly: 1 of 5 dispatches (co-flow-designer, ~100K tokens; one restart after the Mac slept); weekly all-models 17% at cycle start.
2026-11-24 weekly: 0 dispatches (review done by the lead); weekly all-models 16% at cycle start.
2026-12-13 objective 3: 0 dispatches (1 web-fetch for Play's rules).
2026-12-13 launch-readiness: 1 dispatch (explorer code map, ~226K tokens) + 1 web-fetch earlier.
