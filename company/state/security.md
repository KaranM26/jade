# security — state (2026-12-18, weekly)

Mandate: encrypted store, keys, auth, edge functions, prompt injection, Ask Jade quality and cost. Staff: co-security-reviewer, co-ai-evals.

## Done since 11-27
- 12-13: delete-account review, APPROVE IF (EB fetch timeout; iOS never erase on `pending`; "couldn't confirm" copy). security-reports/2026-12-13-delete-account-code-review.md. Follow-ups: webhook ignore deleted users before subscriptions; disconnected banks never revoked at EB.
- 12-14: merchant-dict new keys proposal -> D-security-15 approved by Karan; Founder built it in main (uncommitted); diff reviewed 12-18: APPROVE (12 keys server = iOS; test pins iOS set only). security-reports/2026-12-14-merchant-dict-new-keys.md.
- Earlier, still true: branch co-security-router @ 49f1eac (Haiku first, caps, clamps), ship patch security-reports/security-all-vs-1e9a8a0.patch, FK migration draft (not run).

## Waiting on Karan (all approved, his hands)
- Deploy merchant-dict (before the iOS build), delete-account (after condition 1), ask-finly + categorize from the patch.
- D-security-9 routed eval (~$0.20); D-security-12 migration step 1 orphan counts.
- Optional: delete old gambling/gaming votes in merchant_votes / merchant_dictionary.

## Waiting on others
- Engineering: delete-account iOS conditions 2 and 3 (not seen fixed). Android on hold (D-founder-27).
- D-security-14 webhook 23503 fix: not yet approved; needed before any store subscription.

## Open risks
- No Deno type-check of any function. Research mode on Haiku untested. AV key in URL. Pulse minimisation. Apple token revoke needs SIWA. iCloud makes git and main-checkout reads time out.

## Next
- Nothing to build without a decision. On request: re-review delete-account once conditions land; regenerate the ship patch if branches move.
- UNSENT to Founder (SendMessage classifier failed twice): the merchant-dict APPROVE verdict above.
