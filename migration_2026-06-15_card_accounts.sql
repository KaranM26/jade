-- ════════════════════════════════════════════════════════════
-- FINLY — migration: account type (current vs. credit card)
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- Deploy alongside the updated `bank` Edge Function:
--   supabase functions deploy bank
-- ════════════════════════════════════════════════════════════

-- Enable Banking's harmonised account type for each connected account.
--   CACC = current account · CARD = credit/debit card · SVGS = savings · etc.
alter table public.bank_connections
  add column if not exists account_type text;

-- PRIV = personal · ORGA = business (informational, shown in the UI).
alter table public.bank_connections
  add column if not exists account_usage text;
