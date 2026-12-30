# Typed bills (C): recheck of the ten fixes
28e99d04, iPhone simulator, made-up data, 2026-12-30. Dark throughout; English at normal size, German at the largest size, German Plan at normal size.

## Verdict: APPROVE. C is closed for Design.
| Fix | Result | Shot |
|---|---|---|
| 1 Way back after "Not this cycle" | Overview line and Plan's €0 cell both open the sheet | 05, 07 |
| 2 Dead tap zones | payment list and Plan's cell take a tap in the empty part | 02 |
| 3 "Take a moment" amount | planned "Rent" 900: €285 over = 1.550 − 600 − 120 − 815 − 300. Cancelled, so not compared with Plan after adding | 09 |
| 4 Undo at the largest text, German | own line, whole word | 11 |
| 5 No question about Everyday payments | the cafe is no longer asked as the gym; Other still asked | 01 |
| 6 Take back a Yes or a choice | "Paid: …" with Undo, from Overview and Settings; bill held again, question returns | 03, 04 |
| 7 Cents, amount under the name | yes | 01, 02, 10 |
| 8 Settings line | yes, English on screen; German read in the strings file | 06 |
| 9 VoiceOver label on Plan | includes "Still to come, €X" (accessibility tree, not by ear); the action to open the sheet is still in the code | - |
| 10 Footer, title, alignment | yes | 04, 02, 13 |

New cycle: skip ended, payee remembered. 1.815 − 600 − 46 − 300 = 869, €184 a week (13).

## Two small leftovers, no recheck needed
- Overview's lines (Still to come, Not this cycle, Already paid) react only on the words: tried on "Not this cycle", same code in the other two. Add contentShape(Rectangle()) to all three in LedgerHero.swift.
- Undo at normal size sits tight against the amount, slightly above its baseline, and is only about 18 pt high. Give it space and a 44 pt tap area.

## Outside C, for D-design-3
The "take a moment" sheet does not appear when it matters most: a €600 trip with €435 free to spend was added with no pause, leaving Plan at €0 "nothing free" (08). The limit is a quarter of the budget (€650 here) and looks at nothing else. Suggested: also pause when the item takes Free to spend below zero.

## Not seen
The "short of your savings goal" line; rent settling by itself through Rent & housing; half payment; widget; Siri; VoiceOver by ear.
