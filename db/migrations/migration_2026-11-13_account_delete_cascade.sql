-- ════════════════════════════════════════════════════════════
-- DRAFT (Security & AI, 2026-11-13): make "delete account" actually delete.
-- NOT RUN. Karan runs this by hand in the Supabase SQL editor, after reading step 1.
--
-- Problem (Legal finding F5, verified): entitlements, usage_counters and bank_sessions
-- (migration_2026-07-17_entitlements.sql) have a user_id with NO foreign key to auth.users,
-- unlike the older tables (modules, bank, watchlist, cycle_history, price_targets, ...),
-- so deleting an auth user leaves these rows behind (GDPR Art. 17, and the policy's
-- "full account deletion" promise).
--
-- merchant_votes has no user id by design (device_hash = sha256(user_id|MERCHANT_DICT_SALT)),
-- so SQL cannot delete a user's votes; that needs the edge function that deletes accounts
-- (see company/reports/security/ delete-account spec) because only it holds the salt.
-- ════════════════════════════════════════════════════════════

-- STEP 1 — look first (read-only). Orphans that step 2 will delete:
select 'entitlements'   as t, count(*) from public.entitlements   e where not exists (select 1 from auth.users u where u.id = e.user_id)
union all
select 'usage_counters',      count(*) from public.usage_counters c where not exists (select 1 from auth.users u where u.id = c.user_id)
union all
select 'bank_sessions',       count(*) from public.bank_sessions  b where not exists (select 1 from auth.users u where u.id = b.user_id);

-- STEP 2 — remove orphans, then add the cascades (one transaction; safe to re-run).
begin;

delete from public.entitlements   e where not exists (select 1 from auth.users u where u.id = e.user_id);
delete from public.usage_counters c where not exists (select 1 from auth.users u where u.id = c.user_id);
delete from public.bank_sessions  b where not exists (select 1 from auth.users u where u.id = b.user_id);

alter table public.entitlements   drop constraint if exists entitlements_user_fk;
alter table public.usage_counters drop constraint if exists usage_counters_user_fk;
alter table public.bank_sessions  drop constraint if exists bank_sessions_user_fk;

alter table public.entitlements   add constraint entitlements_user_fk   foreign key (user_id) references auth.users(id) on delete cascade;
alter table public.usage_counters add constraint usage_counters_user_fk foreign key (user_id) references auth.users(id) on delete cascade;
alter table public.bank_sessions  add constraint bank_sessions_user_fk  foreign key (user_id) references auth.users(id) on delete cascade;

commit;

-- STEP 3 — OPTIONAL retention for usage_counters (old periods are inert, see the 2026-07-17 header).
-- period is 'YYYY-MM', 'YYYY-Wnn' or 'YYYY-MM-DD', so the first four characters are always the year.
-- Keeps this year and last year; run by hand, or later from a scheduled job.
-- delete from public.usage_counters where left(period, 4) < to_char(now() - interval '1 year', 'YYYY');

-- Check afterwards (expect 3 rows):
-- select conname from pg_constraint where conname in ('entitlements_user_fk','usage_counters_user_fk','bank_sessions_user_fk');
