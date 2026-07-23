-- ════════════════════════════════════════════════════════════
-- FINLY — market_cache (finly Finance data layer, "market" edge function)
-- Shared server-side cache of PUBLIC market data (price history + fundamentals)
-- so the same ticker is fetched from Alpha Vantage at most once per TTL and
-- reused across all users. Holds NO user data — only public symbols and their
-- market facts. RLS on with ZERO policies: service-role only (the edge function
-- reads/writes with the service key; the client never touches this table).
--
-- Run once in the Supabase SQL editor.
-- ════════════════════════════════════════════════════════════

create table if not exists public.market_cache (
  symbol      text        not null,
  kind        text        not null,          -- 'history' | 'fundamentals'
  data        jsonb       not null,          -- the cached payload (may be JSON null for a symbol with no OVERVIEW)
  updated_at  timestamptz not null default now(),
  primary key (symbol, kind)
);

alter table public.market_cache enable row level security;
-- deliberately NO policies → only the service role (edge function) can read/write.

-- keep the anon/authenticated roles off it entirely (service_role bypasses RLS)
revoke all on public.market_cache from anon, authenticated;
