# Jade launch plan by market: AT, DE, then SI/DK tests (GTM draft, 2026-11-13)

Status: DRAFT for Karan via Founder. Nothing in this file has been sent, posted, bought or signed. Every external action below needs Karan. Legal items are issue-spotting, not legal advice. No public copy may be written until Legal has the claim list (Finance state, gtm row).

Charter read first (company/charter.md). No conflict with the brief: market order matches the charter table (AT first, DE second, SI/DK test) and the offering section 2. Charter constraints that shape this plan: no analytics or telemetry; no "pays for itself"; country of incorporation is undecided (L1) and never assumed; sending or spending waits for Karan; panel output is hypothesis only.

Not read for this plan (not in the brief): the RoPA/policy redline and partner-terms register reports. Where I cite them I cite Legal's state file only.

## Numbers that look wrong or are unreconciled (flagged on sight)
1. Offering line 55 gives Finanzguru Plus as "~EUR 2.99/mo". The official finanzguru.de FAQ says EUR 0.99 per week (about EUR 4.29/mo); EUR 2.99 was not found (store check, 2026-11-04). Do not quote either in public copy; the AT in-app price is unverified.
2. Finance: Plus EUR 34.99/yr costs EUR 1.78 per subscriber-month at typical use but EUR 6.45/mo at today's caps. EUR 34.99/yr is about EUR 2.92/mo. At the caps Plus loses money. Finance says D-finance-5 is needed before launch.
3. Pulse is Plus+Max in the offering but Max-only in code (Legal state item 7). Unreconciled.
4. George AT is 4.8 from 431,335 (official page, 2026-11-04). The 4.9/3.8k in competitors-2026-10.md and in the AT bank-apps report is wrong (store check). Quote AT-storefront figures only.

## 1. Gates that clear before ANY public launch

"Public" means a store listing, a press pitch, or an open TestFlight link. The Vienna cohort (phase 0) has a lighter subset, marked below.

| # | Gate | Quote / source | Owner | Needed for phase 0 cohort? |
|---|---|---|---|---|
| G1 | L1 legal entity | Legal state: "L1 entity (now store-blocking)". Apple 5.1.1(ix): apps in highly regulated fields "should be submitted by a legal entity that provides the services, and not by an individual developer". Apple 3.2.1(viii): money-management apps "should be submitted by the financial institution performing such services and must have necessary licensing and permissions in the locations where you make them available" (https://developer.apple.com/app-store/review/guidelines/, checked 2026-11-13). Country undecided. | Karan decides (D-legal-1, with Founder since 2026-11-12); a real lawyer/Steuerberater advises | Probably. Apple 2.2 says TestFlight builds "should comply with the App Review Guidelines". Whether external TestFlight review enforces 5.1.1(ix) is UNVERIFIED: ask the lawyer, or use internal testers only |
| G2 | Paid Apple enrollment | Memory: widgets/Siri blocked on PAID enrollment. Apple: organisation enrollment needs a D-U-N-S Number for the legal entity; allow up to 5 business days from D&B, then up to 2 days for Apple (https://developer.apple.com/support/d-u-n-s/, via search extract 2026-11-13). EUR/USD 99 per year is from third-party guides only, to confirm on Apple's page. Depends on G1 | Karan (pays, signs); Finance records the cost | Yes for external TestFlight (general knowledge, confirm) |
| G3 | L4 privacy policy rewrite, RoPA, DPIA | Legal state: "L4 policy rewrite + RoPA + DPIA (required)". Next step: Legal drafts replacement policy (EN then DE) after D-legal-1 | Legal drafts; lawyer reviews; Karan publishes | Tester notice only (Legal owns the tester GDPR notice) |
| G4 | Account deletion | Legal state: "Deletion: BLOCK for public launch", no FK to auth.users, no delete-account flow. Apple 5.1.1(v): "If your app supports account creation, you must also offer account deletion within the app" (guidelines page, 2026-11-13) | Security drafts the migration; Karan runs it; Engineering builds the in-app flow | Not for a cohort with no account creation (Engineering to confirm what the cohort build creates server-side) |
| G5 | L10 market-data licences | Legal state: "Twelve Data free tier and Alpha Vantage free key bar commercial use ... Blocks Max as built." | Legal + lawyer (terms); Finance (licence cost) | No (Max not in cohort) |
| G6 | L2 Enable Banking AIS cover | Legal state: "L2 Enable Banking AIS cover (unresolved; contract decides)". fin-regulation: not resolvable from what was found; no register read; lawyer items 1-5, incl. whether Apple 3.2.1(viii) is satisfiable on the EB model. Karan 10-minute task: read FIN-FSA and EBA registers for Enable Banking Oy, host states AT/DE/SI/DK; Karan sends draft EB questions (A8) | Lawyer; Karan (registers, EB contract and questions) | Only for the bank-ask arm. Arm 2 waits on this |
| G7 | L3 advice line | Legal: Discover "do not launch as built"; Pulse `attention`/`nothing_urgent` read as hold signals; ask-finly advice-elicitation evals at 100% before Max | Engineering (guardrails); lawyer; Karan runs evals (no API key here) | Discover/Pulse excluded from cohort build |
| G8 | L6 AI Act | fin-regulation: 50(1) applies since 2026-08-02; the 2026-12-02 grace for 50(2) covers only systems on the market before 2026-08-02, so Jade gets none; no public Ask Jade "including open betas" before the persistent AI label and `ai_generated` flag are in (guardrails 16-17, 19). Karan sends the Anthropic marking question | Engineering (iOS+Android parity); Legal; Karan (Anthropic enquiry) | Yes if Ask Jade is in the cohort build. Safer: switch Ask Jade off for the cohort, or ship 16-17 first. Whether a closed beta is "placing on the market" is lawyer item 11 |
| G9 | L5 paid-tier consumer terms, L7 Impressum, L8 transfers, L9 EAA | Legal state LAWYER list | Legal drafts; lawyer; Karan publishes | L7/L8 as the lawyer advises |
| G10 | Security verdicts | Legal state: AV key in MCP URL (dedicated key, Karan rotates); Pulse quantities (policy discloses, Karan confirms); drop `account_holder` server-side; Supabase project region unverified | Security, Engineering, Karan | Key rotation and region: yes |
| G11 | Finance gate | D-finance-5 on Plus caps (Finance state); price and lifetime decisions (offering "Decisions for Karan" 1-3); Apple Small Business Program (without it break-even 450, with it 367 subscribers; Finance 2026-11-12); entity country affects VAT/tax | Karan decides; Finance models | Not for cohort |
| G12 | Claim list | Finance state: "no copy before Legal has the claim list". "No tracking" must be provable: Finanzguru and finanzblick declare tracking/contact data on their labels, Outbank's label does not (store check 2026-11-04) | Legal (claim list); GTM drafts after | Not for cohort |

DECIDED 2026-11-15 (D-gtm-1, Karan): first-launch scope (was my proposal): Free + Plus, no Max, no Discover, no Pulse until Legal/Engineering clear them. Reason: G5 and G7 are the longest-dated gates and nothing else depends on Max.

## 2. Phases

All dates after G1 are relative to the gate, not calendar promises. Calendar dates shown are proposed drafting dates only.

### Phase 0: Vienna TestFlight cohort (8-10 people)
- Source: price panel (2026-11-11, synthetic, n=20, 0/20 would buy): the panel suggests trust and "my bank app is enough" are the barrier, not the EUR 3.49 point, and that free statement import without a bank link is what several personas said they would try. Hypothesis only; the panel report lists its own design flaws (pre-written objections, global age range, anchoring on EUR 3.49).
- Build: free tier, statement import only (CSV/XLSX + switcher presets; PDF parse 1/month free). No bank sync, no Max features. Ask Jade off unless G8 is done.
- Arm 1 (all 8-10): one full payday-to-payday cycle on import only. At cycle end, structured interview: was the verdict right, what mid-cycle moment mattered (offering section 5: "in their words"), what they would pay (ask the Van Westendorp questions fresh; do not show EUR 3.49 first because the panel anchored on it).
- Arm 2 (the same people, after cycle 1): ask for a bank connection. Measures the trust gate directly (panel report, "Cheapest real test"). Needs G6 and an Enable Banking production agreement; otherwise skip and record why.
- Measurement without telemetry: interviews and a paper/form checklist the tester fills in themselves. No in-app events. Thresholds for go/no-go are NOT set here: Karan sets them before cohort start (open question, owner Karan). Pre-registering them avoids reading noise as signal.
- Recruitment: people Karan chooses personally. No payment, gift, or reward in any form: Apple 2.2 "apps using TestFlight cannot be distributed to testers in exchange for compensation of any kind" (https://developer.apple.com/app-store/review/guidelines/, 2026-11-13). Network recruits are biased; say so in the readout.
- Tester GDPR notice: Legal's (outline exists in Legal's 2026-11-12 RoPA report; Legal drafts after D-legal-1).
- TestFlight mechanics: up to 10,000 external testers per app, by email or public link; the first build of each version needs Beta App Review (Apple App Store Connect Help via search extract, https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers , 2026-11-13). Use email invites, not a public link.
- Timing note: AT 14th-salary spikes fall about end of May/June and end of November (workinaustria.com snippet, date UNVERIFIED; AT bank-apps report 2026-11-04). A cohort starting after the gates will probably miss November. The June spike is the real stress test for pay-cycle detection (competitor gap still unverified).
- Owner: Karan (recruit, interviews); Engineering (build); Legal (notice); GTM (interview script, draft only). Date: start at G1+G2+G3(tester notice)+G10; drafting of the interview script 2026-11-20 (proposal).

### Phase 1: Public Austria
- Gates: G1-G4, G6-G10, G11, G12 for the scope chosen. Phase 0 readout informs the paywall and whether the bank ask goes in onboarding.
- Store: Austrian-German tone. Store localisation DECIDED 2026-11-15 (D-gtm-2): de-AT gets its own localisation. Whether App Store Connect offers a separate de-AT localisation is UNVERIFIED (general knowledge says no; check in the console). If not, the single German listing serves AT and DE and AT-first copy leans into both.
- Screenshots with Erste/George, Raiffeisen, BAWAG, Bank Austria rows (offering section 2). Use bank names only as the lawyer allows (trademark).
- Competitor context in AT iOS (official pages 2026-11-04): George 4.8 from 431,335; Finanzguru 4.5 from 1,690 and declares tracking; Outbank 4.0 from 207. Jade starts with zero reviews. The panel suggests verifiable company + real reviews are conversion flips, so the first reviews matter more than the price point.
- Android: parity applies (charter). Play listing and Play financial-services declaration follow G6 item 5. Play closed-testing requirements for the account type are not researched (owner Engineering/Karan).

### Phase 2: Germany
- Gates: everything in phase 1, plus German Impressum (L7) and a BaFin-specific read in G6 (ZAG AIS test per fin-regulation A4).
- Position: free bank sync is the norm in DE (finanzblick, Finanzguru), so the free tier must stand on statement import and switcher presets (offering section 2). DE comparators: Outbank 4.1 from 17,501; finanzblick 4.3 from 10,491 and declares contact info (store check 2026-11-04).
- Entry criterion: phase 1 outcomes (reviews, interview-reported conversion, support load) read by Karan. No calendar date: relative, G-phase1 + weeks, owner Karan.

### Phase 3: Slovenia and Denmark tests
- Closed and small: select the storefronts, no press, no paid anything. Testers by personal network, count GUESS (owner Karan).
- Not known and not researched: SI/DK UI language support (the brief does not say which languages the app ships), Enable Banking bank coverage in SI/DK, SI/DK competitors, and national investment-advice and AIS texts (Legal lawyer item 16 if beyond a closed test). All open, owner Engineering (languages), Research (competitors), Legal (law).
- Question tested: does the verdict logic and statement-import work with local bank CSV formats and salary patterns; not demand.

## 3. Channels that fit a no-tracking product

Rules: no pixels, SDKs, UTM-tagged paid funnels, retargeting, or install attribution that needs a tracker. No paid social that needs a pixel/SDK. Every outbound item is a draft for Karan to send himself.

| Channel | Country | Cost | Expected reach (source, date checked 2026-11-13) | Owner | Date |
|---|---|---|---|---|---|
| App Store listing + keywords (section 4) | AT, DE | EUR 0 beyond G2 (owner: Finance) | GUESS, no tool volumes | GTM drafts; Karan submits | at phase 1 |
| In-app review prompt after a recap with the cycle closed under (offering section 5) | AT, DE | EUR 0 | Depends on installs; no data | Engineering | with phase 1 build |
| Press pitch, iphone-ticker.de | DE (readers also AT/CH) | EUR 0 (organic pitch; sponsored posts, if any, owner: Finance) | No official media data found. Semrush modelled estimate about 246,060 visits, page dated 2025-11-12, DE then CH then US (https://tr.semrush.com/website/iphone-ticker.de/overview). Modelled, not measured | GTM drafts; Karan sends | after G12, at phase 1 launch |
| Press pitch, ifun.de | DE | EUR 0 (as above) | No official data found. Semrush estimate 1.02M visits in October 2025 (https://www.semrush.com/website/ifun.de/overview, 2025-11-12). Modelled | same | same |
| Press pitch, t3n | DE | EUR 0 (lead-gen products are paid; owner: Finance) | t3n media kit: 7.9M visits/month, IVW 12/2023, no unique-user figure (https://t3n.de/mediadaten/de/). Old, visits not people. A separate t3n page shows 3.21M unique users with no period | same | same |
| Privacy/tech press in AT (candidates not researched: e.g. futurezone.at, derStandard) | AT | EUR 0 | GUESS; not researched | Research to qualify, GTM drafts | before phase 1 |
| Communities: r/Austria, r/wien, r/de, r/finanzen, hand-posted by Karan under each sub's self-promo rules | AT, DE | EUR 0 | r/Austria about 68,800 subscribers (a 2019 comment, stale); r/de figures conflict (1.8m, 528,000, 438K; no dated primary); r/finanzen "more than 600,000 weekly visitors" (presseportal.de/pm/180923/6156989, undated). Treat all as GUESS. Read each sub's rules first; one post, answer questions, no sock-puppets | Karan | phase 1 launch week |
| Bank-switcher moments: AT/DE account switching (AT Kontowechsel under VZKG; Arbeiterkammer page https://wien.arbeiterkammer.at/kontowechsel, found by search, content NOT read) | AT, DE | EUR 0 for content (an explainer on importing statements after switching) | GUESS; no data. Moment is real in the presets (offering section 3) but demand unmeasured | GTM drafts; Legal checks | phase 1 |
| Creators/finance YouTubers and newsletters (no named list yet) | DE, AT | owner: Finance. Any paid integration is spending: Karan approves; and Apple 2.2 forbids paying TestFlight testers | GUESS; not researched | Research builds a list; Karan decides | phase 2 |
| Referral without tracking: a person-to-person "tell a friend" via the system share sheet; App Store offer codes only if Engineering confirms they need no tracking (UNVERIFIED) | AT, DE | owner: Finance | GUESS | Engineering, Legal | after phase 1 |
| Own website/landing (web/landing.html is unlinked marketing) with the data-flow page (offering section 4) | all | owner: Finance (hosting) | none until linked; no analytics | Engineering, Legal | phase 1 |

Measurement choices: no in-app or site analytics. Apple's own aggregate App Store Connect numbers would be the only install signal; whether Karan accepts that as consistent with the charter is a decision for him (not assumed).

Wording to hold until Legal clears: "no ads, no tracking, no commissions" (offering section 4). Never "pays for itself", never nothing-leaves-your-phone: redacted AI calls, the merchant dictionary and bank sync do leave the device (offering section 1).

## 4. ASO keyword set, de-AT and de-DE

Method limit: no keyword-volume tool was used, so every volume/rank/competition judgement below is UNVERIFIED. Facts: the App Store keyword field is capped at 100 characters including commas and is not shown to users (third-party guides: https://www.mobileaction.co/blog/ios-app-store-optimization-keywords-field/ and https://studio.adalo.com/blog/app-store-keywords-field , 2026-11-13; not read from Apple). The 30-character subtitle limit and title/subtitle indexing are general knowledge, UNVERIFIED. Do not repeat words already in the name or subtitle. Do not use competitor names as keywords (Apple's metadata rules are not fetched; confirm before any attempt; Legal also watches trademark).

Reasoning: the job is "left until payday" and statement import; DE and AT users search generic terms, not Jade.

Draft de-AT keyword field (98 characters, counted):
`Haushaltsbuch,Budget,Ausgaben,Kontoauszug,Gehalt,Zahltag,Abos,Sparen,Finanzen,Import,Sonderzahlung`
- Haushaltsbuch, Budget, Ausgaben, Finanzen, Sparen: broadest category terms (guess).
- Kontoauszug, Import: the free-tier hook (statement import).
- Gehalt, Zahltag, Sonderzahlung: the payday job; Sonderzahlung covers 13th/14th salary, an AT case (AT bank-apps report). "Sonderzahlung" is the legal-collective term; whether people search it is unknown.
- Abos: subscriptions feature.

Draft de-DE keyword field (about 90 characters):
`Haushaltsbuch,Budget,Ausgaben,Kontoauszug,Gehalt,Lohn,Abos,Sparen,Finanzen,Import,Ausgabenplaner`
- Swap Zahltag and Sonderzahlung for Lohn and Ausgabenplaner, on the guess that Zahltag and Sonderzahlung are more AT-flavoured and Lohn is common in DE. Unverified; test by looking at which terms the AT and DE storefront results actually return.

Subtitle idea (draft, Legal to clear): "Budget bis zum Zahltag" (AT) / "Budget bis zum Gehalt" (DE), 22 and 21 characters. These follow the offering's DE one-liner.

If the console has no de-AT localisation, use one German list and pick between the two above by Karan. Next step: obtain volume data from a paid ASO tool (owner: Finance; spend needs Karan) or read the storefront autosuggest by hand (Karan, free).

## 5. Budget (no invented figures; every unsourced cell is "owner: Finance")

| Item | Amount | Basis |
|---|---|---|
| Legal entity formation + lawyer (L1, L4, L5, L6) | owner: Finance | not quoted anywhere in the repo |
| Apple Developer Program, organisation | owner: Finance (third-party guides say USD 99/yr; unverified vs Apple) | https://developer.apple.com/support/d-u-n-s/ for the D-U-N-S requirement |
| D-U-N-S number | owner: Finance | Apple page gives timing, not price |
| Google Play developer account | owner: Finance | not researched |
| Enable Banking Y1 | EUR 500/month incl. 1,000 accounts (EUR 6,000/yr), EUR 0.50/account/month | charter non-negotiable 4 and Finance state; quote PDF slide 13; contract not seen by Legal |
| Fixed costs per month | EUR 533 | Finance state (break-even basis); composition not restated here |
| Supabase plan | EUR 25 assumed | Finance state, an assumption |
| Store commission | Apple EU IAP 26%, or 15% with Small Business Program; Google 15% on subscriptions | Finance state, verified 2026-11-12 |
| Market-data licences (L10) | owner: Finance | provider quotes absent |
| Tester incentives | EUR 0, not permitted | Apple 2.2 |
| Press pitches, community posts | EUR 0 cash | organic, Karan's time |
| Sponsored posts, creator integrations | owner: Finance | any spend needs Karan |
| ASO keyword tool | owner: Finance | none used |
| SI/DK localisation | owner: Finance | scope unknown |
| AI tokens per cycle | not cash; Karan's weekly Claude allowance (Finance state) | company ceiling 75% of weekly limit |

Break-even per Finance (2026-11-12): 367 Plus subscribers on EUR 533/month fixed with the Small Business Program, 450 without. A cohort of 8-10 cannot approach this; cohort evidence feeds usage-per-subscriber, which Finance lists as an unknown.

## 6. Risks and what would change the plan

| Risk | Effect | What would change the plan |
|---|---|---|
| G1 slips or the lawyer says Apple 5.1.1(ix)/3.2.1(viii) needs a licensed institution | No store launch at all, in any country | Not a GTM fix. Reconsider Android-first or web distribution; only after Legal's answer (G6 item 5) |
| G6: EB cover does not extend to AT/DE for Jade's model | Bank sync cannot launch; the app is still free-import | Drop bank sync from the launch scope; free tier + import becomes the whole pitch |
| Cohort says verdict is wrong or not trusted | Pitch fails before spend | Pause phase 1; fix the verdict logic first |
| Cohort says bank ask is the blocker (consistent with the panel) | Bank sync is the paid wedge but trusted least | Move bank ask later in onboarding or make Plus a verdict/AI offer; Karan's price decision |
| Panel read as demand | Over-confidence | Panel is synthetic and its report flags its own flaws; it can only justify what to test |
| Zero reviews at launch against George (431,335) and Finanzguru (1,690 AT iOS) | Low store trust | Review prompt, early cohort reviews only if honestly earned (no incentives); lead with the privacy proof |
| "No tracking" claim challenged | Legal and reputational | Legal's claim list first; data-flow page; keep the label narrow |
| Pulse/Discover ship as built | Advice-boundary exposure (Legal ranks them 2 and 1) | They stay out of launch scope |
| Zero telemetry means no funnel data | Cannot optimise | Interviews, App Store Connect aggregates if Karan allows; small samples; accept it |
| Press coverage mentions investing | Pulls MiFID-adjacent scrutiny | Pitch the budget verdict only |
| AI Act 50(2) interpretation | Ask Jade blocked in launch | Launch with Ask Jade after guardrails 16-17, or without it |
| Seasonal timing (Nov Sonderzahlung) | Cohort misses it | Use June as the planned stress test |

## Open questions with owners
- Cohort go/no-go thresholds: Karan.
- Does external TestFlight need G1: lawyer / Apple.
- App Store Connect de-AT localisation exists: Karan (console).
- ASO volumes: Finance (tool), Karan (autosuggest).
- SI/DK languages and bank coverage: Engineering.
- Whether App Store Connect aggregate analytics is acceptable: Karan.
- Cohort build scope (Ask Jade on/off): Engineering with Legal.

## Sources (all checked 2026-11-13 unless noted)
- https://developer.apple.com/app-store/review/guidelines/ (3.2.1(viii), 5.1.1(ix), 5.1.1(v), 2.2; read)
- https://developer.apple.com/support/d-u-n-s/ (search extract)
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers (search extract)
- https://www.semrush.com/website/ifun.de/overview ; https://tr.semrush.com/website/iphone-ticker.de/overview (modelled estimates, page dates Nov 2025)
- https://t3n.de/mediadaten/de/ (search extract; IVW 12/2023)
- https://www.mobileaction.co/blog/ios-app-store-optimization-keywords-field/ ; https://studio.adalo.com/blog/app-store-keywords-field (secondary)
- https://presseportal.de/pm/180923/6156989 (r/finanzen, undated, search extract)
- https://wien.arbeiterkammer.at/kontowechsel (found, not read)
- Repo: company/reports/research/2026-11-11-price-panel.md, 2026-11-04-founder-store-check.md, 2026-11-04-austria-bank-apps.md; company/reports/legal/2026-11-12-fin-regulation.md; company/state/legal.md; company/state/finance.md; product/offering-2026-10.md.

## Addendum 2026-11-13 (Legal review)
Add gates: L11 trademark clearance for "Jade"; EU trader declaration (DSA) and Impressum before submission; Play Data safety form alongside App Privacy label; G4: a login in the cohort build brings Apple 5.1.1(v) account deletion to external TestFlight too. Verdicts: reports/legal/2026-11-13-gtm-claims-review.md.

## Decisions applied 2026-11-15
D-gtm-1: launch is Free + Plus only; no Max, Discover or Pulse. So G5 (market-data licences, blocks Max) and the Pulse tier mismatch no longer gate first launch; they gate Max later. G7 advice line still gates Ask Jade holdings answers. D-gtm-2: separate de-AT store localisation; listings already drafted that way. Still Karan's: entity country, prices, Apple enrollment, whether the console offers de-AT (his console).


## Correction 2026-12-13 (Finance, reports/finance/2026-12-pack.md)
Plus yearly break-even as deployed (Ask on Sonnet): 367 subscribers with Apple's Small Business Program, **450 without** (not 353). Earlier 'about 300 / 353' figures assumed Ask on Haiku. No runway figure until Karan sends the bill figures.
