# Price check: Plus €4.99 and Max €8.99 a month · Finance, 2026-12-21

Karan is **considering** these prices. Nothing is decided and no price file was changed.
Reproduce every figure: `python3 -I company/reports/finance/2026-12-21-price-check.py` (section numbers below match its output).
This is a scenario model: payer counts and usage are assumptions, not forecasts.

## Answer

- **€4.99 / €8.99 work far better than today's proposal.** Plus at €4.99 leaves €2.86 per payer a month, against €1.39 at €34.99 a year.
- **Plus alone breaks even at 187 payers** (Apple 15%) or 222 (Apple 26%). €34.99 a year needs 383.
- **Left at 1,000 Plus payers: €2,330 a month at 1 bank account each, €330 at 5.** Before free users, income tax and social insurance.
- **Two things must be fixed first:** free users currently run on the expensive model, and both plans lose money at today's caps.

## 1. Contribution per payer a month (§1)

Price minus VAT, Apple and typical AI cost. Bank accounts and fixed costs come after.

| Price | AT, 15% | AT, 26% | DE, 15% | DE, 26% |
|---|---|---|---|---|
| **Plus €4.99/mo** | **€2.86** | €2.41 | €2.89 | €2.43 |
| Plus €3.49/mo (today's proposal) | €1.80 | €1.48 | €1.82 | €1.50 |
| Plus €34.99/yr (today's proposal) | €1.39 | €1.13 | €1.41 | €1.14 |
| **Max €8.99/mo** | **€4.88** | €4.06 | €4.93 | €4.10 |
| Max €6.99/mo (today's proposal) | €3.46 | €2.82 | €3.51 | €2.86 |
| Max €59.99/yr (today's proposal) | €2.05 | €1.60 | €2.08 | €1.62 |

€34.99 a year was €1.45 in the December pack. It is €1.39 here because this model adds the cycle check, receipts and three research questions, and uses the measured import cost.

## 2. What a payer costs in AI (§0)

| | Typical | At today's caps |
|---|---|---|
| Plus | €0.67 | €10.14 |
| Max | €1.49 | €13.48 |

**Max, typical, by line:** 22 Ask €0.26 · 8 research questions €0.48 · 4 Pulse €0.48 · 4 Discover €0.08 · 2 imports €0.06 · 2 categorise €0.05 · 4 cycle checks €0.05 · 15 stock reads €0.02 · 4 receipts €0.01.
Quotes and charts use no AI; their cost is the market-data licence (§7).
Plus typical is 27 Ask, 3 research, 4 cycle checks, 2 imports, 2 categorise, 4 receipts.

| Input | Status |
|---|---|
| Import €0.028 | **Measured**: 5 real imports in this morning's function logs, all small. Earlier models assumed €0.10. The caps rows keep €0.10 |
| Ask €0.012, research €0.06, categorise €0.026 | Estimates from the November reports, not measured |
| Pulse €0.12, Discover €0.02, stock read €0.001, receipt €0.003 | Estimates from the code's models and prompt sizes. Discover makes no web search, so the €0.08 in the 11-07 script was too high |
| How often people use each feature | Assumed. No usage data exists |
| USD = EUR 1:1 | House rule. At 1.0855 (ECB rate for 10 Dec) AI costs are about 8% lower |

## 3. Break-even payers, year 1 (§2, AT)

Fixed: Enable Banking €500 + Supabase Pro €25 + Apple €8.25. (Supabase is on the **Free** plan today; Pro is assumed at launch.)

| Mix | Contribution (15%) | 15% | 26% |
|---|---|---|---|
| **Plus only** (launch, Max hidden) | €2.86 | **187** | 222 |
| 10% Max | €3.06 | 174 | 208 |
| 25% Max | €3.37 | 159 | 190 |

These hold at 1 or 2 accounts per payer. At 5 accounts and 26%, Plus only needs 1,142 and 10% Max needs 471. The Max mixes exclude the market-data licence.

## 4. Left per month, before Karan's income tax and social insurance (§3)

After VAT, Apple 15%, typical AI, bank and fixed costs. **Free users are not in this table; see §5.**

| Mix | Accounts per payer | 200 | 500 | 1,000 | 2,000 |
|---|---|---|---|---|---|
| **Plus only** | 1 | €39 | €898 | €2,330 | €4,693 |
| | 2 | €39 | €898 | €1,830 | €3,693 |
| | 5 | €39 | €148 | €330 | €1,693 |
| 10% Max | 1 | €80 | €999 | €2,531 | €5,096 |
| | 2 | €80 | €999 | €2,031 | €4,096 |
| | 5 | €80 | €249 | €531 | €2,096 |
| 25% Max | 1 | €140 | €1,150 | €2,834 | €5,702 |
| | 2 | €140 | €1,150 | €2,334 | €4,702 |
| | 5 | €140 | €400 | €834 | €2,702 |

At 26%, Plus only with 1 account: −€52 / €669 / €1,872 / €3,778.

**Later bank price steps, Plus only, 15%, 1 account (§4):**

| Bank minimum | Break-even | 200 | 500 | 1,000 | 2,000 |
|---|---|---|---|---|---|
| Y1 €500 | 187 | €39 | €898 | €2,330 | €4,693 |
| Y2 €750 | 274 | −€211 | €648 | €2,080 | €4,693 |
| Y3 €1,000 | 361 | −€461 | €398 | €1,830 | €4,693 |
| Standard €1,500 | 536 | −€961 | −€102 | €1,330 | €4,193 |

The quote does not say what counts as an "account", or what accounts above the included number cost during the startup years. The model uses €0.50, then the quote's lower bands above 5,000 accounts.

**After tax: ESTIMATE ONLY, for a real adviser (§10).** Plus only, 15%, 1 account, sole trader in Austria:

| | 200 | 500 | 1,000 | 2,000 |
|---|---|---|---|---|
| Before tax | €39 | €898 | €2,330 | €4,693 |
| After, if the app is his only income | −€121 | €644 | €1,630 | €2,927 |
| After, on top of a job already taxed at 40% | −€121 | €425 | €1,116 | €2,217 |

It uses 2026 rates (2027 not confirmed): income tax bands, 26.83% social insurance with a €551.10 monthly minimum base plus €12.95 accident cover, and the 15% basic profit allowance. The −€121 is the minimum social insurance; an exemption for small profits may remove it (found 12-26: €6,613.20 profit a year in 2026 for Neue Selbständige, WKO; whether he falls under it is open).
For the adviser: under the small-business VAT exemption (turnover to €55,000), the 20% VAT on foreign suppliers is not recoverable. That would add about €105 a month to fixed costs.

## 5. Free users: a correction to my own number (§5)

My reports said a free user costs €0.011 a month and that free AI is affordable. **That is wrong for the live code.** I checked the deployed `ask-finly` (v32) today: it answers free users on Sonnet too.

| Free user using every free cap | Cost a month | Plus contribution left at 5% conversion | At 2% |
|---|---|---|---|
| As deployed (Sonnet) | €0.131 | €0.37 | −€3.57 |
| Haiku-first (built, not deployed) | €0.026 | €2.72 | €1.93 |

This is the ceiling, since most free users will not use every cap. Conversion is unknown. **Haiku-first should ship before any free launch.**

## 6. Caps: both plans lose money today (§6)

Left per payer a month at the caps, Apple 15%, before bank accounts:

| Caps | Plus €4.99 | Max €8.99 |
|---|---|---|
| Today's | **−€6.61** | **−€7.11** |
| 5 imports | **−€4.11** | not run |
| 5 imports + Haiku-first | **−€0.72** | **−€1.79** |
| 5 imports + Haiku-first + 15 categorise + research limit (15 Plus, 30 Max) | €1.35 | €2.38 |

**Karan's idea (30 PDFs in month one, then 5):** affordable. The extra 25 cost €0.70 once at the measured size, or €2.50 at the older estimate. Two cautions:
- **The cap counts imports, not PDFs.** One import can carry several PDFs, up to four large batches. The largest possible import costs about €0.76, so 25 of those would cost €19.
- **Month one still loses €1.15 at the caps**, even with every other fix. Ten imports in month one would probably do the job.

The import cap is not the main leak. Ask (300 a month) and categorise (60) cost more.

## 7. Market-data licence: list price only, terms OPEN (§7)

**Update, same day: Karan found a list price, Twelve Data Venture, $149 a month ($124 billed yearly). Licence terms unconfirmed, add-ons may apply** (`reports/founder/2026-12-21-market-data-price.md`). Apple 15%, $1 = €1, 1 account per payer: Plus only 187 → 239 ($149) or 230 ($124); 25% Max 159 → 203 or 196. About 74 (or 62) people on Max instead of Plus pay for it; at Apple 26%, 91 (or 76). It does not license Ask's research mode, which uses Alpha Vantage. With Max hidden and that tool off, launch needs no licence and break-even stays 187.

For any other price: Each €100 a month adds 35 Plus-only payers to break-even (187 → 222), 33 at 10% Max, 30 at 25% Max.

**Does €8.99 cover the licence?** It depends on the quote. A Max payer leaves €2.02 a month more than a Plus payer (€1.65 at Apple 26%), so each €100 a month of licence needs about 50 people on Max instead of Plus (61 at 26%). Reproduce: §1 Max contribution minus Plus contribution.

## 8. Churn and the yearly price (§8, §9)

| Leave each month | Stay | Worth in total | To hold 500 payers, replace |
|---|---|---|---|
| 3% | 33 months | €95 | 15 a month |
| 5% | 20 months | €57 | 25 a month |
| 10% | 10 months | €29 | 50 a month |
| 15% | 7 months | €19 | 75 a month |

| Yearly price | Off 12 × €4.99 | Contribution a year | Break-even |
|---|---|---|---|
| €34.99 | 42% | €16.72 | 383 |
| €39.99 | 33% | €20.27 | 316 |
| €44.99 | 25% | €23.81 | 269 |
| **€49.99** | 17% | **€27.35** | **234** |

A monthly payer brings €26.32 in year one at 5% churn and €20.54 at 10%. So €49.99 beats monthly from about 5% churn, and €39.99 only from just above 10%. **Keeping €34.99 beside €4.99 would undo most of the increase.** No churn data exists.

## The three assumptions that move it most (§11, 1,000 Plus payers, base €2,330)

1. **Free users and which model they run on:** −€163 with 5% converting on Sonnet at full free caps; €2,184 with Haiku-first.
2. **Bank accounts per payer:** €1,830 at 2 and €330 at 5.
3. **AI use per payer:** €1,658 if usage is double the assumption. Apple at 26% instead of 15% is next, at €1,872.

## Recommendation

**Plus at €4.99 is sound on cost, with a yearly price no lower than €39.99. €8.99 covers Max's AI cost, but do not set a Max price yet.**

Research (`reports/research/2026-12-21-price-check.md`) finds €4.99 defensible but at the top of the range, proposes €39.99 a year (Outbank's yearly price), and finds Max not justified today. Its panel is synthetic: a hypothesis, not demand.
- **€39.99 a year passes the margin check at 1 to 3 bank accounts per payer.** Contribution is €1.69 a month, so it fails at 4 or more once accounts cost €0.50 each. Break-even is 316 payers.
- **€49.99 earns €7.08 more per payer a year** and breaks even at 234. On cost alone I prefer it, but Research has no evidence that people would pay it. It is Karan's trade-off.
- **Max:** I agree with Research. The licence cost is open and most of Max is not in the launch.

Before selling:
1. Deploy Haiku-first Ask.
2. Apply to Apple's Small Business Program (D-finance-8, free).
3. Set caps that cannot lose money: 5 imports (10 in month one), about 15 categorise, and a research limit.
4. Get Enable Banking's definition of an account, then limit accounts, not only banks. Today's cap is 3 banks on Plus, with any number of accounts in each.
5. Do not sell or publish a Max price until the market-data quote is in.

**Also found, for Engineering:** the research trigger in `ask-finly` matches parts of words. "Supermarket", "refund" and "my share of the rent" all switch on web search, at up to €0.06 instead of €0.012. These are core budgeting questions, so real research use may be well above the 3 a month assumed.

## Sources (read 2026-12-21 unless noted)

- AI prices: platform.claude.com/docs/en/about-claude/pricing
- Apple EU 26% / 15%: apple.com newsroom, August 2026 (via search summary; also checked 11-12). Small Business Program: developer.apple.com/app-store/small-business-program. Commission after VAT: developer.apple.com/app-store/subscriptions (from its worked example)
- Enable Banking: quote PDF, slide 13. Supabase: supabase.com/pricing; current plan from the account
- Income tax bands 2026: usp.gv.at (Tarifstufen). Social insurance 2026: wko.at (gewerbliche Sozialversicherungsbeiträge). Profit allowance: wko.at (Gewinnfreibetrag). VAT exemption: wko.at (Kleinunternehmerregelung)
- ECB rate 10 Dec: bancaditalia.it (via search summary)
- Limits: `supabase/functions/_shared/entitlements.ts`; import size: `StatementImport.swift` and `parse-statement/index.ts`
