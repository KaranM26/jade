-- ════════════════════════════════════════════════════════════
-- FINLY — migration: stocks/ETFs watchlist
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- ════════════════════════════════════════════════════════════
create table if not exists public.watchlist (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  symbol     text not null,
  name       text not null default '',
  note       text not null default '',   -- why it's worth watching (from user or AI research)
  created_at timestamptz not null default now(),
  unique (user_id, symbol)
);
alter table public.watchlist enable row level security;
create policy "own watchlist" on public.watchlist
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
