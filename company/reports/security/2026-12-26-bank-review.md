# bank function review (Legal R1, R9), 2026-12-26. Fixed on claude/co-security-d64bd1 @ 033c5705. NOT deployed. Rollback: git revert 033c5705
Both findings CONFIRMED by reading; path traversal confirmed by URL parsing. Nothing tested live.
1. HIGH (was "serious but unlikely"): no ownership check on fetch_tx/balances. Also a crafted account_uid ("../application", "../sessions/<id>?") reached other Enable Banking GET paths with our app key; responses are filtered to transaction fields, so the added exposure is small. Fix: id must be in the caller's bank_sessions.account_uids; encoded in the path.
2. MEDIUM: disconnect left the consent live and removed the only handle to revoke it. Fix: revoke at EB (404 = done) then delete; on failure keep the row and stop serving its accounts; disconnect no longer needs a paid plan. Renewal at the cap sends release_only so the old consent survives a cancelled renewal (iOS changed; Android logged).
3. finalize ignored a failed ledger write (supabase returns {error}, never throws, so the try/catch did nothing): now retried, then consent ended and an error shown.
Tests: bank/test/run.sh 18/18; iOS Bank+CloudClient 62/62; deno check ok.
Limits: a failed revoke is not shown in the app (response has revoked:false; Engineering could say "also remove it at your bank"). Connections disconnected before this fix stay live at EB until they expire and cannot be found from our ledger.

## Before deploying bank (Karan)
A connected account with no ledger row will show "please reconnect". Check in the SQL editor:
  select user_id, count(*) as sessions, sum(cardinality(account_uids)) as accounts from public.bank_sessions group by 1;
Compare with each tester's connected accounts. Then: supabase functions deploy bank ; supabase functions deploy merchant-dict

## MERCHANT_DICT_K
Deployed value NOT confirmed (secrets not read). The code floor is now 5, which settles it once merchant-dict is redeployed. Before that: "supabase secrets list"; if MERCHANT_DICT_K is absent, K is 5.

## Web deletion page: manual procedure
NOT ready, do not publish yet. A by-hand procedure cannot remove merchant_votes: they are keyed sha256(user id | MERCHANT_DICT_SALT) and Supabase does not show a stored secret. It needs the operator variant of delete-account (Flow 13 section 9.3), which also covers the EB revoke. D-founder-5 (publish) waits for Android; Security builds it then, or earlier if Karan wants the page.
