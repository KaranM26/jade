# Verifier checklist and id map (D-founder-9, 2026-11-22)

Frozen code: scratchpad/logic/snap/native (shasum manifest present; JadeCore in the harness is byte-identical: `diff -rq` empty).
Android: compiled classes in ~/Library/Caches/jade-android/core/classes/kotlin/main were built 2026-11-22 12:16:40; the newest Android core source in the snapshot is 2026-11-07 20:49 -> the classes match the snapshot (build time vs file mtime). Called from Java (repro/android/A.java).
Everything else on Android is "read, not run".

## Checklist (written before running; each item is pass/fail)
1. For every candidate: exact input, the real output of each side, the command, then a verdict.
2. Each candidate was tried for refutation: upstream guard, can the UI produce the input, recorded decision (HANDOFF.md, doc comments).
3. D1: call-site table, test vectors, the proposed fix run in the harness.
4. D20: snapshot line still `Int(o["freq_days"]?.parseFloat ?? 0)` and a 1e30 input traps (exit by signal).
5. Founder item 1 (consent dead end) and item 2 (Plan per week vs Overview per day, 4+ stores) answered from real code / contract.

Result: 1 PASS, 2 PASS, 3 PASS, 4 PASS (AskActions.swift:183 in snapshot; `R|crash.d20|exit status=5 reason=signal`), 5 PASS (P7 table, bank function read).

## Verdict codes
CR = CONFIRMED (run) · CRd = CONFIRMED (read, not run) · IBC = INTENDED-BUT-CONFUSING · REF = REFUTED · NR = NOT REPRODUCED (not run; or only the explorer's cited lines exist)

## Id map (source ids -> final id), final verdict, proof
Sources: D# = lead's candidates.md; A#/B-C##/C-F#/D-# = explorer findings numbered as in A-findings.md (pass 2), B-findings.md (C01-C14), C-findings.md (F1-F24), D-findings.md (1-15).

| Final | Sources | Verdict | Proof (harness case) |
|---|---|---|---|
| D1 | D1 | CR | D1.parser D1.roundtrip D1.adjust D1.clamps; Android D1.android |
| SHOP | D1 table row ShopUI:188 (new) | CR | crash.shop_freq |
| D2 | D2 | CR | D2 (Android classes) |
| D3 | D3, B-C04 | CR | D3 |
| D4 | D4 | CR | D4 (iOS run; Verdict.kt:44-54 read) |
| D5 | D5, A1, (lead said NaN: it is -inf) | CR | crash.d5, D5.near |
| D6 | D6, D-1 | CR | D6 |
| D7 | D7 | CR | D7 |
| D8 | D8, C-F24 | IBC | D8; HANDOFF.md:5 "Flagged, not changed"; Savings.swift:80 |
| D9 | D9 | IBC | D9; Savings.swift:77-80 "cash safety net", HANDOFF.md:320 |
| D10 | D10, A2, C-F8, D-simplify1 | CR | D10, P7 |
| D11 | D11, D-13 | CR (31/28/29-day cycles only; mid-cycle join REFUTED: both 73.33) | D11 |
| D12 | D12, A4, A12 | CR | D12 |
| D13 | D13, A3, A11 | CR | D13 |
| D14 | D14, B-C06, C-F13 | IBC | D14; Subscriptions.swift:143 "discretionary cycle budget" |
| D15 | D15, D-6 | IBC | read: Nudges.swift:170-174 comment documents ladderSeen; Nudging.kt:35 |
| D16 | D16 | CRd | OnboardingScreen.kt:210,232 `modules = null`; iOS OnboardingFlow has no reset (grep) |
| D17 | D17 | CR | D17 |
| D18 | D18, B-C13, (B-C03 input A) | REF for callers (26/26 Cycle.totals sites pass categoryKeys); mechanism CR via C03/C12 | C03, C13; grep in report |
| D19 | D19, A7, A14 | IBC | D19; History.swift:76-80 doc, HANDOFF.md:800 |
| D20 | D20, B-C14 | CR | crash.d20 |
| A5 | A5 | CR (hero 3 / insight 8 run; tint 9 read VerdictHero.swift:87) | A5 |
| A9 | A6, A9 | CR | A9 |
| A8 | A8 | CR (usual 300 vs 450). The explorer's "Insights silent" half is NOT reproduced: Insights fires too | A8 |
| A10 | A10, D-14 | REF | A10 (message is true for cycle day 1 + month-end pay) |
| A13 | A13 | CR (Android run; iOS Money.num run + concat read) | A13 |
| A15 | A15 | CRd | JadeRootView.swift:815-816 vs OverviewScreen.kt:100,136 |
| A16 | A16 | CR (insights run; band render read OverviewScreen.swift:131) | A16 |
| A17 | A17, D-2 | IBC | A17 (two labelled lines) |
| A18 | A18, C-F20, C-F21, D-10 | CRd (parity gaps, not logic) | grep: no Android caller of settingBalanceAdjustment; no Watchlist.strip twin |
| C01 | B-C01 | IBC | C01; HANDOFF.md:4462 "CRDT on CARD = excluded, never income" |
| C02 | B-C02 | IBC | C02; Classifier.swift:84-87 "Other is the safe answer (it goes to the AI pass)", HANDOFF.md:140-148 |
| C03 | B-C03 | CR | C03 |
| C05 | B-C05 | IBC | Debts.swift:16-19 "Native diverges since 2026-10-27" (header sentence at :8-9 is stale) |
| C07 | B-C07 | CR | C07 |
| C08 | B-C08 | IBC | C08; Credits.swift:88-89 "other when nothing fits; the user can change it" |
| C09 | B-C09 | IBC | C09 (card counts rows to fix, category total nets) |
| C10 | B-C10 | CR for ARS (in no table) and for a live map lacking the code; whether the live API lacks HRK not checked | C10 |
| C11 | B-C11 | IBC | StatementImportSheet.swift:165,218 labels "Already in this import" / "N repeated" |
| C12 | B-C12 | CR | C12 |
| F1 | C-F1 | CR | F1 |
| F2 | C-F2, F5, F18 | CRd (F2: ModulesScreens.kt:264,349 pass no live map). F5, F18 = NR | read |
| F3 | C-F3 | CR | F3 |
| F4 | C-F4 | CRd (iOS side run, Android sentence from strings.xml:271 + ModulesScreens.kt:303) | F16/F4 |
| F6 | C-F6, F9, F10 | CR | F6 |
| F12 | C-F12 | CR | F12 (Android) |
| F14 | C-F14 | IBC | F14; Shop.swift:62 says "share of the discretionary budget" (denominator is all categories) |
| F15 | C-F15 | CRd | PriceTargets.kt:130-132 |
| F16 | C-F16 | CR (value 22000 includes the 10000 start) | F16 |
| D7n | D-7 | CR | D7n |
| D8w | D-8 | IBC | Nudges.swift:127-132; schedule runs on app open (memory: background store wall) |
| D4c | D-4 | CRd | SetupAndEntry.swift:95 vs SetupChecklist.kt:38 |
| D5c | D-5 | CRd | ConsentBanner.swift:44 vs OverviewScreen.kt:231 (see discrepancies.md X-consent) |
| D9t | D-9 | CRd | Modules.swift:88-105 vs MainActivity.kt:386-389 |
| D12t | D-12 | IBC | TreatModel.kt:21 records the decision (explorer's quote; not re-read) |
| NR group | D-3 search vocab, C-F5, F7, F11, F17, F18, F19, F22, F23, D-10 voice, D-11 concierge | NR | not examined beyond the explorers' cited lines |

## Counts (final ids: 66)
CR 29 · CRd 9 · IBC 15 · REF 2 (D18 callers, A10) · NR 11. Distinct confirmed: 38 (29 run + 9 read).
