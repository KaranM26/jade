-- ════════════════════════════════════════════════════════════
-- JADE — migration: purchase date on holdings
-- Run once in: Supabase Dashboard → SQL Editor → New query
--
-- Gap #7 of product/journeys/know-when-it-hits-my-number/04-build-plan.html.
-- Without it a holding can say "+18%" but not over WHAT PERIOD, which is the
-- half that makes the number mean anything.
--
-- The backfill is created_at, which is when the row was ENTERED, not when the
-- stock was bought. That is a floor, not a fact — the client shows a legacy
-- row's date as an estimate until the user corrects it, and never annualises
-- off an unconfirmed date.
-- ════════════════════════════════════════════════════════════
alter table public.holdings add column if not exists buy_date date;
alter table public.holdings add column if not exists buy_date_confirmed boolean not null default false;

-- existing rows: fall back to the row's creation date, flagged as unconfirmed
update public.holdings
   set buy_date = created_at::date
 where buy_date is null;

-- anything written from here on carries a real, user-entered date
alter table public.holdings alter column buy_date set default current_date;
