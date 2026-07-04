-- ════════════════════════════════════════════════════════════
-- Crowd merchant dictionary (privacy-preserving cross-user learning)
-- Run in the Supabase SQL editor.
--
-- merchant_votes:      one row per (merchant, anonymous device hash).
--                      NO amounts, dates-of-purchase, identities, or user ids —
--                      device_hash is a salted one-way hash computed server-side.
-- merchant_dictionary: promoted mappings only (>= K independent devices agree).
--                      This is the only thing clients ever read.
--
-- RLS is enabled with NO policies on purpose: neither table is readable or
-- writable with the anon/user key. All access goes through the merchant-dict
-- edge function, which uses the service role key and applies the safety filters.
-- ════════════════════════════════════════════════════════════

create table if not exists public.merchant_votes (
  merchant_key text not null check (char_length(merchant_key) between 3 and 40),
  category     text not null check (char_length(category) <= 32),
  device_hash  text not null check (char_length(device_hash) = 64),
  updated_at   timestamptz not null default now(),
  primary key (merchant_key, device_hash)
);
create index if not exists merchant_votes_key_idx on public.merchant_votes (merchant_key);

create table if not exists public.merchant_dictionary (
  merchant_key text primary key check (char_length(merchant_key) between 3 and 40),
  category     text not null check (char_length(category) <= 32),
  votes        int  not null,
  updated_at   timestamptz not null default now()
);

alter table public.merchant_votes      enable row level security;
alter table public.merchant_dictionary enable row level security;
-- no policies: service-role access only (edge function)
