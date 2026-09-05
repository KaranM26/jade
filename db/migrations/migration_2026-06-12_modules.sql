-- ════════════════════════════════════════════════════════════
-- FINLY — migration: module system + portfolio holdings
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- ════════════════════════════════════════════════════════════

-- which optional modules each user has enabled (e.g. {portfolio})
alter table public.profiles
  add column if not exists enabled_modules text[] not null default '{}';

-- portfolio holdings: manual tracking only, no advice, no trading
create table if not exists public.holdings (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users(id) on delete cascade,
  symbol        text not null,                 -- e.g. 'VWCE', 'AAPL'
  name          text not null default '',
  qty           numeric(16,6) not null check (qty > 0),
  buy_price     numeric(14,4) not null check (buy_price >= 0),   -- avg price paid per unit
  current_price numeric(14,4) not null check (current_price >= 0),
  currency      text not null default 'EUR',
  created_at    timestamptz not null default now()
);
create index if not exists holdings_user_idx on public.holdings(user_id);

alter table public.holdings enable row level security;
create policy "own holdings" on public.holdings
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
