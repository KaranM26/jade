-- ════════════════════════════════════════════════════════════
-- FINLY — migration: subscription overrides
-- Lets users (and the AI, on their behalf) mark detected
-- recurring payments as "not a subscription" or force-include.
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- ════════════════════════════════════════════════════════════
create table if not exists public.subscription_overrides (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users(id) on delete cascade,
  merchant_key text not null,                                -- normalized merchant name
  status       text not null check (status in ('excluded','included')),
  created_at   timestamptz not null default now(),
  unique (user_id, merchant_key)
);
alter table public.subscription_overrides enable row level security;
create policy "own sub overrides" on public.subscription_overrides
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
