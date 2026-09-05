-- ════════════════════════════════════════════════════════════
-- JADE — migration: price targets ("know when it hits my number", Pass 1)
-- Run once in: Supabase Dashboard → SQL Editor → New query
--
-- The app is local-first: this table exists so the cloud shape matches the
-- local shim, not because targets are evaluated server-side. Rungs A and B
-- evaluate ON DEVICE and the server never learns a target price — that
-- property is the whole reason `quotes` stays symbol-only. Only rung D
-- (server-side watching, not built, opt-in, separately consented) would
-- ever read this table for evaluation.
-- ════════════════════════════════════════════════════════════
create table if not exists public.price_targets (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users(id) on delete cascade,
  symbol       text not null,
  target_price numeric not null check (target_price > 0),
  direction    text not null check (direction in ('above','below')),
  note         text not null default '',
  created_at   timestamptz not null default now(),
  expires_at   timestamptz,               -- null = never; default horizon is set client-side (90d)
  fired_at     timestamptz,               -- set once, by the device that saw the crossing
  fired_price  numeric,                   -- the price AT the crossing; "now" is fetched fresh
  ack_at       timestamptz                -- card dismissed; the target stays in the roll-up
);
-- at most two targets per symbol (one each side) is a client rule, not a
-- constraint: a partial unique index would also block re-arming a fired one.
create index if not exists price_targets_user_symbol on public.price_targets (user_id, symbol);

alter table public.price_targets enable row level security;
create policy "own price targets" on public.price_targets
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
