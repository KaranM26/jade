-- ════════════════════════════════════════════════════════════
-- Monetisation Phase 1: entitlements + usage metering + bank ledger
-- Run in the Supabase SQL editor.
--
-- entitlements:   one row per paying/comped user. NO row = free tier.
--                 source 'comp' = complimentary (founder/test) — treated
--                 exactly like paid, never expires unless expires_at set.
-- usage_counters: (user, metric, period) → count. period is 'YYYY-MM',
--                 'YYYY-Wnn' (ISO week) or 'YYYY-MM-DD' depending on the
--                 metric's window. Rows accumulate; old periods are inert.
-- bank_sessions:  server-side ledger of bank consents written at finalize.
--                 The local bank_connections table lives client-side only,
--                 so THIS is the countable truth for the connection cap.
--
-- RLS enabled with NO policies on purpose (same pattern as merchant-dict):
-- nothing here is readable/writable with the anon key. All access goes
-- through edge functions using the service role.
-- ════════════════════════════════════════════════════════════

create table if not exists public.entitlements (
  user_id    uuid primary key,
  tier       text not null check (tier in ('free','plus','max')),
  source     text not null check (source in ('iap','stripe','comp','trial')),
  expires_at timestamptz,
  updated_at timestamptz not null default now()
);

create table if not exists public.usage_counters (
  user_id uuid not null,
  metric  text not null check (char_length(metric) <= 32),
  period  text not null check (char_length(period) <= 10),
  count   int  not null default 0,
  primary key (user_id, metric, period)
);

create table if not exists public.bank_sessions (
  user_id      uuid not null,
  session_id   text not null,
  account_uids text[] not null default '{}',
  created_at   timestamptz not null default now(),
  primary key (user_id, session_id)
);
create index if not exists bank_sessions_user_idx on public.bank_sessions (user_id);

alter table public.entitlements   enable row level security;
alter table public.usage_counters enable row level security;
alter table public.bank_sessions  enable row level security;
-- no policies: service-role access only (edge functions)

-- Atomic "increment if under the limit" — one round trip, no read-modify-write
-- race. Returns the NEW count when the increment happened, NULL when the limit
-- was already reached (nothing incremented → caller denies).
create or replace function public.increment_usage(
  p_user uuid, p_metric text, p_period text, p_limit int
) returns int
language sql
security definer
set search_path = public
as $$
  insert into public.usage_counters (user_id, metric, period, count)
  values (p_user, p_metric, p_period, 1)
  on conflict (user_id, metric, period)
  do update set count = usage_counters.count + 1
  where usage_counters.count < p_limit
  returning count;
$$;

-- service-role only; nobody else may execute it
revoke all on function public.increment_usage(uuid, text, text, int) from public, anon, authenticated;
grant execute on function public.increment_usage(uuid, text, text, int) to service_role;

-- ── Founder/master account (run separately with your auth uid from the
--    Supabase dashboard → Authentication → Users). Comp = full Max forever;
--    usage still counts (so meters show real behaviour) but is never denied.
-- insert into public.entitlements (user_id, tier, source)
-- values ('<YOUR-USER-UUID>', 'max', 'comp')
-- on conflict (user_id) do update set tier = 'max', source = 'comp', expires_at = null, updated_at = now();
