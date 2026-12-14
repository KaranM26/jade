# Security review of Design's Flow 13 (delete account), 2026-11-15
Asked by Design (claude/co-design-2c8ffb @ fd89ae7). I could not read the flow HTML from that commit (`.src/f13-body.html` is not at that path in fd89ae7), so this judges the two points as Design described them in the message plus my own code reading. Issue-spotting, nothing run.

## (1) No typed "DELETE" in the UI: APPROVE IF
A typed word is not a security control here (the client sends a constant either way); two deliberate steps plus a system destructive confirm are fine. Conditions:
- The review page states what goes and what stays: local data wiped, bank consents revoked, and that an App Store/Play subscription is NOT cancelled by deleting the account.
- The system confirm's button is the verb ("Delete account"), destructive style, never "OK".
- App Lock check when App Lock is on (as proposed). No re-entry of the password: acceptable, since the unlocked device already holds all the data.
- The client still sends `{"confirm":"DELETE"}` and the server rejects anything else: that is a protocol guard against a stray call, not user intent.
- NO deep link, URL scheme (`com.karan.finly://`), Shortcut/Siri intent or push action may reach the delete call or the review page's confirm step.
- Accessibility: the confirm is reachable and announced by VoiceOver/TalkBack as destructive (Design's WCAG 3.3.4 reasoning is sound).

## (2) Additions to my function spec
- **Revoke Enable Banking sessions before deleteUser: APPROVE.** Verified: `bank` op `forget_session` (bank/index.ts:92-94) only deletes our `bank_sessions` row; nothing calls Enable Banking, so consent stays live at the bank. The EB helper (`ebJwt`, `eb`, bank/index.ts:20-55) is private to that function; extract it to `_shared/enablebanking.ts` (mechanical, but it touches the live bank function: Engineering reviews) and have delete-account call EB's delete-session endpoint (`DELETE /sessions/{session_id}`; I did NOT verify this against Enable Banking's docs, check before building) for every row in `bank_sessions` for the user, treating 404 as already revoked. A failure must not block deletion; it sets `bank_revoked:false` and the UI tells the user to revoke at their bank.
- **Return `{ok:true, bank_revoked:bool}`: APPROVE.**
- **Retry safe: APPROVE IF** the function is ordered so partial failure is retryable: (a) revoke EB sessions, (b) delete merchant_votes, (c) deleteUser LAST; every step idempotent. On the client, a bare 401 is NOT proof of deletion (an expired token also gives 401, and the user would believe an account was deleted that was not). Rule: refresh the session first; only a refresh failure for a missing user (not a network error, not an expired refresh token) after a sent request counts as done; otherwise sign in again and re-call.
- **Revoke Apple token when Sign in with Apple is on: APPROVE, but open.** Apple's guideline requires revoking the token through Apple's REST endpoint using a client secret JWT, and that needs the Apple refresh token captured at sign-in and a paid developer account. Nothing in the repo stores one; needs its own design when SIWA is built.
- **RevenueCat webhook: it does NOT ignore a deleted user.** revenuecat-webhook/index.ts:87-90, the revoke branch and the TRANSFER branch (:66,:73) upsert `entitlements` for any UUID `app_user_id` with no check that the auth user still exists. Today a later RENEWAL/EXPIRATION recreates an orphan row; once the FK migration is applied the upsert fails with a foreign-key error and the function returns 500, so RevenueCat retries. Fix (small, mine to build with approval): treat Postgres error code 23503 on all four upserts as `return json({ok:true, ignored:"deleted user"})`. Also consider RevenueCat's own subscriber-delete API for Art. 17 (Legal's call).

## Order of build
1. FK migration (Karan runs it, step-1 counts first). 2. Webhook 23503 handling. 3. `_shared/enablebanking.ts` + delete-account function. 4. Client flow after Design's doc is final. Nothing is deployed by me.
