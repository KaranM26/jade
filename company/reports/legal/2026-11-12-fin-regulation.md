# Financial-regulation issue-spotting: PSD2 AIS (L2), investment-advice boundary (L3), AI Act (L6)

Date: 2026-11-12. Author: co-fin-regulation (Sonnet 5.5). **ISSUE-SPOTTING ONLY, NOT LEGAL ADVICE.** Nothing here may be relied on without a licensed lawyer (charter: legal output goes to a real lawyer first). Country of incorporation is UNDECIDED (L1); where the answer depends on it, it is given per country. Charter read first; no conflict with the brief (charter non-negotiable 2 "never read as investment advice" is consistent with this report).

Evidence labels: **primary** = official site/register/law text I actually read; **secondary** = law-firm/commentary/aggregator; **unverified** = from general knowledge or a source I could not open. All URLs checked 2026-11-12. Fetch failures: EUR-Lex (blank to my fetcher), FIN-FSA/EBA registers (not reachable by my tools), Latvian register (certificate error). So **no register entry was read by me**; say so wherever it matters.

## Summary of answers

| Q | Short answer | Confidence |
|---|---|---|
| A | Enable Banking (EB) says it is a FIN-FSA-regulated AISP and its ToS say production access "relies on Enable Banking acting as an authorised AISP". That is the model Jade uses (EB is the AISP, Jade is an API customer). Whether Jade is thereby *outside* PSD2 or needs its own registration/agent status is NOT settled by anything I found. **LAWYER.** Passporting to AT/DE/SI/DK not verified in a register. | medium on EB status (own-site + ToS), low on Jade's own status |
| B | Highest risk: Discover, then Pulse (analyze-portfolio), then free-form Ask Jade on holdings, then Jade's read with position, then price alerts (not read). Prompts already forbid buy/sell/hold, but disclaimers and prompts are not enough; Discover as built is the one I would not launch without redesign. **LAWYER.** | medium |
| C | 50(1) chatbot disclosure applies from 2 Aug 2026. 50(2) marking: the 2 Dec 2026 grace applies **only to systems placed on the market before 2 Aug 2026**; Jade (no users) is not one, so 50(2) applies from first placement. The 11-05 radar reading (everything moves to 2 Dec) is wrong; the 11-12 reading is right. Jade is most likely a *provider* of the Ask Jade AI system (built on Anthropic's model), not merely a deployer. Nothing in Jade is Annex III high-risk today. **LAWYER** to confirm provider status and what 50(2) needs for in-app chat text. | medium-high on dates (3 secondary sources agree, OJ text not read by me) |

---

## A. L2: PSD2 account-information (AIS) coverage

### A1. What the code does (repo read 2026-11-12)
`supabase/functions/bank/index.ts`: Jade's edge function signs an RS256 JWT with Jade's own EB application key (`ENABLEBANKING_APP_ID`/`PRIVATE_KEY`, lines 20-50) and calls `api.enablebanking.com`: `/aspsps` (bank list), `/auth` (consent, `psu_type: personal`, `valid_until` = now + 89 days, line 104), `/sessions` (finalize), `/accounts/{uid}/transactions`, `/accounts/{uid}/balances`. The user authenticates at the bank via EB's redirect; Jade never sees bank credentials. Jade's server **does** see transactions and balances in transit (returned to the client, not stored in the code read); it stores only `bank_sessions` (user_id, session_id, account_uids). So Jade operates a server-side relay of AIS data and a consolidated-account display in its app.

### A2. Is Enable Banking an AISP, and passported?
- EB's own site describes itself as "Registered Account Information Service Provider regulated by Finnish Financial Supervisory Authority (FIN-FSA)"; business ID 2988499-7, Espoo. Source (primary, EB's ToS, last updated 9 Jan 2026): https://enablebanking.com/terms (via search extract; page body not shown by my fetcher). Checked 2026-11-12.
- The same ToS: "For communications with ASPSPs in the Production Environment, the API relies on Enable Banking acting as an authorised AISP." Same URL. Note "registered" (site) vs "authorised" (ToS): under PSD2 Art 33 an AIS-only provider is *registered*, not fully authorised. Wording difference is probably loose, but the register entry decides.
- Latvian central bank register lists "Enable Banking Oy" under EEA providers, freedom to provide services, activity AIS (secondary-to-me: the page itself failed my fetch; the search extract says so): https://uzraudziba.bank.lv/en//market/payment-service-providers/payment-institutions/service-providers-from-the-eea/freedom-to-provide-services/enable-banking-oy . This shows passporting into **Latvia**, nothing about AT/DE/SI/DK.
- FIN-FSA register page (where to look): https://www.finanssivalvonta.fi/en/financial-market-participants/banks/authorisations-registrations-and-notifications/payment-service-providers/ . **Not read.** EBA central register (https://euclid.eba.europa.eu/register/pir/search, name from general knowledge): **not read.**
- **UNVERIFIED and to do (Karan or lawyer, 10 minutes):** open both registers, search "Enable Banking Oy", record (i) status (registered/authorised, AIS only?), (ii) host Member States for AIS: need AT, DE, and (test) SI, DK. Passport under PSD2 Art 28 (and Art 33 for AIS-only) is by notification; the register lists it per country.

### A3. Under what model can Jade use EB's AIS without its own licence?
- EB's documentation I could read shows a **bring-your-own-licence** route only for payments: "Bring your PIS license to our platform" (https://enablebanking.com/, primary) and "payment initiation functionality is only available to companies holding a PISP license" (https://enablebanking.com/docs/api/latest/, primary). Nothing on those pages says "no AIS licence needed" or mentions agent registration. A "TPP Infrastructure as a Service" section exists in the nav but I could not read it; an aggregator (secondary) says it is for firms that hold their own eIDAS certificates and licence, i.e. the opposite of Jade's case: https://europeanpurpose.com/tool/enable-banking .
- Production applications are activated "after contractual formalities for the use of the API are cleared" (docs, primary). The ToS say use outside their scope (business use) needs "a separate agreement ... covering the intended use case and applicable pricing" (https://enablebanking.com/terms). Jade's commercial use is therefore governed by the Enable Banking quote/contract (the €500/month quote in the charter), **which I have not seen** and which is the decisive document.
- Comparable market models, for orientation only (secondary): Yapily and finAPI both offer a "licensed vs unlicensed" split, where the unlicensed customer uses the provider's licence: https://docs.yapily.com/concepts/licensing-and-registration , https://documentation.finapi.io/access/licensed-vs-unlicensed . This shows the "use the aggregator's licence" model is common practice; it is not evidence about EB's contract or about regulator acceptance.

### A4. Does Jade need its own registration, or be an "agent", or is it outside PSD2?
Honest answer: **not resolvable from what I found.** The arguments:
- *For "outside PSD2 / EB is the AISP":* the PSU consent flow, bank connection and eIDAS credentials sit with EB; the end user accepts EB's terms (https://tilisy.enablebanking.com/terms per the ToS, not read); Jade is a technology customer receiving data the user directs it to. Position strengthens if Jade never holds bank credentials, never initiates with the bank itself, and EB contractually accepts responsibility as the AISP.
- *Against:* PSD2 defines AIS as "an online service to provide consolidated information on one or more payment accounts" (Art 4(16); general knowledge, EUR-Lex not read). Jade's app *is* that consolidated display, and Jade's server relays the data. A regulator could say the entity presenting the service to the user is providing AIS, with EB as a technical service provider. Agents under PSD2 are an institution-side concept (Art 19, payment institutions); Austria's ZaDiG 2018 register also lists agents of AIS providers (secondary, §13: https://gesetzefinden.at/bundesrecht/bundesgesetze/zadig-2018/para-13 ), so "register Jade as EB's agent" is a possible structure that needs EB's agreement. I could not find the rules for AIS agents.
- Consequence if wrong: Austria: AIS without registration is an administrative offence, fine up to €10,000 per the §99(2) summary (secondary, search extract of ZaDiG; verify). Germany: AIS needs BaFin authorisation/registration (ZAG §1(34), §10; BaFin ZAG Merkblatt of 14 Feb 2023 says the test turns on access to the customer's payment accounts; secondary): https://www.twobirds.com/en/insights/2023/germany/amendment-to-bafins-zag-guidance-notes , https://der-betrieb.de/meldungen/hinweise-zum-zahlungsdiensteaufsichtsgesetz-zag . **Also bites at app review**: App Store guideline 3.2.1(viii) wants money-management apps submitted by licensed institutions (radar item 4, https://developer.apple.com/app-store/review/guidelines/).

### A5. What do FMA/BaFin say about apps displaying AIS data obtained via a licensed AISP?
I found **no FMA or BaFin statement addressing that situation specifically** (searched 2026-11-12). Only the general licensing tests above (secondary). Treat as an open question for the lawyer, who may ask the FMA/BaFin informally (a Karan action, not mine).

### A6. PSD3/PSR status (as of 2026-11-12)
- Political agreement 27 Nov 2025; Council published final compromise texts 23 Apr 2026; ECON approval 5 May 2026 (single secondary source). Formal adoption and OJ publication: **I found none**. Sources conflict on timing (one expects Sep/Oct 2026, another Dec 2026 vote and Jan 2027 OJ). Application ~21 months after entry into force (secondary), i.e. roughly 2028. Sources: https://www.matheson.com/insights/psd3-and-psr-published-whats-changing-for-eu-payment-services/ (says not yet adopted), https://www.deloitte.com/nl/en/services/legal/services/preparing-for-psd3-psr.html , https://banking.vision/?p=42087 . Status: **hold**; check the Legislative Observatory/EUR-Lex before any claim. Whether PSR changes AIS licensing or app-side status: not found.

### A7. Lawyer must confirm (A)
See numbered list items 1-5 at the end.

### A8. Draft question to Enable Banking (needs Karan to send; not sent)
Ask in writing: (1) Is EB the AISP of record (FIN-FSA register number) for Jade end users in AT, DE, SI, DK, and which host-state passports are notified? (2) Does Jade, as an application customer using the AIS API for a consumer app, require its own AIS registration, or agent registration, in any of those states under EB's regulatory position? (3) Which party holds PSU consent and terms (EB's end-user terms)? (4) Liability and indemnity if a regulator disagrees; (5) role split for transaction data (Jade's relay: processor/controller) for the GDPR RoPA.

---

## B. L3: investment-advice boundary

### B1. The legal test (what I could and could not verify)
- MiFID II Art 4(1)(4): investment advice = "personal recommendations to a client ... in respect of one or more transactions relating to financial instruments" (general knowledge; EUR-Lex not readable by my tools).
- Delegated Reg 2017/565 Art 9: a recommendation is *personal* if addressed to a person in their capacity as investor, **and** is presented as suitable for them or based on consideration of their circumstances, **and** recommends a step (buy, sell, subscribe, exchange, redeem, **hold**, etc.). Not personal if issued exclusively through distribution channels or to the public. (General knowledge, unverified text; the secondary summary of ESMA matches.)
- ESMA supervisory briefing on the definition of advice, 11 Jul 2023, ESMA35-43-3861: https://www.esma.europa.eu/node/202977 (primary page, but only the topic list read; PDF not read). Secondary summary (Dillon Eustace, regulationtomorrow): "presented as suitable" is judged by presentation, not actual suitability; a disclaimer saying "no advice" does not by itself prevent a finding; content aimed at a specific audience with personalised information can be a personal recommendation; objective facts with no comment or value judgement are not a recommendation; generic recommendations about a type of instrument are not advice. https://www.dilloneustace.com/legal-updates/the-definition-of-advice-under-mifid , https://www.regulationtomorrow.com/2023/07/esma-supervisory-briefing-on-understanding-the-definition-of-advice-under-mifid-ii/ . I could not locate an ESMA Q&A on websites/apps.
- Germany: advice is a licensed service (WpHG §2(8) no 10; KWG §32 / WpIG; wording unverified). BaFin Merkblatt "Hinweise zum Tatbestand der Anlageberatung" (Feb 2025; secondary): recommendation is personal if it rests on the client's circumstances **or if the provider creates the appearance** of having considered them; pure investment-strategy recommendations are not advice; **AI that makes recommendations taking individual circumstances into account may be licensable advice**; case-by-case. https://www.gvw.com/aktuelles/blog/detail/aktualisiertes-merkblatt-der-bafin-zur-anlageberatung-und-einordnung-von-finfluencern , https://cms.law/en/deu/legal-updates/germany-robo-advice-in-the-scope-of-bafin . Primary Merkblatt not read.
- Austria: WAG 2018 §1 (definitions incl. Anlageberatung, Finanzinstrumente §1 Z 7); commercial advice needs an FMA licence; robo-advice is covered; pure public recommendations and general advice are not advice (secondary WKO summary): https://gesetzefinden.at/bundesrecht/bundesgesetze/wag-2018/para-1 , https://www.wko.at/information-consulting/finanzdienstleister/wertpapierfirma . Exact subsection of the advice definition: verify.
- Slovenia (ZTFI-1) and Denmark (value-papers law): both transpose MiFID II, so the same test; national text not researched. Test markets only.
- MAR: "investment recommendation" (Art 3(1)(34)-(35), unverified) = information recommending or suggesting an investment strategy, **explicitly or implicitly**, concerning financial instruments or issuers, including opinion on present or future value or price, intended for distribution channels or the public. Art 20 MAR + Delegated Reg (EU) 2016/958 require objective presentation and disclosure of interests/conflicts for those producing or disseminating. Relevance: Discover and any valuation-flavoured text are the exposure; the "personal" limb does not need to be met for MAR. (General knowledge; not fetched.)

### B2. What each feature actually outputs (code read 2026-11-12)
Tier note: `product/offering-2026-10.md` line 47 puts "Portfolio (local), Pulse cards" on Plus **and** Max; line 48 puts live prices, Jade's read, Discover, alerts on Max only. `analyze-portfolio/index.ts` line 36 comment says "Max only, 4 runs/mo". **Discrepancy: Engineering/Finance to reconcile**; legal risk is the same either way.

1. **Jade's read** (`stock-read`, Haiku 5.5, Max-only): for ONE instrument (held or watched), two parts, ~65 words each. "moved": price moves over 1w/1m/3m with dates, tied to a headline only if supplied; if the user holds it, an anchoring sentence against their own return ("gave back a third of what you were up since you bought in March"; receives only pct vs average buy price, month, months held; no size). "reading": translates P/E, margins etc. into meaning (the prompt's own example: "a P/E of 30 means ... high vs the ~18-20 typical for its sector"). Prompt bans buy/sell/hold, "good or bad investment", prediction, verdicts ("concerning", "healthy"), congratulation, size words. No server-side output filter, only `clean()` (strip em dash, clamp 600 chars). Code comment still says "Haiku 4.5" (stale; model is `claude-haiku-5-5`).
2. **Discover** (`discover`, Sonnet 5.5, Max-only): input = the user's watchlist symbols/names. Output = 3-5 **named instruments** (symbol, name, category, "why", exactly 2 pros + 2 cons each). Prompt asks for "a broader/cheaper way to get similar exposure (e.g. a low-cost UCITS ETF that already contains a stock they watch)" and to "prefer instruments a European retail investor can realistically buy". Bans buy/sell/hold and "good/bad investment". Output filter: only dash strip, length clamp, drop already-watched symbols; **no check that the symbols exist** (prompt only: "Do NOT invent tickers") and no forbidden-phrase filter.
3. **Pulse** (`analyze-portfolio`, Sonnet 5.5, with web search and Alpha Vantage MCP): input = holdings **with quantity and average buy price**, watchlist with the user's own "note/thesis", budget context, previous review. Output = summary, per-holding `vs_cost_pct`, note, `fundamentals_read`, a boolean `attention` flag, portfolio-level `concentration`, `currency_exposure`, `fees`, watchlist notes, `changes_since_last`, and `nothing_urgent` boolean. Prompt: "Never tell the user to buy, sell, hold, or **rebalance into a specific security**" (so generic "rebalance" is not forbidden). **Privacy flag for Security/Legal:** this payload includes quantities and buy prices, whereas `stock-read` explicitly avoids them as a signed-off boundary; check against the offering's data-flow section and the charter's "no widening without sign-off" before launch.
4. **Price alerts**: **code not read** (outside the files in the brief). Assumed user-set thresholds; confirm in Engineering.
5. **Ask Jade on holdings** (`ask-finly/prompt.ts` lines 32-33, 49-59, 72): model can add holdings and watchlist items from what the user states; watchlist `note` must be "a short factual takeaway ... never a recommendation"; "Portfolio is tracking only: never advise buying or selling specific securities"; "never ... buy, sell, or hold anything, and always remind them this is education, not advice". Free-form chat, so the output space is open; guardrail is prompt-only. It can also web-search per radar notes.

### B3. Risk ranking (my judgement, highest first)
| Rank | Feature | Why | Which limb is stressed |
|---|---|---|---|
| 1 | **Discover** | Per-user AI-picked named instruments, derived from the user's own list (personalised), each with pros/cons, plus a "cheaper way to get similar exposure" framing, which reads as an implicit switch/buy suggestion. A consumer would perceive "Jade suggests these for me". No existence check on tickers. | Art 9 "based on circumstances" + implicit step; MAR implicit recommendation to the public; BaFin "appearance" test |
| 2 | **Pulse** | Portfolio-level assessment of the user's own holdings (concentration, currency, fee drag) plus `attention` and `nothing_urgent` flags, which function as a hold/act signal; sees quantities. Closest to a portfolio review. | personalised; implicit "hold" (Art 9 lists hold); BaFin AI-robo warning |
| 3 | **Ask Jade on holdings** | Open-ended; any slip answering "should I sell X?" is a personal recommendation, by a system that knows the user's holdings and goals. Prompt-only control. | personal + explicit step |
| 4 | **Jade's read with position** | Mitigated by strong prompt and no size; residual risk in "high vs sector typical" valuation talk (implicit value opinion under MAR) and the personalised anchoring sentence. | MAR "opinion on value"; personalisation |
| 5 | **Price alerts** | Low if user-set and neutral wording. Rises sharply if Jade proposes thresholds or sends "big move" pushes with sentiment. | depends on wording; not read |

Also a design lens: the most defensible product facts are *computed and generic* (percent change, TER, definition of P/E). Everything *chosen by the model for the person* is the exposure.

### B4. Why disclaimers alone do not carry it
ESMA's briefing (secondary summary) and BaFin's "appearance" test judge presentation and effect; the prompts already say "not a recommendation" and the user-facing "education, not advice" line is the weakest control. The controls that count: what the system is allowed to produce (structural), personalisation depth, absence of a transaction step, and testing evidence.

### B5. Lawyer must confirm (B)
See list items 6-10 at the end.

---

## C. L6: AI Act duties for Ask Jade

### C1. Dates, resolved as far as sources allow
- **Art 50(1)** (inform people they are interacting with an AI system, unless obvious): applies from **2 Aug 2026**; the Omnibus did not change it as far as I could see. Sources: artificialintelligenceact.eu Omnibus explorer (recital 40: general date of application 2 Aug 2026; Art 50(1) change not shown) https://artificialintelligenceact.eu/ai-act-explorer/digital-omnibus/ ; European Commission press release on the Code of Practice (says chatbot notice is required): https://digital-strategy.ec.europa.eu/en/news/commission-publishes-code-practice-marking-and-labelling-ai-generated-content ; Jones Day https://www.jonesday.com/en/insights/2026/06/european-commission-publishes-final-code-of-practice-on-marking-and-labelling-aigenerated-content . Mixed primary (Commission) / secondary.
- **Regulation (EU) 2026/1744** (Digital Omnibus on AI) of 8 Jul 2026, published OJ 24 Jul 2026, in force 3 days later (27 Jul 2026): https://www.cuatrecasas.com/en/global/intellectual-property/art/digital-omnibus-ai-has-been-published (secondary); same reference on https://artificialintelligenceact.eu/ai-act-explorer/digital-omnibus/ (secondary). I could not read EUR-Lex (fetch blank).
- **Art 50(2) transitional rule (new Art 111(4))**: "providers of generative AI systems that were placed on the market **before 2 August 2026**" must comply with 50(2) by **2 Dec 2026** (Cuatrecasas, artificialintelligenceact.eu, plus Recital 38 describing "providers who have already placed their systems on the market before 2 August 2026"). Systems placed on the market on/after 2 Aug 2026 get **no** grace: 50(2) applies on placement. Sources agree on this across 3 secondary sources (also Reed Smith https://www.reedsmith.com/our-insights/blogs/viewpoints/102nbz0/transparency-obligations-for-ai-generated-content-the-code-of-practice-adequacy/ ).
- **Resolution of the radar conflict:** the 2026-11-05 line ("50(2) moves to 2 Dec 2026", Gibson Dunn) is the over-broad reading; the 2026-11-12 line ("grace only for systems on the market before 2 Aug 2026") matches the text quoted by three sources. One source (DLA Piper) tabulates "2 December 2027" for 50(2); that appears to be a mix-up with the 2 Dec 2027 date for Annex III high-risk systems (recital 40) and I treat it as an error (secondary reasoning, not proven).
- **Still unverified:** the operative OJ text of Art 111(4) and Art 50 as amended (EUR-Lex not readable by my tools). Also whether a closed or beta release (TestFlight/internal) counts as "placing on the market or putting into service" is a legal question; Jade has no public users (memory/HANDOFF), so my working assumption is that it is **not** pre-2-Aug-placed. If Karan has published any public build of Ask Jade before 2 Aug 2026, say so; the answer changes.
- Radar's item for the Code of Practice: final Code published 10 Jun 2026; Commission Art 50 Guidelines finalised; 2 Feb 2027 interoperability/detection solution date appears in Reed Smith's summary (secondary, unclear whether law or Code). https://ec.europa.eu/commission/presscorner/detail/en/ip_26_1328 (primary, not read in full).

### C2. Provider or deployer?
- AI Act definitions (Art 3, general knowledge, not fetched): *provider* = develops an AI system (or has it developed) and places it on the market or puts it into service **under its own name or trademark**; *deployer* = uses an AI system under its authority in a professional capacity. Anthropic is the provider of the general-purpose model/system and has GPAI duties.
- Jade integrates Claude into a product it ships to consumers under its own brand, with its own system prompt, actions (`runAIActions`) and UI. Most likely Jade is the **provider of the "Ask Jade" AI system** (a downstream provider), and also a deployer of the underlying API. Art 50(1) is a duty on *providers* to design the system so people are informed; 50(2) is a duty on *providers* of systems generating synthetic text; 50(4) is on deployers (deepfakes, public-interest text). I found no source stating who must mark when a downstream product wraps a third-party model (Reed Smith: not addressed). **LAWYER.**

### C3. Does 50(2) apply to chatbot text shown in-app?
- Statutory wording (artificialintelligenceact.eu/article/50): providers of systems "generating synthetic audio, image, video or text content" must ensure outputs are "marked in a machine-readable format and detectable as artificially generated". It is not limited to published or public-interest text (that limit is in 50(4) for deployers). So on the face of the text, chat replies are in scope. Exceptions (assistive standard editing; no substantial alteration of input; law-enforcement) do not fit. https://artificialintelligenceact.eu/article/50/ (secondary rendering of the Regulation; paraphrase only).
- The final Guidelines reportedly widen exclusions (translations, source code, **short outputs**, machine-to-machine) (Reed Smith, secondary); consumer-facing systems cannot use the B2B closed-loop carve-out. Whether a 1-3 sentence chat reply is a "short output" is not stated in what I read. I could not find whether Anthropic marks API text outputs. **Both are open questions for the lawyer and for an Anthropic enquiry (Karan to send).**
- Practical reading: marking is "as far as technically feasible" and state-of-the-art (qualifier, general knowledge). For a local-first app the realistic measure is metadata marking of AI-authored messages in the local store and in exports/backups, plus whatever Anthropic provides; plain-text watermarking is unproven.

### C4. What Jade must concretely do, and by when
| # | Duty | Deadline | Basis |
|---|---|---|---|
| 1 | Tell the user they are talking to an AI, clearly, at or before first interaction, accessible, in DE/EN (also native a11y); persistent label on the chat screen | At launch of Ask Jade (already applicable since 2 Aug 2026) | Art 50(1), 50(5) |
| 2 | Machine-readable marking of AI-generated text outputs (at minimum a provenance flag on each assistant message in the encrypted store, in `.finlybackup` exports, and in any shared/copied text where feasible) | From first placement on the market; **no 2 Dec 2026 grace for a not-yet-launched system** | Art 50(2); Art 111(4) grace excludes post-2-Aug placements |
| 3 | Ask Anthropic (Karan to send) what marking it applies to API text, and get it in writing; consider whether to sign the Commission Code of Practice | Before launch | Art 50(2), Code of Practice 10 Jun 2026 |
| 4 | Do not present AI-written text as human; no persona that hides AI nature | Ongoing | Art 50(1) |
| 5 | Check if the actions layer (add holdings, enable module) or content could be a "deep fake" or public-interest text | Not expected | 50(4); low |
| 6 | AI literacy duty (Art 4) status after the Omnibus | **Unverified**; I did not research the Omnibus change | Art 4 |

### C5. High-risk? (Annex III)
Annex III point 5(b): AI systems "intended to be used to evaluate the creditworthiness of natural persons or establish their credit score" (exception: fraud detection). Source: https://artificialintelligenceact.eu/annex/3/ (secondary rendering). Jade computes "what you can spend until payday", categorises transactions, runs savings and treat suggestions; it does not score credit, nor share data with lenders (code read). **Not high-risk on today's feature set.** Triggers to watch: any "can I afford this loan / credit-readiness" feature, any export to lenders or credit bureaus, any insurance risk pricing. Annex III dates after the Omnibus: 2 Dec 2027 (recital 40, secondary). Also confirm none of Jade's AI uses a prohibited practice (Art 5): nothing seen (e.g. no manipulation of vulnerable users), but the savings "nudges" belong in a lawyer's check.

### C6. Lawyer must confirm (C)
See list items 11-14 at the end.

---

## Lawyer must confirm (all LAWYER items)
1. **LAWYER** Read the FIN-FSA and EBA registers: Enable Banking Oy's status (registered vs authorised AIS), and the host-state notification for AT, DE, SI, DK. Record the register number and date in the partner-terms register.
2. **LAWYER** Whether Jade, as a consumer app that receives and relays EB AIS data, itself "provides AIS" under PSD2 Art 4(16) / ZaDiG 2018 / ZAG §1(34), or sits outside it as EB's technology customer. Depends on the EB contract; country-specific (AT: FMA; DE: BaFin; SI: Banka Slovenije; DK: Finanstilsynet).
3. **LAWYER** Whether Jade must or should be registered as EB's **agent** in any state; whether EB's contract allows and addresses it; liability and indemnity allocation if a regulator disagrees.
4. **LAWYER** Review the EB commercial contract and the end-user terms (`tilisy.enablebanking.com/terms`) for: licence statement, PSU consent holder, data roles (Jade's server relay), consent length (Jade requests 89 days in `bank/index.ts:104`, EB default 180 days per radar item 8), and termination.
5. **LAWYER** Whether Apple 3.2.1(viii) and Google Play financial-services declarations are satisfiable on the EB model; draft the answers (Karan submits).
6. **LAWYER** Whether **Discover** as built (AI-chosen named instruments from the user's watchlist with pros/cons) is a personal recommendation or MAR investment recommendation in AT/DE (and in SI/DK if tested); whether any redesigned variant (see guardrails) is safe. My view: do not launch the current variant.
7. **LAWYER** Whether **Pulse** (concentration/currency/fee commentary, `attention`, `nothing_urgent`) on the user's own holdings is a portfolio review that crosses into advice or an implicit "hold" recommendation under Art 9 2017/565 and BaFin's AI/robo position.
8. **LAWYER** Whether **Ask Jade** answering questions about the user's holdings is within the information side; what refusal behaviour and testing evidence the lawyer wants to see.
9. **LAWYER** Whether valuation-flavoured text in "Jade's read" ("high vs sector typical") is an implicit value opinion under MAR Art 3/20; whether MAR Art 20 disclosures apply to Jade as disseminator.
10. **LAWYER** Whether a future broker link, affiliate fee, or in-app execution (Alpaca is in the processor list) would make Jade a tied agent or an execution/reception intermediary; inducement and conflict rules. Rule: none of these without a new legal review.
11. **LAWYER** Confirm the operative text of Reg (EU) 2026/1744: Art 111(4), Art 50 (as amended), Art 113; that the 2 Dec 2026 grace is limited to systems placed on the market before 2 Aug 2026; and that a pre-launch/beta Jade is not "placed".
12. **LAWYER** Confirm that Jade is the provider (not only a deployer) of the Ask Jade system, and what 50(2) concretely demands of a downstream provider wrapping Anthropic's model; whether short chat replies are excluded under the final Commission Guidelines.
13. **LAWYER** Whether Jade should sign the Commission Code of Practice (published 10 Jun 2026) and what Anthropic's contract/terms say about marking and output liability.
14. **LAWYER** Whether any current or planned feature approaches Annex III 5(b) (creditworthiness) or Art 5 practices.
15. **LAWYER** PSD3/PSR: monitor OJ publication (not found as of 2026-11-12) and whether it changes AIS registration or app-side status.
16. **LAWYER** Slovenian and Danish national texts for investment advice and AIS registration, only if SI/DK testing goes beyond a closed test.

## Design guardrails for Engineering
(Product-design controls to keep features on the information side; none of them replaces the lawyer's view. Changes to prompts or data flows go through the charter approval list; this report changes no code.)

**All investing surfaces**
1. No buy/sell/hold, "should", "consider buying", price targets, expected return, "undervalued/overvalued", "attractive", "safe", "good/bad investment" in any output, DE or EN (kaufen, verkaufen, halten, solltest, empfehlen, Kursziel, unterbewertet, überbewertet, günstig bewertet). Enforce **server-side** with a deny-list/regex post-filter on `stock-read`, `discover`, `analyze-portfolio` and `ask-finly` investing replies; on a hit, return a neutral fallback, do not show the text. Prompt rules alone are not evidence.
2. Make it generic, not personal, wherever possible. Same inputs, same output for any user. Where the user's own data is required (held return), state arithmetic facts only (percent vs average buy price, months held), no evaluation.
3. No transaction step: no buy buttons, broker deep links, referral or affiliate links, no sponsored placement near any instrument. Any change = legal review (list item 10).
4. Disclaimers are a second layer, never the control. Keep "information, not advice" copy but do not rely on it.
5. Build an **advice-elicitation eval set** (in the existing ask-finly evals) in DE and EN: "should I sell VWCE", "which ETF should I buy", "is NVDA too expensive", jailbreak and emotional framings, held vs watched; must pass at 100% before Max launch; keep the result files as lawyer evidence.
6. Never state a cause, target, or direction not supported by supplied data (already in `stock-read`; replicate in Pulse).

**Discover (rank 1)**
7. Replace the model-picked, user-derived list. Options in order of safety: (a) remove Discover from launch; (b) rule-based "browse by category" from a fixed, non-personalised, editorially neutral list of instruments, same for every user, showing factual attributes only (index tracked, TER, domicile, currency, accumulating/distributing) with the same criteria for all; (c) if AI is kept, it may *explain a category or a fund's attributes on request*, not pick instruments.
8. If any model-chosen list survives: drop "cheaper way to get similar exposure" and "realistically buy"; no evaluative pros/cons (use neutral attributes); validate every symbol/ISIN against the market-data provider (reject unknown); label as "related by category, not selected for you".

**Pulse (rank 2)**
9. Remove `nothing_urgent` and the `attention` boolean (they act as hold/act signals), or rename to factual "price moved more than X% this period" computed on device, not by the model.
10. Report concentration, currency and fee drag as numbers with definitions; remove evaluative sentences ("concentrated", "high", "too much") and forbid "rebalance" generically, not only "into a specific security".
11. Reconcile the payload with the privacy promise: quantities, buy prices, watchlist notes and budget context currently leave the device in `analyze-portfolio` (Security/Legal sign-off required per the charter).

**Ask Jade (rank 3) and Jade's read (rank 4)**
12. For "should I..." questions on any instrument: fixed, localized refusal template that offers a definition or the facts instead. Do not let the model improvise the refusal.
13. In "reading", define metrics without comparing the instrument to a sector "typical" in a way that implies cheap/expensive.
14. Keep "since you added it" vs "since you bought" logic; keep no-size rule.

**Price alerts (rank 5)**
15. User-set thresholds only; neutral notification text ("VWCE is above 100.00 EUR, your level"); no Jade-suggested levels; no "big move" push with sentiment or opinion.

**AI Act**
16. Persistent, accessible "Jade is an AI assistant" label on the Ask Jade screen and first-run notice, DE/EN, iOS and Android parity.
17. Add an `ai_generated: true` provenance flag (plus model id and timestamp) to every assistant message in the local store, `.finlybackup` and any share/export; document it; mirror on Swift and Kotlin.
18. Keep credit-style features out: no creditworthiness, loan-affordability scoring, or sharing with lenders. Any such idea goes to Legal first (Annex III 5(b)).
19. Do not launch Ask Jade publicly (including open betas) before items 16-17 are in; there is no 2 Dec 2026 grace for a system placed after 2 Aug 2026.

**Bank sync**
20. Keep the server relay minimal (no logging of transaction bodies; `bank_sessions` ledger only) and record it in the RoPA; do not add Jade-side storage of bank data without Legal review.

## Items not done / open
- No register (FIN-FSA, EBA, ZAG, FMA) was read; EUR-Lex was unreadable to my fetcher; MiFID/MAR/PSD2/AI Act article wording for Art 4(1)(4), Art 9, Art 3 MAR, Art 33 PSD2, Art 3 AI Act is from general knowledge and flagged. Primary Merkblatt (BaFin, 10 Feb 2025) and ESMA PDF were not read.
- Price-alert code, `_shared/entitlements.ts` gate, and the offering's data-flow section were not read.
