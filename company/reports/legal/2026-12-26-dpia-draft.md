# DPIA draft: Jade (iOS, Free + Plus launch; friends pilot with Max)

2026-12-26 · Legal (GDPR/DPO specialist) · **Issue-spotting and a draft for a lawyer. Not legal advice.** Not to be relied on, filed or sent to the DSB until a real lawyer has reviewed it (charter approval list, L4). The charter does not conflict with this brief.
Controller as of today: an individual developer, no company (D-founder-14). Entity and country undecided (L1), so "controller" below is a placeholder for that person. DPO: none appointed.
Method: code read 2026-12-26 (edge functions, `_shared/`, iOS `JadeCore`/`JadeUI`). Code wins over older reports. Not read in full: `stock-read`, `discover`, `analyze-portfolio`, `market`, `quotes`, `revenuecat-webhook` bodies (RoPA 2026-11-12 stands for those). Live Supabase and Enable Banking settings were not checked.

**General Counsel's check (2026-12-26).** Re-read in the code and confirmed: the missing ownership check, disconnect not ending the bank consent, the ungated merchant lookup, `categorize` without the holder's name, the Frankfurter call. Corrected: stock read sends no price paid (row 10); a sharing toggle exists in Settings. Policy item 5 in section 6 was fixed today. The rest rests on the specialist's reading.

**Status of R1 and R9 (2026-12-26, Security's review): OPEN.** Both code findings are confirmed. The ownership check is rated high for a public build, disconnect medium. Fixes are on `claude/co-security-d64bd1` @ 033c5705, tested with fakes only, **not deployed**. Until `bank` is deployed, read both rows as they stand. Even then, consents disconnected before the deploy stay live until they expire and cannot be found from our records.

## 1. Is a DPIA required?

**Yes. Recommended before any further real-bank user, and mandatory before public launch.** Art. 35(1) is met on the case-by-case test, and each list below points the same way.

| Test | Result | Source (read 2026-12-26) |
|---|---|---|
| Art. 35(3)(a) automated decisions with legal or similar effect | Not met. Jade scores nothing that gates a service or credit. | Art. 35(3) text, https://gdpr-info.eu/art-35-gdpr/ |
| Art. 35(3)(b) Art. 9 data at large scale | Not met today (small pilot). Inference from transactions is real, see risk R2. | EDPB Guidelines 06/2020 para 5.1: even single transactions can reveal union dues, donations, medical bills; "Most probably a DPIA will be required". https://www.edpb.europa.eu/sites/default/files/files/file1/edpb_guidelines_202006_psd2_afterpublicconsultation_en.pdf |
| Art. 35(3)(c) public-area monitoring | Not met. | same |
| WP248 rev.01 (nine criteria) | **Met: 1 evaluation/profiling** (categorising, "what you can spend", treat ideas: "economic situation, personal preferences"); **4 sensitive or highly personal** (WP248 names "financial data that might be used for payment fraud"); **8 innovative technology** (LLM on financial data). Arguable: 3 systematic monitoring (recurring bank sync), 6 combining datasets (bank + AI + shared list). Not met: 2, 5 (today), 7 (adults only; age gate unverified), 9. WP248: two criteria "in most cases" mean a DPIA. Three are met. | https://ec.europa.eu/newsroom/article29/redirection/document/47711 (PDF read as text) |
| **Austria, DSFA-V** (BGBl. II 278/2018) | **§ 2(2) Z 4 alone triggers** "jedenfalls": processing "unter Nutzung neuer bzw. neuartiger Technologien ... insbesondere durch den Einsatz von künstlicher Intelligenz". Z 1 (solely automated, negative legal or financial effect) not met. § 2(3) (two of: Art. 9 at scale, Art. 10, location, vulnerable people, dataset matching) not met. | https://www.ris.bka.gv.at/eli/bgbl/ii/2018/278/P2/NOR40209192 |
| **Germany, DSK Muss-Liste v1.1 (17.10.2018)** | **Nr. 11 fits Ask Jade**: "Einsatz von künstlicher Intelligenz zur Verarbeitung personenbezogener Daten zur Steuerung der Interaktion mit den Betroffenen oder zur Bewertung persönlicher Aspekte" (example: a system that talks to customers and processes their data by AI to advise them). | https://datenschutz-hamburg.de/fileadmin/user_upload/HmbBfDI/Datenschutz/Informationen/DSFA_Muss-Liste_fuer_den_nicht-oeffentlicher_Bereich_-_Stand_17.10.2018.pdf |
| Art. 36(1) text | Consult the authority where the DPIA "indicates that the processing would result in a high risk in the absence of measures taken by the controller". | https://gdpr-info.eu/art-36-gdpr/ |

**Not read or not verified:** EUR-Lex (timed out; Art. 35/36 taken from gdpr-info.eu, a reproduction); whether DSFA-V has been amended since 2018 (RIS page shown without a version date); whether the DSK list has a newer version than v1.1 (the search found only 2018 copies); the DSFA-AV exemption list (BGBl. II 108/2018, not re-read, Jade is unlikely to fall in it); DSB's own explanatory page; the German state DPAs' own lists. The 2026-11-12 RoPA said the DSFA-V items were unread: now read.

## 2. Description of the processing

Data subjects: app users (adults, 18+ per policy and Apple rating; no age check found in code), and **third parties named on statements and in bank lines** (payers, payees, landlords, friends). Scale: a handful of pilot users now; no volume figures exist, none invented.

### 2A. Flows that leave the phone

Basis column is **proposed**. "Retention (Jade)" is what our code does. Anthropic retention is in section 2C.

| # | Flow | Data, from, to | Purpose / basis | Retention (Jade) | Code |
|---|---|---|---|---|---|
| 1 | Sign-up / sign-in (email, Google, Apple) | Email, password, **display name** (phone to Supabase Auth); OAuth via Google/Apple | Login, 6(1)(b) | Until account deleted | Cloud.swift:173-179, 195-210; delete-account/index.ts:108 |
| 2 | Bank: list, connect, finalize | Country, bank name, return URL (phone to our function to Enable Banking). Finalize: one-time `code` returns session id and accounts (full IBAN seen in transit, only last 4 returned) | PSD2 read access, 6(1)(b) (PSD2 consent is separate) | Server stores **user id, session id, account uids** only | bank/index.ts:97-145 (IBAN :131, ledger :139); bank-callback/index.ts:21-40 |
| 3 | Bank: transactions, balances | Date, amount, counterparty, **remittance text**, bank code description, MCC (Enable Banking to our function to phone). Passes through, not stored | Show money, 6(1)(b) | In flight; platform logs unverified | bank/index.ts:147-227 (remittance :188-189), 229-270 |
| 4 | Bank: disconnect | session id; row deleted. **Consent at the bank is not ended** | Free the cap slot | Row deleted | bank/index.ts:92-95 |
| 5 | Ask Jade chat, recap check-in | Question, history, budget summary (income, fixed costs, category totals, ten latest grocery purchases, country, age band, goal). Names pseudonymised on phone. To Anthropic. Paid tiers: web search plus Alpha Vantage MCP with our key in the URL | Answer, 6(1)(b) | None (usage counter only) | AskAPI.swift:45; AskContext.swift:35-46; ask-finly/index.ts:48,75-97; prompt.ts:99 |
| 6 | PDF statement import | Statement text, country; IBAN/card/email/phone masked on phone, backstop strips email, IBAN, card. Payee names, amounts, dates remain | Import, 6(1)(b) | None | StatementImport.swift:565; parse-statement/index.ts:46,71,76; _shared/redact.ts:19-33 |
| 7 | Receipt scan | OCR text, currency, category names | Line items, 6(1)(b) | None | ReceiptItems.swift:100; parse-receipt/index.ts:47,65,71 |
| 8 | AI sorting | Shop/sender names, in/out, amounts, category names, fixed-expense labels, examples, country. **No account holder** | Categorise, 6(1)(b) | None | Categorize.swift:207; categorize/index.ts:37-38,112-126 |
| 9 | Treat idea (when Apple's on-device model is unavailable) | Surplus, cap, currency, up to 20 recent merchants with category | Suggestion, 6(1)(b) | None | JadeRootView.swift:836; suggest-treat/index.ts:46-56,66-103 |
| 10 | Stock read, Discover (Max/testers) | Symbol, public metrics, headlines; for a held stock: buy month, months held, % return, and whether the date was typed; no quantity, value or price paid (Portfolio.swift:97-111). Watchlist names | Education, 6(1)(b) | None | AiConsent.swift:24; MarketAPI.swift:125-133; stock-read header lines 25-40 (body not re-read) |
| 11 | Merchant lookup | Up to 300 normalised merchant names of **unsorted money-out items**, with the user's JWT. **No tap, no AI sheet, not tied to "Help others"**. Names are not pseudonymised | Skip an AI call, 6(1)(b) or (f) | Not stored; logs unverified | Categorize.swift:186-188; Crowd.swift:35; merchant-dict/index.ts:78-88 |
| 12 | Merchant contribute | Shop name + one of 12 base categories, only if the user said yes, only categories set by hand. Server stores a vote under `sha256(user_id\|salt)` | Shared list, **6(1)(a) consent** (off by default, asked once) | Votes kept until account deletion; public entry only at K>=5 and majority | JadeRootView.swift:912-917; Crowd.swift:98-101; merchant-dict/index.ts:31-38,91-132 |
| 13 | Plan and usage counters | User id, tier, source (`comp` for testers), per-feature counts | Fair-use limits, 6(1)(b)/(f) | None coded; deleted with account | _shared/entitlements.ts:79-110; delete-account/index.ts:102 |
| 14 | Delete account | Revoke EB sessions, delete votes, three tables, then auth user. Never logs ids | Art. 17 | n/a | delete-account/index.ts:64-111 |
| 15 | Exchange rates, direct from phone | Nothing of the user's; Frankfurter sees the IP | Currency conversion, 6(1)(f) | n/a | FX.swift:26,179 |
| 16 | Operational logs | Function name, model, token counts, searches. No user id, no prompt. Platform request logs (IP, path) unverified | Cost, ops, 6(1)(f) | Supabase default, unverified | _shared/usage.ts:15-17,42-51 |
| 17 | Market data, subscriptions (RevenueCat), TestFlight | Per RoPA 2026-11-12 rows 17-20, 23 and section 5. **No RevenueCat SDK in the iOS code found** (grep 2026-12-26), so RoPA row 20 is webhook-only today | | | MarketAPI.swift:57-123 |

### 2B. What stays on the phone
Encrypted store, AES-GCM with a PBKDF2-derived key (JadeStore.swift:63), device secret in the Keychain, this-device-only (DeviceStore.swift:86). Cloud session in the Keychain (Cloud.swift:94). AI "Allow" answers in UserDefaults, never in backups (AiConsent.swift:35). Voice transcription runs on the phone (VoiceInput.swift:22); its text then follows flow 5. Apple's on-device model for treats and sorting. Backups: passphrase-sealed `.finlybackup` (Backup.swift:13-14) and a **plain CSV export** (Backup.swift:30). Jade cannot read or recover any of it.

### 2C. Recipients and transfers (roles proposed)
Supabase (processor; region and function execution region **unverified**). Anthropic (processor, US): DPA with 2021 SCC Modules 2/3 per Anthropic support pages via a third-party summary; DPF status **sources disagree, not verified** (search 2026-12-26). Enable Banking Oy (role open: processor or independent controller, L2). Alpha Vantage and Anthropic's web search (sub-recipients of question text on paid tiers). Frankfurter. Apple. Google.
**Anthropic retention, two Anthropic pages disagree (read 2026-12-26):** the API data-retention page says prompts and outputs "are not retained by default" except for Covered Models (30 days); the models Jade calls (`claude-haiku-5-5`, `claude-sonnet-5-5`, categorize/index.ts:120, parse-receipt/index.ts:79) are not on its Covered list. The privacy-centre article says inputs and outputs are deleted "within 30 days". Both say flagged content can be kept up to 2 years, and the MCP connector is "retained according to standard policy". Sources: https://platform.claude.com/docs/en/build-with-claude/api-and-data-retention ; https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data . Do not print a number in the policy until Karan's account terms are checked.

## 3. Necessity and proportionality, per flow

| Flows | Assessment |
|---|---|
| 1, 13, 14, 16 | Needed to run accounts and limits. Display name is optional-looking but always sent: ask whether it is needed. Minimise logs. |
| 2-4 Bank | Core feature, consent at bank. Proportionate. Gaps: remittance free text passes through (not needed server-side, we only relay); `fetch_tx` and `balances` never check that `account_uid` belongs to the caller (bank/index.ts:147-150,229-232); disconnect leaves the bank consent live (:92-95). |
| 5 Ask | Needed for the feature the user asks for. Free text is the weak point (anything typed goes). Paid-tier web search and Alpha Vantage widen recipients and are not needed for launch (D-legal-6 gate). |
| 6, 7 Import | Alternative exists (CSV/Excel on device, AiConsentUI "Not now" line). Redaction is pattern-based and can miss. Proportionate with the gate. |
| 8, 9 Sorting, treat | On-device and shared-list paths come first (Categorize.swift:178-188); cloud only for the rest. Proportionate. Treat is nice-to-have: on-device first is right. |
| 10 Stock read | Public data plus a minimal position block. Proportionate. Max only. |
| 11 Lookup | Sends names with no sheet. Needed to avoid AI calls, but should be covered by the sort sheet or the sharing choice. |
| 12 Contribute | Optional, off by default, whitelisted categories, K>=5. Proportionate; consent can be withdrawn in Settings (JadeRootView.swift:1213). |
| 15 | Fine; add to the policy. |

## 4. Risks to people

L = likelihood, S = severity (low/med/high). Evidence = what exists now. Residual is my view after current measures.

| # | Risk to people | L / S | Current measures (evidence) | Residual | Further measure | Owner |
|---|---|---|---|---|---|---|
| R1 | **Bank data relayed by our server**: full transaction lists, remittance text, full IBAN in transit; breach or misuse at the function or its logs | L low, S high | JWT check (bank/index.ts:65-66); EB key server-side; nothing stored but ledger (:139); TLS | **Med** | Confirm Supabase log content and retention; stop relaying remittance if not needed; add `account_uid` ownership check against `bank_sessions.account_uids`; verify with EB docs | Security, Engineering |
| R2 | **Third parties' names and special-category inference** (pharmacy, church, party, union dues, therapist) sent to Anthropic | L med, S high | On-device masking: names become `[Person n]`, ids masked, reply unmasked (Pseudonymise.swift:6-22); merchant names, amounts, dates **still leave** (same file); sheet says masking can miss (AiConsentUI.swift:31); merchant-share list excludes health, housing, debt (merchant-dict/index.ts:31-38) | **Med-high** | Lawyer: does Art. 9 attach to inferable merchant names, and is the "Allow" sheet enough as Art. 9(2)(a) explicit consent (it is worded as an Apple permission, not a GDPR consent)? Option: a "sensitive shops" list kept out of AI calls; free-text warning | Lawyer, Engineering |
| R3 | **US transfer** (Anthropic, Alpha Vantage, web search provider, RevenueCat) | L high (it happens), S med | SCCs in Anthropic DPA per summaries; sheet names Anthropic and "US" (AiConsentUI.swift:15-45) | **Med** | Accept and file Anthropic DPA, read sub-processor list, DPF check on the official list, TIA (L8) | Lawyer, Karan |
| R4 | **AI paths that fire without a tap**: recap check-in, auto sort after import/sync, treat refresh, merchant lookup | L med, S med | One gate for every caller: refused before a request is built (Cloud.swift:282; default consent AiConsent.swift:50); recap uses `try?` so a refusal sends nothing (JadeRootView.swift:941-952); sort shows "Sort with AI" button instead (:802) | **Low** for AI; **Med** for lookup (not gated, flow 11) | Gate or disclose lookup; update policy 5.4/5.5 once D-legal-5 text is final | Engineering, Legal |
| R5 | **Prompt injection through merchant names** (statement text, bank lines, receipts) steering the model or its actions | L med, S med | Receipt and treat prompts say input is data (parse-receipt/index.ts:96; suggest-treat/index.ts:93); output sanitised (categorize/index.ts:145-150; suggest-treat/index.ts:120-129); ask actions validated and undoable (D-security-11); injection evals passed (2026-11-02 reports). Ask-finly fenced-block risk F8 is on record (2026-11-06 review) | **Low-med** | Re-run injection evals on the current build; confirm F8 fix shipped | Security |
| R6 | **Re-identification in the shared merchant list**: vote keyed `sha256(user_id\|salt)`, recomputable by anyone with the salt (merchant-dict/index.ts:94); a person-like key (coach, agent) paid by 5+ users could be published (2026-12-14 report) | L low, S med | Off by default (JadeRootView.swift:914); whitelist of 12 categories; blocked-word list (:42-47); phone filters people and own name (Crowd.swift:11-16); K>=5 and majority (:123); votes deleted on account deletion (delete-account/index.ts:97-99) | **Low** | Confirm deployed `MERCHANT_DICT_K` is >=5 (floor in code is 2, :91); keep salt secret; consider per-device pseudonym | Security |
| R7 | **Lost or stolen phone; backup files** | L med, S high | Encrypted store, Keychain this-device-only, app lock (AppLockUI.swift:21-32); passphrase backup (Backup.swift:13-14) | **Med** | The **plain CSV export** (Backup.swift:30) is unencrypted: warn at export. Policy already says no recovery | Engineering |
| R8 | **Account takeover** (email/password, Google, Apple): attacker gets AI paths, bank cap, bank fetch for linked accounts | L low, S high | JWT on every function; Keychain session; consent answers are per device so a new device asks again (AiConsent.swift:5-6) | **Med** | Check password and rate-limit settings in Supabase Auth; ownership check from R1 limits blast radius | Security |
| R9 | **Deletion gaps**: Anthropic copies; Supabase backups and logs; RevenueCat; email requests; **bank consent left open after "disconnect"**; policy promises | L med, S med | delete-account covers EB revoke, votes, 3 tables, auth user (delete-account/index.ts:86-109); live per HANDOFF.md:118 and state/security.md:9 (not re-verified); FK migration still marked "NOT RUN" (migration_2026-11-13 header) | **Med** | Redeploy for the Apple step; fix `forget_session` to end the consent; webhook must ignore deleted users (review 2026-12-13); say what Supabase backups keep (unverified); email requests need an identity check and a manual runbook | Security, Karan |
| R10 | **Wrong AI answers about money** (inaccuracy, Art. 5(1)(d)); advice drift on Discover/stock reads | L med, S med | "AI, not advice" text; Haiku-first with Sonnet redo (ask-finly/index.ts:77-79,133); actions undoable; Discover held from launch (D-legal-3) | **Low-med** | Label AI output in-app (AI Act Art. 50, L6); keep not-advice line | Legal, Design |
| R11 | **Pilot with real bank data, no Enable Banking contract** (D-founder-17): friends' accounts linked to Karan's restricted app | L high (it is happening), S med | Karan links each by hand; EB restricted mode returns only linked accounts (pilot review 2026-12-20 reading of EB docs); notice names the risk; EB Terms "Restriction of Use" unread | **Med** (a contract and lawfulness risk more than a data-leak risk) | Karan accepted this; lawyer read of EB terms (L2); no one outside the named group; stop at launch unless contract exists | Karan, lawyer |
| R12 | **Silent-party data** (people named in bank lines) with no Art. 14 notice | L high, S low-med | Names masked before AI (R2 row); EDPB 06/2020 para 4.2 supports 6(1)(f) with safeguards | **Low-med** | Lawyer: Art. 14(5)(b) reliance; one line in the policy | Lawyer |
| R13 | **Logs and error text**: function errors return `err.message` to the client; platform logs unverified | L low, S low | usage log has no ids or prompts (usage.ts:15-17); delete-account logs no ids (:113) | **Low** | Confirm log retention and IP logging in Supabase | Security |

## 5. Outcome and Art. 36

**View: on present evidence I do not see a residual risk that is clearly "high" in the Art. 36 sense, so prior consultation is probably not required for the Free + Plus launch. This is provisional and a lawyer must decide.** It rests on: local-first storage, no server copy of transactions, name masking, one consent gate on every AI call, opt-in sharing, working account deletion. It flips to "consult the DSB" if any of these stays open at launch:
1. **R2:** a lawyer concludes Art. 9 data goes to Anthropic at scale and no valid Art. 9(2) basis or exclusion can be built.
2. **R11 / L2:** bank sync launches without an Enable Banking contract, or EB turns out to be Jade's processor under terms Jade cannot meet.
3. **R3:** no workable transfer mechanism for Anthropic is confirmed.
4. **R1/R9:** the ownership check and the bank-consent revoke stay unfixed on a public build.
Max (research mode, Alpha Vantage) is out of launch scope (D-legal-6); it needs its own DPIA review before it is sold.

## 6. Policy and RoPA contradicted by code (all of them found)

| # | Document says | Code says | Fix |
|---|---|---|---|
| 1 | RoPA row 10, policy 5.4 and Annex A1: categorize reads `account_holder` | Read removed: categorize/index.ts:37-38. Phone sends no holder name | Delete A1 and the policy sentence once deployment is confirmed (Karan) |
| 2 | RoPA rows 9-16 and policy: names of people may be sent | Names become `[Person n]` on the phone (Pseudonymise.swift:6-22). Missing from the policy as a measure, and its limits are not stated | Add a plain line; state it can miss |
| 3 | RoPA row 22, policy 5.8 bracket: sharing basis open | Off by default, asked once (JadeRootView.swift:914; D-founder-33) so 6(1)(a) consent | Resolve the bracket; the withdraw toggle exists (JadeRootView.swift:1213) |
| 4 | Policy 5.8 reads as if only sharing is optional | Lookup runs automatically for every unsorted money-out merchant, ungated (Categorize.swift:186-188) | Say so |
| 5 | Policy 10 and 11: "delete-account ... not yet built or deployed" | Built and deployed v1 (HANDOFF.md:118; state/security.md:9, not re-verified); Apple step needs a redeploy | Rewrite; align with web delete page review |
| 6 | Policy 10 retention: counters "period plus 3 months"; bank ledger "30 days after consent expires" | No cleanup exists. Counter retention is an optional commented step in the migration; ledger rows are only filtered by 90 days (entitlements.ts:149-153) | Build a job or change the promise |
| 7 | Policy 5.6 "Disconnecting: we delete the connection row" | True, but the bank consent stays open to expiry; account deletion cannot revoke it (bank/index.ts:92-95; delete-account/index.ts:88) | Fix code, then keep the sentence. After a disconnect the row is gone, so a later account deletion cannot end that consent either |
| 8 | RoPA row 6: "merchant/counterparty" | Remittance text and bank-code description are also relayed (bank/index.ts:188-189) | Add to the row and policy 5.6 |
| 9 | Policy 4 login: "email and password hash, or Google" | Display name sent at sign-up (Cloud.swift:179); Apple sign-in is live (Cloud.swift:200); Apple token revoke on deletion is built | Add display name, Apple, revoke step |
| 10 | Policy 6 Anthropic retention "30 days by default" | Two Anthropic pages disagree (section 2C); flagged content up to 2 years | Replace with "per Anthropic's terms" plus the 2-year flagged line, after checking the account |
| 11 | RoPA row 20, policy 5.7 RevenueCat as a live flow | No RevenueCat SDK found in iOS code; webhook only. Testers get Max as `comp` | Mark as "when subscriptions launch" |
| 12 | Policy missing | Direct Frankfurter call from the phone (FX.swift:26); on-device voice (VoiceInput.swift:22); plain CSV export (Backup.swift:30) | Add three lines |
| 13 | Policy 5.1: paid-tier research | Still attached whenever an Alpha Vantage key exists (ask-finly/index.ts:75-84); D-legal-6 gate not yet built | Off for Plus at launch |
| 14 | RoPA F5: orphan rows, no FK | Function now deletes the three tables itself (delete-account/index.ts:102); live FK state unknown (migration not run per header) | Karan runs the read-only count query |

## 7. Open points

| # | Question | Who |
|---|---|---|
| 1 | Is a DPIA owed for the pilot already (real bank data)? I say yes, this draft is it. Sign-off and date. | Lawyer, Karan |
| 2 | Art. 9: inferable categories in merchant names and free text; is an upgraded "Allow" sheet an Art. 9(2)(a) consent? | Lawyer |
| 3 | Enable Banking: processor or controller, licence, DPA, Terms "Restriction of Use", pilot on a restricted app (L2) | Lawyer, Karan |
| 4 | Anthropic: accept DPA on Karan's account, sub-processor list, DPF on the official list, retention terms for the account, zero-retention eligibility | Karan, Lawyer |
| 5 | Supabase: region, edge-function region, backup and log retention, auth settings; DPA accepted | Karan |
| 6 | Ownership check on `fetch_tx`/`balances`; `forget_session` to revoke at EB; webhook ignoring deleted users | Security, Engineering |
| 7 | Gate or disclose merchant lookup; CSV export warning; D-legal-6 switch for Plus research | Engineering |
| 8 | Deployed values: `MERCHANT_DICT_K`, `categorize` without holder, delete-account version, FK migration state | Karan |
| 9 | Art. 35(9) views of users (pilot feedback), review triggers: new function field, vendor, market, Max launch, Android | Legal |
| 10 | Age gate and Apple 18+ answer; DPO need (Art. 37) | Lawyer |
| 11 | Controller identity and a non-personal contact address (L1, L7) | Karan |

**Not verified (summary):** Supabase region and logs; Anthropic DPF listing and sub-processors; EB role and terms; deployed secrets and function versions; client payloads of `stock-read`, `discover`; Android (on hold, not assessed); German-language policy text against this draft.
