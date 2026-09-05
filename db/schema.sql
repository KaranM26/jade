-- ════════════════════════════════════════════════════════════
-- FINLY CLOUD — database schema
-- Run this once in: Supabase Dashboard → SQL Editor → New query
-- ════════════════════════════════════════════════════════════

-- ── profiles: one row per user, created automatically on signup ──
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'New user',
  income      numeric(10,2) not null default 0,
  rent        numeric(10,2) not null default 0,
  gym         numeric(10,2) not null default 0,
  phone       numeric(10,2) not null default 0,
  invest_goal numeric(10,2) not null default 0,
  cycle_day   int not null default 1 check (cycle_day between 1 and 28),
  created_at  timestamptz not null default now()
);

-- ── transactions: every expense (manual, statement import, OCR) ──
create table public.transactions (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  date       date not null,
  merchant   text not null,
  amount     numeric(10,2) not null check (amount > 0),
  category   text not null default 'other',
  oneoff     boolean not null default false,
  source     text not null default 'manual' check (source in ('manual','import','ocr','seed')),
  created_at timestamptz not null default now()
);
create index transactions_user_date_idx on public.transactions(user_id, date desc);

-- ── incomes ──
create table public.incomes (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  date       date not null,
  label      text not null,
  amount     numeric(10,2) not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index incomes_user_date_idx on public.incomes(user_id, date desc);

-- ── pantry items ──
create table public.pantry_items (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,
  emoji       text not null default '🛒',
  name        text not null,
  freq_days   int not null default 14 check (freq_days > 0),
  last_bought date not null default current_date,
  price       numeric(10,2) not null default 0,
  created_at  timestamptz not null default now()
);

-- ── custom categories ──
create table public.custom_categories (
  id       uuid primary key default gen_random_uuid(),
  user_id  uuid not null references auth.users(id) on delete cascade,
  key      text not null,
  label    text not null,
  emoji    text not null default '🏷',
  keywords text[] not null default '{}',
  unique (user_id, key)
);

-- ════════════════════════════════════════════════════════════
-- ROW LEVEL SECURITY — each user can only touch their own rows.
-- This is enforced by the database itself, not by app code.
-- ════════════════════════════════════════════════════════════
alter table public.profiles          enable row level security;
alter table public.transactions     enable row level security;
alter table public.incomes          enable row level security;
alter table public.pantry_items     enable row level security;
alter table public.custom_categories enable row level security;

create policy "own profile select" on public.profiles for select using (auth.uid() = id);
create policy "own profile update" on public.profiles for update using (auth.uid() = id);

create policy "own transactions" on public.transactions
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "own incomes" on public.incomes
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "own pantry" on public.pantry_items
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "own custom cats" on public.custom_categories
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- ════════════════════════════════════════════════════════════
-- AUTO-CREATE PROFILE on signup
-- ════════════════════════════════════════════════════════════
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email,'@',1)));
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();
