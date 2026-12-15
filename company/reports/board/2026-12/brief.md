# Board brief · meeting 1 · 2026-12-13

Chair's brief: facts only, no opinion. Each line names its source under `company/` unless it says otherwise.
Checkpoint before this meeting: `co/pre-20261213-1402-board-monthly`.

## 0. Why the meeting is late
The schedule put it on 2026-12-01. Every Jade Co. schedule was paused from 2026-11-29 to 2026-12-13
(decisions.md D-founder-10). Two things follow: **there is no December finance pack**, and nothing ran from
2026-11-28 to 2026-12-12. The last department cycles are dated 2026-11-23 to 2026-11-27.

## 1. The company in one paragraph
Jade is a local-first personal-finance app. Its job is *what you can spend until payday*, plus an assistant that
acts, with data kept on the device. There are native iOS (Swift) and Android (Kotlin) apps; the web app is
frozen. There is one founder, Karan, and ten AI "departments" (charter.md, org.md). The plan is to launch in
Austria first, then Germany, with Slovenia and Denmark as tests. **No entity exists yet, and its country is
undecided** (charter.md).

## 2. Offer and price (all proposals, none set by Karan)
- Launch scope: **Free + Plus only**, with no Max, Discover or Pulse (D-gtm-1, 2026-11-15).
- Proposed Plus price: €3.49/mo or €34.99/yr (`product/offering-2026-10.md` l.60). The price is "[you set]": undecided (l.49).
- Free: chat 5/month, PDF parse 1/month, **no bank sync** (reports/founder/2026-12-13-testflight-friends/CHECKLIST.md §1, entitlements.ts:82).
- Competitors' prices (offering l.54-56): Outbank €3.99/mo · €39.99/yr; Finanzguru Plus ~€2.99/mo; finanzblick free; MoneyMoney €79.99 one-off.
- Synthetic price panels, n=20 (11-11) and n=24 (11-18): **0 would pay for Plus in month one**. Reasons in v2: trust 12, price 6, habit 5, need 1. Van Westendorp range ≈ €1.01–€4.98; €3.49 sits inside it. The flip the personas name: the payday number proven right on their own statements over 1–3 cycles, with no bank link. **Hypothesis only, not evidence** (reports/research/2026-11-18-price-panel-v2.md).
- Real users: zero. Real feedback: n=1 (an early tester: the savings-tree copy confused them) (state/research.md).

## 3. Money
- Bank sync costs Enable Banking **€500/month in year one, including 1,000 accounts (= €6,000/yr)**, then €0.50/account/month. That is a quote, **never signed** (charter.md §Non-negotiables 4; testflight CHECKLIST §1).
- Model (Finance, 2026-11-19, checked unchanged 11-26): each Plus subscriber on €34.99/yr leaves a **contribution of €1.45/month** (what remains after store fee, VAT and AI cost, with Ask on Sonnet as deployed). Fixed costs are €533/mo: Enable Banking €500 + Supabase €25 (plan assumed) + Apple €8. **Break-even is 367 Plus subscribers** (= 533 / 1.45), or 298 if Haiku-first ships (€1.79 contribution) (reports/finance/2026-11-19-unit-economics-plus.md l.14-20; 2026-11-19-weekly.md l.73). A subscriber using every cap leaves **−€5.31/month** (unit-economics-plus-caps.md l.14).
- Store fees: Apple EU 26%, or 15% with the Small Business Program (a separate application, not made). Google charges 15% on subscriptions (state/finance.md).
- Burn and runway are **unknown**. Finance asked Karan for three numbers (the Supabase plan, last Anthropic invoice, other monthly bills) and has none yet (reports/finance/2026-11-26-weekly.md §3).
- AI spend measured on evals so far: ≈ $0.98 (same source).
- Company operating cost is Karan's Claude Pro weekly allowance: ceiling 75% (D-finance-3). Readings ran 8–39% through November; 3% today.

## 4. Funding (GTM drafts, not sent)
- Six routes were read on official pages (reports/gtm/2026-11-27-funding-verified.md). **FFG Basisprogramm window closes 2026-12-30. INVEST (DE) must be complete by 2026-12-31, and the company applies first.** aws Preseed is up to €89k (€100k with bonus) and accepts pre-founding natural persons. EXIST needs a German university link (none on file).
- **Every route depends on the entity country** (D-gtm-3, waiting on Karan since 2026-11-27).

## 5. Product and engineering
- iOS parity was 53/57 at onboarding. Android: 41 done / 12 partial / 2 blocked / 1 dropped / 1 to-do (state/engineering.md).
- **Launch blocker D-engineering-3:** both apps hard-code tier "max" and never read the entitlement (Modules.swift:70, Onboarding.kt:23). Design has drawn the fix (Flow 09 §10). Waiting on Karan since 2026-11-16.
- **Apple 5.1.2(i) gap (D-legal-5):** three AI calls send financial data to Anthropic with **no tap**: recap check-in at launch, suggest-treat on every data change, and categorize after imports (Legal addendum 11-26; testflight CHECKLIST §1). The fix is drawn (Flow 14). Waiting on Karan since 2026-11-16.
- Logic review (D-founder-9): 317 rules, 38 confirmed discrepancies (reports/engineering/2026-11-22-logic-simplicity/). Karan's rule from 2026-11-22: "it should feel easy and seamless not complicated".
- Packages A (bugs) and B (wording) are built on both platforms and **uncommitted**. Neither has been seen on a phone (reports/founder/2026-11-24-package-a, 2026-11-25-package-b).
- Engineering's Ask crash fix 5043352 is not in the main checkout (state/engineering.md).
- Security's ship patch (Haiku-first Ask, input caps, clamps) is built and approved. It still needs Karan to apply and deploy it (state/security.md).
- No privacy manifest exists in the iOS app, so App Store Connect rejects uploads without one (testflight CHECKLIST §1; being added today).

## 6. Legal (issue-spotting, not advice)
- EN and DE privacy policy, terms and tester notice are drafted. **None is lawyer-reviewed, and none is publishable** (state/legal.md).
- The lawyer package is drafted and **not sent**, and no lawyer has been chosen (D-legal-7, waiting since 2026-11-26). Before launch it needs L1 entity, L4 policy/RoPA/DPIA, L5 consumer terms, L6 AI Act, L7 Impressum/DSA, L8 US transfers, L9 EAA and L11 trademark "Jade".
- The Plus research mode gives Anthropic web search plus an Alpha Vantage MCP on a **non-commercial key** (D-legal-6, waiting).
- Apple age-rating answers are due 2027-01-12 (D-founder-6).

## 7. Go-to-market
- Store listings v2 (de-AT, de-DE, en) are drafted, Legal-reviewed with no blocks, and not published. The lead line is "check the number on your own statements, free, no bank link" (reports/gtm/2026-11-27-store-listings-v2.md).
- Channels without tracking: in-app review prompt, press pitches (iphone-ticker/iFun/t3n; reach figures modelled or stale), and a Vienna TestFlight cohort of 8–10 testers (reports/gtm/2026-11-13-launch-plan.md, 2026-11-27-vienna-cohort-kit.md). The cohort's go/no-go thresholds are unset (D-gtm-4).
- Android has 48 English-only strings, so the Play DE listing waits (state/gtm.md).
- **Today (D-founder-11):** Karan bought the paid Apple Developer account and wants a TestFlight trial for a few friends starting today. Founder's prep recommends internal testers, friends **not signing in** (so no AI call fires), iPhone only, no comps, and bundle id `app.finly.mobile` (testflight CHECKLIST §3).

## 8. Decisions waiting on Karan: 19 open
From state/founder.md "Waiting on Karan". The oldest date from 2026-11-15/16:
D-engineering-2 (parse cap), D-engineering-3 (tier blocker), D-legal-5 (AI consent), D-founder-5 (Play web delete page), D-security-14,
D-legal-6, D-legal-7 (lawyer), D-founder-6, D-design-q1 (Treat at launch?), D-finance-7, D-gtm-3 (entity), D-gtm-4, D-gtm-5,
D-engineering-6…10 (package C), D-research-2 (package D).

## 9. Wrong or stale numbers found while writing this brief
- `state/radar.md` watch-list item 6 still says Enable Banking "€0.50/account/**yr**". The quote and the charter say **/month** (D-finance-4). The same is 12× wrong in Radar's frame.
- `product/research/competitors-2026-10.md` still carries wrong figures (George 4.9/3.8k instead of 4.8★/431k) (state/research.md, state/gtm.md).
- `state/finance.md` writes "€1.45 per subscriber-month" without saying it is the *contribution*, not a cost; `state/gtm.md` reads it as "costs ... 1.78 typical". The source reports say contribution (unit-economics-plus.md l.14).
- CLAUDE.md says journey 1 has eleven flows; there are 12, plus Flows 13 and 14 drafted (state/design.md).

## 10. Questions the chair carried from onboarding (2026-11-02)
1. Incorporation country: still undecided after six weeks. It now has two dated deadlines (§4).
2. How the €6,000/yr bank-sync floor is funded before revenue: **no answer recorded anywhere**. Free has no bank sync; Plus needs 367 subscribers to break even.
3. Whether a no-tracking go-to-market can find users: there is no evidence either way yet. The first real test is today's friends trial.
