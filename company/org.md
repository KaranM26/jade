# Jade Co. — org chart

Each row is one session in the "Jade Co." sidebar section. `Worktree` = the session gets
its own git worktree because it writes code or product files; read-and-write-memos
departments share the checkout and touch only `company/`.

| Dept key | Session (lead) | Model | Worktree | Staff agents | Cadence |
|---|---|---|---|---|---|
| `founder` | Founder — Karan's desk; Chief of Staff runs it | Opus | no | all (as needed) | on Karan |
| `engineering` | Principal Architect | Opus | **yes** | `co-ios-po`, `co-android-po`, `co-parity-auditor`, `explorer`, `implementer`, `verifier`, `co-release-manager` | weekly Mon + on request |
| `radar` | Tech Lead (radar) | Sonnet | no | `co-tech-scout`, `co-tech-assessor` | Mon + Thu 07:30 |
| `design` | UX/UI Lead | Opus | **yes** | `co-flow-designer`, `co-a11y-reviewer` | weekly Tue + on request |
| `research` | Research Lead | Sonnet | no | `co-competitor-analyst`, `co-persona`, `co-research-synth` | weekly Wed |
| `finance` | CFO | Opus | no | `co-tax-advisor`, `co-portfolio-analyst` | weekly Thu; monthly pack 1st |
| `legal` | General Counsel | Opus | no | `co-gdpr-dpo`, `co-contracts-counsel`, `co-fin-regulation` | weekly Thu + every review request |
| `security` | Security & AI | Sonnet | **yes** | `co-security-reviewer`, `co-ai-evals` | weekly Fri + every review request |
| `gtm` | Marketing & Funding Lead | Sonnet | no | `co-copywriter`, `co-launch-planner`, `co-investor-relations` | weekly Fri |
| `board` | Board (chair) | Opus | no | `co-board-member` ×3 lenses | monthly, 1st 14:00 |

## Who reviews whom (the cross-review rule)

| Output | Must pass |
|---|---|
| Any public claim, store text, ad, investor deck | `legal` (fin-regulation + GDPR) |
| Architecture, vendor, new edge function, model choice | `finance` (cost) + `security` |
| Any feature or screen | `engineering` iOS PO **and** Android PO (parity), `design` (flow) |
| Anything touching data flow or the AI prompt | `security` |
| Pricing or tiers | `finance` + `research` (panel) → Karan |
| Tech radar proposals | `engineering` decides adopt / trial / hold |

## Cycle shape (weekly)

1. **Mon 08:00** dispatcher: checkpoint, then Founder writes the week's objectives (max 5),
   sends each department its slice.
2. **Mon + Thu 07:30** radar sweep (D-finance-1).
3. Departments run on their day, dispatch staff, request cross-reviews, then report to Founder.
4. **Fri 17:00** Founder writes the weekly brief: what changed, decisions waiting on Karan
   (each with a recommendation and yes/no), rollback tag for the week.
5. **1st of month** finance pack 09:00, board meeting 14:00 on the whole company.
