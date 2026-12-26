# Flow 16 History: review on screen

Design · 2026-12-26 · `claude/co-engineering-7d1f90@74dc9867`, fresh install in the iOS Simulator, the same made-up statement (87 rows), month starting on the 28th. English, German (Austria), and the largest text size (AX5).

**Verdict: APPROVE IF 1 to 4 are fixed.** At normal text size the screen does what Karan approved, and every number is right. The conditions are one German string, the arrows' tap size, and two things at the largest text.

## Fix before it is done

| # | What happens | Where | Fix | Shot |
|---|---|---|---|---|
| 1 | **English in German:** "Tag 29 of 30". Older than this change, and my build 6 walk missed it. The catalogue already has "%@ of %@". The same line hardcodes ", closed" for past months (read in code, not seen on screen). | `HistoryScreen.swift:188` | Use localised strings for both | de-01 |
| 2 | **Largest text: the ring covers its own total.** "€1.652 ausgegeben" runs under the donut. | Donut centre, near `HistoryChartsUI.swift:253` | At accessibility sizes, put the total above the ring | xl-02 |
| 3 | **Largest text: money out is cut off** in the month rows: "rein €3.180 · raus €…". | `HistoryChartsUI.swift`, month rows | "in" and "out" on their own lines | xl-06 |
| 4 | **By shop's arrows are about 13 × 17 pt**, under the 24 pt minimum of WCAG 2.2. They fit the text size, not the finger. | `MerchantMonthSection` | 44 × 44 pt frame with a content shape | en-05 |

## Should fix, same files

| # | What happens | Fix |
|---|---|---|
| 5 | Largest text: payments and shops break words and lose names ("Lebensmitt / el", "Dauera / uftrag…"). xl-01, xl-04 | Name on its own full line, amount below, as the category rows now do |
| 6 | Largest text: month labels under the charts read "•••" or "2…", the legend breaks ("Einna / hmen"), and the top axis label touches the text or range picker above. xl-05, 07, 08. Your renders were at accessibility3; this is two steps larger. | Hide the month labels when the list below names the months; legend one per line; space above the chart |
| 7 | The month picker says "Current" and never shows its dates; the drawing had "28 Nov – 27 Dec". en-02 | Show the dates for the current month too |
| 8 | Each chart page says its title twice: in the bar and as a grey heading. en-05, 06 | Drop the grey heading |
| 9 | Shop sheet shows raw dates, "2026-11-17". Range labels say "Oct 28", payments say "28 Oct". | One date style, `DayText.short` |

## Belongs to fix group 1

- **Finding 2 (statement ends early) also shows here:** "€203 less than usual on Credit card" and the green "−€203" marks compare 12 days of data with a full month. Hide both in that state. Flow 15 §2 says it for Overview; History is the same rule.
- **Finding 10 (month start) is easy to hit:** pay day set to the 28th, but the pay came on Friday the 27th, so this month shows €0 in and last month €8.811, two salaries. A pay day on a weekend does this to anyone.

## Section 5 checks for History

| Check | Result |
|---|---|
| Donut total equals Money out | Yes. €1.652; the seven slices add up to it |
| By shop adds up to the same month's Money out | Yes, for this month (€1.652) and the last (€2.176) |
| English, German, largest text: nothing cut, no broken numbers | English yes. German: 1. Largest text: 2, 3, 5, 6 |

Also right: order is month, where it went, payments, More charts. 10 newest, then "Show all 15", which opens all 15. The picked month carries into By shop and back. All four ways to add data open the right screen from the empty state. "You kept €9.200 across your last 3" and all four month rows match the file by hand. Axes read €1.000 in German.

Not checked: a month with no payments, only one month of data, a saved old order (your tests cover the order), dark mode, VoiceOver by ear, a real phone.
