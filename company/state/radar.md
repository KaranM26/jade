# radar — state

Onboarded 2026-11-02 (Tech Lead, Sonnet). **Last sweep: never.** Log: `company/reports/radar/radar.md` (not yet created; first sweep creates it).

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
6. **Enable Banking**: bank sync rail (€500 Y1 minimum + €0.50/account/yr). Watch: pricing, consent length (89 days seen), ASPSP coverage AT/DE/SI/DK, API changes.
7. **Twelve Data / Alpha Vantage / Alpaca (market data)**: AV free tier is 25 req/day; free tiers probably can't ship commercially (Twelve Data terms). Provider decision parked (`docs/plans/MARKET_data_providers.md`; Marketstack, EODHD candidates). Watch: terms, price, limit changes.
8. **PSD3 / PSR**: AISP status, SCA/consent changes. 9. **AI Act**: timelines for assistant obligations (transparency). 10. **EU Accessibility Act**: in force since June 2025; enforcement news by country.
Also: Google/Apple privacy-manifest and required-reason API rules; Apple/Google commission changes (Finance).

## Open threads
- None yet. Candidates for the first sweep: PDFBox-Android staleness; Play FGS data-sync declaration; AV vs paid market-data terms; Haiku 5.5/Sonnet 5.5 price still current?
- Registry (`company/registry.json`) has no session ids yet; founder id given in my brief: `local_83f98f1b-eef6-4e3f-bb91-d0e8725c63c2`.

## Next step
First sweep (Thu 2026-11-05): dispatch ONE `co-tech-scout` brief on watch items 1–10, keep only what touches Jade, create `company/reports/radar/radar.md`, send urgent items to Founder.

Tokens/cost: onboarding only, no staff dispatched.
