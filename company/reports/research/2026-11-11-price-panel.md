# Price panel, n=20 — SYNTHETIC (2026-11-11). A hypothesis, not evidence of demand.

Reproduce: `python3 -I .claude/skills/company/tools/panel.py --dir company/research/panel-price-2026-11 tally` and `python3 -I .claude/skills/company/tools/van_westendorp.py company/research/panel-price-2026-11/answers --price 3.49`.
Inputs: customer.json, pitch.md (Plus €3.49/mo or €34.99/yr, Max €6.99/€59.99, lifetime €89 ex-sync as an unpriced possibility). Haiku personas, seed 11, 20 answers, all valid. Tools print "$"; every figure here is EUR per month.

## Result
- **0 of 20 would buy** at the pitch as written (AT 10, DE 10 across five segments). Reasons: trust 10, price 6, habit 2, need 2.
- Van Westendorp (monthly, Plus-style): too cheap ≈ €1.01, bargain ≈ €2.01, expensive ≈ €4.00, ceiling ≈ €4.00. Medians: too cheap 0.99, bargain 1.99, getting expensive 4.00, too expensive 5.99. €3.49 sits inside the range but above the bargain point; free-only personas put "too expensive" at €3.00 or below.
- Recurring flips (who would convert): use the payday verdict free **without connecting a bank** and see it right for a full cycle; verifiable company + real reviews; free trial of the bank connection; something the bank app cannot show (can I afford X).

## What the panel suggests (hypotheses)
1. Trust and "my bank app is enough" are the barrier, not the price point. The product pitch's bank-connection ask is the sticking point; free statement import without a bank link is what several personas said they would try.
2. A trial or a verdict-proving free tier matters more than €3.49 vs €2.99.
3. No evidence on lifetime: only one persona mentioned it. Finance's finding stands (lifetime must exclude bank sync).

## Why 0/20 must not be over-read (design flaws, mine)
- Every card is dealt a pre-written objection, and the pitch itself said "no store reviews yet": the panel was built to find objections, so a 0% buy rate is partly an artefact.
- `age` is one global range: P012/P013 are "young starter or student" aged 45/55; P013 flagged it. Income prints with "$"; I told wave 2 it is EUR, wave 1 read it as given. Segment-level conclusions are therefore weak (most cells n≤7, "thin").
- Price answers anchor on the €3.49 in the pitch (P019 says so).
- Personas cannot tell us usage per subscriber (Finance's open question).

## Cheapest real test
Vienna TestFlight cohort (offering §5): 8–10 people, free tier with statement import only, ask at cycle end whether the verdict was right and what they would pay; second arm: ask for a bank connection after cycle 1. Measures the trust gate directly.

Next run (if wanted): per-segment age ranges, a no-objection control arm, a pitch variant "try free, connect a bank later", n≤50.
