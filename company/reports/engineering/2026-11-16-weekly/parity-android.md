# Parity audit: Android column of the web → native map (2026-11-16)

Worktree: `/Users/karanmody/Documents/Finance/finly-cloud/.claude/worktrees/co-engineering-7c0ed6` (HEAD 5043352).
Map: `docs/plans/parity/parity_map.json` (fields `android` and `android_note` added to all 57 rows; iOS fields unchanged, checked by script).
Checklist `docs/plans/PARITY_web_to_native.md`: NOT regenerated (see "Generator" below).
Charter read first; it does not conflict with the brief.

## Counts (Android)

| Status | Rows |
|---|---|
| done | 41 |
| partial | 12 |
| blocked | 2 |
| dropped | 1 |
| todo | 1 |
| **Total** | **57** |

Status words follow the JSON vocabulary, so "todo" (shown as "to do" in the checklist) is used, as in the iOS column.

## Rows not done, with reason

| Row | Android | Reason (Kotlin evidence) |
|---|---|---|
| A3 Portable backup | partial | Portable export and import exist (`BackupUI.kt:118`, `:52`). Readable CSV copy missing: no CSV code in app or core. |
| A4 Demo | partial | Demo, DemoAI and leave exist (`MainActivity.kt:426`). "Play the cycle story" (demoPlayRecap) missing. |
| A9 Entitlements and paywall | blocked | Play Billing not built; `Onboarding.kt:23` PHONE_TIER = max. Waiting on Karan (billing decision and Play account). |
| B4 Statement import | partial | Import, PDF, OCR, redaction exist. Missing: per-row category and kind edit (`AddData.kt:243`, tap only toggles inclusion); several spreadsheets refused (`AddData.kt:189`); no select-all. |
| B6 Manual entry | partial | Add works (`AddData.kt:78`). No delete of an expense or income anywhere. iOS also lacks row delete (only "Delete purchase", `PurchaseSheet.swift:114`), so the iOS "done" is open too. |
| C3 AI categorise | partial | Cloud step, after-import and after-sync triggers exist. On-device model step missing; waits on F2. |
| D5 Cycle rhythm rail | partial | Pace curve drawn (`OverviewScreen.kt:329`). `Pace.rail` computed (`OverviewModel.kt:29`) but never drawn. |
| D6 Insights and treat | partial | suggest-treat path only (`TreatModel.kt`). On-device treat step missing; waits on F2. Not yet run against the live server (PLAN). |
| F1 Ask Jade | partial | Nine actions, undo, chats, changes, demo answers present. Missing: retry last answer (no `retryLastAnswer` in `AskUI.kt` or `Ask.kt`); no starter questions found. |
| F2 On-device AI | blocked | Not built. Gemini Nano or server route needs Karan's decision and privacy sign-off. |
| G1 Plan | partial | Plan page, pause and add present. "Ask Jade to plan my month" (planWithAI) missing. |
| G7 Watchlist | partial | Watch page present. Missing: "By sector" count strip; editing a row's name or note (tap opens the stock sheet). |
| G10 Savings | partial | Net position, tree, accounts, projection present (`ModulesScreens.kt:255`). Missing: per-account balance adjustment, accounts sheet, Refresh now, editing other savings (`:277` read only). |
| H3 Alternate app icons | dropped | No alternate icons; `AndroidManifest.xml:10` launcher icon only. Dropped on both platforms (see iOS flag below). |
| H6 Widgets and Siri | partial | Widget and app shortcuts exist. No voice or Siri equivalent; widget not yet placed on a launcher (PLAN). |
| I1 Icon set and illustrations | todo | Material icons and category colours stand in (`JadeKit.kt:233`, `JadeTheme.kt:81`); web icon set and illustrations not carried over, as on iOS. |

## Where HANDOFF or PLAN said done, and the code disagrees

1. `docs/plans/PLAN_android_port.md:33` lists **A3** as built. `BackupUI.kt:118` is the only export; no readable copy.
2. PLAN :33 lists **B6** as built. `AddData.kt:78-99` adds only; no delete path.
3. PLAN :33 lists **D5** as built. `OverviewModel.kt:29` computes the rail; no composable reads it (`OverviewScreen.kt:155` draws only the pace card).
4. PLAN :33 lists **G1** as built. `ModulesScreens.kt:138-186` has no "plan my month" action.
5. `HANDOFF.md:22` (2026-11-02 night): "Only A9 (Play Billing) and F2 (on-device AI) remain". PLAN :56 says the same. The code has 12 partial rows, 1 todo, and H3 dropped. This is the largest disagreement.
6. HANDOFF :22 and PLAN :56 say **A4** is built. "Play the cycle story" is absent (`MainActivity.kt:426` has Leave only).

Stale in the other direction (code is ahead of the docs, no action needed for the audit): PLAN :53 "not started" for B3, B5, C2, C3, D7, F1, G4, G5, G6, G8 (all have code now, superseded by PLAN :56); PLAN's B2 "receipt rail missing" (`SetupChecklist.kt:44` has it); PLAN's I2 "nav slider not ported" (`JadeKit.kt:206` lens exists); HANDOFF 2026-11-01 Ask entry (line 49) "Chats open from Ask, not a tab" (`MainActivity.kt` MainTabs has a Chats tab) and "demo gives a fixed note" (`MainActivity.kt:173` DemoAI); HANDOFF 2026-11-02 market entry "not ported: G5, G6, G8, holding editor" (all in `PriceAlertsUI.kt`).

## iOS column (not edited, flagged for the PO)

- **H3** iOS is "done" in the map, but commit `5012e5a` (2026-10-28, "Drop the alternate app icons") removed them. PLAN :54 already calls the row stale.
- **B6** iOS is "done" with no row delete (only purchase delete). Same gap as Android.

## Generator

`scratchpad/verify_parity.mjs` exists and runs offline. `--check` passes: 632 functions, each in exactly one of 57 rows. I did NOT run it in write mode: it writes "⬜ to do" in the Android column for every row and the sentence "Android: every row is still to do" (hardcoded), and its "Where it stands" table counts iOS only. Running it would overwrite the checklist with stale Android status and produce no Android count. The md is untouched. To get the Android count, the generator needs a change (read `r.android`, count it in "Where it stands", add a "dropped" icon). Code changes are outside this brief.

## Other notes

- A working-tree change appeared during the audit: `native/android/.../JadeKit.kt` (+4) and `OverviewScreen.kt` (+7/-3). Not mine; I did not touch it. Verdicts on those two files may reflect either state.
- Observed, not assessed: `AndroidManifest.xml:26-27` bank-callback and login-callback `<data>` entries have no scheme attribute. `takeLink` checks the host only.
- Path: the brief names this file under side-session-notes, which the charter confirms for worktree departments. The system note asked for company/; I followed the brief and the charter.
- Not verified on a device: every "done" row is emulator or unit-tested only (HANDOFF). Notes say where a live server call or scheduled firing is not yet recorded.
