# iOS ConsentBanner Reconnect vs the bank connection cap (2026-11-24, read-only)
Verdict: APPROVE IF the button follows the rule below. Read: supabase/functions/bank/index.ts:72-145, _shared/entitlements.ts:135-154, BankRail.swift:106-125, BankModel.swift:279, OverviewScreen.swift:340-352, OverviewScreen.kt:222-234. Nothing run.

## How the cap works (verified)
- Cap = rows in `bank_sessions` whose `created_at` is within the last 90 days (entitlements.ts:149-153). Plus 3, Max 5; `comp` and `trial` entitlements are exempt (bank/index.ts:77).
- It is checked ONLY on `op:"connect"` (bank/index.ts:76-86), before the redirect. A denial is `gateDenial` with reason `limit` and feature `bank_cap`.
- A row is written at `finalize` (:139), and removed only by `forget_session` (:92-94), which the client calls when the LAST local account of a session is disconnected (BankRail.sessionToForget, BankModel.swift:279). Expiry removes nothing: the row just ages out of the 90-day window. A consent is valid 89 days, so an expired consent still counts for about one more day.

## What goes wrong with a naive Reconnect
Reconnect = a fresh `connect` + `finalize` = a NEW session row, while the old row still counts. So a Plus user with 3 banks cannot renew any of them (3 used, 3 cap) until the old row ages out, and one with 2 banks who renews A (3 rows) is then blocked renewing B. This is the normal case, not an edge case. The generic message ("Disconnect one to make room", BankRail.swift:120-122) would be wrong for a renewal.

## The rule the button must follow
1. Reconnect starts a normal `connect` for the SAME bank (bank_name and country of the connection being renewed). Never try to reuse or extend the old session: Enable Banking consents cannot be extended, a fresh authorization is needed.
2. Offer it only when the consent is expiring (the banner's window, at most 7 days left) or expired, and only for paid tiers.
3. Call `connect`. If it is denied with `limit`/`bank_cap` AND this is a renewal: call `forgetSession(oldSessionID)` for the session being renewed, then retry `connect` ONCE. Never forget first (if the user abandons the bank page, nothing was lost); never forget a session that is not the one being renewed; if the retry is denied too, show the normal limit message.
4. On `finalize` success: replace the old local connection(s) of that bank (match bank name + masked IBAN) with the new ones so there are no duplicates; do not call `forgetSession` again for the old session if step 3 already did (it is idempotent either way).
5. Do not revoke the old consent at the bank on reconnect (nothing in `bank` can, and a failed renewal would leave the user with no connection). Revocation arrives with delete-account's shared Enable Banking helper.
6. A renewal that is abandoned or fails must leave the existing connection and its data untouched.

## Accepted residual risk
Between step 3 and the old consent's expiry (at most about 7 days) the ledger shows one connection fewer than the user really holds (the old consent still syncs locally). That is cap + 1 for under a week, which costs Jade at most about €0.50 per extra account per month in Enable Banking fees. It is the same exposure any user already has by editing the client, since `forget_session` is client-called and the cap is honour-based.

## Cleaner version (needs a server change, mine to build with a go, deploy is Karan's)
`connect` takes `renews_session_id`; the server excludes that session (if it belongs to the caller and is in its last 7 days or expired) from the count. Then the client never forgets early and the cap stays exact. Until then the rule above is safe to ship in the iOS app alone.
