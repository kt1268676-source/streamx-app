-- =====================================================================
-- StreamX — Supabase schema draft 001: user profiles
-- Phase 3 (Authentication). Run in the Supabase SQL editor.
-- Apply order: this file, then later feature migrations.
--
-- SECURITY MODEL (master rules 23–28):
--   * RLS is ON for every table; the anon key can never bypass it.
--   * Profile row creation happens ONLY server-side via a trigger
--     (security definer) — the client can never self-create profiles.
--   * coins / premium_until are NOT client-writable: UPDATE privilege is
--     revoked at column level and later granted only to server-side
--     functions (rewards/premium phases). A user can never grant
--     themselves coins or premium time from Flutter.
--   * Service-role key is never used in the Flutter client.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Table
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  email         text not null unique,
  display_name  text,
  avatar_url    text,
  coins         integer not null default 0 check (coins >= 0),
  premium_until timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

comment on table public.profiles is
  'StreamX user account data. children: coins wallet, premium window.';

create index if not exists profiles_email_idx on public.profiles (email);

-- ---------------------------------------------------------------------
-- 2. Sign-up hook: create the profile row for every new auth user
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  insert into public.profiles (id, email, display_name)
  values (
    new.id,
    new.email,
    coalesce(
      new.raw_user_meta_data ->> 'display_name',
      split_part(new.email, '@', 1)
    )
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------
-- 3. Row Level Security
-- ---------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.profiles force row level security;

-- Read: only the owner sees their own profile.
create policy "profiles_select_own"
  on public.profiles
  for select
  to authenticated
  using (auth.uid() = id);

-- Update: owner can edit their own row, but column privileges below
-- restrict WHICH columns those updates may touch.
create policy "profiles_update_own"
  on public.profiles
  for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- No insert/update/delete policies for anon: anonymous users can never
-- touch profiles. Deletion cascades from auth.users (admin-side).

-- ---------------------------------------------------------------------
-- 4. Column-level anti-abuse: lock coins / premium_until from clients
-- ---------------------------------------------------------------------
-- `authenticated` may only update cosmetic columns directly.
revoke update on public.profiles from authenticated;
grant update (display_name, avatar_url, updated_at)
  on public.profiles to authenticated;

-- Coins/premium changes will be granted exclusively to security-definer
-- SQL functions / edge functions in the rewards (Phase 5) and premium
-- (Phase 6) migrations. Until then nobody can touch them from clients.

-- ---------------------------------------------------------------------
-- 5. updated_at bookkeeping
-- ---------------------------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at
  before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- 6. RLS smoke checks (run after applying, as an authenticated user):
--    select * from public.profiles;              -- only your own rows
--    update public.profiles set coins = 999999;  -- denied at column level
-- ---------------------------------------------------------------------
