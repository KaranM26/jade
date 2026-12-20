# security — state (2026-12-20, onboarding after repo move)
Mandate: store, keys, auth, edge functions, prompt injection, Ask Jade quality/cost. Staff: co-security-reviewer, co-ai-evals.
Branch claude/co-security-d64bd1 == main ebd408f. Verified: deno check 16/16, eval tests 6/6, delete-account tests 8/8, no secrets tracked.
Waiting on Karan: confirm deploys (ask-finly, categorize, merchant-dict D-15); D-security-9 eval run; D-security-12 migration steps; delete-account deploy.
Waiting on Founder: record whether D-founder-16 covers Enable Banking session revoke (D-security-14 EB part).
Open risks: AV key in URL; Pulse minimisation; Apple token revoke on delete (SIWA now built); Haiku research mode untested.
Next: review Apple/Google sign-in token handling + Flow 13 UI. Report: security-reports/2026-12-20-onboarding.md
