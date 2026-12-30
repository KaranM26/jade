# Walk script: the parts of 0f87a6a4 nobody has seen (objective 2, week of 2026-12-28)

Status 2026-12-30: ready, waiting for Engineering's "slot is free". No build needed: 0f87a6a4 was built on 12-29 (r8-build.log, BUILD SUCCEEDED). One simulator ("Jade design"), shut down at the end. Findings only, no fixes. Made-up data only.

Launch switches: -JadeNoLogin YES, -AppleLanguages/-AppleLocale, -JadeImportFile <made-up file>, -JadeSeedDemo, -JadeBalanceDemo YES.

## A. Dark mode first (German)
Seen 12-29: welcome, about, goals, money in, doors, importer, review, Face ID, Overview top.
1. Money out with a bill row, plan with figures, reminders
2. Overview, scrolled to the end; + menu
3. Money: History, one chart, Plan, Subscriptions; Find and edit; one payment's detail
4. Chats empty and the AI permission sheet (send nothing)
5. Settings: every section; Budget; Modules; Backup; Lock
6. Savings with the tree, Portfolio (demo data), month story and recap
7. Pickers, menus, delete warnings, keyboard on a text field
8. Largest text on Overview, Money and Settings
On each: text and icons against their background, card edges, light-only pictures, status colours, white flashes.

## B. Setup in English (en-GB, light)
All 7 steps once with answers, once skipped. Cut or German text, "1 Dec" dates, amounts, titles in the bar. Doors at the largest text.

## C. Bank door
"Connect my bank" -> trust page -> "How can the data stay on my phone?" -> Back -> "Import a statement instead" -> back in -> "Not now".
Second pass: Continue -> sign-in form, left empty -> Close. STOP there: the bank list needs a real login and the live server. No sign-in, no bank.
Bank list, waiting, done and failed pages: read in code, marked as not seen. Connected look: demo data only.
Check: Face ID timing after each way out.

## D. Manual door
"I'll enter it myself" -> save one expense and one income; cancel; empty and wrong amounts; comma amounts; another currency; date in the past. Then Overview, History and Face ID timing.

## E. Small widget (light, dark, German, largest text)
Fresh data (fresh.csv): amount a day. Old data (pilot-statement.csv): dated, no amount a day. Before any payment. App Lock on: no numbers.

## Read before the walk (to confirm or drop on screen)
- d05: door icons in dark are a fixed light-mode blue: 2.0:1 against their circle (3:1 needed). Calculated from code.
- d02, d04, d05: input boxes and cards on the tinted setup pages: 1.04-1.13:1, input boxes have no outline.
- d03: empty choice circles about 2.2:1 in dark, 2.0:1 in light.
- d07: with an older import, Overview shows a warning card above the number as well as "Stand 12. Dez."; check whether a third note follows below.
- Code: the month story draws a tiny tree when Jade knows no savings balance; Savings hides the tree in that case.
- Code: trust page says "There is no copy of your transactions anywhere but this phone"; compare with Legal's list before calling it a finding.

## For Karan's iPhone (short list, goes in the report)
1. VoiceOver by ear: setup, Overview, one payment, import review.
2. Lock-screen widgets: rectangular, round, one line; phone locked and unlocked; App Lock on.
