-- Flow 06 · cycle close and recap
-- One row per CLOSED cycle. Written once, at close, and never recomputed:
-- a bank sync landing after the boundary must not silently rewrite a verdict
-- the user has already been told they won, because that breaks a streak
-- retroactively for a cycle they had already finished.
--
-- The streak derived from this table is the product's success signal, and it
-- is observable ON DEVICE ONLY. Nothing here is ever aggregated, counted or
-- transmitted — that constraint is what makes measuring it legitimate at all.
-- Do not add a trigger, a view, or an analytics hook to this table.
--
-- Run by hand in the Supabase SQL editor. The app is local-first; this exists
-- for the cloud-backed path only.

create table if not exists public.cycle_history (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,

  -- ISO date strings, compared lexically. NEVER store a timestamp here:
  -- the whole app compares cycle dates as text and mixing the two silently
  -- breaks the ordering that closeCycle() and streak() depend on.
  start       date not null,
  "end"       date not null,

  budget      numeric(12,2) not null default 0,
  actual      numeric(12,2) not null default 0,

  -- derived ONCE at close, then frozen
  verdict     text not null check (verdict in ('under','over')),

  -- top three categories at close: [{category, amount}] — stored so card 2 can
  -- compare against a prior cycle without recomputing history that may since
  -- have been corrected
  top         jsonb not null default '[]'::jsonb,

  closed_at   timestamptz not null default now(),

  -- closeCycle() is idempotent on start; this is the constraint that enforces it
  unique (user_id, start)
);

alter table public.cycle_history enable row level security;

-- Same shape as every other user-scoped table in this schema.
drop policy if exists "cycle_history owner" on public.cycle_history;
create policy "cycle_history owner" on public.cycle_history
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create index if not exists cycle_history_user_start_idx
  on public.cycle_history (user_id, start);
