# iOS product owner review of the top-10 logic simplifications (D-founder-9), 2026-11-22
Read-only. Checked against the frozen iOS snapshot (JadeCore/Plan, OverviewModel, Nudges, Voice, SavingsUI, AskActions, Settings) and HANDOFF.md. Charter read: no conflict with this brief.

## Verdict: SIGN OFF IF. Eight of ten agree; #1 and #3 need conditions (and #1 has one factual error).

## Per item
1. Safe to spend: AGREE IF.
   - FACT ERROR: "+ planned money in before payday, as Plan does today" is false on iOS. Plan.swift:63 is `safe = base - upOut`; `upIn` is computed and shown, never added. Pick one: leave planned income out (simpler, conservative) or add it as a new rule. Worked example (600 / 20 days / 100 bill: 30 to 25, Plan 175/wk) is true; C2 (5 days, 100 left: day 20, "until payday") true.
   - Double-subtract risk is already solved in Plan (settled-bill matching, Plan.swift:49-60). Reuse that function for Overview rather than rewriting; Overview would inherit its 10-day / 10% match heuristic.
   - Moves on iOS: hero perDay (OverviewModel:55), Voice.swift:33 spoken "about X a day" (Siri/Shortcuts intent output changes), weekly nudge (Nudges:128, via Plan.perWeek), AskContext, Insights. No stored field. No widget code exists in the snapshot (blocked on enrollment), so nothing breaks there, but the future widget blob must use the new rule from day one.
   - Simpler for the user: yes, one number. It is the headline, so Karan decides, and the first-run copy "per day" must say "after planned bills".
2. Reminders: AGREE. Nudges.swift:124-126 and NotificationsUI.swift:19-22 confirmed. Bonus: no money figure on the lock screen (privacy plus). Needs a new EN+DE string both platforms; the weekly one (Nudges:128) is a separate, bigger change tied to #1.
3. Retire "include fixed costs": AGREE IF. Examples check out arithmetically (1,900 of 2,700 to 400 of 1,200, left 800; 9-day left -690 to 360). Conditions: (a) iOS's toggle is "Include fixed costs in charts" (SettingsPagesUI:135, key `charts_include_fixed`), not "totals"; report's wording is off. (b) Stored key must stay decodable (Model.swift:13/44, SettingsEdit:70, backups, Android). Stop writing it, never drop it. (c) Ask action `set_charts_include_fixed` (AskActions:136,222,294,561,689) is in the ask-finly system prompt: removal means an edge-function change, a redeploy and a security review (D-security-11 confirm list). Karan's call. (d) It deletes a web/Android parity feature, so parity doc and Android must move together. Cheaper alternative if Karan balks: fix X6 only (multiply blended fixed by share). I would keep #3 but rank it after the quick wins.
4. One pace message: AGREE. Insights.swift:135 vs Pace.swift:99 confirmed. Pure display.
5. One verdict for closed cycle: AGREE IF the "less income than expected" line ships with it (else a missing salary is hidden). Note HistoryCharts.swift:152 also reads chartsIncludeFixed, so sequence after or with #3. Past recaps already stored say "under"; History will now match them.
6. Savings words: AGREE. Matches D-founder-8 (an early tester confused by tree copy). Touches "NET POSITION" (SavingsUI:140), the VoiceOver label "% of a 3-month safety net" (:167) and the visible line (:168): both must change together or VoiceOver and screen disagree. Not a reversal: "money tree = cash safety net" (HANDOFF ~321, Karan) stays; only labels change. Agree with NOT changing the target. Check the German.
7. Tree reacts only when cash moved: AGREE IF the baseline moves from health to net cash. Today `TreeHealthStore` (jade.treeHealth.v1, SavingsUI:263-269) stores health; use a new key (e.g. jade.treeNet.v2), first read = "first", so no wrong "grew" after upgrade. Does not reverse the 2026-11-07 decision (health not total because stocks are not saving): net cash still excludes stocks.
8. Usual: AGREE. Display only.
9. Thin threshold: AGREE. VerdictHero.swift:87 confirmed (floor x 3 = 9). Keep FX.threshold scaling. Tint is colour-only already; no new accessibility cost.
10. Onboarding: AGREE. First of the cheap ones for new users. Do it with the parser fix (D-founder-10, pending Karan's yes), since both touch amount fields in OnboardingFlow.

## Reordering
- Move up: #10, #2, #4, #7 (cheap, no number moves, visible in the first week). Also fold X2 (ShopUI:188 crash) and X12 (consent Renew, App Review 5.1.1(ix)-adjacent: no dead end for a bank consent flow; also needs Karan's call on forget_session) ahead of all ten as bugs.
- Keep #1 first among the number changes, but do it after the cheap ones so the headline change lands with consistent copy.
- Do not drop any. If one must go, drop nothing; defer #3 behind #1.

## Platform checks
- Privacy manifest / nutrition label: no impact (no new data, no new API; #2 reduces lock-screen content).
- HIG / Dynamic Type / VoiceOver: only #6 and #1 change spoken/visible strings; update accessibility labels with them. Dark mode: no impact.
- Vectors: all ten touch Swift vectors; iOS suite (556) and Android differential must both regenerate. #2/#4/#6/#7/#9/#10 are string-only or small.

## Decisions of Karan reversed
None outright. Touching but not reversing: "money tree = cash safety net" (#6), tree health keyed baseline 2026-11-07 (#7), "fixed costs in charts" setting that exists on web, iOS and Android (#3, parity), debt-repayment counting (unaffected). #3 removes a feature, so it needs his explicit yes.
