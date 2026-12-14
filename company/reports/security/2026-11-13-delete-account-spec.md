# delete-account: spec (DRAFT, nothing built, 2026-11-13)
Why: Legal F5 / my verdict (4) of 2026-11-12. The FK migration (db/migrations/migration_2026-11-13_account_delete_cascade.sql on branch co-security-router) fixes three tables but nothing in the repo deletes an account at all, and merchant_votes cannot be cleaned by SQL.

Edge function `delete-account` (new function = needs Finance cost + Security review per org.md; deploy is Karan's):
1. POST, Bearer JWT, `auth.getUser()` as in ask-finly. Body must be `{"confirm":"DELETE"}`; reject anything else.
2. Compute `device = sha256hex(user.id + "|" + MERCHANT_DICT_SALT)` (same code as merchant-dict/index.ts:91) and `delete from merchant_votes where device_hash = device` (service role).
3. `supabase.auth.admin.deleteUser(user.id)`: with the migration applied this cascades profiles-era tables, entitlements, usage_counters, bank_sessions.
4. Do NOT log the user id or email. Return `{ok:true}`; client then wipes the local store and signs out.
Open points for Karan/Legal: Enable Banking consent should be revoked too (call their API to delete the session before dropping bank_sessions; needs a check of the AISP terms); RevenueCat subscriber record is separate (account deletion does not cancel an App Store subscription: UX copy must say so); merchant_dictionary rows are k-anonymous aggregates and stay; Anthropic retention is outside our control (Legal's retention item). Client UI: Settings → Account → Delete account with a typed confirmation, iOS + Android parity (Design flow first, per /journey).
Not built because it is a new edge function and a privacy-promise change: approval-list item.
