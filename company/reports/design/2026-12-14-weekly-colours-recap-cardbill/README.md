# Design · 2026-12-14 · weekly slice: dark colours, recap copy, card-bill fit

Code read (read-only) in the main checkout on 2026-12-14, overnight build, uncommitted. Files: `JadeUI/JadePalette.swift:112-160`, `JadeCore/Corrections.swift:218-258`, `JadeCore/Model.swift:260-266`.

## 1 · Dark-mode category colours

**Method (re-runnable):** compute the WCAG contrast of each dark step against the dark card `surface` 0x353432 (and page `bg` 0x242321), then the CIELAB ΔE76 to the nearest of the 20 built-in categories (`Model.builtIn`).
- My rule: ≥ 3:1 for chart parts.
- The palette's own target: ≥ 11 ΔE from every other category.
- Script: `/private/tmp/claude-501/s/529887446627/scratchpad/` (inline python in the session; the formulas are standard sRGB→lab).

| Key | Dark now | On card | Nearest category (ΔE) | Verdict | Proposed dark | On card | Nearest (ΔE) |
|---|---|---|---|---|---|---|---|
| housing | 8396AE | 4.11 | credit_card **9.4** | too close | **A2B8D8** | 6.15 | travel 13.2 |
| utilities | D8BE4A | 6.74 | cash 20.4 | keep | – | | |
| phone_internet | 95A3DA | 5.05 | subscriptions 15.4 | keep | – | | |
| insurance | D49AC4 | 5.46 | subscriptions 11.7 | keep (at the floor) | – | | |
| debt_repayments | D98A78 | 4.65 | eating_out 13.8 | keep | – | | |
| fun | EB7AA3 | 4.65 | health **10.2**, gifting 11.0 | too close | **F27FB8** | 5.04 | gifting 15.5 |
| credit_card | 9AA6B2 | 5.02 | housing **9.4** | too close | **8E959C** (neutral grey: a card bill is a placeholder, not a kind of spending) | 4.10 | other 17.1 |

- **Contrast:** all seven pass 3:1 on the card and on the page, so contrast is not the problem. Distinctness is: housing, credit card and fun are too close to a neighbour.
- **A real clash, light and dark:**
  - housing = the old `fixed_costs` hue (harmless: the synthetic category is gone).
  - utilities = `gambling` and phone_internet = `gaming`.
  - Anyone whose rows still carry Gambling or Gaming (kept as legacy) sees **the same colour as Utilities / Phone & internet** in the same chart.
  - Fix: give the legacy keys the generic custom-slot colours, not the standard set's.
- Light steps were not re-checked (the build comment says ≥ 4.5:1 and ≥ 11 ΔE).

## 2 · Recap copy: the month as a statement (EN · DE)

These replace "You closed €X under" and every budget word. Same three lines as Overview (Flow 15 §1.3). Reader-paced, pausable (memory: jade-must-feel-easy).

| Card | EN | DE |
|---|---|---|
| 1 · label | YOUR SEPTEMBER · 28 Aug – 27 Sep | DEIN SEPTEMBER · 28. Aug – 27. Sep |
| 1 · big | €220 left over | €220 übrig |
| 1 · line | €2,000 came in. €900 went to bills, €880 to everyday. | €2.000 kamen rein. €900 gingen an Fixkosten, €880 an den Alltag. |
| 1 · negative month | €80 more went out than came in. | Es ging €80 mehr raus als rein. |
| 1 · no money in | Nothing came in this month, and €640 went out. | Diesen Monat kam nichts rein, und €640 gingen raus. |
| 2 · bills | Bills: €900. Rent €800, gym €60, internet €40. | Fixkosten: €900. Miete €800, Fitness €60, Internet €40. |
| 2 · bills changed | Electricity was €18 more than last month. | Strom war €18 mehr als letzten Monat. |
| 3 · everyday | Everyday: €880. Most went on eating out (€500). | Alltag: €880. Am meisten für Essen gehen (€500). |
| 3 · vs last month | €60 less than in August. | €60 weniger als im August. |
| 4 · moved | You also moved €300 to savings. That's still your money. | Außerdem hast du €300 aufs Sparkonto gelegt. Das ist weiterhin dein Geld. |
| 5 · plan (only with a savings goal) | Your plan was to save €300. You saved €300 and had €220 left over on top. | Dein Plan: €300 sparen. Gespart: €300, und €220 sind zusätzlich übrig. |
| 5 · plan missed | Your plan was to save €300. This month €80 went in. | Dein Plan: €300 sparen. Diesen Monat wurden es €80. |
| card note (if a card bill counted) | €612 was a card bill. Import the card statement to see what it was. | €612 waren eine Kreditkartenabrechnung. Importiere die Abrechnung, um zu sehen, wofür. |
| first month | Your first month in Jade, from 3 Sep. | Dein erster Monat mit Jade, ab 3. Sep. |
| last · action | See the month › | Monat ansehen › |

Rules:
- No "under/over", no praise or blame words ("great job", "too much").
- Moved money and the plan are never in the "left over" sum.
- The savings tree grows with **moved to savings**, not with "under budget". This is a Design reading: confirm with Karan.
- Copywriter to check AT wording ("Fixkosten" and "Alltag" are from Flow 15 §1.2).

## 3 · Where Flow 15's card-bill rule doesn't fit `applyingCardBills` (Corrections.swift:233)

What the build does:
- It finds a bill by phrase (`cardBillPhrases`).
- It treats the bill as covered when **one import batch** (rows sharing `created_at`) has positive rows dated in the 2 months before the bill that sum to it within 1%.
- Covered bills become excluded; the rest go to "credit_card" if they were in other or bills.

| # | Gap | What goes wrong | Flow 15 says | Sev |
|---|---|---|---|---|
| C1 | **Totals that differ by more than 1% never match** (fees, interest, FX charges, a statement cycle that isn't the bill's) | Purchases count **and** the bill counts, so a month is overstated by the whole bill. This is the double count M4 exists to stop. | §1.5 row 4: purchases count, the bill becomes moved, and the difference shows with one tap to file it | **B** |
| C2 | **Refunds on the card statement are left out of the sum** (`a > 0`) | A statement with a refund sums above the bill → no match → double count | Net the statement (purchases − refunds) | **B** |
| C3 | **The sum is the whole batch** | Two months' card statements imported together, or a card CSV picked with a bank CSV in one go, never match → double count | Match per statement or per card (last four digits first) | **B** |
| C4 | Detection is by phrase only; no user override to say "this is a card bill" | "MC 4417 Abbuchung" or "Barclaycard" stays an ordinary payment in Other | §4 item 4: money-out menu "Card bill → which card" | E |
| C5 | No card identity: no last-four match, no "which card?" | With two cards, a bill can be matched by the wrong card's statement if totals happen to agree | §1.5 matching: last four digits, then total ±1% within 10 days of closing | E |
| C6 | The window is 2 calendar months before the bill | A statement covering purchases older than that never matches → double count (rare) | Closing-date window | P |
| C7 | A bill the classifier filed elsewhere (say "shopping") never becomes "credit_card" | It hides among everyday spending, with no note | Every detected bill goes to Credit card unless the user changed it | P |
| C8 | **Silent switch:** a bill turning moved changes past months with no message | The user's September number changes overnight, unexplained | §4 item 8: "Your bill of 15 Sep (€612) now counts as moved: these purchases replace it." | E |
| C9 | **No UI at all**: no "Add a card statement" door, no note on the bill row, no review line, no difference to file | Card users can't learn the rule exists | §3 step 4, §1.5 note, §4 items 4 and 8 | E |
| C10 | Default group Everyday (build) vs Bills (my reading) | Waiting on Karan | – | – |

Also seen, not card-related: the build's standard set has **household** and **bills ("Other bills")** but **no Personal care**, which Flow 15 §1.2 lists (Karan's agreed set). Either the set or the flow doc needs to change; that's Karan's call.

**Smallest fix for C1–C3 (for Engineering to size):**
- Match per card statement, not per batch. Use last-four digits when both have them, else net total ±1%.
- When last-four matches but the totals differ, still mark the bill moved and record the difference for the review line.
