# Flow 16 shorter setup + lock-screen widgets: verification checklist (written before checking)
Worktree: .../worktrees/co-security-f72b20, base 89b04158 + uncommitted setup. Spec: flow16.txt (S1-S7). Made-up data only.
Each item is PASS/FAIL/N/A with a command or file:line in REPORT.md.

1. Screens: Step enum == welcome, about, goal, moneyIn, moneyOut, plan, nudges, doors (OnboardingFlow.swift Step). Concierge/story/tree/tab step/"You're all set" absent (grep).
   1a canBack true for about..plan only; false on welcome, nudges, doors.
   1b Door tap calls finish(rail) -> onDone at once, no extra step. JadeRootView: .card -> importingStatement (importer detects card statement itself: verify in importer code).
   1c "I'll add it later" -> finish(nil) -> empty Overview.
2. Save once, on "Looks right" (commit() in next() for .plan only). Onboarding.finish writes income, invest_goal=typed save, income_stability, income_gap, name, country, cycle day, goals, bills. Skipped (nil) writes nothing. Survives backup, restore, Reset; old profiles open.
3. Step 6: no income -> "No plan yet..." and no EUR 0; save > income -> negative sum + warning; save failure keeps step + answers + error.
4. Plan figures change no ledger number (test thePlanChangesNoLedgerNumber meaningful? mutate).
5. S7: irregular -> Ledger.expectedOnDay false -> LedgerHero.expectedLine and EmptyMonthCard show no date; DE key exists.
6. Reminders: Turn on -> permission asked -> doors; Maybe later -> no ask; NudgePrefs.master correct in both; schedule after onDone. Compare with HEAD flow. Lost: first-cycle budget figures, AI consent, DemoEntryButton, backup door.
7. Legal line EN+DE == legal report section 1 exactly; "How this is handled" opens privacy in a sheet. NOTE DE report text: "So gehen wir damit um".
8. Largest text: one field per row, pickers stack, Continue outside ScrollView, door tag wraps.
9. German: every new String(localized:) / Text key has de value in app xcstrings, placeholders match; sum row signs via Money.text of negative.
10. Widgets 89b04158: rectangular dated "As of 12 Dec"/"Stand 12. Dez."; inline "EUR3,978 left · as of 12 Dec"; last day "1 day"/"1 Tag"; strings in widget xcstrings with de.
11. Mutation: revert (a) invest_goal write, (b) stability write, (c) expectedOnDay, (d) everythingElse; each must make a ShorterSetupTests test fail.
12. ANDROID_PENDING rows (setup, widgets) match what was built.
13. Render EN+DE of as many of the 8 steps as possible (PNG).
14. Full suite at end. List spec items not built.
