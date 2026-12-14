# Price panel v2, n=24 — SYNTHETIC (2026-11-18). A hypothesis, not evidence of demand.

Reproduce: `python3 -I .claude/skills/company/tools/panel.py --dir company/research/panel-price-v2-2026-11 tally` and `python3 -I .claude/skills/company/tools/van_westendorp.py company/research/panel-price-v2-2026-11/answers --price 3.49`. Inputs: customer.json, pitch.md in that folder. Tools print "$"; all figures EUR/month for Plus.

## What changed from v1 (2026-11-11, n=20)
- Pitch = launch tiers only (Free + Plus €3.49/mo or €34.99/yr; no Max, no lifetime; D-gtm-1). Free works fully with no bank connection; bank link is the Plus part. Personas answered two things: would they pay for Plus in month one, and would they install Free.
- No pre-dealt objection (v1 gave every card one). Ages 27–54 and no "student" labels (v1 had a 55-year-old "student"). Income prints "$" but personas were told it is EUR.
- Still in the pitch: "new app from a new company, no store reviews yet" (true, deliberate).

## Result
- **0 of 24 would pay for Plus in month one.** Reasons: trust 12, price 6, habit 5, need 1 (v1: trust 10, price 6, habit 2, need 2).
- Van Westendorp (monthly): too cheap ≈ €1.01, bargain ≈ €2.49, getting expensive ≈ €4.99, ceiling ≈ €4.98 (v1: €1.01 / €2.01 / €4.00 / €4.00). €3.49 sits inside the range and just above the bargain point. Medians: too cheap 0.99, bargain 1.99, expensive 4.99, too expensive 7.00. Free-only personas (≈ 6 of 24) put "too expensive" at €2.50–€3.00 or below.
- Most answers said they would install and try Free (read from the 24 reasons; not hand-counted: I did not tabulate it). The recurring flip is the same as v1: the payday number proven right over 1–3 cycles on their own statements, no bank connection, then reviews and a named, checkable company.

## What the panel suggests
1. Removing the seeded objection did not move the buy rate off 0: the barrier looks real in this synthetic population, and trust (new company, bank link) is its largest share.
2. A free tier that proves the verdict without a bank link is the conversion path these personas describe; the ask to pay comes after proof, not at install.
3. Price range widened upward (ceiling ~€5) once Free was clearly a full tier, so €3.49 is not the obstacle; the missing proof is.
4. No evidence on lifetime or Max (out of pitch).

## Limits (read before quoting)
Haiku personas, one seed (23), single prompt framing; segment cells n≤8; price answers anchor on the €3.49 in the pitch; personas cannot give usage per subscriber (Finance's open question) or real conversion. Free-tier retention is unmeasured: P018 and P023 said they would not keep using Free if it means hand-importing statements monthly.

## Cheapest real test (unchanged)
Vienna TestFlight cohort, free tier + statement import only, 8–10 people; ask after one cycle whether the verdict was right and what they would pay; offer the bank connection after cycle 1 and record who accepts.
