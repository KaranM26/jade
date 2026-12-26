# Partner-terms register, 2026-11-12

**DRAFT issue-spotting by contracts counsel (an AI). Not legal advice. Nothing here has been
sent, signed, accepted or negotiated; all of that is Karan's, and anything relied on goes to
a real lawyer first.** Country of incorporation is undecided (L1): every "who is the
contracting party" answer below depends on it. All vendor pages were read on **2026-11-12**
through a page-summarising fetch tool, not word for word; section numbers come from those
summaries. Verify against the live text before relying on any line.

Charter read first. No conflict with this brief, except the Enable Banking price note (see
that section): the brief says charter and offering still say "/year"; on 2026-11-12 both files
say per month (charter.md:37, offering-2026-10.md:35-37).

## Headline

1. **All three market-data vendors are probably not licensed for what Jade does** (fetch
   prices, cache them in one shared `market_cache`, show them to every user). Twelve Data's
   free tier forbids commercial use outright and Alpha Vantage's free key is personal and
   non-commercial. Alpaca could not be confirmed. This is the one issue that can force a
   rebuild or a spend decision before launch.
2. **Anthropic's Usage Policy treats personalised buy/sell/hold recommendations as "high-risk"**
   and asks for a qualified human reviewer and clear AI disclosure. That collides with
   "Jade's read", Discover and Ask Jade on holdings, and with L3.
3. **Apple 5.1.1(ix) / 3.2.1(viii) ask regulated finance apps to be submitted by the legal
   entity**, not an individual. That ties to L1.
4. **The Alpha Vantage API key is embedded in a URL handed to Anthropic** for the MCP call.
5. Supabase project region is not stated anywhere in the repo; it is a question for Karan.

---

## 1. Enable Banking (bank sync, AIS)

**Use.** `supabase/functions/bank/index.ts:18` (`EB = https://api.enablebanking.com`), `:37`
(RS256 JWT, `aud: api.enablebanking.com`), `:43` (all calls), `:139` (stores `bank_sessions`
user_id, session_id, account_uids). Account and transaction data pass through the edge
function to the device.

**Terms read.** https://enablebanking.com/terms (direct fetch returned only the title; content
below is from a search excerpt of that page, checked 2026-11-12) and
https://enablebanking.com/docs/faq (checked 2026-11-12).
- Licence: limited, non-exclusive, non-transferable use of the Control Panel and API. Use
  outside the Terms' scope needs a separate agreement covering the use case and pricing.
- Production calls to banks rely on Enable Banking acting as the authorised AISP (FIN-FSA,
  EBA register).
- FAQ: **full production needs a signed contract and company KYB**; restricted production is
  linking your own accounts only; apps "can't be made available to the public before a
  contract is signed". Pricing is volume-based on accounts per month, with a monthly minimum.
- FAQ does not say whether an unlicensed company can act as agent, and does not name the data
  controller. It says Enable Banking does not store or cache data beyond delivering it.
- Apps must supply ToS and privacy-policy links and a data-protection contact, checked at
  activation. Today's privacy policy is inaccurate (legal.md gap list), so activation could
  be refused or later flagged.

**DPA / transfers.** Not found on the pages read. Enable Banking is Finnish, so likely EU
processing; not confirmed. Ask.

**Price conflict (flagged, not resolved).** Brief: charter and offering say "EUR 500 Y1 minimum
+ EUR 0.50/account/year". Memory (`enable-banking-quote.md`) and the two files as they stand
today: EUR 500 **per month** incl. 1,000 accounts = EUR 6,000/yr, EUR 0.50/account/month
(charter.md:37; offering-2026-10.md:35-37, "corrected 2026-11-05 from /year"). I did not read
the quote PDF (slide 13). Karan or Finance should confirm against the PDF and the signed
contract wording; a 12x error changes the Plus/Max margin case.

**Red flags.**
- L2: whether Jade operates under Enable Banking's AISP licence as an agent or as a customer
  needing no licence is **not answered by public terms**. A written statement is needed.
- Full production cannot go live to the public without a contract and KYB, and KYB needs a
  legal entity (L1).
- Liability cap, governing law, termination and SLA not verified from public pages.

**Ask (draft, not sent).**
1. Under which legal basis does an unregulated app operator use your AISP licence in AT and DE:
   agent, technical service provider, or customer? Please confirm in the contract.
2. Who is controller and who is processor for account and transaction data; do you offer a DPA
   (SCCs if any non-EU processing)?
3. Is the quoted fee EUR 500 per month or per year, what is the monthly minimum, and how are
   "accounts" counted (connected vs active; reconnect every 180 days)?
4. Liability cap, uptime commitments, exit and data-deletion terms, notice for fee changes.
5. Can a sole-trader or pre-incorporation entity sign, or is a company required for KYB?

---

## 2. Anthropic (Ask Jade, categorise, receipts, statements, analysis)

**Use.** Messages API calls: `ask-finly/index.ts:75`, `categorize/index.ts:111`,
`discover/index.ts:81`, `suggest-treat/index.ts:66`, `parse-receipt/index.ts:71`,
`parse-statement/index.ts:76`, `stock-read/index.ts:224`, `analyze-portfolio/index.ts:81`
(model `claude-sonnet-5-5`, `:90`). Free tier never gets web search (`ask-finly/index.ts:65-67`).
Anthropic's MCP connector is used with a third-party server (see section 8).

**Terms read.** Commercial Terms https://www.anthropic.com/legal/commercial-terms (page shows
effective 2025-06-17), Usage Policy https://www.anthropic.com/legal/aup, retention
https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data
(all checked 2026-11-12).
- **Training:** Anthropic commits not to train on Customer Content from the Services. Short
  quote: "may not train models on Customer Content".
- **Retention:** API inputs and outputs auto-deleted within 30 days (exceptions: agreed
  arrangements such as zero data retention, legal needs, policy enforcement). Flagged
  conversations: inputs/outputs up to 2 years, classifier scores up to 7 years. The phrase
  "not stored" must not be used publicly; "deleted within 30 days by default" is the supported
  claim.
- **Ownership:** Customer owns outputs. IP indemnity from Anthropic with exclusions
  (combinations, customer inputs); Jade indemnifies Anthropic for claims from its users'
  inputs and policy breaches, uncapped.
- **Customer duties:** decide where human review is needed; tell users outputs may be wrong
  (D.3). Liability: indirect excluded, direct capped at 12 months of fees, which for a small
  spender is small.
- **Usage Policy, finance:** personalised recommendations to buy, sell, hold or allocate among
  specific investments, and personal tax advice, are "high-risk"; a qualified person must
  review and be able to change the output before it reaches the individual, and the recipient
  must be told AI was used. General educational content is excluded. Consumer chatbots must
  disclose they are AI.
- **Personal data:** collecting private information without permission is barred.
- Only Jade's own contract is covered; third-party features (MCP servers) are outside
  Anthropic's responsibility (A.2).

**DPA / transfers.** The Commercial Terms incorporate an Anthropic DPA by reference (C). I did
not fetch the DPA text, so SCC/DPF mechanism and sub-processors are unverified. Ask for the
executed copy. Anthropic is US-based; L8.

**Red flags.**
- **High-risk finance clause:** Jade's read, Discover, `analyze-portfolio`, and Ask Jade
  answers about specific holdings may be "personalised recommendations". No human reviewer
  exists in the loop. Either design out recommendations (educational framing, no
  buy/sell/hold) or accept breach risk, which allows suspension (I.3). Ties to L3 and MiFID.
- AI disclosure must be visible at least at session start (L6 overlaps).
- Statement and receipt parsing sends the user's financial text to Anthropic; the privacy
  policy says receipts are processed on device (legal.md gap 3). App Store 5.1.2(i) wants
  explicit permission for third-party AI sharing.
- Indemnity for users' inputs is uncapped; a user pasting someone else's data is Jade's risk.

**Ask (draft).**
1. Send the DPA, sub-processor list and the transfer mechanism (SCCs vs DPF).
2. Is zero data retention available at Jade's volume and is there an EU-region option?
3. Does the "high-risk" clause apply to a tool that explains a user's own portfolio without
   recommending trades? What does Anthropic expect as "qualified review" for a consumer app?
4. Are MCP-connector requests (server URL incl. query string) logged by Anthropic and for how
   long?

---

## 3. Supabase (auth, edge functions, tables)

**Use.** Every function under `supabase/functions/*`; tables `bank_sessions`, `entitlements`,
`merchant_votes`, `market_cache`, login accounts (legal.md gap 1). Personal data held: account
email, user IDs, bank session IDs and account UIDs, entitlement, `device_hash`.

**Terms read.** DPA https://supabase.com/legal/dpa (checked 2026-11-12): Version 1 dated
2026-08-01, supplements the Terms with Supabase Pte. Ltd.; **no separate signature**,
acceptance of the Agreement counts as signing the EU SCCs (Modules 2 and 3, Irish law) plus
UK and Swiss addenda; Supabase is processor; general authorisation for sub-processors, 30 days'
notice, 5 days to object; breach notice within 48 hours of a confirmed incident. Sub-processor
list: https://supabase.com/legal/customer-resources/subprocessor-list (not read).

**Region.** Not in the repo (searched HANDOFF.md, DEPLOY_CHECKLIST, config.js). **Open
question for Karan:** which region is the project in? If not an EU region, SCCs apply to the
whole stack and the "private base" claim weakens. Do not state "EU-hosted" until checked in
the dashboard.

**Red flags.** Supabase's own Terms (liability cap, termination, plan limits) were not read in
this pass. The account holder is Karan personally today (L1). The DPA is click-through, so
Karan should save a dated copy.

**Ask (draft).** Confirm project region and edge-function execution region, whether functions
run only in the project region, backup location, and the sub-processor list for that region.

---

## 4. RevenueCat (subscriptions, entitlements)

**Use.** `supabase/functions/revenuecat-webhook/index.ts`: webhook with shared-secret header
(`:50-52`), `app_user_id` must equal the Supabase auth UUID (`:9`, `:31`, `:81-82`), writes
`entitlements` (`:87`, `:98`). So RevenueCat holds a stable per-user ID linked to purchase
state; the email is not sent by this code (SDK-side behaviour not checked).

**Terms read.** https://www.revenuecat.com/terms/ and https://www.revenuecat.com/dpa/
(checked 2026-11-12).
- Fees: refer to RevenueCat's pricing page and an Order tied to a monthly tracked-revenue
  ceiling; auto-renews unless cancelled 30 days before; fees can change at term end. Exact
  percentage not stated in the terms (verify on pricing page).
- Liability capped at 12 months of fees. Termination for breach after 30 days' cure; non-payment
  can lead to downgrade.
- Customer must make all disclosures and obtain consents for RevenueCat's and Stripe's
  processing of users' data, including in its privacy policy (2.2).
- DPA (effective August 2026): customer controller, RevenueCat processor; EU SCCs (Irish law) +
  UK addendum + Swiss terms; **DPF not mentioned**. 13 sub-processors listed, essentially all
  US, including AWS, Snowflake, ClickHouse and **OpenAI and Anthropic (for AI features)**.
  Sensitive data "not applicable".

**Red flags.** (a) Privacy policy must name RevenueCat (gap 2) and its AI sub-processors.
(b) Sub-processors in the US only, so transfer risk assessment needed (L8). (c) Apple and
Google remain merchants of record for IAP; RevenueCat is not, so VAT/consumer terms for paid
tiers (L5) are Jade's concern, not RevenueCat's.

**Ask (draft).** Can AI-feature sub-processing be disabled for Jade's account? Is data stored
in EU region? Confirm what identifiers the SDK sends beyond `app_user_id` (device ID, IP,
email) and the retention period after user deletion.

---

## 5. Twelve Data (quotes fallback, history, symbol search)

**Use.** `quotes/index.ts:133-145` (`/quote`, secondary US provider, 60 s TTL `:70`);
`market/index.ts:172-182` (`/time_series`, history fallback); `market/search.ts:92`
(`/symbol_search`, not cached). Results from `quotes` and `history` are written to the
service-role `market_cache` (`market/index.ts:26-29, 99-105`) and **served to all users**
(comment: "shared across ALL users").

**Terms read.** https://twelvedata.com/terms and https://twelvedata.com/pricing (checked
2026-11-12; pricing page is the personal view; the commercial tab was not shown).
- **Free Tier data cannot be used for commercial purposes (§2.3(l)).** Jade's own code
  comments say it is on the Basic (free) plan (`quotes/index.ts:19-21`).
- Licence covers internal use and showing data to the customer's "Authorized Users";
  **redistribution or external display needs a Redistribution Rights add-on or a separate
  written agreement** (§2.2(e), §2.4), with attribution rules.
- Pricing page lists Basic as "internal non-display" and Grow ($79/mo, personal) as "internal
  display"; European listings start at Grow (EOD) or Pro. Exchange data may need exchange
  agreements and fees; Jade would carry the compliance and indemnify Twelve Data (§3, §9.1(e)).
- **Caching beyond the documented timeframes is prohibited (§2.3(g))**; the timeframes sit in
  Documentation I did not read. A 20 h history and 15 min quote cache might be fine or not.
- On termination, delete data within 30 days (§16.2).

**DPA.** Not relevant for personal data (only public tickers, plus the typed search string in
`search`, which is user-typed text but not identifying). Confirm what Twelve Data logs.

**Red flags.** Free tier plus commercial paid app plus shared cache plus display to users =
likely outside licence. **Blocking until a commercial display licence is in place or the
provider is removed.** Cost goes to Finance: price check is Karan's.

**Update 2026-12-26** (`2026-12-26-twelve-data-terms-check.md`; pages read through a summarising
tool, so clause numbers still need a direct read). The Venture business plan ($149/mo, price not
rechecked) says it covers showing data to customers. Do not rely on it until Twelve Data confirms in
writing: non-US approval for Xetra, Frankfurt and Vienna and its price; cache windows; AI use (the
terms are silent). Xetra and Frankfurt are listed as end of day, Vienna's delay is not stated.
Customer indemnity is uncapped; terms can change on posting.

**Ask (draft, not sent).** Replaced by the questions in the 2026-12-26 file.

---

## 6. Alpaca (US snapshots, daily bars, news)

**Use.** `quotes/index.ts:90-92` (`/v2/stocks/snapshots?feed=iex`, primary US quote, 60 s TTL);
`market/index.ts:144-155` (`/v2/stocks/bars`, history); `market/index.ts:264-275`
(`/v1beta1/news`, Benzinga-sourced headlines; 6 h cache shared across users). Shown to users
in the Invest tab and fed to AI ("why a stock moved").

**Terms read.** https://alpaca.markets/disclosures, https://alpaca.markets/data and
https://docs.alpaca.markets/docs/about-market-data-api (checked 2026-11-12).
- Plans: Free $0 (IEX only, 200 calls/min, described as for developers and researchers);
  Algo Trader Plus $99/mo (all US exchanges). The page says nothing on commercial use,
  redistribution or display to end users. Data is "not warranted as to completeness or
  accuracy".
- The disclosures page links exchange agreements (NASDAQ OMX Global Subscriber Agreement, NYSE
  Market Data Display Services Agreement) which I did not open, and the Terms & Conditions PDF
  (a four-page 2021 copy) could not be read as text. The docs FAQ returned 403.
- **I could not find an express licence to redistribute or display Alpaca market data to
  third parties through a non-Alpaca app.** The data is available to Alpaca account holders; a
  free key from a trading-account sign-up is generally for the account holder's own use. This
  inference is unverified.

**DPA.** No personal data sent (public tickers), but Alpaca account registration details are
Karan's. Not needed unless Broker API is adopted.

**Red flags.** Caching one fetch for all users is redistribution in most data licences.
News headlines are Benzinga content, which carries its own redistribution limits. Status:
**unclear, lean no** for the current free-key, shared-cache design. Alpaca's Broker/Data
partner programmes are the likely licensed route.

**Ask (draft).** Does the Basic/free Market Data plan allow showing IEX-sourced quotes, daily
bars and news headlines to end users of a third-party consumer app that does not hold Alpaca
accounts; if not, which programme or agreement does; are headlines licensed for display and for
sending to an LLM; attribution requirements.

---

## 7. Alpha Vantage (non-US quotes, fundamentals, search, MCP)

**Use.** `quotes` (non-US chain, 15 min TTL, `quotes/index.ts:71`); `market/index.ts:207`
(`TIME_SERIES_DAILY`), `:319` (`SYMBOL_SEARCH`), `:392` (`OVERVIEW`, fundamentals cached 7
days and shared across users, `:19-24`); **MCP server `mcp.alphavantage.co`** attached to
Anthropic calls: `ask-finly/prompt.ts:93` (when `withSearch` and a key exists, paid tiers
only), `analyze-portfolio/index.ts:106`.

**Terms read.** https://www.alphavantage.co/terms_of_service/ (PDF, read in full),
https://www.alphavantage.co/premium/ and https://www.alphavantage.co/support/ (checked
2026-11-12).
- Grant (§2a): personal, non-commercial use, unless agreed otherwise in writing.
- **"Commercial use" includes** any purpose beyond private investment analysis; use on behalf
  of a firm; and providing information to **"individuals or entities other than User"**
  (§2a(ii)-(iii)). Jade meets (ii) and (iii) on the plain text. Commercial users are told to
  email premium@alphavantage.co.
- Licence is non-transferable; use restrictions, no warranty ("as is"), Massachusetts law.
- Free key: 25 requests/day. Premium plans on the page: 75 to 1,200 req/min, USD 49.99 to
  249.99/month, "no daily limits", MCP supported. **The premium page does not say it grants
  commercial or redistribution rights**; a written agreement is still needed.
- No stated terms for the MCP endpoint beyond the general ToS; the same key is used.

**DPA.** None found; no personal data intended. The MCP carries Anthropic-chosen tool queries
(tickers) only, but confirm.

**Red flags.**
- **Blocking: free key + commercial app + sharing data with all users breaches §2a on the
  plain wording.** Premium alone may not cure it.
- The 25/day free limit is already the app's scarcest resource (market/index.ts:14-17), so
  the design is engineered around a plan that cannot legally carry commercial traffic.
- **Secret exposure:** `mcp_servers[].url` contains `?apikey=<ALPHAVANTAGE_API_KEY>`, so the
  key is transmitted to Anthropic and may appear in their logs and traces. Hand to
  Security/Engineering; rotate if premium key is bought.
- Fundamentals (EPS, P/E, market cap) shown in-app are third-party content under the same
  limits.

**Decision 2026-12-21 (D-legal-6).** Testers only on the current key. Launch gate: commercial licence
in place, or the tool off, including Ask's research mode on Plus.

**Ask (draft, not sent).** Replaced by the questions in `2026-12-26-twelve-data-terms-check.md`.

---

## 8. Apple (App Store; Developer Program License Agreement)

**Use.** iOS distribution; IAP subscriptions (Plus/Max) via RevenueCat; Sign in / account
creation; bank sync, AI and investing features inside the app.

**Terms read.** App Review Guidelines https://developer.apple.com/app-store/review/guidelines/
(checked 2026-11-12; last ~14k characters of the page were not read). **The Developer Program
License Agreement was not fetched** in this pass: its terms (Schedule 2 subscription
requirements, liability, termination, App Store fees and EU/DMA alternatives) are
unverified.
- **3.1.1:** unlocking features needs In-App Purchase; no licence keys or own mechanisms;
  restorable purchases need a restore path. 3.1.2: subscriptions must offer ongoing value,
  span at least 7 days, work across the user's devices, describe the offer before the ask
  and meet DPLA Schedule 2.
- **5.1.1(i)** privacy policy must be linked in-app and in App Store Connect and describe all
  collection, uses, third parties, retention and deletion. Today's policy is inaccurate
  (L4), so a rejection or later takedown is plausible.
- **5.1.1(v)** account creation requires in-app account deletion.
- **5.1.1(ix):** highly regulated fields (banking, financial services, crypto exchanges) must
  be submitted by the **legal entity providing the service, not an individual developer**.
  **3.2.1(viii):** money-management and investing apps should come from the financial
  institution with licensing in each market.
- **5.1.2(i):** disclose and get **explicit permission before sharing personal data with
  third-party AI**.

**Red flags.** Karan as an individual submitting a bank-aggregation and investing app (L1,
L2); AI-sharing consent flow for Ask Jade, receipts and statements; paid-tier
"pays for itself"-type wording is separately barred by the charter; EU consumer subscription
disclosures (L5) sit on top of Apple's. Whether a non-licensed AIS front-end counts as a
"financial institution" under 3.2.1(viii) is unclear; a pre-review question to Apple is the
safe route.

**Ask (draft, to Apple via App Review pre-submission or Developer Support).** How does 5.1.1(ix)
apply to a budgeting app that uses a licensed AISP's API but is not itself regulated; is an
organisation account (D-U-N-S) required; is explicit in-app consent per AI feature expected, or
one consent screen.

---

## 9. Google Play (Developer Program Policies; Play Billing)

**Use.** Android distribution; subscriptions through Play Billing via RevenueCat; ML Kit OCR
telemetry (decision on record, policy must disclose; android-mlkit-telemetry-accepted).

**Terms read.** Financial Services policy
https://support.google.com/googleplay/android-developer/answer/9876821 and Payments policy
https://support.google.com/googleplay/android-developer/answer/9858738 (checked 2026-11-12).
The Developer Distribution Agreement and the Data Safety and User Data policies were **not**
read.
- **Financial features declaration** is required for any app with financial features, and apps
  must follow the regulations of each region they target. The page's detailed rules concern
  loans, earned-wage access, binary options and listed countries (not AT, DE, SI, DK); it did
  not cover account aggregation or investing apps, so Jade's category is unclear. Principle
  quoted: deceptive or harmful financial products are not allowed.
- **Payments:** digital goods and subscriptions must use Play Billing; no steering to other
  payment methods; prices and terms must be disclosed accurately and match Play's billing
  UI. Alternative billing exists only through enrolled programmes in eligible regions (EEA not
  named on the page).
- Developer verification and registration deadlines appear on the policy-deadlines page
  (https://support.google.com/googleplay/android-developer/answer/9876714): a Play Console
  registration deadline of 2026-09-30 is listed, so confirm Jade's developer account status.

**Red flags.** The declaration is made by the account holder, again Karan personally (L1).
Data Safety form must match actual data flows (bank sessions, AI, ML Kit). Any mention of web
payment for paid tiers inside the app breaches the steering rule.

**Ask (draft).** Through Play Console support: whether an AIS-based budgeting app needs the
financial features declaration with a licence upload in AT and DE, and whether an individual
account may publish it.

---

## Summary table

| Vendor | Allows Jade's current use? | Blocking issue | Action (Karan decides) |
|---|---|---|---|
| Enable Banking | Unclear | No public answer on agent vs customer licence (L2); full production needs contract + KYB (entity); price per month vs per year inconsistent in the brief | Send questions; confirm quote PDF slide 13; resolve L1 and L2 first |
| Anthropic | Unclear | Usage Policy "high-risk" finance clause vs personalised holdings advice; AI disclosure; DPA text unread | Lawyer view on L3/L6; request DPA; consider recommendation-free framing |
| Supabase | Yes (DPA click-through, SCCs) | Region unknown; own Terms unread | Karan checks dashboard region; save dated DPA |
| RevenueCat | Yes, with disclosure | Privacy policy must name it and its US/AI sub-processors | Update policy (L4); ask to disable AI sub-processing |
| Twelve Data | **No** (on free tier) | Free tier barred from commercial use (§2.3(l)); display and redistribution need a licence; shared cache | Venture plan looks right but needs written answers first (2026-12-26 check) |
| Alpaca | Unclear, lean no | No express licence found for display or shared caching of IEX data and Benzinga news | Ask; likely a data-partner agreement or alternative source |
| Alpha Vantage | **No** (on free key) | Personal, non-commercial grant; providing data to others is "commercial use" (§2a); API key in the MCP URL sent to Anthropic | Written commercial agreement or remove; Security to handle key exposure |
| Apple | Unclear | 5.1.1(ix) / 3.2.1(viii): entity submission; 5.1.2(i) AI consent; policy accuracy; DPLA unread | Entity decision (L1); policy rewrite; pre-submission question |
| Google Play | Unclear | Financial features declaration; account holder is an individual; Data Safety accuracy | Same as Apple; read Distribution Agreement and User Data policy |

## Not verified (open)

DPLA full text; Google Developer Distribution Agreement and User Data policy; Anthropic DPA
text; Supabase ToS and region; Enable Banking full terms (liability, law, DPA); Alpaca Market
Data terms and IEX/Benzinga licences; Twelve Data Documentation (cache timeframes) and the
commercial pricing tab; RevenueCat pricing percentage. Nothing here was sent to any vendor.
