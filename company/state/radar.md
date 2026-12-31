# radar — state

Re-onboarded 2026-12-20 (fresh session after the repo move to ~/Developer/jade; read charter, org, departments, finance budget; no sweep run, none due). Nothing in this file changed except this line and Next step.

Onboarded 2026-11-02 (Tech Lead, Sonnet). **Last sweep: 2026-12-31** (report `reports/radar/2026-12-31-sweep.md`; nothing urgent). Previous: 2026-12-29 (report `reports/radar/2026-12-29-sweep.md`; nothing urgent; 12-28 slot run a day late). Previous: 2026-12-26 (report `reports/radar/2026-12-26-sweep.md`; nothing urgent; 12-24 did not run). Previous: 2026-12-21 (report `reports/radar/2026-12-21-sweep.md`; nothing urgent; prior sweep 2026-12-14) (report `reports/radar/2026-12-14-sweep.md`; log `reports/radar/radar.md`). 11-30 to 12-10 sweeps did not run (Karan paused the runs for two weeks, not a fault; closed in `company/decisions.md` 12-14. D-radar-1 also closed: Karan handles Enable Banking; draft stays in the 12-14 report). 12-17 sweep SKIPPED: weekly usage 92% (>=75% skip rule, state/finance.md). Next: Mon 2026-12-21 (weekly limit resets 12-18 21:00 UTC); that sweep covers everything since 12-14.

## Cadence (D-finance-1, approved by Karan, relayed by Founder 2026-11-02)
Sweeps run **Mon + Thu 07:30** (not daily); first: **Thu 2026-11-05**. Each sweep covers everything since the previous one. Budget: **1 staff dispatch per cycle** (see `state/finance.md`), so one `co-tech-scout` brief covering the whole watch list; assessor only when a finding warrants a proposal and budget allows. No sweep now.

## Mandate
Know everything new in the stack before it bites; turn it into proposals. Staff: `co-tech-scout` (daily sweep, Haiku), `co-tech-assessor` (proposals). Proposals → Engineering (decides adopt/trial/assess/hold), + Finance if money. Urgent (policy deadline, security advisory, price change) → Founder same day. Entry format: date, item, source, ring.

## Watch list (each item: what Jade uses today → what to watch)
Baseline from repo/HANDOFF read 2026-11-02; not yet checked against the outside world.
1. **iOS / Swift / SwiftUI / Foundation Models**: native iOS, `JadeLanguageBackend` seam (no `LanguageModel` protocol or PCC in the iOS 26.5 SDK; watch for either). UIScene adopted. Widgets/Siri blocked on paid Apple enrolment. Watch: new SDK betas, deprecations, BGTask rules.
2. **Android / Kotlin / Compose / ML Kit**: compileSdk/targetSdk 37, minSdk 26. ML Kit OCR (telemetry accepted, must be disclosed). LiteRT 2.2.0 (name model), WorkManager 2.9.1, PDFBox-Android 2.0.27.0 (last release Jan 2023: stale-dependency risk), Material Icons Extended. Watch: Play target-API deadlines, foreground-service-type declaration (data-sync FGS came in via a dependency), 16 KB page size, ML Kit person-name type (none today).
3. **Supabase**: edge functions (Deno) are the whole backend; Auth requires a symbol in passwords. Watch: Deno/runtime changes, Auth changes, pricing, deprecations.
4. **Anthropic models & prices**: live use `claude-sonnet-5-5` ($2/$10 per MTok), `claude-haiku-5-5` ($0.10/$0.50) per HANDOFF 2026-11-02; check the live pricing page, never cached tables. Watch: new models, deprecations, price moves, MCP/web-search tool changes (`ask-finly`, `analyze-portfolio` use Alpha Vantage MCP).
5. **App Store & Play policy**: review guidelines, privacy labels, Data safety form, finance-app rules, subscription/IAP rules, Play Billing (A9 pending).
6. **Enable Banking**: bank sync rail (Y1 ramp: €500/**month** incl. 1,000 accounts, i.e. €0.50/account/month; quote PDF slide 13 only, not publicly verified). Watch: pricing, consent length (89 days seen), ASPSP coverage AT/DE/SI/DK, API changes.
7. **Twelve Data / Alpha Vantage / Alpaca (market data)**: AV free tier is 25 req/day; free tiers probably can't ship commercially (Twelve Data terms). Provider decision parked (`docs/plans/MARKET_data_providers.md`; Marketstack, EODHD candidates). Watch: terms, price, limit changes.
8. **PSD3 / PSR**: AISP status, SCA/consent changes. 9. **AI Act**: timelines for assistant obligations (transparency). 10. **EU Accessibility Act**: in force since June 2025; enforcement news by country.
Also: Google/Apple privacy-manifest and required-reason API rules; Apple/Google commission changes (Finance).

## Open threads
- Apple 5.1.2(i) third-party-AI disclosure/permission → Legal then Karan (privacy promise = approval list).
- Apple age-rating declarations due 12 Jan 2027 → Karan.
- CLOSED 11-16 (Founder, D-finance-4): prompt.ts:13 now says $0.10 (verified). AI Act question answered by Legal 11-12 (`reports/legal/2026-11-12-fin-regulation.md`): don't re-scout unless EUR-Lex text turns up. Haiku >100K = 5x price confirmed; statement-import prompt size still unmeasured (Finance/Engineering).
- Legal verdicts 11-16 (`reports/legal/2026-11-16-apple-512-ai-consent-and-age-rating.md`): Apple 5.1.2(i): Jade does NOT meet it (no AI permission prompt on either platform); fix = just-in-time Allow/Not now sheet, new launch gate G13; privacy promise unchanged. Age rating: both answers "no" (no dating, no location API); Karan submits. 5.1.2(i) date resolved 11-19: published 13 Nov 2025 (TechCrunch, secondary); Apple news hx9s63c5 is a 2020 ATT item, not this rule (11-16 report miscited it).
- Enable Banking: Jade asks 89d consent, default 180d; HSBC/Eihbank/Werhahn DE removed; €500/mo still quote-PDF only.
- Market data (Twelve Data, Alpha Vantage, Alpaca): display terms → Legal+Finance; provider decision parked.
- iOS 27 Foundation Models protocol (assess); Siri AI not in EU.
- Unreached: EUR-Lex text, Alpaca agreement, PSD3 plenary/Council after 29 Apr, Google Play news.

## Next step
Mon 2027-01-04: usual narrow brief since 12-31 (Apple, Play, Supabase, Enable Banking, PSD3 Official Journal; Anthropic pricing/deprecations read directly). Karan: age-rating answers due 12 Jan 2027.

Tokens: 1 scout dispatch per sweep (~72K on 12-14).
