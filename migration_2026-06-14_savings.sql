-- ════════════════════════════════════════════════════════════
-- FINLY — migration: savings / net-worth module
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- ════════════════════════════════════════════════════════════

-- cash the user holds outside connected accounts (savings account elsewhere, cash, etc.)
alter table public.profiles
  add column if not exists savings_extra numeric(12,2) not null default 0;

-- cached balance per connected account (refreshed when the Savings tab opens)
alter table public.bank_connections
  add column if not exists balance numeric(14,2),
  add column if not exists balance_at timestamptz;
