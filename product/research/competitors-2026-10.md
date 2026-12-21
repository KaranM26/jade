# Jade: competitive research (2026-10-27)

> **Corrected 2026-11-04.** Store figures re-read from the official pages (`company/reports/research/2026-11-04-founder-store-check.md`); Finanzguru AT coverage and EU prices from Research's 2026-11-04 reports in `company/reports/research/`. Corrected cells are marked (corrected 2026-11-04).
>
> **Prices re-read 2026-12-21** (`company/reports/research/2026-12-21-price-check.md`): MoneyMoney is now a yearly subscription, Copilot's price changed, Outbank and YNAB unchanged. Marked (corrected 2026-12-21).

**Verify first: claims that change the positioning** (check these yourself before you rely on anything below)

| # | Claim | Source | How to check |
|---|---|---|---|
| V1 | Finanzguru already says it shows "how much money is left until the next salary" and what is still due this month | Finanzguru DE App Store listing: https://apps.apple.com/de/app/finanzguru-konten-vertr%C3%A4ge/id1214803607 | Install it, connect an account, look for Prognose / Budget. Note which of these are Plus-only (one third-party source says Budget is Plus-only: https://www.urlaubstracker.de/kreditkarte/finanzguru/) |
| V2 | Finanzguru: 4.7★ from 128,342 ratings (DE store, read today) | same listing | Open the listing |
| V3 | Finanzguru earns commission from insurance and contracts it brokers through a separate insurance subsidiary | https://www.handyhase.de/magazin/finanzguru-erfahrungen/ and https://www.ftd.de/vermoegen/finanzguru-erfahrungen/ | Check the Impressum / Vermittlerregister |
| V4 | Outbank's App Store text says data is stored "only on the device", with no central servers, and it covers 4,500+ banks in DE/AT/CH | https://apps.apple.com/de/app/outbank-banking-finanzen/id1094254051 (the earlier id1094255754 link is the macOS app) (corrected 2026-11-04) | Open the listing. **Outbank is Jade's closest match on privacy and region** |
| V5 | finanzblick is free, and its forecast projects the balance from recurring items | https://www.buhl.de/finanzblick , https://www.buhl.de/finanzblick/?p=553 | Open the pages |
| V6 | PocketGuard's "Leftover" (formerly "In My Pocket") plus a newer "Pace" feature is the US version of Jade's verdict + pace curve | https://pocketguard.com/help-category/plan/ , https://www.thepennyhoarder.com/budgeting/pocketguard-review/ | Read the help article |
| V7 | Copilot's AI assistant "can take actions you approve", which is the same idea as Ask Jade's actions | https://apps.apple.com/us/app/copilot-track-budget-money/id1447330651 | Open the listing |

**Main finding:** "safe to spend until payday" is *not* new. Finanzguru (DE market leader), PocketGuard, Revolut Pockets and finanzblick's forecast all offer some version of it. Jade's difference has to come from **how** it does this (local-first, pay-cycle-native, verdict-first, no commissions) and **where** (Austria + Germany), not from the idea itself.

---

## 1. Per-app notes

### DACH / EU

**Finanzguru** (Frankfurt, dwins GmbH)
- Promise: all accounts and contracts in one place. AI spots contracts and insurance in transactions and lets you cancel for free.
- Pricing: free base tier. Finanzguru's own site says Plus costs **€0.99/week** (≈ €4.29/mo; https://finanzguru.de FAQ). The €2.99/mo figure (financer.de) has no official source. Budget and the forecast are Plus-only. The AT in-app price is **UNVERIFIED** (only visible inside the app) (corrected 2026-11-04).
- Bank sync: Germany-first, but **Austrian banks are supported**: vendor help lists Erste/Sparkassen, Raiffeisen, Volksbanken, Bank Austria and BAWAG/easybank (N26/Revolut not listed), and a developer reply on the AT App Store confirms "einige Österreichische Banken". AT users report contract cancellation works for Germany only (corrected 2026-11-04).
- Privacy and business model: BaFin-regulated, German servers (financer.de). It earns commission when it brokers contracts or insurance (V3), runs a health-insurance comparison with KassenKompass (urlaubstracker.de), and builds "statistical twins" from anonymised data (ftd.de). The App Store privacy label (AT and DE) **declares tracking**: identifiers and usage data. Data linked to you: financial info, contact info, user content, identifiers, usage data, diagnostics (corrected 2026-11-04).
- Safe-to-spend: yes, "money left until next salary" plus a forecast (V1).
- Rating: 4.7★, 128k ratings on iOS DE; 4.5★ from 1,690 on iOS AT; Play (AT) 4.4★ from 80,400, 1M+ downloads (corrected 2026-11-04). Trustpilot 3.9 (handyhase, Feb 2026).
- Complaints: key features moved behind Plus, slow support, contract detection gets things wrong, cash withdrawals can't be categorised, some providers missing (Klarna Flexkonto, Revolut savings), energy comparison only looks at the monthly instalment (App Store reviews, ftd.de).

**finanzblick** (Buhl / WISO)
- Promise: free multibanking and a household budget book. Links to WISO Steuer.
- Pricing: "permanently free", no in-app purchases (https://www.buhl.de/finanzblick). Revenue comes from cross-selling other Buhl products (inference, **UNVERIFIED**).
- Bank sync: 4,000+ German banks via HBCI/FinTS. Austria is not mentioned.
- Privacy: BaFin-licensed, own servers in Germany, "Always Encrypted". Cloud sync through a buhl:Konto.
- AI: none advertised beyond "intelligent" categorisation.
- Safe-to-spend: a balance forecast from recurring items (V5) and budget limits with low-budget alerts. No pay-cycle verdict.
- Rating: 4.3★ from 10,491 on iOS DE; Play (DE) 4.3★ from 14,800. The privacy label declares tracking (contact info) (corrected 2026-11-04).

**Outbank** (Outbank GmbH, owned by FP Finanzpartner AG)
- Promise: secure "Made in Germany" multibanking with payments.
- Pricing: subscription only. Individual €3.99/mo or €39.99/yr, Business €9.99/mo or €99.99/yr, 14-day trial (https://outbankapp.com/preise/).
- Bank sync: 4,500+ banks, insurers, PayPal, Amazon and crypto in **DE/AT/CH** (V4).
- Privacy: says data stays on the device. Syncs through "Secure Sync". The App Privacy label still lists contact info, IDs and crash data.
- AI: none found.
- Safe-to-spend: none. A reviewer complains there is no forward-looking balance forecast (App Store listing).
- Rating: 4.1★ from 17,501 on iOS DE, but only 4.0★ from 207 on iOS AT; Play (DE) 3.8★ from 1,920. Label declares no tracking (corrected 2026-11-04).
- Complaints: categorisation, rigid monthly reporting periods, feels complicated, bank-specific connection bugs.
- Business size: "several tens of thousands" of paying customers (https://www.mobiflip.de/?p=424027).

**MoneyMoney** (Mac only)
- Local Mac multibanking app. **Yearly subscription** for new buyers: Basic €79.99/yr, Pro €99.99/yr, incl. VAT, 30-day trial (https://moneymoney.app/preise/). Earlier one-time licences stay valid (corrected 2026-12-21; this file said €79.99 one-off).
- **No iPhone app** and none planned. No AI, no safe-to-spend.
- Matters to Jade because it is the reference point for privacy-minded DE power users, and it shows they will pay about €80 a year.

**Banking4** (Subsembly)
- Local storage, optional iCloud/Dropbox/WebDAV sync, about €9.99 one-off, 3,000+ German banks (https://www.konto.org/software/banking-4/).
- Austria **UNVERIFIED**. A banking tool, not a coach.

**Moneyboard**: no usable sources found. **UNVERIFIED** throughout.

**George** (Erste / Sparkasse AT)
- The default "competitor" for Austrian users: the bank's own app.
- Offers categories, labels, budget planning and "personalised tips" (https://www.sparkasse.at/baden/privatkunden/digitales-banking/george-kennenlernen). Free, but only covers its own accounts.
- Rating: 4.8★ from 431,335 on iOS AT; Play (AT) 4.8★ from 152,000. The 4.9 / 3.8k figure was an aggregator's (corrected 2026-11-04).

**N26** (Spaces)
- Sub-accounts with their own IBANs, rule-based automatic transfers, round-ups.
- Smart plan €4.90/mo (https://n26.com/en-at/press/press-release/n26-launches-n26-smart-a-new-premium-digital-bank-account-to-help-customers-save-and-spend-with-confidence).
- Only works for N26 accounts. No pay-cycle verdict found.

**Revolut**
- Analytics with budgets, period comparisons, custom categories (https://help.revolut.com/de-AT/help/accounts/budget-and-analytics/what-is-the-analytics-dashboard/).
- **Pockets** sets money aside for bills and shows what's left to spend each month, available in AT/DE (https://www.crowdfundinsider.com/?p=170079, undated).
- Open banking links to other DE banks, launch date **UNVERIFIED** (https://thefintechtimes.com/?p=50385).
- Built into the bank and free with the account.

**bunq**
- "Finn" GenAI assistant (Dec 2023, later made conversational) answers spending questions inside the bank (https://www.finextra.com/newsarticle/44145/bunq-makes-genai-assistant-fully-conversational).
- Only covers bunq accounts. Monthly EUR plans: Free €0, Core €3.99, Pro €9.99, Elite €18.99 (bunq.com, Oct/Nov 2026). Yearly prices and which plan includes Finn **UNVERIFIED** (corrected 2026-11-04).

**Emma** (UK)
- Plus £4.99/mo or £41.99/yr, Pro £9.99 or £83.99, Ultimate £14.99 or £124.99, 7-day trial (https://help.emma-app.com/en/category/emma-upgrades-1y06pdm/).
- No EUR price published anywhere, and **no DE/AT bank coverage** found (no ETA from staff since 2021) (corrected 2026-11-04).
- Known for subscription and "wasteful spending" detection. Plus is capped at 4 bank logins.

**Spendee** (CZ)
- Free tier includes bank sync and one budget. Plus $1.99/mo or $14.99/yr. Premium $5.99/mo or $35.99/yr. Prices "vary by country" (https://www.spendee.com/pricing).
- Conflict: a 2026 review says bank sync is paid-only (https://joingerald.com/learn/financial-wellness/spendee-app-review).
- Complaints: patchy bank coverage, keeps logging out (Capterra).

**Wallet by BudgetBakers** (Prague)
- Premium price **UNVERIFIED**: the DE App Store copy says €1.99/mo ex-VAT or €14.99/yr, but its in-app purchase list shows €5.99, €17.99, €29.99, €49.99 (lifetime), €59.99 (3-year), and no official pricing page loads. €4.49 is a third-party estimate only (corrected 2026-11-04).
- Bank sync via Salt Edge, plus Yodlee listed as a processor (https://europeanpurpose.com/tool/wallet-by-budgetbakers).

**Toshl**
- Pro $2.99/mo or $19.99/yr. Medici $4.99/mo or $39.99/yr adds automatic bank import, but the listing only mentions US/CA (https://apps.apple.com/ng/app/id921590251). EU sync **UNVERIFIED**.
- Playful manual tracker.

### US / global reference

**YNAB**
- Zero-based "give every euro a job".
- $14.99/mo or $109/yr, 34-day trial with no card (https://www.ynab.com/pricing). Bank import for "select … EU banks".
- No AI on the pricing page.
- Complaints: price, a method that takes weeks to learn, sync drops (https://pocketclear.app/blog/ynab-complaints-problems.html).

**Copilot Money**
- iOS-only, design-led, 4.8★ from ~31k ratings, Editors' Choice. $9/mo or $109/yr on one plan, USD only (https://copilot.money/pricing) (corrected 2026-12-21).
- AI "Money Assistant" that takes actions you approve.
- Says it doesn't sell data, show ads, or train third-party AI on your data (V7). Its privacy label still lists financial info linked to you.
- Complaints: no Android or web, price, split transactions (https://www.mezzi.com/blog/copilot-money-2026-pricing-change-what-annual-subscribers-should-do).

**Monarch**
- $14.99/mo or $99.99/yr. Plus tier $199/yr. Couples, net worth, AI assistant (winter 2026, date approximate) (https://www.thepennyhoarder.com/budgeting/monarch-money-review/).
- "We never sell your financial data… Never any ads" (https://www.monarch.com/pricing).

**Rocket Money**
- Free tier. Premium on a sliding scale of $7–14/mo.
- Bill negotiation takes **35–60% of the first year's savings** (https://www.rocketmoney.com/learn/personal-finance/how-much-does-rocket-money-cost).
- Shows how a subscription-cancellation feature gets turned into revenue.

**Cleo**
- Chat-first AI with a sassy tone. Plus $5.99, Pro $8.99, Builder $14.99.
- Revenue from cash advances and express-transfer fees ($3.99–14.99) (https://web.meetcleo.com/pricing).
- US only. The "AI friend" positioning taken to its extreme.

**PocketGuard**
- One number: **Leftover** (money left after bills, planned spending and savings) plus **Pace** (V6).
- About $12.99/mo, $74.99/yr or $149.99 lifetime, figures verified 10 Jul 2026 (https://www.fincomparelab.com/guides/pocketguard-pricing/). Whether a free tier still exists is disputed.
- **The closest concept to Jade, but tied to the calendar month and US-only.**

**Quicken Simplifi**
- "Spending Plan" cash-flow budgeting with a 12-month forecast.
- ~$2.99/mo first year, then $5.99/mo, billed annually. No free tier (https://www.moneycrashers.com/simplifi-quicken-review/).

**Lunch Money**
- $10/mo or $100/yr USD (https://lunchmoney.app/pricing). EU import via Plaid lists AT and DE; coverage "some or most" institutions. EUR price **UNVERIFIED** (corrected 2026-11-04).

**Actual Budget**
- Open-source, local-first envelope budgeting with optional end-to-end-encrypted sync (https://actualbudget.org/).
- Free if you self-host.
- EU bank sync now goes through **Enable Banking**, the same provider as Jade, because GoCardless closed to new signups in July 2025 (https://actualbudget.org/docs/advanced/bank-sync/).
- Covered approvingly as a "Finanzguru alternative" by t3n (https://t3n.de/news/finanzguru-alternative-open-souce-app-ausgaben-1678190/).
- Needs a server and is for technical users.

---

## 2. Comparison table

Key: Safe = safe-to-spend / pay-cycle concept. Priv = privacy and business model.

| App | Price (2026) | AT sync | DE sync | Priv | AI | Safe | iOS ★ |
|---|---|---|---|---|---|---|---|
| **Jade** | not set (Free/Plus/Max) | yes (Enable Banking, paid) | yes | on-device, no telemetry | chat + actions + on-device | **pay-cycle verdict, pace, streak** | n/a |
| Finanzguru | free + Plus €0.99/wk | **yes** (some AT banks) | yes | cloud, commissions, anonymised twins, **tracking label** | contract-detection AI | "left until salary" + forecast (Plus) | 4.7 (128k) DE / 4.5 (1.7k) AT |
| finanzblick | free | not stated | yes (FinTS) | cloud, DE servers, **tracking label** | none | balance forecast | 4.3 (10.5k) |
| Outbank | €3.99/mo, €39.99/yr | **yes** | yes | local-first claim | none | none | 4.1 (17.5k) DE / 4.0 (207) AT |
| MoneyMoney | €79.99/yr (Basic), €99.99/yr (Pro) | partial / UNVERIFIED | yes | local (Mac) | none | none | Mac only |
| Banking4 | ~€9.99 one-off | UNVERIFIED | yes | local + optional cloud | none | none | UNVERIFIED |
| George | free (bank) | own bank | no | bank | "tips" | budget plan | 4.8 (431k) AT |
| N26 Spaces | Smart €4.90/mo | own bank | own bank | bank | none found | Spaces / rules | UNVERIFIED |
| Revolut | free–paid plans | own + some OB | own + some OB | bank | none found | **Pockets: left this month** | UNVERIFIED |
| bunq | €0 / 3.99 / 9.99 / 18.99 per mo | own bank | own bank | bank | Finn chat | none found | UNVERIFIED |
| Emma | £4.99–14.99/mo (no EUR) | no | no | cloud, offers UNVERIFIED | some | none found | UNVERIFIED |
| Spendee | $0–5.99/mo | patchy | patchy | cloud | none | budgets | UNVERIFIED |
| Wallet (BB) | €1.99 or €5.99/mo UNVERIFIED | Salt Edge | Salt Edge | cloud, Yodlee | none found | budgets / planned payments | UNVERIFIED |
| Toshl | $2.99–4.99/mo | UNVERIFIED | UNVERIFIED | cloud | none | budgets | UNVERIFIED |
| YNAB | $14.99/mo, $109/yr | select EU | select EU | cloud, subscription | none | zero-based method | UNVERIFIED |
| Copilot | $9/mo, $109/yr | no | no | no ads or data sale | **assistant + approved actions** | none | 4.8 (31k) |
| Monarch | $14.99/mo, $99.99/yr | no | no | no ads or data sale | Q&A assistant | forecasting (Plus) | UNVERIFIED |
| Rocket Money | free + $7–14/mo | no | no | bill-negotiation fees | some | none | UNVERIFIED |
| Cleo | $5.99–14.99/mo | no | no | cash-advance fees | **chat-first** | none | UNVERIFIED |
| PocketGuard | ~$12.99/mo, $74.99/yr, $149.99 life | no | no | subscription | none found | **Leftover + Pace** | UNVERIFIED |
| Simplifi | ~$2.99→5.99/mo | no | no | subscription | none found | spending plan | UNVERIFIED |
| Actual | free (self-host) | Enable Banking | Enable Banking | **local-first, E2EE, OSS** | none | envelopes | n/a |


---

## 3. Patterns

### What nearly every competitor does that Jade lacks or underplays

1. **Contract/subscription cancellation as a hero feature**: Finanzguru (free cancellation letters), Rocket Money, Emma. Jade detects subscriptions but doesn't help you act on them.
2. **Transfers and payments** (Outbank, Finanzguru, banks). Jade is read-only. That's fine, but it means Jade won't replace a banking app.
3. **A free tier that includes bank sync**: finanzblick and Finanzguru are free *with* sync. Spendee says it is too. **Jade making bank sync paid puts it at a disadvantage in DE**, where free sync is what people expect.
4. **Cross-device / web / iPad** (YNAB, Monarch, Outbank sync, finanzblick browser). Copilot is criticised for not having it.
5. **Couples / shared** (Monarch, Spendee wallet sharing, N26 shared Spaces).
6. **Social proof**: Finanzguru has 128k ratings and a 1.5M-user claim (https://www.privatebankerinternational.com/news/scor-paypal-13-million-funding-round-for-finanzguru/). Jade starts at zero.

### What Jade does that few or none do

1. **The pay cycle runs from payday to payday as the core unit, not the month.** PocketGuard and Revolut Pockets work by calendar month. Finanzguru talks about salary but is built around accounts and contracts.
2. **Local-first and phone-native, combined with an AI assistant that takes actions.** Outbank, MoneyMoney and Banking4 are local but have no AI. Copilot, Monarch and Cleo have AI but store everything in the cloud. **No product I found combines local-first + AI that acts + DACH bank sync.**
3. **On-device AI first** (Apple Foundation Models) before any cloud call: none found.
4. **Statement import with on-device redaction then AI parsing**: none found. Most DACH apps rely on FinTS/PSD2 only.
5. **Return-after-lapse handling and a cycle streak**: none found explicitly.
6. **Breadth:** debts in both directions linked to a person, Smart Shop / pantry, a "pause" before big spends, and portfolio education. None of the 12+ apps covers all of these. **Breadth is a risk as well as a USP**, because it can blur the "can I spend this?" promise.
7. **No commissions, offers or brokerage**, as opposed to Finanzguru, Rocket Money and Cleo.

---

## 4. USP candidates (honest)

| Candidate | Credible? | Why |
|---|---|---|
| "Safe to spend until payday" | **Not unique.** | Finanzguru, PocketGuard, Revolut Pockets and finanzblick's forecast all overlap. Only usable as the job, not as the differentiator. |
| Local-first privacy | Partly. | Outbank already claims "data only on your device" in DE/AT/CH for €3.99/mo. Jade needs proof (no telemetry, on-device redaction, a published data-flow page), not just the claim. |
| AI that acts, on a privacy-first base | **Strongest.** | No DACH competitor has a chat that acts. Copilot does, but it is cloud-based and US-only. |
| Austria-first | Credible, but contested. | finanzblick is Germany-only. Finanzguru now supports some AT banks (still DE-first: cancellation is DE-only, 1.7k AT ratings vs 128k DE). Austrians mostly have George, Outbank, or the bank apps (corrected 2026-11-04). |
| No commissions / no selling you products | Credible against Finanzguru. | Must be stated explicitly in the store listing. |
| Pay-cycle-native (payday to payday) | Credible and specific. | Small, but it is the exact actor's mental model. |

**Recommended one-liner:**
> "Jade tells you what you can spend until payday, and it never leaves your phone." (DE: *„Was du bis zum Gehalt ausgeben kannst – und nichts davon verlässt dein iPhone."*)

The phrase "nothing leaves your phone" needs a footnote, because AI calls (redacted), the crowd dictionary and bank sync do leave the device. To avoid an overclaim, use "your data stays on your iPhone" plus a transparent list of exceptions.

---

## 5. Ranked improvement opportunities

| # | Opportunity | Evidence | Impact on the job | Size | Conflict? |
|---|---|---|---|---|---|
| 1 | **Rethink "bank sync = paid".** Free tier with 1 bank connection, or a sync trial, then Plus. | finanzblick and Finanzguru are free *with* sync; Spendee lists sync on its free tier; Emma caps logins per tier. Enable Banking year one is €500 per **month** including 1,000 accounts (€0.50/account/month) (corrected 2026-12-21). | Without sync the verdict needs manual entry, and new users leave before the first useful verdict. | M (packaging + cost model) | none |
| 2 | **A public "Where your data goes" page + App Privacy label of "Data Not Collected"** (or as close as possible), shown in onboarding. | Outbank's "local only" claim vs its label; Copilot's label shows financial data linked; Finanzguru's tracking category. | Trust is what moves a privacy buyer to connect a bank. | S | must be accurate: lists AI/redaction, crowd dictionary, sync |
| 3 | **Lead with Austria** (store listing, George/Erste, Raiffeisen, BAWAG coverage proof, AT-German copy). | Finanzguru supports some AT banks but is DE-first (corrected 2026-11-04); finanzblick is DE-only FinTS; Outbank is the main DACH multibank option. | Less competition, same job. | S–M | none |
| 4 | **Cancellation-letter generator for detected subscriptions** (on-device template, user sends it), no brokerage. | Finanzguru's free cancellation is its hero feature; Rocket Money and Emma do the same. | Frees cycle money, and fits "no nasty surprise". | M | none, as long as there are no switching commissions |
| 5 | **Lifetime / one-off option for Plus**, and a yearly price around €30–40. | MoneyMoney €79.99/yr subscription; Banking4 €9.99 one-off; PocketGuard $149.99 lifetime; Outbank €39.99/yr anchors DE. | Lower friction for subscription-weary DACH users. | S | Max/AI cost must stay a subscription (cloud AI and live data are ongoing costs) |
| 6 | **Make the pace curve and "left until payday" the widget / Lock Screen face.** | PocketGuard is built around "one number"; Finanzguru shows "left until salary" inside the app. | The verdict seen without opening the app is the job. | M (blocked: App Groups need paid enrollment, per memory) | none |
| 7 | **Confirm-before-act in Ask Jade, matching Copilot's "actions you approve"** (Jade has undo; consider a preview card). | Copilot listing (V7). | Trust in AI changes to money data. | S | none |
| 8 | **Import from Finanzguru / Outbank / MoneyMoney / YNAB CSV with presets.** | Outbank already offers "import from other apps"; switchers are the realistic early market. | First verdict on day 1 with real history. | S–M | none (processed on device) |
| 9 | **Shared pay cycle for couples** (local P2P or exported summary, no server copy). | Monarch couples, N26 shared Spaces, Spendee shared wallets. | Many salaried households share one budget. | L | **risk**: any server sync conflicts with local-first; must be E2EE or device-to-device |
| 10 | **iPad / Mac (Catalyst) via encrypted iCloud** for the same user. | Copilot criticised for no web; Outbank and MoneyMoney users are on Mac. | Reconciling and reviewing are easier on a big screen. | M | iCloud E2EE (Advanced Data Protection) is not the default, so state it clearly |
| 11 | **Trim visible scope at launch**: hide Smart Shop / Portfolio behind "More" until cycle 2. | Every top-rated app has one clear promise (PocketGuard "one number", Copilot design); Outbank criticised as "complicated". | Keeps "can I spend this?" front and centre. | S | none |
| 12 | **Cash-withdrawal handling** (split cash into categories, or "cash envelope"). | Finanzguru reviews: cash withdrawals can't be categorised. | Cash is still common in AT/DE, and it is a blind spot in the verdict. | S | none |
| 13 | **Salary-day detection that copes with weekend/holiday shifts and 13th/14th salaries** (Urlaubs-/Weihnachtsgeld in AT). | AT pays 14 salaries per year; no competitor found handling this explicitly. **UNVERIFIED as a gap.** | Prevents a wrong verdict in June and November/December. | S–M | none |
| 14 | **Reviews and press flywheel**: in-app rating prompt after a good cycle recap; pitch to iphone-ticker / ifun / t3n (they covered Actual and MoneyMoney as privacy alternatives). | t3n's "Finanzguru alternative" piece; ifun's MoneyMoney coverage. | Discovery. | S | no tracking: use SKStoreReviewController only |
| 15 | **Portfolio "AI read": keep it education-only and add a visible disclaimer and source data.** | Cleo, Monarch and others drift into "advice"; MiFID II rules in AT/DE. | Protects trust. | S | **conflicts with "no investment advice" if the wording drifts.** Audit the prompts. |

Rejected because they conflict with the principles: insurance/energy switching commissions (Finanzguru model), cash advances (Cleo), bill negotiation for a cut of the savings (Rocket Money), anonymised-twin analytics (Finanzguru).
