# Runbook: deploy the `bank` + `merchant-dict` fix (033c5705)

2026-12-29 · Security & AI · **Nothing has been deployed or run. Karan has not approved this yet.**

## The app on your phone (74dc9867): no need to update it first
It lacks `release_only`, so a renewal that hits the bank cap (3 Plus, 5 Max) makes the new server treat
it as a real disconnect: **the old consent is revoked and its row deleted before the new one exists.**
- New bank sign-in succeeds: no difference.
- Cancelled or fails: that bank stops syncing until you connect it again. Imported transactions stay.

It can only happen if your entitlement `source` is **not** `comp` or `trial` (those skip the cap) **and**
`counting_toward_cap` is at the cap. Step 1 shows both. If both are true, don't tap Reconnect until the
app is updated. The newer app against today's live server behaves as today, so either order works.

## 1. Row check (Supabase SQL editor, read only)
```sql
select u.email, e.tier, e.source, e.expires_at,
       count(b.session_id) as sessions,
       count(b.session_id) filter (where b.created_at > now() - interval '90 days') as counting_toward_cap,
       coalesce(sum(cardinality(b.account_uids)), 0) as accounts
from public.bank_sessions b
full join public.entitlements e using (user_id)
left join auth.users u on u.id = user_id
group by 1, 2, 3, 4 order by 1;
```
Compare `accounts` with the bank accounts each person sees in their app. Fewer: someone will have to
reconnect. Equal or more is a good sign, not proof (old and renewed consents add ids too); **Sync now**
after the deploy is the real test.

**Who must reconnect:** anyone with an account shown in the app but not in these rows. Possible causes:
connected before the ledger existed, a ledger write that failed silently, or a renewal at the cap that was
cancelled. They see "This bank connection is no longer linked. Please reconnect it." (balances stop
updating). No Reconnect button appears for this: **disconnect that bank, then connect it again**, and
check for doubled transactions after the first sync.

Also: `select count(*) from public.merchant_dictionary where votes < 5;` The new floor does not remove
entries already published with fewer than 5 votes. Above 0 means a cleanup migration, on your word.

## 2. Deploy (bank first; ask testers not to connect or renew meanwhile)
```bash
git -C ~/Developer/jade worktree add --detach /tmp/jade-bank 033c5705
```
```bash
cd /tmp/jade-bank && supabase functions deploy bank --project-ref agdzhjmtainufezpgamx
```
```bash
cd /tmp/jade-bank && supabase functions deploy merchant-dict --project-ref agdzhjmtainufezpgamx
```
No SQL, no new secrets. **Until this is merged, don't deploy these two from main or another branch**:
that silently undoes the fix.

## 3. Test
1. Phone, bank settings: **Sync now** says "Already up to date" or imports; balances still show.
2. Function logs for `bank`: no 500s, no `bank: consent revoke failed`.
3. Optional, ends a real consent: disconnect one bank, check it shows revoked in the Enable Banking
   control panel, connect it again.
4. `merchant-dict`: import or categorise something; logs show 200.

The "someone else's account gets 403" case is covered only by the offline tests (18/18, simulated bank).

## 4. Go back to the live version
The parent commit holds what is live now (`bank` v20, `merchant-dict` v6; compared by reading, not byte
for byte).
```bash
git -C ~/Developer/jade worktree add --detach /tmp/jade-bank-old 033c5705~1
```
```bash
cd /tmp/jade-bank-old && supabase functions deploy bank --project-ref agdzhjmtainufezpgamx
```
```bash
cd /tmp/jade-bank-old && supabase functions deploy merchant-dict --project-ref agdzhjmtainufezpgamx
```
This brings both holes back. Consents already revoked stay revoked. Rows the new server edited do no harm.
