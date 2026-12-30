# Typed bills (C) and the two dark mode 5 fixes, checked on screen
595d5fef, simulator iPhone, made-up data, 2026-12-30. English + German; dark for most screens, light for Settings, Overview, the sheet and Plan; largest text in German.

## Verdict
- Dark mode 5: **PASS**, both. White button label, grey headings and footers, green buttons, red delete rows are back; Find & edit bar is solid in dark (01-03). Its two menus are readable; I did not open them.
- C: **APPROVE IF 1-4 are fixed.** Every amount I checked was right.

## Amounts checked (left over − held − savings = free)
| Case | Shown | Shot |
|---|---|---|
| Rent 620 typed, not paid | 1.607 − 620 − 150 = 837 | 04 |
| Not this cycle | 1.607 − 0 − 150 = 1.457 | 07 |
| Gym 35 added in Settings; €620 to "M. Muster" (Other), not answered | 987 − 655 − 150 = 182 | - |
| Payment chosen after a No; gym added by hand | 952 − 0 − 150 = 802 | - |
| Demo, German: rent 780, gym 35 | 1.550 − 815 − 300 = 435, same on Plan | 16 |
| Planned "Rent" 900 beside typed Rent 780: counted once | 1.550 − 120 − 815 − 300 = 315 | 19 |
| Early pay starts a new cycle: bills held in full again | 2.595 − 826 − 300 = 1.469 | 22 |
| The same with a €100 trip, 33 days left | 1.369, €290 a week | 20 |

## Must fix before C is done
1. **No way back after "Not this cycle"** when it was the only bill left: the Overview line and Plan's cell disappear, and Undo with them (07, 08). Gap in Design's rule, now written.
2. **Dead zone in the payment list:** only the words react; a tap between name and amount does nothing (tried twice). Same in Plan's "Still to come" cell. Needs a full-width tap shape.
3. **The "take a moment" sheet ignores held-back bills:** it said €650 would be left, Plan then said €315 (17, 19). `Plan.pause` uses `baseRemaining`.
4. **Undo breaks mid-word** at the largest text in German: "Rückgän/gig" (14).

## Should fix with it
5. Too many questions for small bills: a €38,50 cafe was asked as the €35 gym (12). Rule changed: never ask about payments filed under Everyday, except Other.
6. A wrong Yes, or a wrong choice, can never be taken back and is remembered for later cycles (read in the code, not tried). Rule added.
7. Payment list and question round real payments (€39,50 shows as €40) (10). Show cents.
8. Settings says the app "never subtracts" typed bills; that now misleads. New line in Flow 15.
9. VoiceOver: Plan's card leaves out "Still to come" (read from the accessibility tree, not by ear).
10. Small: sheet footer says "held back" when all are skipped (06); payment list title keeps "…"; with five figures "Frei verfügbar" wraps and drops its amount below the row (20, align the cells at the bottom).

## Older problems, not part of C
- "Take a moment" sheet: "1 day" in English inside German; the day count divides by left over per day but says "everyday spending"; waiting button is black on black in dark (17); text cut off at the largest size (18).
- Settings, Budget: the number keypad has no Done and stays open after Save.

## Not seen
The "short of your savings goal" line; rent settling by itself through Rent & housing; half payment; widget; Siri; VoiceOver by ear.
