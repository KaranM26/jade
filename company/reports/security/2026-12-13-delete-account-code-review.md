# delete-account function + iOS flow: review (2026-12-13)

Verdict: **APPROVE IF** (1-3). Read the function, AccountDeletion.swift, DeleteAccountUI.swift, Cloud.swift invoke/refresh, config.toml. Ran test/run.sh: 12 PASS (fakes). Not run: Swift tests, Deno type-check, the real EB call.

The function meets my 2026-11-13 spec and 11-15 order conditions (revoke, votes, rows, deleteUser last; 401 never success; no ids logged; verify_jwt stays on by default).
EB endpoint: correct. `DELETE /sessions/{session_id}`, PSU headers optional, 200 on success (https://enablebanking.com/docs/api/reference/). Response for an already closed/revoked session is not documented per code (422 possible): that only shows the manual bank line. Harmless.

## Conditions
1. **Function, before deploy.** `revoke()` has no timeout and runs serially. A hanging EB call outlasts the client's request, which then reads as failure. Add `signal: AbortSignal.timeout(5000)` to the fetch.
2. **iOS, data loss.** `AccountDeletion.finish`: `pending` + `session == nil` falls through to `erase()`. A Keychain read that fails at launch (`try? store.load()`) after a kill mid-call erases the phone with no server confirmation. Never erase on `pending`: `if case .pending = s { stage = nil; return }`.
3. **iOS, false message.** If the server deletes but the answer is lost (timeout, network drop), S1 says "Nothing has changed". Retry gets 401, refresh is rejected, the session is cleared, and the phone is never erased although Erase was chosen. It is also false after a partial server failure (consents revoked, rows gone, deleteUser failed). Fix: copy "We couldn't confirm your account was deleted. Try again." and, on a retry whose refresh says the user no longer exists, treat it as done (11-15 rule). Copy alone is enough for the pilot; the erase-on-retry can follow.

## Follow-ups (not blocking the pilot)
- Before any store subscription: revenuecat-webhook must ignore deleted users. Without the FK migration a late event re-creates an entitlements row with the deleted id; with it, 500 and retries. S1 must then also say the subscription is not cancelled.
- Pre-existing: `forget_session` (disconnect, renewal) drops the ledger row without ending the consent at EB, so account deletion cannot revoke those, yet `bank_revoked` is true. Fix in `bank`: call EB DELETE there too.
- If revoke fails and a later step fails, the retry has no session rows left and returns bank_revoked:true.
- The FK migration is no longer needed for this function; it stays useful as a backstop.
