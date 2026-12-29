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

## Live model (prices NOT decided: D-finance-9)

- **Model: `reports/finance/2026-12-21-price-check.py`** (+ `.md`). Pack tables: `2027-01-pack.py`. The `numbers-plus-*.json` files and the December pack are the old basis (€1.45 / 367).
- **Contribution** per payer-month (never "cost"), AT, Apple 15% / 26%: Plus €34.99/yr €1.39 / €1.13; €39.99/yr €1.69 / €1.38; €4.99/mo €2.86 / €2.41; Max €8.99/mo €4.88 / €4.06.
- **Break-even, Plus only:** 383 / 316 / **187** at 15% (474 / 386 / 222 at 26%). Fixed €533.25/mo at launch.
- Both plans lose money at today's caps (Plus −€6.61, Max −€7.11 at €4.99 / €8.99). Accounts per payer matter most: 1,000 payers leave €2,330 at 1 account, €330 at 5.
- Ask is on Sonnet for EVERY tier in the live ask-finly (v32, re-checked 12-26): €0.012 a question; a free user up to €0.131/mo (€0.026 Haiku-first, built, not deployed). Import €0.028 measured (n=5).
- Bank line: "no evidence of a charge", never "€0" (Legal 12-20). Enable Banking Y1 €500/mo, €0.50/account/mo. **Free bank sync is unaffordable.**
- Market data: Twelve Data Venture $149/mo ($124 yearly billing), "list price, licence terms unconfirmed, add-ons may apply". Does not license Alpha Vantage. Max hidden + that tool off = no licence at launch.
- Supabase: FREE plan (12-26), logs kept 1 day. Pro $25 assumed at launch.

## Waiting on Karan

- For burn and runway: (1) last month's Anthropic API invoice, (2) cash set aside for Jade, (3) a look at the Enable Banking Control Panel (restricted mode? any contract or billing?).
- D-finance-7 (send vendor questions: yes) · D-finance-8 (Apple Small Business Program: yes) · D-finance-9 (plan with €4.99/mo + €39.99/yr, no Max price: yes) · D-finance-6 (console token read, approved 11-15, not done).

## Open threads

- Usage per user: no data. The pilot is the first source; comped friends have no ceiling. usage_counters totals would show it, but SQL runs only on Karan's word.
- Ask's research trigger matches "supermarket", "refund", "share of the rent" (up to €0.06 a question). Sent to Founder for Engineering 12-21.
- D-finance-5 (parse cap 5) and D-engineering-2: approved / waiting, not in the code (entitlements.ts:42 still 30).
- Enable Banking: what counts as an "account", and the price above the included number in the startup years. EB Terms "Restriction of Use" still unread.
- No company (D-founder-14): tax questions in `reports/finance/2026-12-26-no-company-tax-issues.md`; needs a real adviser before the first sale. Residence and job not on file.
- The lifetime tier fork.
- Weekly % readings: 39 → 59 (wk 1), 22 (11-13), 34 (11-20), 39 (11-27), 93 (12-17), 9 (12-20), 1 (12-26, just after reset). Caps unchanged.

## Cycles

- 2026-12-17: skipped (93% used). 2026-12-24: ran late, on 12-26, one staff dispatch (tax advisor, ~63K tokens). January pack done: `reports/finance/2027-01-pack.md`.

## Next step

**Week of 12-28 (Founder objective 4, 8d19d4c8):** Friday 1 Jan, before Board at 14:00: re-check the January pack (`reports/finance/2027-01-pack.md`) against decisions.md, the live ask-finly version and the caps; change only what changed; then tell the Board session it is ready. Burn and runway stay "unknown" until Karan sends the Anthropic invoice, the cash figure and the Enable Banking check: no estimates. Prices undecided (D-finance-9). **Skip Thursday 12-31's weekly unless something is urgent.**
After that: re-cost AI from real pilot usage if available; re-run the model if D-finance-9 is decided or Haiku-first is deployed.
