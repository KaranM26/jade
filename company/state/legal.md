# legal — state

_Onboarded 2026-11-02 (General Counsel, Opus). Everything here is **issue-spotting, not legal
advice**. Statements about the code are from a repo read on 2026-11-02; statements about law
are from general knowledge, unsourced until a staff pass verifies them (marked "verify")._

## Mandate (departments.md)
Keep Jade lawful in AT/DE/SI/DK and its promises true: RoPA + DPIA (bank, AI, ML Kit); privacy
policy and terms in sync with the code; partner-terms register; review every public claim and
investing feature on request; keep the LAWYER-before-launch list below.

## Gap between the published policy and the code (found on onboarding)
`web/privacy.html` (5 Sep 2026) and `web/terms.html` (13 Jun 2026) predate native, paid tiers,
investing and Android. Concretely, the policy says or omits:
1. "The only thing held on our servers is your login account" — **false**. Server tables also
   hold `bank_sessions` (user_id, session_id, account_uids: `supabase/functions/bank/index.ts:139`),
   `entitlements` (user_id, tier, expiry, from `revenuecat-webhook`), `merchant_votes`
   (merchant key + category + `device_hash`), `market_cache` (not personal).
2. Processors not named: **RevenueCat**, **Twelve Data**, **Alpaca**, **Alpha Vantage** (incl.
   `mcp.alphavantage.co` in `analyze-portfolio`), **Google ML Kit** (Android OCR, telemetry
   accepted 2026-11-02 on condition the policy discloses it), Apple/Google stores.
3. Off-device AI paths not described: `categorize`, `discover`, `suggest-treat`,
   `analyze-portfolio`, `parse-receipt` (policy says receipts are "processed entirely on your
   device").
4. The merchant-dictionary contribution (k-anonymous, but it *is* a data flow) is not mentioned.
5. "Your own name" redaction — Android has no name detector yet (name-mask replacement undecided).
6. Terms call Jade "a free beta"; paid Plus/Max via IAP are built. No subscription, renewal,
   cancellation or withdrawal-right clauses; no AI-assistant clause beyond "not advice".

## LAWYER before launch (for Karan — each needs a real lawyer/Steuerberater)
| # | Issue | Why it matters | Blocks |
|---|---|---|---|
| L1 | **Entity + country of incorporation** (undecided) | Controller is "Karan Mody" personally; liability, Impressum, VAT, contracts all hang off it | everything |
| L2 | **PSD2 / AISP coverage**: Jade under Enable Banking's licence as agent, or as its customer with no licence needed? | Wrong answer = unlicensed AIS in AT/DE (FMA/BaFin). Verify Enable Banking's FIN-FSA status + their contract wording | bank sync |
| L3 | **Investment-advice boundary**: Jade's read, Discover, Pulse, price alerts, Ask Jade on holdings | Personal recommendation on a specific instrument may be advice under MiFID II / WAG 2018 / KWG | Max tier |
| L4 | **Privacy policy rewrite + RoPA + DPIA** (bank data + AI = likely DPIA-mandatory) | Policy is materially inaccurate today (gap list above) | store submission |
| L5 | **Consumer terms for paid tiers**: auto-renewal, withdrawal right for digital content (AT FAGG / DE §356(5) BGB — verify), liability cap validity under KSchG/AGB law | Current cap ("intent or gross negligence") may be void against consumers | paid launch |
| L6 | **AI Act duties for Ask Jade** (chatbot transparency; verify application date/any delay) + AI output liability | Assistant acts on data; must disclose it is AI | Ask Jade |
| L7 | **Impressum / provider disclosures** (AT §5 ECG, §25 MedienG; DE §5 DDG — verify) | Missing on web and in app | store listing |
| L8 | **International transfers**: Anthropic, RevenueCat, Alpaca, Alpha Vantage, Twelve Data are non-EU — DPAs + transfer basis | "Not used to train" and "not stored" claims need the vendor terms behind them | launch |
| L9 | **Accessibility Act** applies to consumer banking-adjacent services? (verify scope for a PFM app) | EAA in force since June 2025 | launch |

## Open threads (waiting on whom)
- None dispatched yet. Founder: confirm priority order L1→L4 before the first cycle.

## Next step
First cycle (Thu): dispatch `co-gdpr-dpo` (RoPA + processor list + policy redline from the gap
list), `co-fin-regulation` (L2 + L3 with sources), `co-contracts-counsel` (partner-terms register:
Enable Banking, Anthropic, RevenueCat, Twelve Data, Alpaca, Alpha Vantage, Supabase, Apple, Google).
