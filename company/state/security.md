# security — state (2026-12-20, onboarding after repo move)
Mandate: store, keys, auth, edge functions, prompt injection, Ask Jade quality/cost. Staff: co-security-reviewer, co-ai-evals.
Branch claude/co-security-d64bd1 == main ebd408f. Verified: deno check 16/16, eval tests 6/6, delete-account tests 8/8, no secrets tracked.
Waiting on Karan: confirm deploys (ask-finly, categorize, merchant-dict D-15); D-security-9 eval run; D-security-12 migration steps; delete-account deploy.
Waiting on Founder: record whether D-founder-16 covers Enable Banking session revoke (D-security-14 EB part).
Open risks: AV key in URL; Pulse minimisation; Apple token revoke on delete (SIWA now built); Haiku research mode untested.
Next: D-security-16 spec done (security-reports/2026-12-20-d-security-16-revoke-spec.md): EB endpoint verified; Apple revoke needs authorizationCode from a fresh SIWA at delete time (app never sends it today). Awaiting Founder/Engineering: agree request shape, then Security builds function + fake tests. Karan: Apple client id, 4 APPLE_* secrets, deploy.
2026-12-21 reviewed: Engineering 54306e6 APPROVE; Design broker-import 83c6a141 APPROVE IF (ticker pattern, parser limits, name cap, resetTables). Open: XLSX.swift can crash on a malformed file (shipped in statement import).
