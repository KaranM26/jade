-- ════════════════════════════════════════════════════════════
-- FINLY — migration: nicer display names for Google sign-ins
-- Google provides full_name/name in user metadata; the original
-- trigger only looked for display_name (email signups).
-- Run once in: Supabase Dashboard → SQL Editor → New query
-- ════════════════════════════════════════════════════════════
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(
      new.raw_user_meta_data->>'display_name',  -- email signup (Finly form)
      new.raw_user_meta_data->>'full_name',     -- Google
      new.raw_user_meta_data->>'name',          -- other OAuth providers
      split_part(new.email, '@', 1)
    )
  );
  return new;
end;
$$;
