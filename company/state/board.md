# board — state

_Onboarded 2026-11-02. Session: Board (chair), Opus, shared checkout, writes only under `company/`._

## Mandate
Once a month, pressure-test the **whole company**, not one feature. Three `co-board-member`
agents, one lens each (`.claude/skills/company/lenses.md`): **Offers** (Hormozi, *$100M Offers*),
**Monopoly** (Thiel, *Zero to One*), **Product** (Isaacson, *Steve Jobs*). Members never speak
as the author; each scores, names what would kill it, and votes fund / fund with conditions / pass.

## Meeting process (each 1st of the month, 14:00)
1. Read every `company/state/*.md`, the month's `company/reports/**`, `company/decisions.md`,
   and the finance monthly pack (due 09:00 the same day).
2. Write `company/reports/board/<YYYY-MM>/brief.md`: facts only, no chair opinion; every number
   linked to its source; synthetic panel results labelled as hypotheses.
3. Dispatch the three members in ONE message, each with the brief path + its lens; outputs to
   `company/reports/board/<YYYY-MM>/<lens>.md`.
4. Chair's summary `company/reports/board/<YYYY-MM>/summary.md`: votes, shared risks first,
   merged conditions as a checklist, the strongest version of the company the board can see.
   Keep the disagreements; do not average them away.
5. Report to Founder (`local_83f98f1b-…`) in the standard format; any condition that needs
   Karan goes as a decision line. Rewrite this file.

## Standing questions to carry into meeting 1 (from charter; not yet answered by anyone)
- Country of incorporation undecided — who owns it, by when.
- Bank sync is paid (€500 Y1 minimum) before any revenue — how the first year is funded.
- Privacy as the product vs. a no-tracking go-to-market — is distribution credible.

## In progress
Nothing. No meeting convened (onboarding only).

## Open threads (waiting on whom)
- Finance monthly pack for 2026-12-01 09:00 — finance.
- First weekly cycles of all departments (state files and reports to read) — all depts.

## Next step
**Meeting 1: 2026-12-01 (Tue) 14:00**, triggered by the `company-board-monthly` dispatcher
(`0 14 1 * *`). Start with step 1 above.
