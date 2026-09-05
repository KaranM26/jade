-- ════════════════════════════════════════════════════════════
-- FINLY — migration: demographics & multi-market foundation
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- Safe for existing data: everything defaults to current (AT/EUR) behavior.
-- ════════════════════════════════════════════════════════════

alter table public.profiles
  add column if not exists country  text not null default 'AT',
  add column if not exists currency text not null default 'EUR',
  add column if not exists locale   text not null default 'de-AT',
  add column if not exists age_band text,            -- '18-24' | '25-34' | '35-44' | '45-54' | '55+' (optional)
  add column if not exists goal     text,            -- 'budgeting' | 'saving' | 'debt' | 'investing' (optional)
  add column if not exists onboarded boolean not null default false;

-- mark existing users as already onboarded so they don't see the wizard again
update public.profiles set onboarded = true where income > 0;

-- per-row currency so multi-currency accounts are possible later
alter table public.transactions
  add column if not exists currency text not null default 'EUR';

alter table public.incomes
  add column if not exists currency text not null default 'EUR';
