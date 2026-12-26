# Fix group 1 and the History fixes: checked on screen

Design · 2026-12-26 · `claude/co-engineering-7d1f90@3389cbf9`, fresh install, iOS Simulator, German (Austria), normal and largest text (AX5). Made-up user with €3.180 pay on the 28th and the made-up statement that ends on 12 Dec.

**History: APPROVED.** The four conditions are met. Two leftovers at the largest text (B1, B2).
**Fix group 1: APPROVE IF A1 to A3 are fixed.** Walk findings 1, 3 and 4 are fixed. Finding 2 is fixed on Overview, but not yet on Plan and History.

## A. Fix before group 1 is done

| # | What happens | Fix | Shot |
|---|---|---|---|
| A1 | **Plan makes an undated promise from old data:** "€3.964 frei verfügbar / Woche, noch 2 Tage", with payments ending 12 Dec. History's month card and "Im Schnitt €55 pro Tag" (which counts the days without data) have no date either. Flow 15 §2: every number is dated. | "Stand 12. Dez." on Plan's card and History's current month. Hide the daily average in this state. | 04, 05, 15 |
| A2 | **Two full stops:** "bis 12. Dez.. Füge neuere hinzu". My wording did not allow for the dot in the date. | DE: „Bis 12. Dez. sind deine Zahlungen da. Füge neuere hinzu, um dein Tempo zu sehen.“ EN stays. | 03 |
| A3 | **German widget notes do not fit the smallest widget (148 pt), even at normal text.** Measured, not seen: about 84 pt of room, 100 to 120 pt of text. | Shorter notes below; cap the note's text size at xxxLarge. | none |

Widget notes (tapping the widget opens the app, so "Open {app}" can go):

| State | EN | DE |
|---|---|---|
| No payments | Add your payments in {app}. | Füge deine Zahlungen in {app} hinzu. |
| Before pay | Your pay isn't in yet. | Dein Gehalt ist noch nicht da. |
| Before pay, dated | No pay in yet as of 12 Dec. | Bis 12. Dez. kein Gehalt eingegangen. |

Measured at 148 pt: 40 to 60 pt at normal size (84 pt of room), up to 78 pt at xxxLarge (about 77 pt, so tight). Larger sizes do not fit, which is why the cap is needed. The measurement assumes 16 pt margins and the app name "Jade".

## B. Should fix, largest text only

| # | What happens | Fix | Shot |
|---|---|---|---|
| B1 | The month picker cuts its dates: "28. O…. Nov." | Dates on their own full line under the picker | 08 |
| B2 | "Compare categories" still shows "2…" and "A…" under the chart | Hide those labels, as on the other chart | 16 |
| B3 | Plan's "wenn dein Gehalt da ist" breaks to one word per line, because it uses the big-number size | A text size, not the number size | 17 |
| B4 | Shop sheet breaks "Ausgegeb / en" | Stack the two figures | 12 |

## C. Small, any time

- "−€1.652" stands right under the big "−€1.652". The line can start at "Bisher ist mehr…". My Flow 15 wording caused this. Shot 06.
- Overview's parts can be €1 off the total: 5.630 − 928 − 725 = 3.977, shown 3.978. Each figure is rounded on its own.

## What passed

| Walk finding | Result |
|---|---|
| 1. Expected pay counted as money | Fixed. €0 in, pay shown as expected, minus in plain ink, Plan waits for pay |
| 2. Statement ends early | Overview fixed: dated, no pace claim, import button. Plan and History: A1 |
| 3. New app warns you | Fixed. No warning with pay typed in and no payments |
| 4. Review sheet cuts the first character | Fixed at normal text |

| History fix | Result |
|---|---|
| 1 German "von", "abgeschlossen" | Passed |
| 2 Total above the ring | Passed |
| 3 Money in and out on their own lines | Passed |
| 4 Arrows 44 pt | Passed (79 × 79 in tap space, about 43 to 44 pt) |
| 5 Payment and shop names | Passed |
| 6 Chart labels and legend | Passed, except Compare (B2) |
| 7 Dates on the picker | Passed at normal text; cut at the largest (B1) |
| 8 Doubled titles | Passed |
| 9 Date styles | Passed on the sheet; the chart labels are left as agreed |

Pay on Friday 27 Nov now starts the month on the 27th when pay is typed in, so the "two salaries in one month" case from my last review did not appear here.

Not checked: the widget on a home screen, Siri and Ask sentences, English for this build, the refund and one-day wording, dark mode, VoiceOver by ear, a real phone.
