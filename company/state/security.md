# security — state (2026-12-26, weekly)
Mandate: store, keys, auth, edge functions, prompt injection, Ask Jade quality/cost. Staff: co-security-reviewer, co-ai-evals.
Branch claude/co-security-d64bd1 (pushed, not merged): ask-finly→ask-jade (D-founder-37), Apple revoke server half (d306eeca, D-security-16). Nothing of it deployed.

## Waiting on Karan
- Apple key + 4 APPLE_* secrets, then redeploy delete-account (live is v1). Steps: security-reports/2026-12-21-apple-revoke-build.md
- Deploy ask-jade then ask-finly. categorize looks undeployed since 10-28. D-security-9 eval run and D-security-12 migration still unrun.
- EB repeat-delete: run scratchpad/eb_repeat_delete.mjs with a SANDBOX app.
- CLAUDE.md note still says "Founder to log"; change to D-founder-37 needs Karan's yes.
## Waiting on others
- Engineering: Apple iPhone half; "Delete everything" should sign out; drop implicit-token fallback; XLSX.swift crash on a malformed file (broker D9 waits on Karan).
## Next
Review Engineering's Apple iPhone half when pushed. Report: security-reports/2026-12-26-weekly.md
Bank review 033c5705: ownership + revoke fixed on branch, not deployed; check bank_sessions rows before deploy. security-reports/2026-12-26-bank-review.md

## 2026-12-29
- Bank runbook: security-reports/2026-12-29-bank-deploy-runbook.md (nothing deployed; live bank v20, merchant-dict v6).
- Action 8 removed from ask-jade: claude/co-security-d64bd1 c5c3aaa5 (not deployed, no paid evals).
