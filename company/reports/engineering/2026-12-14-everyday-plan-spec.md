# Spec: pace, insights, nudges, Plan, Recap, History and Treat under the money model (D-founder-24)

_Engineering, 2026-12-14. Read against Founder's build (`~/Library/Caches/jade-ios-src`). **Karan decides the rule**; this is the spec and the recommendation. No code changed._

## Oracle re-run first
`run-v2.sh ~/Library/Caches/jade-ios-src` gives **all 10 V lines PASS, identical to `expected-output-v2.txt`**:
- left over = 3977.56 (5630.00 in − 1652.44 out);
- the card bill counts;
- savings moves are excluded;
- re-import adds nothing;
- identical rows in one file both import.

## The rule (recommended)
One number replaces `viewBudget` everywhere it is still read:

```
everydayPlan = (income − plannedBills − savingsGoal) × share + extra
everydaySpent = Ledger.everyday            (never Ledger.out, never Cycle.totals.spent)
plannedBills  = the setup's fixed costs, when the user gave any
              else last closed cycle's Ledger.bills (what bills actually were)
              else 0
```
- **Why it can't double count:** bills sit only on the plan side, and only everyday spending is compared with it. Rent day moves `bills`, never `everydaySpent`, so pace stays put. That was the failure Founder hit when trying `viewBudget = income − savings`.
- **With fixed costs set, `everydayPlan` equals today's `ccBudget`.** So most call sites only swap the spent side: `t.spent` becomes `Ledger.everyday`.
- **The fallback for people who skipped fixed costs is the only new arithmetic.** Without it, a user with no fixed costs would be compared with nearly all their income. **Karan decides:** last cycle's actual bills (recommended), or 0.
- `fixAdj` (AskActions.swift:727, Insights.swift:138, :247) goes: it existed only for the old switch.

## Per site
| Site | Today | Change |
|---|---|---|
| Nudges over budget, `Nudges.swift:137-139`, fed by `NotificationsUI.swift:21-22` | `viewBudget − spent` | Input becomes `everydayPlan` and `everydaySpent`. The nudge says "everyday spending is ahead of plan", not "over budget". |
| Pace (Ask), `AskActions.swift:727-728` | `(spent − fixAdj) − (viewBudget − fixAdj) × passed/total` | `everydaySpent − everydayPlan × passed/total` |
| Insights remaining and pace, `Insights.swift:101, 138-139` | `viewBudget − spent` | `everydayPlan − everydaySpent` for pace. For any "remaining" shown to the user, use `Ledger.leftOver`, so it matches the hero. |
| Treat surplus, `Insights.swift:247-250` | same, with `fixAdj` | `everydayPlan × passed/total − everydaySpent`. The guard projects everyday only. |
| Plan.calc, `Plan.swift:47, 66` | `base = viewBudget − spent` | `base = Ledger.leftOver` (the hero's number). Then `safe = base − planned out not yet posted − savingsGoal`. **Don't subtract `stillToCome` as well:** a planned item and a still-to-come bill can be the same rent. Count a merchant once, and prefer the planned item. |
| Recap verdict, `Recap.swift:46-48` | spent vs `viewBudget` | Verdict = `leftOver ≥ 0` (kept or short). Second line = everyday vs `everydayPlan`. |
| History per cycle, `History.swift:33-35` | `budget: viewBudget` | Same as Recap (D-engineering-8 already asked for one verdict). |
| Widget, `WidgetPublisher.swift:14` | `budget: viewBudget` | Publish `leftOver` and drop `budget`, or publish `everydayPlan` labelled "plan". |
| Onboarding preview, `OnboardingFlow.swift:262-263` | `viewBudget / days` | Keep it, labelled as the plan ("about €X a day for everyday"). It is `ccBudget` and is right as a plan. |
| Extra-pay preview, `OverviewScreen.swift:492` | `viewBudget − extra + amount − spent` | `everydayPlan` with the extra, minus `everydaySpent` |
| Shop weekly, `Shop.swift:73`; subscriptions share, `Subscriptions.swift:145` | `ccBudget` | No change: these are plan figures and already right. |
| `Budget.viewBudget` / `chartsIncludeFixed` | | Delete both once the above are moved. Keep the profile field readable for old stores. |

## Vector regeneration (Founder's item 2)
- **What exists:** 18 test comments marked `D-founder-24` across 15 test files (Hero, History, HistoryCharts, Insights, Recap, Plan, AskContext, CardBill, Classifier, ClassifierAudit, LocalMerchants, AIKeepsHandEdits, PackageA, AskActions, NativeDivergence). These are the web-vector checks now declared as divergences.
- **Rule:** the new expected values must not come from the Swift code under test (that would be circular). Use the method that found two live bugs before (memory: port against generated vectors).
  1. **Reference:** a ~150-line Python `ledger_ref.py` that implements only §1.5:
     - in / bills / everyday / moved;
     - the category groups with user overrides;
     - left over, `everydayPlan` and the fallback;
     - the card-bill rule (M4).
     The oracle's independent CSV ledger is the seed for it.
  2. **Inputs:** keep each web vector's input JSON as it is. Only its expected block is regenerated.
  3. **Output:** `native/ios/JadeApp/Tests/JadeCoreTests/Vectors/ledger-v1.json`, one case per old divergence, each carrying `"source": "ledger_ref.py@<sha256>"`. Swift tests load it and replace the commented `#expect`s.
  4. **Android:** ports against the same JSON (`android/core/src/test/resources/`), so parity is proven by the same file.
- **Size: M**, about one day. The reference is the work; swapping the tests is mechanical.
- **Order:** do it after Karan picks the fallback rule, because Recap, Plan and pace vectors depend on it.

## Android (Founder's item 4)
Nothing has started. The port follows the iOS order and uses the shared vectors. Per the D-founder-21 brief it is parity debt for this pass: the pilot is iPhone-only.
