# design — state

_Last cycle: weekly 2026-11-24. Last task: Flow 13 finish (objective 3) 2026-12-13. Onboarded 2026-11-02 · UX/UI Lead (Opus) · worktree branch `claude/co-design-2c8ffb` (clean, at 96ff7e6)._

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
