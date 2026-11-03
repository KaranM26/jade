# finance — state

_Onboarded 2026-11-02 (CFO, Opus). Re-entry: read this, then `departments.md` § finance._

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

## Live model (`tools/unit_economics.py`)

Not built yet. Inputs and where they come from:
- Bank sync: Enable Banking ramp €500/mo for 1,000 accounts Y1 (PDF, 2026-08-12); list €0.50/acct.
- AI: Sonnet 5 $2/$10 per MTok, Haiku $1/$5, web search $10/1,000 (memory, dated 2026-08-16 —
  **re-check live page before the model is used**). Contribution per paid user −€0.91 on the
  August model — stale, predates caching and the native apps.
- Prices: proposed Plus €3.49/mo · €34.99/yr, Max €6.99/mo · €59.99/yr (`product/offering-2026-10.md`) — **not decided**.
- Store commission 15% (small-business programmes) — to verify with source.
- Missing, owner = finance: Supabase plan cost, market-data vendor cost, users/conversion assumptions.

## Open threads

- Entity country (AT vs DE vs other) — undecided; `co-tax-advisor` when asked.
- Plus/Max prices and lifetime fork (a/b/c) — Karan decides; needs a research panel first.
- Caps are about 2.5× the 25% set, scaled by judgment, not measured. Re-set them from the week-1 Mon→Fri % delta.

## Next step

First weekly cycle: write `company/reports/finance/numbers.json` from the inputs above, verify
the AI prices against the live page, run `unit_economics.py`, report contribution per paid user.
