# finance — state

_Onboarded 2026-11-02 (CFO, Opus). Re-onboarded 2026-12-20 in ~/Developer/jade (new session local_6598d68f, per registry.json). Re-entry: read this, then `departments.md` § finance._

**2026-12-20 re-entry reading:** Pro, extra usage off, weekly all-models **9%** (resets Fri 12-25 21:00), 5-hour 21%. All 10 sessions were re-booted at once today, so each paid its ~77K baseline again; watch the Mon reading. Repo move changed no finance inputs (all paths repo-relative; model JSONs and price-floor.py present).

## The binding constraint: Karan's Claude plan, not money

Measured 2026-11-02 ~21:10 (`get_usage`): account is on **Pro**, extra usage **off**.
Weekly all-models limit **39% used with 3d 23h to reset**; 5-hour window 19%. So the company
spends no cash on tokens — it spends **Karan's own weekly allowance**, the same one his
engineering work runs on. Every session also pays a fixed **~77K-token baseline** just to exist
(system prompt + tools + MCP + skills + memory, measured in this session) before any work.
Ten departments on a Pro plan is the risk; the budget below is sized to it.

## Token budget per cycle (set 2026-11-02)

**Company ceiling: 75% of the weekly all-models limit** (D-finance-3, 2026-11-03; was 25%).
Karan keeps 25%. Pro stays (D-finance-2). The week resets Fri ~21:00.
**Skip rule (read the weekly % with `get_usage` at cycle start):**
- **≥75% used:** every department cycle is skipped. Leads answer review requests alone, with no staff, and tell Founder. The last 25% is Karan's.
- **≥60% used:** only founder, engineering and security run. The rest defer to after the reset.
- The weekly % includes Karan's own use, so the company can stop early in a heavy week for him. That is intended.

| Dept | Cadence | Staff dispatches / cycle | Lead context at close | Notes |
|---|---|---|---|---|
| founder | Mon + Fri | 2 | 300K | records weekly % at Mon checkpoint and Fri brief |
| engineering | weekly | 10 | 600K | `explorer` (Haiku) before any Sonnet worker; every change through `verifier` |
| radar | Mon + Thu 07:30 (D-finance-1) | 2 | 200K | assessor only on a hit |
| design | weekly | 5 | 400K | screenshots are expensive |
| research | weekly | 6 + panel | 300K | one persona panel/month, **n≤50** Haiku; n=100 needs Founder's OK |
| finance | weekly + pack 1st | 4 | 300K | pack runs `unit_economics.py` |
| legal | weekly | 5 | 400K | lead answers review requests alone; staff for a new law/vendor |
| security | weekly | 5 | 400K | evals run by Karan (no API key here) |
| gtm | weekly | 4 | 300K | no copy before Legal has the claim list |
| board | monthly | 3 (fixed) | 300K | members read the brief only, not the repo |

**Rules:** a dispatch is one staff agent call. Briefs name the files to read — no "explore the
repo". Haiku for sweeps, Sonnet for specialists, Opus only for leads (charter). A department
that hits either cap stops, writes its state, and reports "over budget" to Founder.

**Why these numbers (reasoning, not measurement yet):** 9 departments × ~4 cycles/week at
~77K baseline is already ~2.8M tokens/week of overhead before work; context is cached on
re-entry, which is why a hard cap on *staff dispatches* (each a fresh ~30–80K agent) is the
lever that actually moves the weekly %. Re-set after week 1 from the Mon→Fri % delta that
Founder records; per-department attribution is not measurable from one session, so the
dispatch count is the proxy.

## Live model (last run 2026-12-13, December pack `reports/finance/2026-12-pack.md`)

- Inputs: `reports/finance/numbers-plus-yearly.json` (typical use), `numbers-plus-caps.json` (at the caps), and Founder's `reports/founder/2026-11-07-price-floor.py` (audited 11-12).
- **Plus €34.99/yr, Ask on SONNET as deployed (prompt.ts:8): contribution €1.45 per subscriber-month (net revenue after store cut and variable cost €0.612), break-even 367** on €533/mo fixed (533 / 1.45). With D-security-9 (Haiku first) the contribution would be €1.79 and break-even 298. Ask ≈ $0.012/q on Sonnet; my earlier $0.0007 wrongly assumed the Haiku routing was live (corrected 11-19). Plus at today's caps costs €6.45/mo in variable cost (a real cost, against €2.07 net revenue; 11-12 weekly), so D-finance-5 is needed before launch.
- **PRICE CHECK 12-21 (Karan considering Plus €4.99 / Max €8.99; NOT decided):** `reports/finance/2026-12-21-price-check.md` + `.py`. Plus contribution €2.86 (15%) / €2.41 (26%), break-even 187 / 222; Max €4.88 / €4.06. Both lose money at today's caps (−€6.61 / −€7.11). Yearly: Research proposes €39.99, which passes at 1–3 accounts per payer (break-even 316); €49.99 is better on cost (234). Max: no price until the licence quote (both departments). The .py is now the live model; the €1.45 / 367 above is the old basis for €34.99/yr.
- **CORRECTED 12-21: a free user is NOT €0.011.** Live ask-finly v32 answers free users on Sonnet: up to €0.131 a month at the free caps, €0.026 Haiku-first. Only parse, categorize and receipts run on Haiku for free. Haiku-first must ship before a free launch. **Free bank sync stays unaffordable.**
- Measured 12-21 (function logs, n=5 small imports): €0.028 per import, not €0.10. One import can hold several PDFs; the largest possible is about €0.76. Supabase is on the FREE plan today (€0; logs kept 1 day), Pro $25 assumed at launch.
- Store commission verified 11-12: Google 15% on subscriptions; **Apple EU IAP 26%, or 15% only with Small Business Program enrolment**. Without SBP, Ask on Sonnet: **€1.19 contribution, break-even 450** (Board, confirmed 12-13; the old ~353 assumed Haiku Ask). The paid Apple account exists since 12-13, so SBP can be applied for now.
- AI prices verified live 11-05. Enable Banking €500/mo Y1, €0.50/acct/mo (D-finance-4: wording corrected).

## Open threads

- Thinking tokens: unmeasured. D-finance-6 approved 11-15: Karan reads console output tokens per request for one week; re-cost when he does.
- D-finance-5 approved 11-15 (PDF-only Plus cap of 5; Engineering builds).
- **Market data (D-legal-6 decided 12-21, decisions.md): commercial licence by launch, or the tool off. Covers Ask research mode, so it is a PLUS launch cost, not Max-only** (replaces my 11-19 "no launch exposure"). Price: **list price only, Twelve Data Venture $149/mo or $124 billed yearly; terms unconfirmed** (`reports/founder/2026-12-21-market-data-price.md`). It does not license Alpha Vantage, the tool Ask research uses. The public $49.99 (Alpha Vantage) / $99 (Twelve Data Pro) prices are personal plans, not a commercial price. Not in the €533/mo fixed or break-even 367. Sensitivity (arithmetic, not a quote): every €100/mo of licence adds 69 Plus subscribers to break-even at €1.45 contribution. Tool off = €0 licence. Testers stay on the non-commercial key. Max break-evens for the quotes/market tabs: 11-19 weekly.
- **D-finance-7 REVISED 12-21: yes, send now** (was "no for now", which assumed Max-only). Questions are free, set the licence-or-off choice, and commit to nothing. Alpha Vantage first (it is the research-mode tool), Twelve Data as the alternative. Drafts: Legal's partner register §5 and §7; add "does it cover AI answers written from the data?". Waits for Karan's word; not sent.
- **Unmodelled Plus cost: research questions.** wantsResearch is a broad regex ("share", "market", "index", "fund", "price of"...). It runs on Sonnet (D-security-7) + $10/1,000 searches, worst case ≈$0.06/question (3 searches max via max_uses + result tokens) vs $0.012 for a plain Sonnet Ask. Measure the research share with D-finance-6; consider a research sub-cap.
- Founder's price-floor.py, section 2: exact one-line fix sent 11-15 (`var(u, sync=False)`, label "before sync"); break-evens unchanged.
- Usage per subscriber: no data. The Vienna TestFlight cohort is the real source.
- The lifetime fork. (Supabase plan and Max model answered 12-21.)
- **Entity: no company for now (D-founder-14, 12-14).** Karan is an independent developer until the app earns. Finance consequence, not yet costed: costs and any store revenue run through him personally (Einzelunternehmer-style VAT/OSS and income tax questions; co-tax-advisor, issue-spotting only). FFG/INVEST routes closed for now.
- **Friends pilot cost (D-founder-15/17):** Karan pays friends' AI (comped to Max: Sonnet, research, discover) and banks run on PRODUCTION Enable Banking. Open: does production use trigger the €500/mo Y1 minimum, and is that a contract signature (D-board-3 says no signature until the money has a source)? Check the Enable Banking quote/terms with Legal; do not assume. **Answered 12-20: no evidence of a charge** (that restricted mode is free is implied by EB's docs, not stated; Legal note, open item 5). Legal APPROVE IF (`reports/legal/2026-12-20-eb-production-pilot-billing.md`): without a contract the production app runs in 'restricted mode' (EB FAQ + docs, read 12-20), and the €500/mo binds only through a signed contract + KYB. Finance re-read the quote PDF (repo root, 14 pages, pricing slide = startup ramp + standard €1,500 minimum invoicing + €0.50/0.30/0.20 per account): **no clause on billing at activation**; it is a price sheet, not terms. Conditions (Legal): Karan confirms the Control Panel shows restricted, with no contract/KYB/billing; a handful of named friends, free, Karan links each; nothing public before a contract. Still unverified: EB Terms 'Restriction of Use' (page loaded empty for Legal).
- Budget caps: unchanged (Founder now logs the weekly %). Readings so far: 39% → 59% (week 1), 8% (11-12), 22% at Fri 11-13 (end of week 2), 30% at 11-19, 34% at Fri 11-20 (end of week 3), 31% at 11-26. The company is far under 75%.

## Skipped cycles

- 2026-12-17 weekly: SKIPPED under the skip rule (weekly limit 93% used, resets Fri 12-18 21:00). Nothing worked on.

## Next step

**Week of 12-21 (Founder objective 4, eb37cf3):** run in the Thu 12-24 cycle: January pack for 1 Jan (bank line "no evidence of a charge"; burn/runway waits on Karan's bill figures); Board meeting 2 reads it at 14:00. **2026-12-20:** First cycle: (1) cost the friends pilot: AI per comped Max user from the pilot console (bank side 12-20: no evidence of a charge under restricted mode; free is implied, not stated); (2) January pack on 1 Jan; (3) tax view of 'no company' (co-tax-advisor). Burn and runway are still blocked on Karan's three bill figures (asked 11-26). Next: re-cost the AI lines from the friends-trial usage and D-finance-6. Re-run §2 of the December pack when SBP or D-security-9 lands. January pack: market data = Twelve Data Venture $149/mo ($124 yearly billing), marked "list price, licence terms unconfirmed, add-ons may apply" (Founder 12-21); show break-even with and without it, since with Max hidden and the Alpha Vantage tool off launch needs no licence; use the 12-21 price-check model; write the bank line as "no evidence of a charge", never "€0"; label €1.45/€1.79/€1.19 as contribution, never cost (Board 12-21).
