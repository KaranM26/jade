# RoPA draft, processor list, DPIA screening and privacy-policy redline

Prepared 2026-11-12 by the GDPR/DPO specialist, Jade Co. Legal.
**ISSUE-SPOTTING AND DRAFTS ONLY. This is not legal advice.** Nothing here may be published or relied on until a real lawyer has reviewed it (charter: approval list). Country of incorporation is **undecided** and not assumed; "controller" below means whoever the controlling entity turns out to be (today the policy names Karan Mody personally, Vienna).

Charter check: no conflict with the brief. Charter non-negotiable 1 ("nothing leaves the device except the paths in the offering's data-flow section") is itself out of date against the code; see section 4 and open question 2.

Method: code read on 2026-11-12 (`supabase/functions/*/index.ts`, `_shared/`, `db/migrations/`). Client-side payload builders (what Swift/Kotlin actually put into `context`, `holdings`, `texts`) were NOT audited here; edge functions only show what they will accept. Where the server accepts more than the policy promises, I flag it.

Paths are relative to the repo root. "EF" = edge function, hosted on Supabase (Frankfurt per the policy, unverified for the Edge Function execution region; see 2.1).

---

## 0. Findings that matter most (read this if nothing else)

| # | Finding | Risk | Needs lawyer |
|---|---|---|---|
| F1 | Policy: "The only thing held on our servers is your login account." Code holds 4 more personal-data tables (`bank_sessions`, `entitlements`, `usage_counters`, `merchant_votes`) keyed on the user id or a re-derivable hash. | High (inaccurate Art. 13 info) | Review of rewrite |
| F2 | `analyze-portfolio` receives **quantity and buy price per holding** (`analyze-portfolio/index.ts:42`). Policy's narrowing sentence ("never receives how many shares you hold") is true only for `stock-read`. The policy implies holdings quantity never leaves; it does, for Max Portfolio Pulse. | High | Yes |
| F3 | "Receipt ... processed entirely on your device ... only the extracted text ... is sent": receipt text and categorize/discover/suggest-treat/analyze paths are not described. `ask-finly` sends a free-text `context` plus chat history to Anthropic and can attach web search and the Alpha Vantage MCP (`ask-finly/index.ts:41,75`). | High | Yes |
| F4 | `merchant_votes.device_hash` is SHA-256(user_id + one secret salt) (`merchant-dict/index.ts:90-91`). Anyone holding the salt can recompute it for any user, so it is **pseudonymous, not anonymous** (Art. 4(5)). "k-anonymous" applies to the public dictionary only. Merchant keys can be sole-trader or person names despite the filter. | Med | Yes |
| F5 | No FK to `auth.users` and no deletion code on `bank_sessions`, `entitlements`, `usage_counters` (`db/migrations/migration_2026-07-17_entitlements.sql`): deleting the auth account leaves orphan rows. Art. 17 and the policy's "full account deletion" promise are not met by code. No retention period exists for any table. | High | Partly (retention periods) |
| F6 | Android: ML Kit sends usage/performance metrics to Google even though recognition is on-device (Google ML Kit terms, checked 2026-11-12). Karan accepted this on 2026-11-02 on condition the policy discloses it; it does not. Android also has no own-name detector, while the policy says own name is redacted. | High until fixed | No (copy) / Yes (wording) |
| F7 | Policy and Terms still say "beta", browser/web language ("inside your browser"), AES-256 in browser; product is now native with paid IAP via RevenueCat. No RevenueCat, Apple, Google Play disclosure. | Med | Yes (consumer terms) |
| F8 | All EFs return `Access-Control-Allow-Origin: *` and `revenuecat-webhook` auth is a plain shared secret compare (`revenuecat-webhook/index.ts`, `!==`). Not a GDPR text issue; pass to Security for Art. 32 evidence. | Low | No |

---

## 1. Record of processing activities (Art. 30 draft)

Controller block to complete (Art. 30(1)(a)): entity UNDECIDED; contact currently modykaran079@gmail.com; DPO: none appointed (likely not mandatory at this scale, Art. 37, unverified; open question 9); EU/AT representative: not needed if established in the EU, depends on L1.

Common to every row: data subjects = Jade app users (natural persons, adults; age gate not found in code, open question 10). "Third-party individuals" in free-text paths = payees named on statements.

Legend: Basis = **proposed**, to be confirmed by a lawyer. Transfer: "SCC?" = non-EU recipient, mechanism must be checked per section 2. Retention "none coded" = no deletion or expiry logic found.

### 1A. Off-device paths (edge functions)

| # | Activity | Data categories | Purpose | Legal basis (proposed) | Recipient / processor | Third-country transfer? | Retention | Code anchor |
|---|---|---|---|---|---|---|---|---|
| 1 | Account login (Supabase Auth, email/password or Google) | Email, password hash, Google identity, auth timestamps, IP in auth logs (unverified) | Authenticate; the user id keys every server row | Art. 6(1)(b) contract | Supabase (processor); Google if Google sign-in (independent controller for its own sign-in) | Supabase: EU region, group US/SG, see 2.1; Google: US | Until account deleted; Supabase backup retention unverified | Supabase-managed (`auth.users`), not in repo. JWT check at `ask-finly/index.ts:26`, `bank/index.ts:65` |
| 2 | Bank list | `country` (2 letters) | Show banks | 6(1)(b) | Enable Banking | Finland/EU (unverified) | Not stored | `bank/index.ts:97-101` |
| 3 | Bank connect | `bank_name`, `country`, `redirect_url`, derived `valid_until` (89 days), random `state` | Start PSD2 consent (user consents at bank) | 6(1)(b). PSD2 explicit consent is a separate PSD2 concept, not the GDPR basis (EDPB 06/2020; see 6.1) | Enable Banking (see 2.3 for role) | EU (unverified) | Not stored by Jade | `bank/index.ts:103-117` |
| 4 | Bank callback redirect | `code`, `state`, `error` query params, forwarded to `com.karan.finly://` | Return user to app | 6(1)(b) | Supabase (EF request logs) | See row 1 | Supabase function logs, period unverified | `bank-callback/index.ts:22-27` |
| 5 | Bank finalize | `code` -> Enable Banking returns session id, accounts (uid, name, **masked IBAN last 4**, bank, currency, type). Written to server: `bank_sessions` row | Create consent, count connections for plan cap | 6(1)(b) (cap = contract term); 6(1)(f) for abuse limit | Enable Banking; Supabase | EU (unverified) | `bank_sessions`: none coded (deleted on `forget_session` only) | `bank/index.ts:118-145` |
| 6 | Bank fetch transactions | Request: `account_uid`, `date_from`. Response (passes through the EF to the device, **not stored**): date, merchant/counterparty, amount, currency, MCC, booking dates, external id. Counterparty names may identify third persons. | Show/categorise transactions | 6(1)(b) | Enable Banking -> Supabase EF (in transit) -> device | EU (unverified) | In-flight only; EF logs not verified to exclude | `bank/index.ts:147-` |
| 7 | Bank session forget | `session_id` | Free cap slot | 6(1)(b) | Supabase | see row 1 | Row deleted | `bank/index.ts:91-95` |
| 8 | `bank_sessions` table | `user_id`, `session_id`, `account_uids[]`, `created_at` | Connection cap (3 Plus / 5 Max) | 6(1)(b), 6(1)(f) | Supabase | see row 1 | **none coded; no FK to auth.users** | `bank/index.ts:139`; `db/migrations/migration_2026-07-17_entitlements.sql` |
| 9 | Ask Jade chat (AI) | `question`, `context` (device-built summary: budget figures, category totals, pantry, holdings per policy), `history`, `kind`, `lang`. Free-text, so may contain anything the user types, incl. names or health/religion by inference | AI assistant | 6(1)(b) (feature the user requests). Art. 9 not intended; free text may leak special categories: user-initiated, minimise (open question 5) | Anthropic (see 2.2); if research question: Anthropic web search and Alpha Vantage MCP | US (Anthropic) -> check | Anthropic API retention: unverified/conflicting (2.2). Jade: none (usage counts only) | `ask-finly/index.ts:41,75,83` |
| 10 | Categorize | `merchants[]` (name, side, amount, index), `categories`, `country`, `fixed_expenses` (label, amount), `account_holder` **(user's own name)**, `examples` | AI categorisation | 6(1)(b) | Anthropic | US | none | `categorize/index.ts:37,111` |
| 11 | Parse statement | `text` / `texts[]`: statement text with IBAN/card/email stripped on device (+ server backstop: email, IBAN, card only). Remains: dates, amounts, payee names, **other numbers, addresses, employer name** | Import transactions | 6(1)(b) | Anthropic | US | none | `parse-statement/index.ts:46,76`; `_shared/redact.ts:16-34` |
| 12 | Parse receipt | `text` (OCR), `currency`, `categories`. Shop, items, possibly loyalty/payment remnants | Receipt line items | 6(1)(b) | Anthropic | US | none | `parse-receipt/index.ts:47,71` |
| 13 | Stock read | `symbol`, market metrics, headlines, trend block, `currency`, `lang`; **if held:** `position` {basis, month, months_held, pct} | Per-stock AI read | 6(1)(b) | Anthropic | US | none | `stock-read/index.ts:177,224`; privacy comment lines 25-40 |
| 14 | Analyze portfolio (Pulse) | `holdings[]` {symbol, name, **qty, buy_price, current_price**}, `watchlist`, `budget_context` (<=1500 chars), `prev_review` (<=4000 chars of prior report), `currency`, `lang`. Anthropic web search + Alpha Vantage MCP attached | Portfolio review | 6(1)(b) | Anthropic; Alpha Vantage via MCP (key in URL, `analyze-portfolio/index.ts:106`) | US | none | `analyze-portfolio/index.ts:33,42,77,81,106` |
| 15 | Discover | Public tickers + names from watchlist, `lang`. Watchlist reveals interests only | Related instruments | 6(1)(b) | Anthropic | US | none | `discover/index.ts:41-57,81` |
| 16 | Suggest treat | `surplus` (clamped 0-5000), `cap`, `currency`, `recent_merchants` (names + categories), `lang` | Treat suggestion | 6(1)(b) | Anthropic | US | none | `suggest-treat/index.ts:46-50,66` |
| 17 | Quotes | `symbols` (<=25 tickers) | Prices | 6(1)(b). Tickers alone are not personal, but the **set of tickers per authenticated user + IP** is, to the vendor only if per-user attribution exists; calls come from Supabase's IPs, so low | Alpaca, Twelve Data, Alpha Vantage (processors of Jade, or independent; see 2.4) | US (all three, unverified) | Cache only | `quotes/index.ts:93,144,181,227-231` |
| 18 | Market data (history, fundamentals, news, search) | `op`, `symbols`, search `keywords` (free text typed by the user, `market/index.ts:319`) | Charts, headlines | 6(1)(b) | Alpaca, Twelve Data, Alpha Vantage | US | Cache | `market/index.ts:150,181,207,271,319,392` |
| 19 | Entitlement read | `user_id` from JWT | Gate paid features | 6(1)(b) | Supabase | see row 1 | n/a | `entitlement/index.ts`; `_shared/entitlements.ts:80` |
| 20 | RevenueCat webhook (incoming) | RevenueCat sends `app_user_id` (= Supabase user id), product id, entitlement ids, expiry ms, event type, transfer ids. The webhook body likely carries more (price, store, country; unverified; code reads only the listed fields) | Grant/revoke paid tier | 6(1)(b); 6(1)(c) for accounting records | RevenueCat (see 2.5); Apple/Google as stores | RevenueCat US (unverified) | `entitlements` row: none coded | `revenuecat-webhook/index.ts:60-100` |
| 21 | Merchant dictionary lookup | up to 300 normalised merchant keys | Skip AI call | 6(1)(b) | Supabase | see row 1 | none | `merchant-dict/index.ts:75-83` |
| 22 | Merchant dictionary contribute | <=100 items {merchant key (3-40 letters), whitelisted category}; EF computes `device_hash` | Crowd categorisation | 6(1)(a) consent **or** 6(1)(f) with LIA. Opt-in recommended (open question 4). Nothing in policy; code does not show a consent toggle (client not audited) | Supabase | see row 1 | `merchant_votes`: none coded | `merchant-dict/index.ts:86-132` |
| 23 | Edge-function logs | Per-call: function, model, token counts, searches (no user id, no prompt) via `JADE_USAGE`; platform request metadata (IP, user agent, path) kept by Supabase, unverified | Cost control, ops | 6(1)(f) | Supabase | see row 1 | Supabase default, unverified | `_shared/usage.ts:38-50` |

### 1B. Server tables

| Table | Columns (personal in bold) | Purpose | Basis | Retention | Anchor |
|---|---|---|---|---|---|
| `auth.users` (Supabase) | **email, password hash, provider identity** | Login | 6(1)(b) | Until deletion | Supabase-managed |
| `bank_sessions` | **user_id, session_id, account_uids[]**, created_at | Cap | 6(1)(b)/(f) | none coded; no FK | `migration_2026-07-17_entitlements.sql`; `bank/index.ts:139` |
| `entitlements` | **user_id**, tier, source, expires_at, updated_at | Paid access | 6(1)(b) | none coded; no FK. Accounting records may need 7 years (BAO s.132 AT / AO s.147 DE, unverified: lawyer) | same migration; `revenuecat-webhook/index.ts:66-98` |
| `usage_counters` | **user_id**, metric, period, count | Fair-use limits per AI feature | 6(1)(b)/(f) | none coded; no FK | same migration; `_shared/entitlements.ts:101,126` |
| `merchant_votes` | merchant_key, category, **device_hash** (pseudonym), updated_at | Crowd votes | see row 22 | none coded | `migration_2026-07-02_merchant_dict.sql`; `merchant-dict/index.ts:106` |
| `merchant_dictionary` | merchant_key, category, votes (k>=5, majority) | Public mapping | n/a if truly aggregate, but merchant keys that are persons could be personal data | n/a | `merchant-dict/index.ts:121` |
| `market_cache` | symbol, kind, data (public market data) | Cost control | not personal | TTL in code | `quotes/index.ts:239,310`; `market/index.ts:86,101` |
| `bank_connections` and other legacy tables | **user_id, iban_masked, bank**, etc. | Legacy pre-local-first schema | n/a | **Verify they do not exist in the live project** | `db/migrations/migration_2026-06-12_bank.sql` |

### 1C. On-device (not in RoPA scope if the controller never receives it, but list for completeness)

Encrypted local store (transactions, holdings, chat history, profile incl. optional age band); iOS Keychain/Face ID key; Android ML Kit OCR (row F6/2.6). The household exemption does not apply to Jade, but Art. 4(2) "processing" by the controller does not occur for data it never receives (lawyer to confirm this local-first reading; see open question 1).

---

## 2. Processor / recipient list

Roles are **proposed**. Where I could not read the vendor's own terms I say "unverified". Checked on 2026-11-12.

### 2.1 Supabase (database, Auth, Edge Functions)
- Role: processor (Supabase DPA incorporated in its terms).
- Hosted: Frankfurt (eu-central-1) is an available region; GDPR doc warns backups, logs, edge-function execution and sub-processors may affect residency. Jade's actual project region and where EF code runs: unverified (check dashboard).
- Transfer: DPA defines the 2021/914 SCCs; Supabase's FAQ says transfers to Singapore/US run under SCCs. Third-party blog claims clause 12.2 makes acceptance equal to signing: unverified.
- Sources: https://supabase.com/legal/dpa ; https://supabase.com/legal/privacy-resources/data-residency-and-transfers-faq ; https://supabase.com/docs/guides/security/gdpr-compliance (all checked 2026-11-12 via search snippets only, pages not read in full).
- Sends: everything in rows 1-8, 19-23, plus every EF request in transit.

### 2.2 Anthropic (Claude API)
- Role: processor under Anthropic Commercial Terms, which incorporate its DPA by reference (search snippet, 2026-11-12; https://www.anthropic.com/legal/commercial-terms).
- Hosted / transfer: US presumed; SCCs inside the DPA: **unverified** (only a third-party explainer claims it). DPF status: unverified.
- Retention: sources **conflict** (30 days vs 7 days since 14 Sep 2025); Anthropic docs say some models require 30-day retention. Do not write a number into the policy until read from https://platform.claude.com/docs/en/build-with-claude/api-and-data-retention (checked 2026-11-12, only snippets). The current policy claim "not stored by us ... not used to train" must be tied to this.
- Not-used-for-training default for API data: per docs snippet, 2026-11-12; wording to be confirmed.
- Sends: rows 9-16. Web search tool and Alpha Vantage MCP are server-side tool calls made by Anthropic on Jade's behalf: the user's query text can reach a search provider and Alpha Vantage. Sub-processor chain must be checked in Anthropic's sub-processor list (unverified).

### 2.3 Enable Banking Oy (PSD2 AIS)
- Role: **unclear**. Plausibly a processor for Jade (a Nomentia sub-processor list dated 2025-02-17 names it as a sub-processor for bank API connections; one third-party source) but as a licensed AISP it may be an **independent controller** for the data it retrieves for the user (EDPB treats the AISP as controller of its own AIS processing). This depends on L2 (is Jade the AISP's agent or its customer?). Do not state a role in the policy until L2 is settled.
- Hosted: Finland/EU presumed; sub-processors (e.g. Google Cloud per The Paypers profile): unverified. https://enablebanking.com/privacy (is for its website/Control Panel only, checked 2026-11-12).
- Licence: sources differ; FIN-FSA register entry not found. Policy currently says "a licensed account-information service provider": **unverified**; do not publish until verified.
- Sends: rows 2-7. Needs their DPA/ToS and sub-processor list from Karan's contract.

### 2.4 Market-data vendors: Twelve Data, Alpaca, Alpha Vantage
- Role: Jade sends only public tickers and symbol-search keywords. Probably not "personal data" in isolation; the vendor sees Supabase's IP and Jade's API key, not the user. Treat as **recipient/supplier**; DPA not strictly required if no personal data (lawyer to confirm). The Alpha Vantage MCP path (`analyze-portfolio:106`, `ask-finly`) is invoked by Anthropic with Jade's key.
- Hosting/DPF/SCC for all three: **unverified** (no source read). US presumed.
- Watch: free-text `keywords` (`market/index.ts:319`) is user-typed; low risk.

### 2.5 RevenueCat
- Role: processor for end-user data per RevenueCat's own GDPR page; developer must disclose in its policy. https://www.revenuecat.com/gdpr (checked 2026-11-12, via search snippet).
- DPA: versions Dec 2025 and a June 2026 one exist; read the current one: https://revenuecat.com/dpa .
- Hosting / DPF / SCC: **unverified** (could not find a DPF certification entry).
- Receives from the app: app user id (= Supabase user id), store receipt/purchase info, IP, device/OS (unverified). Sends Jade: row 20. Because the user id is the Supabase auth id, RevenueCat sees the same pseudonym as Jade.

### 2.6 Google ML Kit (Android on-device OCR, `com.google.mlkit:text-recognition` 16.0.1, bundled)
- Anchor: `native/android/app/build.gradle.kts:34`; `gradle/libs.versions.toml:15`.
- Google's terms: input data and results are processed on device and not sent to Google; ML Kit **sends metrics on performance and usage of the APIs** and may contact Google servers for fixes and models; **developers must tell users** about this. https://developers.google.com/ml-kit/terms (checked 2026-11-12).
- Role: Google = independent controller for those metrics (unverified; Google terms do not name the role). Transfer: US/group, DPF/SCC unverified.
- Karan accepted telemetry on 2026-11-02 on condition of disclosure. Not yet in policy.
- Google Play Data safety form must match (Play console, outside repo).

### 2.7 Apple (App Store, StoreKit, TestFlight, Sign in / iCloud if used)
- Role: independent controller for App Store/TestFlight/IAP; recipient of nothing Jade sends beyond the app itself. Apple's TestFlight privacy page: https://www.apple.com/legal/privacy/data/en/test-flight/ (fetched 2026-11-12).
- Jade receives from Apple: purchase status via RevenueCat; TestFlight tester data (section 5). Transfer: not Jade's.
- Note: native iOS has no Apple privacy manifest evidence in this read (not in scope; Security to check required-reason API declarations).

### 2.8 Google Play (store, Play Billing)
- Role: independent controller for billing and distribution. Data safety form is a duty of the developer. Source for form requirements not fetched: unverified.

---

## 3. DPIA screening (Art. 35)

**Answer: a DPIA is required. Treat as mandatory before launch, bank sync and AI paths in scope.**

Reasoning (WP248 rev.01 criteria, used by both national lists; EDPB-endorsed; source not re-fetched, unverified here, well known):
1. Financial data = highly personal ("sensitive" in WP248 sense even though not Art. 9) - met.
2. Data on vulnerable people? Not shown. Consumers only; age gate unknown.
3. Innovative technology: generative AI applied to financial data; on-device OCR - arguably met.
4. Evaluation/profiling: categorisation, budget "what you can spend", treat suggestions, portfolio review - met in a soft form.
5. Large scale: **not met today** (beta, Vienna cohort). It may be at launch. Not required by itself when two other criteria are met.
Two or more criteria usually means a DPIA (WP248). Two met on any reading.

Lists:
- **Austria, DSFA-V** (BGBl. II Nr. 278/2018, in force 10 Nov 2018, DSB list of processing that always needs a DPIA; § 2 numbered criteria): the criteria follow WP248; I could confirm the instrument and its logic via the DSB Erläuterungen but **could not read the numbered items of § 2**. RIS: https://www.ris.bka.gv.at/eli/bgbl/ii/2018/278/P2/NOR40209192 ; DSB: https://dsb.gv.at/sites/site0344/media/downloads/erlaeuterungen_zur_dsfa-v.pdf (both checked 2026-11-12, snippets only). The DSFA-AV whitelist (BGBl. II 108/2018) is the opposite list: Karan should confirm Jade falls under none of its exemptions (unlikely). **Unverified whether any DSFA-V item names personal-finance apps.**
- **Germany, DSK "Muss-Liste" for the non-public sector** (adopted by DSK 2018-06-06, v1.1 dated 2018-10-17, on the DSK/Landes-DPA sites; state DPAs also publish their own). https://datenschutz-hamburg.de/fileadmin/user_upload/HmbBfDI/Datenschutz/Informationen/DSFA_Muss-Liste_fuer_den_nicht-oeffentlicher_Bereich_-_Stand_17.10.2018.pdf (checked 2026-11-12, snippet only; list contents not read). Whether current: unverified. Examples named in search: scoring, behaviour analysis.
- Even if neither list names Jade, both lists are non-exhaustive: the case-by-case test under Art. 35(1) and WP248 applies.
- Mitigating: local-first, no persistent server copy of transactions, k-anonymity, redaction on device. These go into the DPIA as measures, not as a reason to skip it.

**DPIA outline (headings only)**
1. Description of processing: scope, purposes, data flows (use section 1A), recipients, retention, technology (local store, edge functions, LLM).
2. Necessity and proportionality: basis per purpose; minimisation (pre-send redaction; clamped fields; Haiku/Sonnet choice); accuracy; storage limitation; information; rights; processors; transfers.
3. Risk assessment (likelihood x severity to data subjects): (a) re-identification from statement text sent to the LLM after redaction fails; (b) payee/third-party data (Art. 14 for people named on statements); (c) LLM output errors on financial matters (inaccuracy, Art. 5(1)(d)); (d) prompt/response retention at the AI vendor; (e) transfer to US; (f) loss of the sole copy (device-bound key, no recovery: availability risk, Art. 32); (g) device compromise; (h) bank consent data in transit through Jade's EF; (i) pseudonym linkage in `merchant_votes`; (j) orphan rows after account deletion; (k) special categories inferred from merchants (health, religion, trade union) or typed free text; (l) minors.
4. Measures: technical (AES-256 local store, keychain, redaction on device + backstop, JWT-gated EFs, k>=5, salt secret), organisational (no analytics policy, vendor DPAs, retention schedule, deletion job, incident process Art. 33/34, 72 h).
5. Residual risk and decision; consultation with the DSB (Art. 36) only if high residual risk remains.
6. Stakeholder views (Art. 35(9)): test cohort feedback.
7. DPO advice (or reasons none) and sign-off; review trigger (new EF field, new vendor, new market, Android name detector).
8. Annexes: RoPA, processor DPAs, transfer impact assessments, redaction test results, AI-vendor retention evidence.

---

## 4. Policy redline (`web/privacy.html`, 5 Sep 2026)

Replacement text is plain English and **placeholder-only until entity, vendor DPAs and retention are confirmed**. `[brackets]` = to fill.

### 4.1 Intro paragraph (line 32)
- Quote: "your financial data stays on your own device ... It leaves your device only momentarily - when you ask the AI a question or sync a bank - and even then we never store it."
- Wrong: data also leaves for statement import, receipts, categorisation, stock reads, portfolio review, treat suggestions, discover, market lookups and merchant contributions (`categorize/index.ts:37`, `parse-statement`, `parse-receipt`, `analyze-portfolio:33`, `suggest-treat:46`, `discover:41`, `merchant-dict:86`). "We never store it" is true of Jade's database for these paths (no writes found) but not of Anthropic, whose retention is unverified; and Jade does hold other personal data (F1).
- Replace: "Your financial data is kept on your device, encrypted. It leaves your device only when you use a feature that needs a server: asking Jade a question, importing a statement or receipt, connecting a bank, and a few lookups. Each is listed in 'Where your data goes' below. Jade does not keep a copy of your transactions on its servers. Some of the companies that process a request may keep it for a short time; we name them below."

### 4.2 "What we collect" (line 35)
- Quote: "The only thing held on our servers is your login account..."
- Wrong: also `bank_sessions` (`bank/index.ts:139`), `entitlements` (`revenuecat-webhook/index.ts:66`), `usage_counters` (`_shared/entitlements.ts:101`), `merchant_votes` (`merchant-dict/index.ts:106`).
- Replace: "On our servers we keep: (1) your login (email and password hash, or Google sign-in identity); (2) your plan (Free, Plus or Max), its expiry and how you subscribed, so we can unlock the features you paid for; (3) a count of how many times you used each AI feature this month, to apply fair-use limits; (4) if you connect a bank, an ID for the bank connection and the account IDs under it, so we can enforce the limit on connections; (5) if you choose to share merchant categories, see 'Merchant names'. We do not keep your transactions, balances, budgets, holdings or chat history on our servers. [Retention: ... deleted when you delete your account, or after N months.]"

### 4.3 "Where data lives" (line 38)
- Quote: "inside your browser ... The only thing on our servers is your login account, held by Supabase Auth in the European Union (Frankfurt, Germany)."
- Wrong: product is native; server tables beyond Auth (F1); Frankfurt claim covers Auth/DB, **EF execution region and Supabase group transfers unverified** (2.1).
- Replace: "Your data is stored in encrypted form on your phone; the key is kept in the phone's secure storage and never leaves it. Our servers are run by Supabase, [in the EU (Frankfurt)]. Supabase is part of a group that also operates outside the EU; where data is transferred outside the EU it is under the EU Standard Contractual Clauses."
- Same sentence, "Receipt and statement files you scan are processed entirely on your device and are never uploaded; only the extracted text, with account identifiers removed, is sent": file itself stays on device (true by `parse-*` receiving text only: `parse-receipt/index.ts:47`; `parse-statement/index.ts:46`). Incomplete: say what the text still contains (payee names, amounts, dates, possibly other numbers or addresses) and that it goes to Anthropic (section 4.8).

### 4.4 "Bank connections" (line 41)
- Quote: "Enable Banking Oy, a licensed account-information service provider under PSD2 ... stored only on your device ... never in our database."
- Wrong/incomplete: (a) licence status **unverified** (2.3); (b) transactions pass through Jade's Supabase edge function in transit (`bank/index.ts:147-`), not just "your device and your bank"; (c) the server stores the session id and account ids (`bank/index.ts:139`); (d) "revoke at any time in the app": check the app does it (client not audited).
- Replace: "Bank access runs through Enable Banking Oy [licence details verified by Legal]. You give consent at your bank; it is read-only and expires after about 90 days. Your transactions pass through our server on their way to your phone, but are not saved there. We save only the connection ID and the account IDs of the connection, to apply the limit on connections that comes with your plan. Enable Banking [processes this as our processor / as an independent controller] see their privacy notice [link]."

### 4.5 "AI features" (lines 44-45)
- Quote: "a summary of the relevant financial data (budget figures, category totals, pantry items, holdings) is sent ... This happens per request, is not stored by us, and is not used by Anthropic to train models."
- Wrong: (a) Anthropic's own retention is unverified/conflicting (2.2); "not stored" cannot cover them; (b) the sent data includes free-text questions and chat history (`ask-finly/index.ts:41`), your own name (`categorize/index.ts:37 account_holder`), fixed-expense labels, and for Portfolio Pulse **quantities and buy prices** (`analyze-portfolio/index.ts:42`); (c) research questions let Anthropic's web search and Alpha Vantage run on your query (`ask-finly/index.ts:75`; `analyze-portfolio:104-106`); (d) "narrower per-stock read" sentence is correct for `stock-read` only (`stock-read/index.ts:31-37`) but placed so it reads as if all stock AI is that narrow; (e) the AI Act duty to tell users they are talking to an AI applies from 2 Aug 2026 (see 6.3), which an in-app label, not the policy, satisfies.
- Replace: "Jade's AI features are provided by Anthropic. When you use one, your device sends that request to our server, which passes it to Anthropic: [list per feature below]. We do not store the request or answer. Anthropic [keeps API requests for up to N days for safety and abuse checks, then deletes them / retention to be confirmed] and does not use API data to train its models [source]. Anthropic is in the USA; transfers rely on [mechanism]. The assistant is an AI, not a person, and its output is not financial advice. What each feature sends: Ask Jade - your question, chat history and a summary of your budget; for questions about markets it may search the web and query a market-data service. Statement import - the statement text with account numbers, card numbers, emails and phone numbers replaced. Receipts - the receipt text. Categorising - merchant names and amounts, your own name, and your recurring-expense labels. Treat ideas - recent merchant names and categories, and your spare budget. Stock reads - public market data about the stock and, only for a stock you hold, your percentage return and the month you bought. Portfolio review (Max) - your holdings including shares held and buy price, and a budget summary. Discover - tickers on your watchlist."

### 4.6 "Statements and receipts" (line 49)
- Quote: "your own name where it appears as the account holder"
- Wrong: Android has no own-name detector yet (company/state/legal.md gap 5; Android name-mask replacement undecided); server backstop covers only email, IBAN and card (`_shared/redact.ts:16-34`). Also: "photos are processed by an on-device OCR engine": true on Android via ML Kit; ML Kit sends usage metrics to Google (section 4.9).
- Replace (until Android is fixed): "On iPhone, Jade also replaces your own name where it appears as account holder. On Android this is not yet done: your name may appear in the text sent for reading." Preferred fix: ship the detector or do not send the holder line; then delete this sentence.

### 4.7 "What we never do" (line 52)
- Quote: "There are no analytics trackers or third-party advertising scripts in the app."
- Wrong/incomplete: Android ML Kit metrics to Google are third-party usage telemetry (ML Kit terms, 2026-11-12); RevenueCat SDK collects purchase and device data; the web page itself loads Google Fonts (line 7-9) which transmits the visitor IP to Google (LG Muenchen I, 3 O 17493/20 of 20 Jan 2022, from memory, unverified; lawyer). "We do not train AI models on it": fine for Jade; say vendors' position separately.
- Replace: "We do not sell your data, share it for advertising, or use it for marketing, and the app has no analytics or advertising trackers of our own. Two services built into the app do receive technical data: RevenueCat (to manage subscriptions) and, on Android, Google's text-recognition component (see below). Host the web fonts ourselves." (Fonts: engineering fix.)

### 4.8 Missing section: Merchant names (crowd dictionary)
- Evidence: `merchant-dict/index.ts:86-132`.
- Add: "To categorise shops without asking an AI every time, Jade can share, from your phone, the name of a business and the category you gave it (for example 'Billa - groceries'). We send no amounts, dates or account details and we filter out names that look like transfers or people. We store one vote per device, using a scrambled version of your account ID that we can recompute, so a vote is linked to you in principle but is not visible to anyone else. A name becomes part of the shared list only when at least [5] separate users agree. You can [switch this off in Settings / delete your votes by emailing us]. [Basis: consent, if opt-in]."
- Caveat: "k-anonymous" and "scrambled" claims need engineering to confirm opt-in/out exists in both apps; and decide whether `device_hash` should be unlinkable (rotate/destroy salt, or key HMAC by device) for F4.

### 4.9 Missing section: Android text recognition
- Evidence: `native/android/app/build.gradle.kts:34`; Google ML Kit terms 2026-11-12.
- Add: "On Android, Jade reads photos and scans with Google's ML Kit text-recognition, built into the app. The image and text are processed on your phone and are not sent to Google. ML Kit does send Google technical information about how the component performs and is used (metrics), as described in Google's terms [link]. We do not control or receive that information. Google [is an independent controller of it]."

### 4.10 Missing section: Subscriptions and purchases
- Evidence: `revenuecat-webhook/index.ts:60-100`; RevenueCat docs.
- Add: "Plus and Max are bought through the App Store or Google Play. Apple or Google handles payment; we never see your card. We use RevenueCat to manage subscriptions: it links your purchase to your Jade account ID and tells us your plan and expiry. RevenueCat [is our processor, located ..., transfer mechanism ...]. We keep a record of your plan and its expiry [for N years]."

### 4.11 Missing section: Market data
- Evidence: `quotes/index.ts:93,144,181`; `market/index.ts:150,181,207,271,319`.
- Add: "Prices, charts and headlines come from Alpaca, Twelve Data and Alpha Vantage. We send only public stock symbols and search words you type, from our server, not your phone, so these providers do not receive your account or device details."

### 4.12 "Your rights" (line 55)
- Quote: "access, correct, export, or delete ... within 30 days. ... lodge a complaint with the Austrian Data Protection Authority."
- Wrong/incomplete: (a) GDPR time limit is one month (Art. 12(3)), "30 days" is shorter in some months and longer in others - say "one month"; (b) code has no deletion routine for server tables (F5); (c) missing rights: restriction, objection (Art. 21, needed if row 22/23 use legitimate interest), withdrawal of consent, data portability scope, right not to be subject to automated decisions (Art. 22: not triggered on current evidence); (d) complaint authority depends on the user's residence: DSB for AT, the competent Land authority for DE, Slovenia's IP RS, Denmark's Datatilsynet (charter table); (e) contact is a personal Gmail address; (f) the local data is not controllable by Jade - say so.
- Replace: "You have the right to access, correct, delete, restrict and export your data, to object to processing based on our legitimate interests, and to withdraw consent at any time. We reply within one month. Most of your data lives only on your phone, so you control it there; for data we hold (your login, plan, usage counts, bank connection IDs, merchant votes) write to [address]. You can complain to the data protection authority where you live or work; in Austria that is the Datenschutzbehoerde (dsb.gv.at)."

### 4.13 "Beta notice" (line 58) and "Contact" (line 61)
- Quote: "encrypted transport, hashed credentials, server-side API secrets" ; "Data controller: Karan Mody (Jade), Vienna".
- Incomplete: controller identity depends on L1; Art. 13(1)(a) needs full identity and contact; Art. 13(1)(b) DPO contact if any; missing: legal bases per purpose (Art. 13(1)(c)), recipients (13(1)(e)), transfers and safeguards (13(1)(f)), retention (13(2)(a)), right to withdraw/complain (13(2)(c)-(d)), whether providing data is a contract requirement (13(2)(e)).
- Add a "Legal bases and retention" table (copy from section 1) and "Transfers outside the EU" para naming Anthropic, RevenueCat, Alpaca, Twelve Data, Alpha Vantage, Google, with mechanism per vendor once checked.

### 4.14 Not on the page at all
- Children/age (open question 10); automated-decision statement; security measures Art. 32 summary; changes-to-policy clause with date; language (DE version needed for AT/DE launch - Art. 12(1) intelligibility; German for German-speaking consumers is the safe course, lawyer).

---

## 5. TestFlight / beta tester note (Vienna cohort)

Source: Apple, "TestFlight & Privacy", https://www.apple.com/legal/privacy/data/en/test-flight/ (fetched 2026-11-12; the page's own date was reported as 27 Jan 2025 by a search snippet).

What a cohort adds, as Apple states it:
- Apple collects tester name and email, invitation type and status, install/session/crash counts, device model and OS, symbolicated crash logs, and for feedback: screenshots, comments, battery level, connection type. IP is used to approximate location for region-restricted apps.
- Apple shares this with the developer; the developer may use it to improve its app and related products but **may not share it with a third party** ("not permitted to share this information with a third party").
- Retention at Apple: beta feedback one year; crash and usage data "until bugs are resolved". Access/deletion requests go to the developer.
- Public-link joiners: email and name are not visible to the developer (confirmed on the English page text as fetched).
- Testers cannot opt out of crash/usage collection (per search summary of Apple's page; confirm wording).

So Jade (as the "Application Provider") becomes a controller of: tester email/name, feedback text and screenshots (which can show financial data), crash logs, plus any contact it holds from recruiting. Screenshots in feedback may show real transactions: advise testers to use demo/sample data.

Legal basis (proposed): tester email and invitation, 6(1)(b) (participation agreement) or 6(1)(f) (legitimate interest in quality testing, documented LIA); feedback content, 6(1)(f) or 6(1)(a) if it is voluntary and optional; interviews/recordings, 6(1)(a) consent. Do not treat the tester as an employee or a minor. Lawyer to decide; no Art. 9 data should be requested.

If testers use the real backend (Supabase, Anthropic, Enable Banking) they are ordinary users and sections 1-4 apply in full, including paid-tier comps (`entitlements.source = 'comp'|'trial'`, see `_shared/entitlements.ts`). Recommendation: a closed beta uses the same privacy notice as production (this report's redline), not a separate weaker one.

**Short tester notice must say** (plain English, one screen, German + English):
1. Who we are and how to contact us (entity UNDECIDED, so fill after L1).
2. What we receive via Apple: name/email (unless public link), crash logs, usage counts, and anything you type or screenshot in TestFlight feedback. Please do not include real account numbers or other people's data in screenshots.
3. Why: to fix bugs and improve Jade; basis: [legitimate interest / your agreement].
4. We will not share it with anyone else (Apple's rule) and will keep feedback for [N months] after the beta ends.
5. The app itself: link to the full privacy notice, with a note that your finance data stays on your phone except for the features listed there.
6. Rights and how to ask (access, deletion, objection; contact), plus the right to complain to the DSB.
7. Participation is voluntary; you can leave TestFlight at any time and ask us to delete your feedback.
8. If we run interviews or record sessions: ask separately, with consent, say where recordings are stored and for how long.
9. No payment and no reward conditional on data. If rewards are planned, flag as tax/competition-law question.

Also: any feedback form outside TestFlight (Google Form, email) creates a new processor (not Google Forms unless a DPA is in place) - prefer TestFlight feedback or e-mail only, and add it to the RoPA.

---

## 6. Open questions for a real lawyer

6.1 PSD2 vs GDPR: confirm GDPR basis for bank data is Art. 6(1)(b) with PSD2 "explicit consent" kept separate (EDPB Guidelines 06/2020 on PSD2/GDPR interplay, https://www.edpb.europa.eu , not re-read: unverified), and whether Enable Banking is processor or independent controller (L2).
6.2 Does the "local-first, we never receive it" position hold up when the data passes through Jade's own edge functions (bank transactions, statement text, AI context) and is logged by the platform? Where does Jade's controllership of in-transit data start and end? (Also relevant to charter non-negotiable 1, which is stricter than what the code does.)
6.3 AI Act: Art. 50(1) chatbot disclosure appears to apply from 2 Aug 2026 and was not delayed by the Digital Omnibus (secondary sources: Goodwin 2026-08, https://www.goodwinlaw.com/en/insights/publications/2026/08/alerts-technology-dpc-eu-ai-act-transparency-obligations-now-in-force ; Jones Walker; checked 2026-11-12). Confirm against the Official Journal text and the Art. 50(2) marking carve-out (to 2 Dec 2026), and whether Jade is a "provider" or "deployer".
6.4 Merchant dictionary: consent vs legitimate interest; is a salted-hash vote that Jade can recompute "anonymous"? Is a merchant key that equals a sole trader's personal name personal data? Should salt be destroyed or votes keyed per device?
6.5 Special categories: merchants and free-text questions reveal health (pharmacy), religion, union dues, sexual orientation by inference. Do Art. 9 duties attach (CJEU C-184/20 and C-252/21 on inference)? Does the chat need an Art. 9(2)(a) explicit-consent gate?
6.6 Third parties on statements: payee and sender names go to Anthropic. Art. 14 notice impossible/disproportionate (Art. 14(5)(b))? Is the household/personal exemption extended to users, leaving Jade as the sole controller?
6.7 Transfers to Anthropic, RevenueCat, Alpaca, Twelve Data, Alpha Vantage, Google: for each, is there DPF certification or SCCs, and is a TIA needed? (None verified in this pass.)
6.8 Retention schedule and deletion: set periods for `entitlements` (tax/accounting duties: AT BAO s.132 / DE AO s.147, 7 vs 10 years: unverified), `bank_sessions`, `usage_counters`, `merchant_votes`; engineering to add FK cascade or deletion job (F5).
6.9 DPO mandatory under Art. 37(1)(b)/(c) (large-scale regular monitoring? or financial data at scale) or DSG s.5/BDSG s.38? Appoint voluntarily?
6.10 Minors: minimum age, any gate, German-language and Austrian parental-consent rules (Austrian age of digital consent is 14, DSG s.4(4), unverified).
6.11 Controller identity and Impressum: who is "we" once L1 is decided; EU representative needs; whether a personal Gmail may remain the privacy contact.
6.12 Is a DPIA needed before the Vienna TestFlight, or before public launch only? (Recommended: before any real-bank user.)
6.13 The DSFA-V § 2 text and the DSK Muss-Liste contents were not read in this pass; confirm no listed category (e.g. credit scoring-like profiling) is triggered.
6.14 The policy's Google Fonts embed (privacy.html lines 7-9): whether to self-host (LG Muenchen I 3 O 17493/20, from memory, unverified).
6.15 Consumer-terms and IAP issues (withdrawal right, auto-renew disclosure) are out of this report's scope; carried as L5.

---

Files read: charter, `company/state/legal.md`, `web/privacy.html`, `product/offering-2026-10.md` s.4, all 15 `supabase/functions/*/index.ts` (payload parsing and fetch hosts; bodies skimmed), `_shared/entitlements.ts`, `_shared/usage.ts`, `_shared/redact.ts`, four `db/migrations/*`. Not read: client code that builds payloads, `web/terms.html`, Supabase dashboard (region, log retention, backups). No file other than this one was written.
