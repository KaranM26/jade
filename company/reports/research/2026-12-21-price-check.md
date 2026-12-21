# Price check: Plus €4.99 / Max €8.99 a month (2026-12-21, Research)

Karan is considering these prices; nothing is decided. Outside figures were read on 2026-12-21 (sources in §1 and in the three `2026-12-21-prices-*.md` files next to this one; those were read through a summarising fetch tool, so spot-check before any public use). Panel results are **synthetic = hypothesis**, not demand.

## Verdict

| Price | Verdict | In one line |
|---|---|---|
| Plus €4.99/mo | **Defensible, not proven. At the top of the range.** | Above Outbank and Finanzguru's headline rate; needs a yearly price near €39.99 |
| Max €8.99/mo | **Not justified today** | The extra features are not licensed, not at launch (D-gtm-1), and nobody in the panel wanted them |

**Recommendation:** Plus at **€4.99/mo or €39.99/yr** as the working price, set for real only after the pilot. **Do not set or publish a Max price** until market data is licensed and Max has something a free portfolio app does not.

## 1. Competitors (DE; AT prices not separately published or not read)

| App | Monthly | Yearly | What paid adds | Free has bank sync? | Source |
|---|---|---|---|---|---|
| Finanzguru Plus | **€0.99/week** (≈ €4.29/mo). €2.99/mo only in secondary sources | not on official page (€29.99–35.99 in secondary sources; in-app list shows both, unlabelled) | analyses, budgets, free-to-spend, forecast | **yes** | https://finanzguru.de |
| Outbank | €3.99 | €39.99 | multibanking, payments, analysis, sync (14-day trial) | no free tier seen | https://outbankapp.com/preise/ |
| finanzblick | free | free | n/a | **yes** | https://www.buhl.de/finanzblick |
| MoneyMoney (Mac) | — | **€79.99** / €99.99 | bank retrieval, updates | no free tier | https://moneymoney.app/preise/ |
| YNAB | $14.99 | $109 | method, sync, 6 people | no free tier | https://www.ynab.com/pricing |
| Copilot (no AT/DE offer) | $9 | $109 | one plan incl. assistant | — | https://copilot.money/pricing |
| Wallet | UNVERIFIED (in-app list €5.99 / €17.99 / €29.99, periods unlabelled) | UNVERIFIED | — | not read | https://apps.apple.com/de/app/id1032467659 |
| George, BAWAG app | free with account | | spending overview | own bank | AT App Store (Mein ELBA: search snippet only) |
| N26 Smart | €4.90 | not shown | a bank account with budgeting extras | own bank | https://n26.com/en-de/pricing |
| **Portfolio (Max's rivals)** | | | | | |
| Parqet Plus / Investor | €11.99 / €29.99 | discounted, figure not shown | 5 / 20 portfolios, full analysis | free tier lists broker autosync | https://www.parqet.com/pricing |
| getquin Premium / Wealth | — | €89.99 / €149.99 (before country taxes) | **AI** analysis, dividends | free has unlimited broker connections | https://getquin.com/pricing |
| Finanzfluss Copilot Plus | — | €69.99 | deeper analysis, unlimited budgets | free has auto-import, 350+ providers | https://www.finanzfluss.de/copilot/preise/ |
| Delta | conflicting figures on its store page | conflicting | real-time, AI uses | — | https://apps.apple.com/de/app/id1288676542 |

Our file: Outbank €3.99 **confirmed**. Finanzguru ≈ €4.29 **confirmed as the weekly headline price** (what a given user is charged is not verified). Fixed in `product/research/competitors-2026-10.md`: MoneyMoney (yearly subscription, not one-off), Copilot price, an old Enable Banking "€0.50/account/year" line. The George, Outbank-rating, Wallet and Lunch Money rows my state file called wrong had already been corrected on 11-04.

## 2. Where €4.99 and €8.99 sit, and what the gap buys

- **€4.99** is €1.00 above Outbank (+25%), €0.70 above Finanzguru's weekly rate, about N26 Smart. Against it: Finanzguru, finanzblick and the banks give bank sync free. For it: Plus is bank sync + 300 AI questions, which no DACH app read here offers, and it costs us money per account.
- **€39.99/yr** (my proposal) = €3.33/mo, exactly Outbank's yearly price. The draft's €34.99 undercuts it. Finance to check the margin.
- **€8.99** is under Parqet Plus monthly, above getquin Premium (€7.50/mo, yearly billing, with AI) and Finanzfluss Plus (€5.83/mo, yearly billing).

What Max adds over Plus **in the code** (`supabase/functions/_shared/entitlements.ts`): 5 banks instead of 3; live quotes and charts; per-stock read (60/mo); Discover (20/mo); Pulse (4/mo); price alerts (need quotes). Chat, imports, receipts limits are **identical**.

**Not justified for +€4:**
1. Live data: D-legal-2 bars Max live prices on free market-data keys; D-legal-6 (today) makes a commercial licence a launch gate.
2. The Jade portfolio is typed by hand. The three free tiers above connect to brokers.
3. D-gtm-1: no Max, Discover or Pulse at launch.
4. Panel: zero Max picks (§3).

**Mismatches to settle before a paywall (not fixed by me):**
- `offering-2026-10.md` puts **Pulse in Plus**; the server gives it to **Max only**.
- The iOS app has tier logic off and no paywall (`Modules.phoneTier` returns "max"), so no price is live anywhere. Changing it now costs nothing.

## 3. Panel (SYNTHETIC, n=24 per run, Haiku, same 24 cards and seed as v2)

| | v2 (11-18) | A | B |
|---|---|---|---|
| Prices shown | Plus 3.49 / 34.99; no Max | Plus 3.49 / 34.99, Max 6.99 / 59.99 | Plus 4.99 / 49.99, Max 8.99 / 79.99 |
| Would pay in month one | 0/24 | **0/24** | **0/24** |
| "Maybe Plus later" | not asked | 13 | 12 |
| Picked Max, now or later | n/a | 0 | 0 |
| Said the shown Plus price is at or past "too expensive" | 3 | 8 | 10 |
| Van Westendorp range (Plus, monthly) | €1.01–4.98 | €1.01–4.49 | €1.01–5.00 |
| "Getting expensive", median | 4.74 | 3.99 | 4.99 |
| Main reasons | trust 12, price 6, habit 5 | trust 10, price 8, habit 6 | trust 10, price 8, habit 5 |

The yearly prices in B and in A's Max were my choice; Karan named monthly only. **No yearly-versus-monthly evidence:** nobody bought, so nobody chose a billing period.

**What it means for €4.99:** it sits on the ceiling of every run (PME 4.49–5.00), so about the upper limit these cards accept, not a comfortable middle. 10 of 24 rejected it outright, against 8 rejecting 3.49.

**Do not read more into it.** (a) The same €3.49 got 3 rejections in v2 and 8 in A, so run-to-run or pitch noise is larger than the A–B gap. (b) Answers follow the price shown ("expensive" moved 3.99 → 4.99 with the pitch). (c) Zero buys at both prices: the panel cannot separate them on conversion. (d) Persona briefs print income in "$" while calling it EUR (same as v2, kept for comparability). (e) Pitch changed from v2 by more than price (Max tier, portfolio and import lines in Plus).

Reproduce: `python3 -I .claude/skills/company/tools/panel.py --dir company/research/panel-price-v3a-2026-12 tally` (and `v3b`), `van_westendorp.py <dir>/answers`.

## 4. Strongest evidence

**Plus €4.99, for:** inside all three panel ranges (just); 12–13 of 24 would consider Plus later; nothing read here sells bank sync plus an acting AI in DACH; bank sync has a real per-account cost.
**Against:** free bank sync at Finanzguru, finanzblick and the banks; Outbank €3.99; trust is the top refusal and a new app cannot price like an established one; 10/24 called it too dear.

**Max €8.99, for:** under Parqet Plus monthly; data licence and AI costs have to be paid by someone.
**Against:** the four points in §2.

## 5. What the pilot can settle

Friends will not give a clean price answer (they are kind, and on TestFlight nobody pays). Ask after at least one full cycle, without naming a price first:

1. "What do you pay each month or year for apps now? Which did you stop paying for, and why?"
2. "If this app stopped working tomorrow, what would you do instead?" Then: "What would have to be true for you to pay for connecting your bank automatically? What would that be worth to you per month, and per year?"

Record the unprompted figure before any follow-up. Also record behaviour: did they ask for bank connection unprompted, and did they still import a statement in cycle 2. A real price test needs strangers and a paywall with two prices (StoreKit), after launch; with no analytics, read it from App Store Connect sales.

## Handed to Finance
Unit economics at 4.99 / 8.99, the €39.99 yearly check, and whether Max covers a commercial data licence.
