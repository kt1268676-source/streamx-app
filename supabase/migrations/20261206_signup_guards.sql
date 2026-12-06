-- =====================================================================
-- StreamX — 2026-12-06 signup guards
--
-- 1. Reject disposable email domains at signup (BEFORE INSERT trigger).
-- 2. Add a DORMANT verified-email guard on wallet writes, via the
--    existing "profiles_update_own" RLS policy. It is armed only when
--    verification_guard_config.enabled is flipped AFTER Confirm email
--    is enabled in the Supabase dashboard (new APK).
-- 3. Grandfather every user who exists at migration time (all 6),
--    including the 3 unverified ones. No existing row is edited/deleted.
-- 4. Revoke unused anon write grants on public.profiles.
--
-- Test first: 20261206_signup_guards_test.sql (red before, green after).
-- Rollback SQL is at the END of this file, commented out.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Guard configuration (dormant by default)
-- ---------------------------------------------------------------------
create table if not exists public.verification_guard_config (
  id      boolean primary key default true check (id),
  enabled boolean not null default false,
  updated_at timestamptz not null default now()
);

insert into public.verification_guard_config (id, enabled)
values (true, false)
on conflict (id) do nothing;

alter table public.verification_guard_config enable row level security;

drop policy if exists "verification_guard_config_read" on public.verification_guard_config;
create policy "verification_guard_config_read"
  on public.verification_guard_config
  for select to authenticated
  using (true);

comment on table public.verification_guard_config is
  'DORMANT email-verification guard. Flip enabled=true only after Confirm email is on in the dashboard.';

-- ---------------------------------------------------------------------
-- 2. Grandfather list — snapshot of users alive at migration time
-- ---------------------------------------------------------------------
create table if not exists public.verification_guard_exempt (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  reason     text not null default 'grandfathered at 2026-12-06 migration',
  created_at timestamptz not null default now()
);

alter table public.verification_guard_exempt enable row level security;

insert into public.verification_guard_exempt (user_id)
select id from auth.users
on conflict (user_id) do nothing;

comment on table public.verification_guard_exempt is
  'Users who signed up before the email-verification guard existed; never edit or delete these rows.';

-- ---------------------------------------------------------------------
-- 3. The guard helper (one decision point for every coin/VIP write)
-- ---------------------------------------------------------------------
create or replace function public.email_verification_required(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
           (select enabled from public.verification_guard_config where id = true),
           false
         )
         and not exists (
           select 1 from public.verification_guard_exempt where user_id = p_user
         )
         and exists (
           select 1 from auth.users
           where id = p_user and email_confirmed_at is null
         );
$$;

comment on function public.email_verification_required(uuid) is
  'True only for post-migration unverified users AFTER the guard is armed.';

revoke all on function public.email_verification_required(uuid) from public;
grant execute on function public.email_verification_required(uuid) to authenticated, service_role;

-- 4. Gate the wallet row. All coin-crediting RPCs are SECURITY DEFINER and
--    update public.profiles; FORCE RLS applies to them, so this single
--    policy change gates every one of them without rewriting their bodies.
drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles
  for update
  to authenticated
  using (
    auth.uid() = id
    and not public.email_verification_required(auth.uid())
  )
  with check (
    auth.uid() = id
    and not public.email_verification_required(auth.uid())
  );

-- ---------------------------------------------------------------------
-- 5. Disposable domain block at signup
-- ---------------------------------------------------------------------
create table if not exists public.blocked_email_domains (
  domain     text primary key,
  created_at timestamptz not null default now()
);

alter table public.blocked_email_domains enable row level security;

insert into public.blocked_email_domains (domain) values
  ('mailinator.com'),
  ('yopmail.com'),
  ('10minutemail.com'),
  ('tempmail.com'),
  ('temp-mail.org'),
  ('guerrillamail.com'),
  ('trashmail.com'),
  ('throwawaymail.com'),
  ('getairmail.com'),
  ('fakeinbox.com'),
  ('dispostable.com'),
  ('sharklasers.com'),
  ('spam4.me'),
  ('jetable.org'),
  ('bugmenot.com')
on conflict (domain) do nothing;

create or replace function public.reject_disposable_signup()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_domain text;
begin
  if new.email is null then
    return new;
  end if;

  v_domain := split_part(lower(new.email), '@', 2);

  if v_domain <> '' and exists (
    select 1
    from public.blocked_email_domains d
    where d.domain = v_domain
       or v_domain like '%.' || d.domain
  ) then
    raise exception
      'Signup with disposable email domain (%) is not allowed', v_domain
      using errcode = '42501';
  end if;

  return new;
end;
$$;

comment on function public.reject_disposable_signup() is
  'BEFORE INSERT on auth.users: rejects disposable domains with a visible error.';

drop trigger if exists reject_disposable_signup on auth.users;
create trigger reject_disposable_signup
  before insert on auth.users
  for each row execute function public.reject_disposable_signup();

-- ---------------------------------------------------------------------
-- 6. Least privilege: anon never writes profiles.
--    Signup profile creation is done by handle_new_user() (SECURITY
--    DEFINER), not by the anon role — verified by test T2.
-- ---------------------------------------------------------------------
revoke all on public.profiles from anon;

-- =====================================================================
-- MANUAL ROLLBACK — run these statements ONLY if a live test fails.
-- They reverse this migration and preserve every existing user.
-- =====================================================================
-- begin;
--   grant all on public.profiles to anon;
--   drop trigger if exists reject_disposable_signup on auth.users;
--   drop function if exists public.reject_disposable_signup();
--   drop table if exists public.blocked_email_domains;
--   drop policy if exists "profiles_update_own" on public.profiles;
--   create policy "profiles_update_own"
--     on public.profiles for update to authenticated
--     using (auth.uid() = id)
--     with check (auth.uid() = id);
--   revoke all on function public.email_verification_required(uuid) from authenticated, service_role;
--   drop function if exists public.email_verification_required(uuid);
--   drop table if exists public.verification_guard_exempt;
--   drop table if exists public.verification_guard_config;
-- commit;
--
-- Note: the rollback intentionally does NOT drop or alter auth.users rows,
-- profiles rows, coin balances or sessions.
-- =====================================================================
