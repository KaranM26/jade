# Board meeting 2 · preparation (written 2026-12-21, chair)

Meeting: **2027-01-01 14:00**. This file is the chair's working checklist, not the brief. On the day the chair
writes `brief.md` (facts only) from every state file and December's reports, then dispatches three members.
Each line below is scored against evidence. "?" = still to collect by 31 Dec.

## Meeting 1 conditions, scored so far (source: reports/board/2026-12/summary.md §"Merged conditions")

| # | Condition | Status 12-21 | Evidence |
|---|---|---|---|
| 1 | A+B committed; signed-out walk on Karan's iPhone; build from a commit | ? | founder.md, D-board-1 row (Founder: yes to this part) |
| 2 | No dead ends in friends build | **Superseded in scope**: D-founder-15 gives friends the full app (sign-in, Max comp, AI paid by Karan) | decisions.md D-founder-15 |
| 3 | Accurate signed-out privacy text | Legal reviews exist; check fit with the full-app pilot | reports/legal/2026-12-14-friends-pilot-notice-en.md, -friends-pilot-review.md |
| 4 | Each friend's export checked by hand | ? (Founder: deferred to the Vienna cohort) | founder.md, D-board-1 row |
| 5 | Feedback script + D-gtm-4 thresholds before invite | ? | — |
| 6 | Entity decided | **Moot**: no company for now | decisions.md D-founder-14 |
| 7 | No Enable Banking signature (D-board-3) | **Held**: production app in restricted mode, no contract/KYB; Karan still to confirm in the Control Panel | reports/legal/2026-12-20-eb-production-pilot-billing.md; D-founder-17 |
| 8 | Finance re-run at 26% | **Done**: 450 without SBP / 367 with | state/finance.md l.54, l.179 |
| 9 | Open decisions ≤ 8 | **Not met**: 13 open (12-20) | state/founder.md "Waiting on Karan" |
| 10 | Beachhead written (Austria, Vienna, salaried iPhone, 14-salary year) | **Not met**: no "beachhead" in product/offering-2026-10.md or state/gtm.md (GTM paused) | grep 12-21 |
| 11 | Plus paywall draft after a closed cycle | ? | Design state |
| 12 | One sourced AT/DE market-growth figure; cohort result | ? (Research paused) | — |
| 13 | Package D drawn | ? (D-engineering-6..10 + D-research-2 still open; may be overtaken by D-founder-24 money model) | founder.md |

## Wrong numbers from meeting 1

| Item | Status 12-21 |
|---|---|
| Finanzguru €2.99 in offering | Fixed (no "2.99" in product/offering-2026-10.md) |
| Break-even 353 → 450 in finance.md | Fixed (l.54, l.179) |
| 353 in GTM launch plan | Fixed (no "353" in reports/gtm/2026-11-13-launch-plan.md) |
| "€1.45 per subscriber-month" unlabelled | **Still unlabelled** in state/finance.md l.52; should say contribution. Owner: Finance |
| Radar /yr → /month | Fixed (no "/yr" in state/radar.md) |

## New since meeting 1, for the brief
- D-founder-14 (no company), -15 (full-app pilot), -17 (production EB, Karan links each bank), -24/-25 (money model; overnight build).
- Legal 2026-12-21 report: PSD3/PSR and Apple 3.1.1(a): read for the brief.
- Finance January pack: waits on Karan's three monthly bill figures; read it first if it lands.
- Radar 12-21 sweep; Security 12-20 revoke spec.

## Facts from Founder, 2026-12-29 (re-check on the day)
- 12-26 pilot fixes and the shorter setup: built, approved by Design, **not merged** (claude/co-engineering-7d1f90 @ 0f87a6a4). Bears on conditions 1, 2 and 13.
- The live bank function has a privacy gap: fixed, **not deployed** (claude/co-security-d64bd1 @ 033c5705). Until deployed, the brief must call it live and open.
- Burn and runway: **unknown** until Karan sends three figures. State that; do not estimate.
- Open decisions: count "Waiting on Karan" in founder.md on the day (the 13 above is from 12-20).
- Order: hold the meeting after Finance's pack lands.

## Tally (corrected 2026-12-29)
13 conditions: 2 met (7, 8), 2 overtaken (2, 6), 2 not met (9, 10), 1 partly evidenced (3), 6 to collect (1, 4, 5, 11, 12, 13).
The 12-21 report said "3 met": it wrongly counted the wrong-numbers table as a condition and left out condition 3.

## On the day
1. Re-check every "?" row against state files and reports dated ≤ 12-31.
2. Write `brief.md` (no opinions), dispatch Offers/Monopoly/Product in one message, write `summary.md`, report to Founder.
