# D-security-16: EB revoke check + Sign in with Apple revoke spec (2026-12-20)
Decision: company/decisions.md l.132 (518a9eb). Spec only, no code change, no deploy. Sources read 2026-12-20.

## 1. Enable Banking revoke: endpoint VERIFIED
Source: https://enablebanking.com/docs/api/reference/ ("User sessions")
- `DELETE https://api.enablebanking.com/sessions/{session_id}`, Bearer RS256 JWT (kid = app id, iss "enablebanking.com", aud "api.enablebanking.com", max TTL 86400 s). Success 200 `{"message":"OK"}`. Doc: "PSU's bank consent will be closed automatically if possible".
- delete-account/index.ts:49-57 matches method, path, auth and claims (its JWT TTL is 3600 s, fine).
- UNVERIFIED: docs list 404 among error codes but never say a repeat DELETE returns 404. The code treats 404 as revoked, a safe assumption; any other failure sets bank_revoked=false and deletion continues (matches D-security-16). Confirm the repeat-delete behaviour once in EB sandbox (Karan's sandbox pilot accounts), not in prod.
- Note: "if possible" means the bank consent may stay open at the bank; the app copy for Flow 13 should say "we ended Jade's access", not "the bank consent is cancelled".

## 2. Sign in with Apple revoke: spec
Sources (Apple, read 2026-12-20): .../documentation/signinwithapplerestapi/revoke-tokens ; .../generate-and-validate-tokens ; .../accountorganizationaldatasharing/creating-a-client-secret
- Revoke: `POST https://appleid.apple.com/auth/revoke`, form-urlencoded: client_id (App ID/Services ID, no Team ID), client_secret, token (refresh or access token), token_type_hint. 200 also when the token was already invalid.
- Exchange: `POST https://appleid.apple.com/auth/token` with grant_type=authorization_code, code (single use, valid 5 min), client_id, client_secret -> returns access_token, refresh_token, id_token.
- client_secret: JWT, alg ES256 (P-256), header kid = 10-char Sign in with Apple key id; claims iss = Team ID, iat, exp (max 15777000 s = 6 months), aud "https://appleid.apple.com", sub = client_id.

### Gap found in the code
iOS (BankModel.swift:122-134, Cloud.swift:241) sends only `identityToken` to Supabase `id_token` grant. It never reads `cred.authorizationCode`, and Supabase gets no Apple refresh token. So the server has nothing to revoke today.

### Design (recommended: nothing stored, privacy-preserving)
1. At delete time, Flow 13 asks for a fresh Sign in with Apple (only for users whose provider is apple; the session's `app_metadata.provider`), and takes `cred.authorizationCode`.
2. Client sends `{"confirm":"DELETE","apple_authorization_code":"<code>"}`. Guard changes from "exactly one key" to "confirm + optional code string, max 2 keys, code <= 2 KB".
3. delete-account, BEFORE deleteUser: exchange code at /auth/token, then revoke the returned refresh_token (hint refresh_token). Same rule as EB: failure never blocks deletion; response adds `apple_revoked: boolean`. Never log the code or tokens.
4. Alternative (store a refresh token at sign-in) rejected: it puts a long-lived Apple secret in the DB, widening what the server holds.
- Google/email users: no Apple step, `apple_revoked` omitted.

### What it needs (all Karan's hands, none done)
- Secrets: APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY (.p8 from a Sign in with Apple key), APPLE_CLIENT_ID (the iOS bundle id; must equal the audience Supabase's Apple provider expects). Supabase's Apple provider config is not visible from the repo: confirm which client id it uses. Adds new secrets and a deploy: both wait for Karan.
- Engineering: Flow 13 iOS step (re-auth + send code); Design: copy for the extra Apple sheet. Android: Google/email only, Apple token N/A (log in ANDROID_PENDING only if Android gets Apple sign-in).
- Tests: extend delete-account/test/fake.ts with a fake Apple endpoint: code exchange ok/fail, revoke ok/fail, order (Apple before deleteUser), no code or token in logs.
- Review rule: App Store 5.1.1(v) (account deletion) - Apple's wording not read in this pass (page not fetched); check before submission.

## Data-flow check (charter: Security reviews anything touching data flow)
Adds Apple as a recipient of an authorization code from the server at deletion time only. No new personal data to our servers beyond a single-use code held in memory. Needs privacy-policy mention? Legal to decide (Apple already knows the user).

## Open / next
- Karan: confirm Supabase Apple client id; ok to add the four APPLE_* secrets when we build.
- Security builds the function change + fake tests once Engineering agrees the request shape (below). Proposed request shape is above.
