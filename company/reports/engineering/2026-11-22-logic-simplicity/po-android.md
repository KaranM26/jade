# Android PO review: ten logic simplifications (D-founder-9)
Date 2026-11-22. Read-only; no Gradle, no emulator. Source: the frozen snapshot of native/android plus top10.md and discrepancies.md. Charter read first; nothing in it conflicts with the brief. Every Kotlin claim below was read in the snapshot, none run.

## Overall
SIGN OFF IF. Seven are right on Android as written (2, 4, 6, 7, 8, 9, 10 with notes). Three need changes before Karan decides: #1 (factual error plus a new arithmetic mismatch on the hero), #3 (retires a shipped web feature, Ask action and server prompt), #5 (must follow #3). Each item says what is needed. No code changed.

## Factual errors in top10.md (Android)
- E1. #1 says the new rule adds "planned money in before payday, as Plan does today". Plan does NOT. MoneyModules.kt:46 and :65: `safe = base - upOut`; `upIn` is a separate field and the comment says upcoming INCOME stays out "on purpose". That is a recorded decision (HANDOFF.md 2026-10-22 PLAN: "upcoming INCOME is left out of the weekly figure on purpose"). Adding it would reverse that decision. The worked example (600 left, 20 days, 100 bill, 30 to 25, Plan 175/week) is true because it has no income item; it hides the error.
- E2. #1 "Open risk: a planned item that has already posted must not be subtracted twice." Already solved in Plan.calc (MoneyModules.kt:48-62): it matches a posted transaction to the planned item (merchant key match, amount within 10 percent, within 10 days) and drops it. It is a fuzzy match, so moving it under the headline is the real risk, not a gap to invent.
- E3. #10 example reads "Your cycle budget EUR 1,000" then "first look EUR 300". On Android the income step shows "about EUR X per day" (OnboardingScreen.kt:205, 235; Onboarding.kt:70 divides by 30), and "Your cycle budget" is the first-look screen (strings ob_look_title). The /30 mismatch (X20) is real on Android; the wording example is the iOS flow, not the Android one.
- Not an error but unverified: #3 "History bars drop by 1,500". HistoryCharts.kt:85-89 builds `spent`, and `outflow = spent + fixedOut` where fixedOut is the fixed total when the switch is OFF. So outflow is already "all money out" in both modes; whether the drawn bar is `spent` or `outflow` I did not trace. The claim may only be true for one of the two columns.

## Item by item
| # | Verdict | Worked example true on Android? | Who moves true? | What it touches on Android |
|---|---|---|---|---|
| 1 Safe to spend | AGREE IF | Yes (30 to 25, Plan 175; 5 days/100 left: Plan 100) | Yes: Overview perDay = remaining / days.left (OverviewModel.kt:41-42) ignores `db.upcoming`; Plan.calc subtracts | see below |
| 2 Reminders | AGREE | Yes: cycle_start uses current-cycle `b.viewBudget` (Nudging.kt:67-70, Nudges.kt:86); 1,200 + 300 extra = 1,500; share 0.3 = 360 | Yes, nobody's on-screen figure moves | see below |
| 3 Fixed-cost switch | AGREE IF | Yes: Cycle.kt:74-93 gives 1,900 of 2,700; ccBudget gives 400 of 1,200; left 800 both. 9-day case: 810/1500 gives -690, off gives 360 | Yes: only `chartsIncludeFixed` true | see below |
| 4 Pace | AGREE | Yes: Insights.kt:110-117 (+67 vs even line) and Pace.kt typicalCurve (needs 2+ past cycles with spending) | Yes, display only | see below |
| 5 Closed cycle | AGREE IF | Yes: HistoryCharts.kt:85-86 saved = landed income - fixed - spent - goal = -800; Recap.kt:55-59 compares spent with viewBudget = under 200 | Yes | see below |
| 6 Savings words | AGREE | Yes; Android strings sav_net "Your safety net", mh_net_label "Net position", mh_net_of "3-month safety net, cash only" | Nobody's amount | copy only, EN + DE |
| 7 Tree | AGREE IF | Yes: 3,000 cash, goal 300: target 3 x (2300-300) = 6,000 = 0.5; at 3,300 target 9,000 = 0.333, so "shrank" today | Yes | see below |
| 8 Usual | AGREE IF | Yes: History.usual divides by `series.size` including an empty cycle (History.kt:104-110); Pace.typicalCurve and Insights skip empty | Yes | see below |
| 9 Thin | AGREE | Yes: hero tint at perDay < floor x 3 (VerdictHero.kt:68), insight at 8 (Insights.kt:97) | Yes, 8 to 9 a day only | see below |
| 10 Onboarding | AGREE IF | Partly (E3) | n/a | see below |

### 1. Safe to spend: AGREE IF (Karan decides; build after #3)
- Drop the "+ planned money in" clause (E1) or Karan must consciously reverse the 2026-10-22 decision.
- New visible inconsistency: the hero line (Voice.safeToSpend, widget text, hero sub) reads "EUR 600 left for 20 days, about EUR 25 a day". 600/20 is 30. Either "left" also drops by the planned bills ("EUR 500 free after EUR 100 planned") or the arithmetic a user can do in their head breaks. This is the opposite of simpler. Needs a copy decision first.
- Widget: JadeWidget.line builds `OverviewModel` from db without `db.upcoming`, so the widget, the hero, Voice and the weekly reminder all need the same constructor change. Widget has no stored summary, so nothing goes stale; this is one signature change in core, no migration.
- Third per-day formula exists: OverviewScreen.kt:308 (the extra-pay card) computes its own perDay. It must move with the rest or the drift returns.
- Vectors: HeroVectorTest and OverviewVectorTest read vectors generated from the real JS (web frozen). Planned-item cases will no longer match the web; regenerate from Swift (as the port-against-real-Swift rule does) and note the intended divergence in PARITY. Shortcuts: shortcuts.xml has only add_expense; no Android surface quotes a figure that is not on this list.
- Plan "per week" under 7 days becomes "until payday": new EN + DE strings and a hero pill change (ModulesScreens.kt:152-153); the "weeks left" concept in Plan.Result goes away.
- Simpler for the user: yes in principle (one figure everywhere), only if the left/per-day arithmetic is closed.

### 2. Reminders: AGREE (do first)
- Not only "same for weekly": the weekly body is built for 4 Mondays ahead from today's Plan.perWeek (Nudges.kt:88-91), so week 4 quotes a number up to 3 weeks old. The "edge" nudge (Nudges.kt:99-108) also bakes spent/left; it is rescheduled on every open, so it is stale only when the user goes quiet, which is its purpose. Leave edge.
- Android specifics: title and body are stored in the PendingIntent extras (Nudging.kt:50, 98-103) so replacing the copy needs no stored field and no migration; the boot receiver reschedules from the store and is unaffected. NudgesTest changes only. Generic copy is also kinder on a lock screen (VISIBILITY_PRIVATE already).
- Simpler: yes, and it removes a number that can be wrong.

### 3. Fixed-cost switch: AGREE IF
- Stored field `charts_include_fixed` (Model.kt:14) is part of the shared store format that iOS and the web write. Stop reading it; do NOT delete or rename (CLAUDE.md orphaning rule). Existing users: none (memory: no users), so no migration beyond ignoring it.
- Ask: `set_charts_include_fixed` is a live AI action (Ask.kt:225, 285, 360, 482), named in the `ask-finly` system prompt. Retiring needs the prompt change and a deploy by Karan (CLAUDE.md), and until then Android must keep parsing the action and answer "no longer a setting" or the model gets an error path. Also Ask context lines (Ask.kt:80, 537, 545) and the suggestion chips.
- UI: the switch and note in Settings (SettingsPages.kt:131, string bd_charts_note); the `fixed_costs` History category (History.kt:21); Insights/Treat `fixAdj` (Insights.kt:111, Treat.kt:42).
- Parity: it is a web feature, and the 2026-10-21 rule is "both must port EVERY web feature". Retiring it needs a PARITY_web_to_native.md amendment recorded by Karan, on both platforms in one change.
- Order: land #3 before #5 and #1, since both rewrite the same budget lines.
- Simpler: yes, this is the largest single confusion removed (two meanings of "spent").

### 4. Pace: AGREE
- Caveat: Overview cards can be hidden by the user (CardLayout). If the straight-line insight is removed and the user has hidden the pace card, they lose the only pace message. Keep the even-line fallback inside the surviving card, or show the usual line in the insight band when the card is hidden.
- Insight text keys (ins.pace.*) come from the shared catalog; removing a key must be mirrored on iOS (l10n missing check).

### 5. Closed cycle: AGREE IF
- Must ship the replacement line ("EUR 1,000 less income than expected") in the same change, EN + DE, or the late-salary case disappears.
- Land after #3: HistoryCharts.kt:85 `fixedOut` logic goes away with the switch; doing #5 first means rewriting it twice.
- Stored CycleRecord says under/over already; no stored change. Past History verdicts will change retroactively; acceptable (no users).
- History "kept/short" answers "did I save", Recap answers "did I stay in budget". They differ legitimately; unify the word, keep both numbers visible, as the proposal says.

### 7. Tree: AGREE IF
- Android keeps the baseline in SharedPreferences `jade.treeHealth.v1` (MainActivity.kt:151, 202-205) and clears it in store clear (line 195). Moving to cash needs a new key, that key added to the clear list, the old key removed, and `SavingsTree.change(last, now)` (core) changed on both platforms: 5 identical tests each (11-07 HANDOFF) must be updated together.
- THRESHOLD 0.005 is in health units; cash needs a currency-scaled threshold (FX.threshold) or EUR 1 noise reads as growth.
- Decision check: the 2026-11-07 decision is "health not total" and "grow from last visit". Comparing cash keeps both in spirit (stocks still excluded). It changes the implementation, not the decision; mention to Karan.

### 8. Usual: AGREE IF
- Also redefine the "null under two cycles" guard in History.usual (it counts cycle ids, History.kt:100-101), to "under two cycles with data", as Pace.typicalCurve does (Pace.kt:24-26). Otherwise the History and Pace curves still disagree at the edge.
- It follows the 2026-10-27 native decision (skip empty cycles) that Pace and Insights already obey; this is a bug fix more than a simplification.

### 9. Thin: AGREE
- Trivial. Accessibility: the tint is colour-only on the hero; the words already come from the insight band, so keep the insight text tied to the same threshold or TalkBack users get the opposite message to sighted users at EUR 8 to 9.

### 10. Onboarding: AGREE IF
- Also change `/ 30` to the real cycle days (X20, Onboarding.kt:70); otherwise "about EUR 73 a day" meets a first-look 70.97. The brief calls it A (no number changes), but on Android it moves the preview by about 3 percent.
- Stories were slowed on 2026-11-22 (D-founder-7, StoryPace): add the "This first cycle is 9 days" as a line on the existing beat, not a new beat.

## Parity gaps to close first
| feature | Android | iOS | fix owner |
|---|---|---|---|
| Hero per day vs Plan (X10) | per day ignores upcoming; Plan floors weeks at 1 (MoneyModules.kt:64) | same (Plan.swift:63-64) | Engineering, both, before #1 |
| Pace insight vs card (X4) | Insights.kt:110 and Pace.kt | Insights.swift:135 and Pace.swift:99 | Engineering, both |
| History usual empty cycle (X14) | History.kt:104-110 | History.swift:146-158 | Engineering, both |
| Reminder number (X3) | Nudging.kt:67-70 | NotificationsUI.swift:19-22 | Engineering, both |
| Tree baseline store | SharedPreferences key | TreeHealthStore | Engineering, both, together |
| Ask `set_charts_include_fixed` | Ask.kt:285 | iOS Ask equivalent | Karan deploys ask-finly prompt change (#3 only) |
No gap blocks #2, #4, #6, #8, #9; they are identical in both cores today.

## Play and Android policy
No item adds permissions, data collection, network, or a Data safety change. Item #2 shows less on the lock screen, not more. ML Kit disclosure is untouched. Font scale: #1 and #6 lengthen copy ("Cash EUR 1,000 of EUR 6,900 (three months of income, after investing)"); check at 200 percent and in German before sign-off. I have not seen these screens run.

## Order I would use, and what to drop
1. #2 (smallest, removes a wrong number). 2. #8, #4, #6, #7, #10 (no stored risk, both platforms, copy plus tests). 3. #3, then #5, then #1 (the three that change numbers; Karan decides each; #1 last because it needs the copy decision and the E1 correction). 4. #9 last or fold into #1: low value, one number.
Drop: nothing outright. Defer the "+ planned money in" part of #1 permanently unless Karan reverses the 2026-10-22 decision.

## Recorded decisions touched
- REVERSED if built as written: HANDOFF 2026-10-22 PLAN, "upcoming INCOME is left out of the weekly figure on purpose" (via #1 E1).
- Amended, not reversed: 2026-10-21 "both must port EVERY web feature" (parity rule) if #3 retires the web switch; 2026-11-07 tree "health, not total" (#7 keeps the intent).
- Not touched: Overview Spent row and "In your accounts" card (HANDOFF around line 573), 2026-10-27 skip-empty-cycles, the hero stays the headline.
