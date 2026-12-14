## 3. Top 10 simplifications
Ranked by how much confusion each removes. Effort: S under a day, M 1-3 days, both platforms together. Bugs are fixed as bugs (section 2) and are not repeated here, except where the simpler rule is the fix.

| Rank | Simplification | Group | Effort | Risk |
|---|---|---|---|---|
| 1 | One "safe to spend" figure | B numbers change | M | high: it is the headline |
| 2 | Reminders never quote a number worked out days earlier | A | S | low |
| 3 | Retire "include fixed costs in totals" | B | M | medium: an Ask action and stored setting |
| 4 | One pace message at a time | A | S | low |
| 5 | One verdict for a closed cycle | B | S | medium: past cycles change verdict |
| 6 | Savings: two totals with honest names | A | S | low |
| 7 | The tree reacts only when cash moved | A | S | low: new stored baseline |
| 8 | One meaning of "usual" | B | S | low |
| 9 | One "running thin" threshold | B | S | low |
| 10 | Onboarding: name the full-cycle figure | A | S | low |

### A. No number changes

**2. Reminders.** Before: a reminder scheduled today says next cycle has "about €1,500". After: "A new cycle started. See what's safe to spend", and the number is computed when the app opens. Example: income 1,200 spendable plus 300 extra this cycle: the false €1,500 disappears, the €1,200 on Overview is untouched; a mid-cycle joiner stops being told €360. Same for the weekly reminder. Removes X3. Tests: nudge vectors and both Nudges suites.

**4. Pace.** Before: "€67 more than the even-pace line" and "€100 less than usual" on one screen. After: compare with your usual once there is history, with the even line until then; never both. Example: that user sees only "€100 less than usual"; spent, left and per day are untouched. Removes X4. Tests: insights vectors.

**6. Savings words.** Before: "NET POSITION €5,000" over a bar reading €1,000 of €6,900, "3-month safety net". After: "Savings and investments €5,000", then "Cash €1,000 of €6,900 (three months of income, after investing)". Say "Debts are not subtracted". Tier lines stop claiming a "safety net banked". No amount moves. I do NOT recommend changing the target now: three months of actual spending needs history and a fallback, so it is a second rule to explain. It equals today's target for someone who spends exactly their budget. For someone with income 3,000, goal 300, fixed 1,500 and 700 of other spend it would move 8,100 to 6,600, and €3,300 cash from 41% to 50%. Tests: savings copy only.

**7. Tree.** Before: a raise from €2,300 to €3,300 with €3,000 in cash says "shrank". After: grew or shrank compares cash with the last visit; a target edit or a first balance refresh says nothing. It needs a new stored key, so upgrading users see no false message, and a currency-scaled threshold. The bar still goes 50% to 33%. Removes X17. Tests: both SavingsTree suites.

**10. Onboarding.** Before: "Your cycle budget €1,000", then a first look of €300 with no reason. After: "In a full cycle €1,000", then "This first cycle is 9 days, so €300". Android has no such first-look line: there the income step's "about €X per day" is labelled the same way and the /30 becomes an explicit "in a 30-day cycle". No amount moves. Tests: onboarding strings.

### B. Numbers change: Karan decides each

**1. Safe to spend.** Before: Overview per day ignores planned bills; Plan subtracts them and divides by weeks. After: one rule everywhere (Overview, Plan, Insights, weekly reminder, Ask): (left − planned bills still due) ÷ days left, as Plan does today; planned money in stays out, as Karan decided on 2026-10-22; a week is that × 7, and under seven days it reads "until payday". Who moves: anyone with planned items. €600 left, 20 days, €100 bill: "€600 left, €30 a day" becomes "€500 safe, €25 a day (€100 held for bills)"; Plan stays €175 a week. With five days and €100 left and no plan, the day stays €20 and Plan's "/week" becomes "€100 until payday". Users with no planned items keep their daily figure. Removes X10. Tests: hero, plan, insights, nudge and context vectors. Reuse Plan's existing settled-bill match so a posted bill is not subtracted twice. The Siri/shortcut line, Android widget and extra-pay card move in the same change.

**3. Fixed-cost switch.** Before: a setting gives two meanings of budget and spent, and Subscriptions always uses one of them. After: budget and spent are always day-to-day money; fixed costs are their own line. Who moves: only people with the switch on. Income 3,000, fixed 1,500, goal 300, €400 spent: "€1,900 of €2,700" becomes "€400 of €1,200", and left stays €800. In a 9-day first cycle with nothing spent, left goes from −€690 to €360. That cycle's History total drops by the €1,500 of fixed costs. Keep the stored field readable; the Ask action and its prompt entry go (Security review, Karan redeploys), and PARITY needs an amendment, because this removes a ported web feature. The iOS PO would defer it and fix only X6; the Android PO wants it before #5 and #1. I recommend it before #1, so the new figure has one base. Removes X6 and the Subscriptions mismatch. Tests: hero, history, recap, insights, context and Ask-action vectors.

**5. Closed cycle.** Before: History "€800 short", Recap "€200 under". After: History uses Recap's test (spent against that cycle's budget). Who moves: cycles where money received differs from profile income. Income 3,000 of which 2,000 arrived, fixed 800, spent 2,000: History becomes "€200 under". Money received stays visible as its own figure. Risk: hides a real cash shortfall if salary never arrived, so show "€1,000 less income than expected" there. Tests: history chart and recap vectors.

**8. Usual.** Before: History counts an empty past cycle as zero; Pace and Insights do not. After: usual = average of past cycles that have data, everywhere. Who moves: anyone with a gap. The "fewer than two cycles" guard must count cycles with data too. Cycles 600, 600, empty: History's usual goes from €400 to €600. Removes X14. Tests: history and pace vectors.

**9. Thin.** Before: €3, €8 and €9 a day each mean "thin" in a different place. After: €8 (currency-scaled) for colour and insight; €3 stays only as the hidden floor under which a daily figure is not worth showing. Who moves: €8 to €9 a day. At €8.50 the hero stops being tinted; no amount moves. Removes X13. Tests: hero and insights vectors.
