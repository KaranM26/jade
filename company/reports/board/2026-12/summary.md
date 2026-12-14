# Board · meeting 1 · 2026-12-13 · chair's summary

Sources: the brief (`brief.md`) and three memos: `offers.md`, `monopoly.md`, `product.md`, all in this folder.
Synthetic panel findings are treated as hypotheses throughout. Nothing here is legal or tax advice.

## Vote

| Lens | Score | Vote |
|---|---|---|
| Offers | 4/10 | FUND IF |
| Monopoly | 4/10 | FUND IF |
| Product | 5/10 | FUND IF |

**Board result: FUND IF, unanimous, average 4.3/10.** No member passed. No member would fund it as it stands.

## Shared risks (named by two or three members)

1. **Trust, not price, is the barrier.** All three say this. In the panel, 0/24 would pay in month one and 12/24 named trust as the reason (synthetic). €3.49 is not the problem; proof on the user's own statements is. The first number a user sees must be right.
2. **The €6,000/yr bank-sync floor has no source of money.** Offers and Monopoly raise this: do not sign Enable Banking until the money has a source and/or demand is shown. 100 Plus customers would still lose €388/month (533 − 100 × 1.45).
3. **The entity country blocks everything downstream.** Offers and Monopoly raise this: funding (FFG closes 2026-12-30, INVEST must be complete by 2026-12-31), store seller identity, the lawyer, and the Impressum. It is six weeks old and dated deadlines are 17 days out.
4. **Decisions move slower than building.** Monopoly and Product raise this: 19 open decisions, and packages A and B are built but uncommitted and never seen on a phone. The company produces faster than its one decision-maker can absorb.
5. **The build contradicts the offer.** Offers and Product raise this: tier hard-coded to "max" (D-engineering-3), refusal screens, and an old privacy text. A friend cannot experience Free vs Plus as designed.

## Disagreements (kept, not averaged)

- **What Plus sells.** Offers: keep the bank link in Plus, but sell it as "your number keeps itself up to date" and ask for payment only after a closed cycle. Monopoly: model Plus *without* sync and sign nothing until the cohort clears its thresholds. Product: for this trial and v1, cut everything that is not "statement in, right number out". The chair sees one sequence that fits all three: prove the number first with no sync; whether sync becomes the paid step is decided on cohort data, not now.
- **How to shrink the company.** Product: run five departments instead of ten until the trial reports, and pause Radar and the GTM press work. The others do not raise it. This is an org change, and it is Karan's call.
- **The moat claim.** Monopoly treats an App Store "Data Not Collected" label as the defensible proof against Finanzguru. **Chair's caution:** signed-in use creates server rows (account, entitlements, bank sessions: Legal 11-12) and AI calls, so the label must state exactly what is collected. "As close as possible, stated exactly" is the bar, never "Data Not Collected" as a slogan. Legal decides the wording.

## Merged conditions (checklist, one owner each)

**Before the first friend is invited (Product + Offers):**
- [ ] Founder: A + B committed; Karan walks a fresh signed-out install on his own iPhone; the TestFlight build comes from a commit.
- [ ] Engineering: no reachable refusal, paywall, sign-in, Max, bank-sync or Treat screen in the friends build. Check: tap every tab on a fresh install and find zero dead ends. Use the D-engineering-3 slice or a TestFlight-only flag.
- [ ] Legal: an accurate short privacy text for signed-out use, or a written note that the current text is not wrong for it.
- [ ] Engineering: each friend's bank CSV/XLSX export imports, and the payday number is checked by hand against the statement.
- [ ] Research + GTM: a one-page feedback script, plus go/no-go thresholds (D-gtm-4) set by Karan **before** the invite. At minimum: "verdict right after cycle 1", "would pay €X", "accepts a bank link after cycle 1".

**Before 2026-12-30:**
- [ ] Founder/Karan: entity country decided and recorded in decisions.md; Legal's lawyer package (D-legal-7) asks about Apple 3.2.1(viii)/5.1.1(ix).
- [ ] Finance: do not sign Enable Banking until the €6,000/yr has a named source **and** the cohort clears its thresholds. Model Plus with and without sync.

**Before the next board (2027-01-01 14:00, or as rescheduled):**
- [ ] Finance: re-run unit economics at Apple's 26% (no Small Business Program application exists yet). Chair's arithmetic from `numbers-plus-yearly.json`: €2.43 − €0.632 − €0.612 = **€1.19 contribution, break-even ≈ 450**, not 367. Check the 1,000-account cap: 1,000 / 367 = 2.7 accounts per subscriber against a 3-bank Plus cap.
- [ ] Founder: open decisions ≤ 8. Package C (D-engineering-6…10) decided in one sitting.
- [ ] GTM: write the beachhead down. Austria first, Vienna, salaried iPhone users with no bank link, 14-salary year. Put it in the offering and the listings.
- [ ] Design (Legal reviews): draft the Plus paywall shown only after a closed cycle, led by the user's own accuracy figure; no return or advice claims.
- [ ] Research: one sourced AT/DE market-growth figure, with URL and date; cohort result on "right from statements alone".
- [ ] Design: package D (onboarding ≈ 8 steps, calmer Overview) drawn for the build after the friends build.

## Wrong numbers to correct (flagged; owners fix in their own files)

| Where | Says | Should say | Source | Owner |
|---|---|---|---|---|
| `product/offering-2026-10.md` l.55 | Finanzguru Plus ~€2.99/mo | €0.99/week ≈ €4.29/mo (vendor FAQ; €2.99 never found) | reports/research/2026-11-04-founder-store-check.md l.34, 45 | GTM |
| `state/finance.md` (Store commission line) | "Without SBP, break-even is ~353" | ≈ 450 at today's Sonnet costs (the 353 predates the 11-19 correction) | numbers-plus-yearly.json; reports/finance/2026-11-12-weekly.md l.26 | Finance |
| `reports/gtm/2026-11-13-launch-plan.md` | break-even ~353 | 367 (SBP) / ≈ 450 (no SBP) | as above | GTM |
| `state/finance.md` | "€1.45 per subscriber-month", without saying what it is | **contribution** €1.45 (`state/gtm.md` reads it as a cost) | unit-economics-plus.md l.14 | Finance |
| `state/radar.md` watch item 6 | €0.50/account/**yr** | /**month** (D-finance-4) | charter.md | Radar |

## The strongest version of the company the board can see

A Vienna-first app for salaried iPhone users that does one thing: you import your own bank export, and Jade gives you a payday number that turns out right over the next cycle. Nothing leaves the phone, and no bank link is needed. Payment is asked for only after that proof, and the privacy label and data-flow page state exactly what the paid tier sends. Bank sync becomes the paid convenience once a cohort shows people will pay for it, and not before the €6,000/yr is funded. It runs on a smaller company that decides as fast as it builds.

## Decisions for Karan (from this meeting)

- **D-board-1:** Make the five "before the first invite" conditions the gate for the friends trial? Recommendation: **yes.** It can still start today if the build has no dead ends; the rest is under an hour of Karan's time plus one commit.
- **D-board-2:** Decide the entity country this week, with the lawyer (D-gtm-3 + D-legal-7)? Recommendation: **yes.** The grant deadlines are 2026-12-30/31.
- **D-board-3:** No Enable Banking signature until the funding source is named and the cohort clears its thresholds? Recommendation: **yes.**
- **D-board-4:** Pause Radar and the GTM press work until the friends trial reports (Product lens; the other members are silent)? Recommendation: **Karan's call.** The chair leans yes for Radar's Monday sweep and no for GTM's cohort work, which the trial needs.
