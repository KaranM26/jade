# Board memo: the Monopoly lens (2026-12-13)

**Score 4/10 | Vote: FUND IF**

Lens: Monopoly (lenses.md). Inputs read: charter, lens, brief, competitors-2026-10.md, price-panel-v2, gtm launch-plan. No conflict between the charter and the brief. All figures are the brief's or the cited reports'. Panel results are hypotheses.

**Numbers flagged on sight**
- The brief §2 quotes the offering's "Finanzguru Plus ~€2.99/mo". The corrected competitor file and the launch plan say Finanzguru's own FAQ gives €0.99/week (about €4.29/mo), and €2.99 has no official source. Do not quote it.
- Two break-even figures are in circulation: the brief says 367 (298 with Haiku), and the launch plan says about 353 (about 300 with the Small Business Program, Finance 11-12). They come from different model dates. Finance should retire one of them.

## The seven questions
1. **Engineering: incremental.** Several apps already offer "left until payday": Finanzguru ("left until salary", Plus-only), Revolut Pockets and finanzblick's forecast. The only piece that could be 10x better is narrow: **a correct payday number from your own statements, with no bank link and nothing kept on a server.** Every DACH competitor with a forecast needs a bank link. The 10x claim needs proof, and the proof is the verdict being right on a tester's own statements.
2. **Timing: plausible, not proven.** GoCardless closed to new signups in July 2025, which pushes small players to Enable Banking. MoneyMoney doubled its price to €79.99 in September 2026. Both are in the competitor file. On-device AI is arriving. None of this creates urgency for buyers.
3. **Monopoly: the small market exists.** Proposed beachhead: **salaried iPhone users in Austria, Vienna first, paid on a fixed payday with 14 salaries, banking with Erste/George, Raiffeisen or BAWAG, who want one cross-bank payday number without linking a bank.** The AT storefront is thin. Finanzguru has 4.5★ from 1,690 ratings and declares tracking. Outbank has 4.0★ from 207. George has 4.8★ from 431,335 but covers only its own accounts. Thin also means small. Germany is not the beachhead, because free bank sync is the norm there and Jade's Free tier has none.
4. **People: one founder is the bottleneck.** 19 decisions are waiting on Karan, the oldest from 2026-11-15. Two have dated funding deadlines on 12-30 and 12-31. Ten AI departments produce faster than one person can decide. The decisions are what limits progress.
5. **Distribution: not yet a channel, only a list.** See below.
6. **Durability: none of the four moats exists today.**
   - *Proprietary technology:* none yet. AT statement parsers and Sonderzahlung handling are a candidate, but the gap is unverified.
   - *Network effects:* weak. The k-anonymous merchant dictionary is the only one.
   - *Scale:* negative. A €6,000/yr fixed cost lands before any revenue.
   - *Brand:* possible. The only durable edge is **counter-positioning**. Finanzguru earns broker commissions and declares tracking, so it cannot credibly claim "Data Not Collected" without breaking its own model. Outbank could make that claim, but it has no forecast and no AI.
7. **Secret: not yet stated.** The candidate secret is that in AT the barrier is trust in the bank link, not price. The panel points this way (trust 12 of 24 reasons, €3.49 inside its €1.01–€4.98 range), but it is only a hypothesis. Today's friends trial is the first real test.

**What stops a copycat in month six?** Today, nothing.
- Finanzguru already ships the payday number.
- George could add a forecast for its 431k-rating base.
- What they cannot copy quickly is a business with no commissions and no tracking, proven by an App Privacy label and a published data-flow page.
- Jade can also be first to own "no bank link needed" in Austrian German, with real AT reviews behind it.

Both of these are a brand moat earned by being first, and only if they are proven first.

## Distribution: how the first 100 arrive, and the cost
- **1–10:** the Vienna TestFlight cohort, people Karan picks himself. Cash cost €0; Apple 2.2 forbids paying testers. The cost is Karan's interview time, which is unmeasured.
- **11–100:** the review prompt after a good recap, one hand-written post each in r/wien and r/Austria (follow each sub's rules), an AT privacy-press pitch (futurezone/derStandard, not yet researched), and an Arbeiterkammer Kontowechsel explainer. Cash cost €0 each. Every reach figure is modelled, stale or a guess. Conversion is unknown.
- **What each one really costs:** if these 100 are Free import-only users, the marginal cost is about €0 beyond the Apple fee Karan has already paid. If they are Plus with bank sync, the €533/mo fixed cost against a €1.45/mo contribution means 100 subscribers lose about **€388/month** (533 − 145). A subscriber who uses every cap costs −€5.31/mo on top of that. Before you have 100 who would pay, bank sync is a cost, not a channel.
- **No tracking** means interviews and a self-filled checklist. That is enough for 100 users. It is not enough to optimise a funnel, so accept that.

## What is strong
- The counter-positioning against Finanzguru is real and structural: it rests on its business model, not on features.
- Austria is a thin, specific market for standalone finance apps, with a concrete payday quirk: 14 salaries.
- The no-bank-link proof path is both the trust fix the panel suggests and the cheapest thing to test.
- The company is honest with itself: wrong numbers get flagged and synthetic results are labelled as such.

## The top 3 things that would kill it
1. **No legal right to distribute.** No entity exists. The launch plan (citing Apple guidelines, checked 2026-11-13) says Apple 3.2.1(viii) and 5.1.1(ix) want regulated-field finance apps submitted by a legal entity that holds the needed licensing. If a lawyer reads that as fatal, there is no AT store launch at all. Every funding route also waits on the entity country.
2. **No wedge vs Finanzguru and George.** If testers find the verdict merely as good as Finanzguru's and still need a bank link to trust it, Jade is a me-too in a market where the leader has 128k DE ratings and AT bank support.
3. **Breadth and a fixed cost before demand.** Signing Enable Banking puts a €6,000/yr floor in place before anyone has said they will pay (0/44 in two synthetic panels). The logic review found 317 rules with 38 discrepancies. Spread that thin, Jade cannot be dominant at anything.

## Questions for the founder
1. In one sentence, what do you believe about Austrian payday money that Finanzguru and George get wrong?
2. Will you launch Plus without bank sync, selling it as the verdict plus AI, until the cohort shows people want the bank link?
3. What would make you stop: what result from the friends trial or the cohort means "no wedge"?
4. Which three of the 19 waiting decisions will you close this week?

## Conditions (checklist; each item has an owner)
- [ ] **Entity country decided and written to decisions.md before 2026-12-30**, with the lawyer asked whether 3.2.1(viii)/5.1.1(ix) can be met. Owners: Founder (decision record) and Legal (lawyer question draft).
- [ ] **Beachhead written down:** one-line target customer (AT, Vienna-first, salaried, iPhone, no bank link), placed in the offering and the store listings. Owner: GTM.
- [ ] **Cohort go/no-go thresholds pre-registered before the cohort starts (D-gtm-4).** At minimum: share of testers who say the verdict was right after one cycle, and share who would pay without a bank link. Owners: Research drafts, Karan sets.
- [ ] **No Enable Banking signature until the cohort readout clears the thresholds.** Finance models Plus without sync at €34.99/yr. Owner: Finance.
- [ ] **Proof of the moat in the product:** App Privacy label target "Data Not Collected" (or as close as possible) and a published data-flow page, both cleared by Legal before any public listing. Owners: Security, then Legal.
- [ ] **One claim of 10x tested:** cohort result on "verdict right from statements alone", reported against Finanzguru's Plus forecast on the same tester where possible. Owner: Research.
- [ ] **Decision queue under 10** by the next board meeting. Owner: Founder.
- [ ] **Wrong figures corrected:** the Finanzguru price in the offering (l.55), and one break-even figure. Owners: GTM, Finance.
