# research — state (onboarded 2026-11-02)

**Mandate:** the outside view: competitors, customers, prices, per market (AT, DE; tests SI, DK).
Staff: `co-competitor-analyst`, `co-persona`, `co-research-synth`. Panels via `.claude/skills/company/tools/panel.py`
(`--dir company/research/panel-<slug>`), price answers via `van_westendorp.py`. All panel output is synthetic = hypothesis only.

## What I know (sources read: competitors-2026-10.md, offering-2026-10.md, charter, org, departments)

- Competitor file (2026-10-27) covers ~22 apps. Main finding: "safe to spend until payday" is not unique
  (Finanzguru, PocketGuard, Revolut Pockets, finanzblick forecast). Strongest USP candidate: AI that acts on a
  local-first base; closest rival on privacy+region is Outbank (€3.99/mo, €39.99/yr, DE/AT/CH).
- Offering draft: Free / Plus / Max; bank sync paid (Enable Banking €500 Y1 + €0.50/account/yr). Proposed Plus
  €3.49/mo or €34.99/yr, Max €6.99/mo or €59.99/yr, lifetime fork (a/b/c) — all **[Karan sets]**.

## Gaps in the record (my open questions)

- UNVERIFIED in the competitor file: Finanzguru AT bank coverage and its privacy label; finanzblick rating;
  bunq/Emma/Toshl/Wallet/Lunch Money EU pricing and coverage; Banking4 AT; Revolut OB launch date.
- Finanzguru "Budget is Plus-only" (V1) unconfirmed; V1–V7 are for Karan to check by hand.
- No demand evidence at all for SI or DK; no segment/persona cards exist yet; the 14-salary AT gap (opp. #13) is unverified.
- Competitor data is 6 days old; prices (MoneyMoney doubled Sept 2026, Finanzguru A/B-tests) move.

## Open threads (waiting on whom)

- None dispatched. No panel run (onboarding only). Pricing/tier changes need Finance + a research panel before Karan.

## Next step (first real cycle, Wed)

1. Monthly competitor refresh: `co-competitor-analyst` per UNVERIFIED competitor (Finanzguru AT, Outbank, finanzblick, George first), output `company/reports/research/`.
2. Persona panel `--n 20` on the Plus/Max price points and lifetime fork (AT first, DE second), then `van_westendorp.py`;
   label synthetic; propose the cheapest real test (Vienna TestFlight cohort interviews, per offering §5).
3. Hand price findings to Finance (cost) — nothing is sent outside the company.
