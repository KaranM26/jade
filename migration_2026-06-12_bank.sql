-- ════════════════════════════════════════════════════════════
-- FINLY — migration: bank connections (Enable Banking)
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- ════════════════════════════════════════════════════════════

create table if not exists public.bank_connections (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users(id) on delete cascade,
  session_id   text not null,
  account_uid  text not null,           -- Enable Banking account uid
  bank_name    text not null,
  bank_country text not null default 'AT',
  account_name text not null default '',
  iban_masked  text not null default '',
  currency     text not null default 'EUR',
  valid_until  timestamptz,             -- PSD2 consent expiry (~90 days)
  last_synced  timestamptz,
  created_at   timestamptz not null default now(),
  unique (user_id, account_uid)
);
alter table public.bank_connections enable row level security;
create policy "own bank connections" on public.bank_connections
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- stable per-transaction id from the bank, used for exact dedup on re-sync
alter table public.transactions add column if not exists external_id text;
alter table public.incomes      add column if not exists external_id text;
create index if not exists transactions_external_idx on public.transactions(user_id, external_id);
create index if not exists incomes_external_idx on public.incomes(user_id, external_id);
