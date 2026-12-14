# Setup stress test: 2026-12-14 (D-founder-30)

## UPDATE 14:10: re-run on D-founder-31 (first cycle from the last pay day), main checkout HEAD on android-cloud-features

**2 FAIL of 37 checks, both cause R2. Cause R1 is fixed.** `zsh harness/run.sh` · output in `harness/output.txt`.

- **Case 1 (Karan's phone), before data:** 28.11–27.12, Day 17/30, expected in €2,678.57 (full pay, not cut), left €2,678.57 (1a PASS).
- **Case 1, after the 1 Nov–14 Dec statement:** 27.11–27.12 (pay learned on Friday 27.11), Day 18/31, in €2,678.57 arrived, out €1,128.30, left €1,550.27. No day is lost (1b–1e PASS).
- **Case 6** (a statement that starts before setup): December's pay counts (6a PASS).
- **Case 7** (pay day 28 → 1): 27.11–31.12, nothing lost or doubled (7a/7b PASS).
  - Note: the pay of 27.11 is learned as an early pay for 1 December, so this one cycle is 35 days long ("Day 18/35").
  - It is correct by the early-pay rule, but Design may want the pay-day change to start the new rule at the next pay.
- **NEW case 9:** setup with no data, then a bank sync bringing the pay of 28.11 (and, in a second run, 27.11) plus 5 payments. **PASS:**
  - Money in switches from expected €2,678.57 to the actual €2,678.57 once, never €5,357.14.
  - Out is €1,031.25 and left over is €1,647.32, both matching the rows.
  - A second sync of the same rows adds nothing.
  - The month starts on the day the pay landed.
- **Still FAIL (R2):**
  - 1f: the cycle 28.10–26.11, which the statement only half covers (it starts 1.11, so the pay of 28.10 is missing), closes in Recap as in €0, out €1,199.10, "over".
  - 8f: the same for the first cycle of an older setup.
  - Fix: `closingPastCycles` (`Recap.swift:218`) skips a cycle that starts before the earliest stored row, or closes it with no verdict.
- **Still open, from case 1 before data:** left over shows €2,678.57 with out €0, because the 16 days before setup are unknown. The coverage line I recommended ("Spending before 14 Dec isn't in yet. Import your statement…") is not in D-founder-31. It is for Design and Karan.

The original 13:45 report follows (its R1 findings are now fixed).

---

_Engineering. Run on the main checkout at 22ff616 plus its uncommitted work, synced to `~/Library/Caches/jade-ios-src-engineering` at 13:35. No app code changed._

**Run it:** `zsh harness/run.sh`. It takes about 40 s and drives the real JadeCore:
- `Onboarding.finish`, then `StatementImport.preview/commit` (statement CSV);
- then `OverviewModel`, `History.summary` and `closingPastCycles`.

Full output is in `harness/output.txt`. The expected values come from the agreed rules, not from the app:
- all-flows: "A month runs payday to payday";
- D-founder-24: money in = what arrived, and the setup answers are a plan;
- D-founder-28: the alert.

## Result: 9 FAIL, all from two causes

| # | Cause | Fails | Where |
|---|---|---|---|
| **R1** | **The first cycle starts on setup day, and nothing ever undoes that.** `Onboarding.finish` writes `first_cycle_from = today`. `CycleBounds.offset` then cuts the cycle that holds it to start there, with `share` = days left ÷ cycle length. When a statement later brings in the pay and spending from before setup, the cut stays. Those days belong to **no cycle at all**: not the current one, not History, not Recap. | 1b 1c 1d 1e, 6a, 7a 7b | `Onboarding.swift:109`, `Payday.swift:19`, `Cycle.swift:57-58`; the share reaches money in via `OverviewModel.swift:86` (`share: budget.share`) |
| **R2** | **A cycle whose pay came before the user's data starts is closed as a loss.** `Recap.close` only needs ≥4 rows. The pay is missing, so money in = 0 and the verdict is "over". History shows the same €0 in. | 1f, 8f | `Recap.swift:54`; `closingPastCycles` `Recap.swift:218` |

Everything else passes:
- Overview, History and Recap agree on every closed cycle (case 8).
- Early pay on a Friday starts the cycle; late pay is counted in its cycle.
- The alert stays quiet while pay is expected, including late pay and pay missing from the file.
- Two incomes add up.
- Stored pay days 29, 30 and 31 roll over February with no gaps or overlaps.

## Case 1, number by number (Karan's phone)

Pay day 28, setup on 14 Dec, income €2,678.57. That income is the value that gives €1,250; Karan's own income is not in this report.

**Before any data** (reproduced: 1a PASS): Day 1/14, expected in €1,250.00, "nothing has come in yet".
- **Cycle 14.12–27.12:** the nominal cycle is 28.11–27.12 (`CycleRule.day` 28). `firstFrom` = 14.12 lies inside it, so `Cycle.swift:57` returns `start: 14.12`, `share` = 14/30 = 0.467.
- **Day 1/14:** `CycleDays.of` on 14.12–27.12.
- **€1,250:** no income row is in the cycle, so `Ledger.inIsExpected` = true and money in = `profile.income × share` = 2678.57 × 14/30 = 1250.00 (`MoneyModel.swift:98`, share from `Budget.sharing`).
- **"Nothing has come in yet":** `inIsExpected`.

**After importing a statement for 1 Nov–14 Dec:**
- 28 Nov 2026 is a Saturday, so the pay landed Friday 27 Nov. `Payday.rule` learns that `arrivals`["2026-11"] = 27.11.
- The nominal cycle becomes 27.11–27.12 (31 days). `firstFrom` still cuts it to 14.12, and `share` becomes 14/31.
- The app now shows **expected in €1,209.68**, still "nothing has come in", out €0.00, left €1,209.68.
- The real pay of €2,678.57 on 27.11 and **€1,128.30 of spending (27.11–13.12) are in no cycle.**
- The cycle before (28.10–26.11) is closed in Recap as **in €0, out €1,199.10, "over"**. The file starts 1.11, and the pay of 28.10 is not in it (R2).

**What each alternative would show for case 1:**

| | Before data | After the statement |
|---|---|---|
| **Today (setup-day start)** | 14.12–27.12 · Day 1/14 · expected in 1,250.00 · left 1,250.00 | 14.12–27.12 · Day 1/14 · expected in 1,209.68 · out 0 · left 1,209.68 · **17 days and €2,678.57 in / €1,128.30 out lost** |
| **A: first cycle from the last pay day** (drop `first_cycle_from`) | 28.11–27.12 · Day 17/30 · expected in 2,678.57 · out 0 · left 2,678.57 | 27.11–27.12 · Day 18/31 · **in 2,678.57 (arrived) · out 1,128.30 · left 1,550.27** |
| **B: setup-day start only until data reaches back past it** | as today | as A |

**Engineering's recommendation: A, plus one honest line while nothing reaches back to the cycle start.**
- A follows the agreed "payday to payday" rule, has no share arithmetic, and never loses a day.
- Its one weakness is before any data: out €0 and left €2,678.57 overstate the month, because the 16 days before setup are unknown.
- The fix for that is a line, not a cut. Something like: "Spending before 14 Dec isn't in yet. Import your statement to see this month whole."
- The cost is a small `Ledger` "covered from" flag (earliest stored row date vs cycle start), and wording from Design.
- B gets the same numbers after import but keeps two rules and the share. Its "Day 1/14" still feels wrong to Karan before any data.

**R2 fix, either one:**
- Do not close a cycle that starts before the earliest stored row (a coverage check in `closingPastCycles`).
- Or close it without a verdict ("not enough data for this month").

R2 also covers 8f: the first cycle after a setup on 1 Sep (1.9–27.9, pay 28.08 not in the file) is closed "over". Under A that cycle would be 28.08–27.09 and still miss its pay, so R2 needs its own fix whichever alternative is chosen.

## The other cases

- **2, pay day 29/30/31:**
  - The onboarding and Settings pickers offer **1…28 only**: `OnboardingFlow.swift:368`, `SettingsPagesUI.swift:117`, and the clamp in `SettingsEdit.swift:68`.
  - Someone paid on the 30th picks 28. The 28th and 29th then run in the new month before the pay, which reads as "expected", and the alert stays quiet (2p PASS).
  - The core handles a stored 29/30/31 correctly, February included (2-29, 2-30, 2-31 PASS).
  - **Product question for Design:** offer "last working day" in the picker (`salary_timing` = `month_end` exists, but only Ask can set it).
- **3, early or late pay:** PASS. Early pay is learned. Late pay sits in its cycle, and before it lands the alert is quiet. By design (`Payday.swift` header), the cycle never moves back for late pay.
- **4, income edge cases:** PASS.
  - With income 0, there is no alert.
  - With income set but none in the file, the pay reads as expected and the alert is quiet.
  - Two incomes: money in is what arrived (1,800 before the second pay), and November shows both (3,000).
  - Note: with income 0 the first cycle is 14.12–31.12 "Day 7/18" on 20.12. That is R1 again, with no money effect.
- **5, savings goal above income:** the alert is **on for the whole month** (left 942.50 < goal 2,500), and free to spend shows −1,557.50. That is correct by D-founder-28's rule. Product question: should setup accept a goal larger than income, or should the alert treat an impossible goal differently?
- **6, statement before or after setup:**
  - 6a FAILs (R1): December's pay on 1.12 is in no cycle, and the app expects 2,129.03 = 3,000 × 22/31.
  - A file that ends before this month leaves it empty, quietly (6b PASS). History shows November whole (6c PASS).
- **7, changing the pay day after setup (28 → 1):**
  - FAIL (R1): the month still starts on 14.12, because the setup date lies inside the new 1.12–31.12 cycle too.
  - 27.11–13.12 is lost. With pay day 1, the pay of 27.11 is learned as an early December pay.
  - Recap records never overlap (7c PASS).
- **8, Overview vs History vs Recap:** all three agree on every closed cycle (PASS). Only 8f (R2) fails.

## For Founder

Fix R1 by choosing A or B (Karan's call), and fix R2 with the coverage check. Both are core-only changes; the harness's checks 1b–1f, 6a, 7a–7b and 8f are the acceptance test. Android: one line in ANDROID_PENDING once fixed (its `CycleRule.firstFrom` is the same port).
