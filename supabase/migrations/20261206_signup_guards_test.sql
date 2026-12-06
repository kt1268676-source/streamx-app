-- =====================================================================
-- StreamX — rolled-back verification test for 20261206_signup_guards.sql
-- Run with: paste into Supabase SQL editor (or MCP execute_sql).
-- Every check runs INSIDE one transaction that always ROLLBACKs.
-- NO existing user, profile, coin balance or session is modified.
-- Expected BEFORE the migration: FAIL at T1 (RED).
-- Expected AFTER  the migration: all "TEST OK" notices, no exception (GREEN).
-- =====================================================================

begin;

-- Collect a visible proof row for every check (returned before ROLLBACK).
create temp table test_results (check_name text primary key, ok boolean not null);

-- T1 — anon must have NO write privilege on public.profiles.
do $$
begin
  if has_table_privilege('anon', 'public.profiles', 'INSERT')
     or has_table_privilege('anon', 'public.profiles', 'UPDATE') then
    raise exception 'FAIL T1: anon can still INSERT/UPDATE public.profiles';
  end if;
  raise notice 'TEST OK T1: anon has no write privilege on profiles';
  insert into pg_temp.test_results values ('T1_anon_no_write', true);
end $$;

-- T5 — grandfathering: all 6 pre-migration users are exempt, including
-- the 3 unverified ones; nobody is deleted or modified by this test.
-- Runs BEFORE the simulated signup so the test user is not counted.
do $$
declare v_missing int;
begin
  select count(*) into v_missing
  from auth.users u
  where not exists (
    select 1 from public.verification_guard_exempt g where g.user_id = u.id
  );
  if v_missing > 0 then
    raise exception 'FAIL T5: % pre-existing users are not grandfathered', v_missing;
  end if;
  if (select count(*) from auth.users) <> 6 then
    raise exception 'FAIL T5: expected 6 pre-existing users';
  end if;
  raise notice 'TEST OK T5: all 6 existing users grandfathered, 3 unverified stay exempt';
  insert into pg_temp.test_results values ('T5_grandfathered_6', true);
end $$;

-- T2 — a normal Gmail signup must still create its profile row
-- while anon has no grants (profile insert comes from the SECURITY
-- DEFINER trigger, not from the anon role). This simulates GoTrue.
insert into auth.users (
  id, email, created_at, aud, role, raw_user_meta_data
) values (
  '00000000-0000-0000-0000-0000000000a1',
  'guard-test-a1@gmail.com',
  now(), 'authenticated', 'authenticated',
  '{"display_name":"Guard Test","terms_accepted":"true"}'::jsonb
);
do $$
begin
  if not exists (select 1 from public.profiles
                 where id = '00000000-0000-0000-0000-0000000000a1') then
    raise exception 'FAIL T2: signup trigger did not create the profile';
  end if;
  if not exists (select 1 from public.profiles
                 where id = '00000000-0000-0000-0000-0000000000a1'
                   and accepted_terms_at is not null) then
    raise exception 'FAIL T2: signup trigger did not stamp accepted_terms_at';
  end if;
  raise notice 'TEST OK T2: Gmail signup -> profile created, terms stamped';
  insert into pg_temp.test_results values ('T2_signup_creates_profile', true);
end $$;

-- T3 — disposable domain must be rejected at signup with a clear error.
do $$
declare v_blocked boolean := false;
begin
  begin
    insert into auth.users (
      id, email, created_at, aud, role, raw_user_meta_data
    ) values (
      '00000000-0000-0000-0000-0000000000a2',
      'fresh@mailinator.com',
      now(), 'authenticated', 'authenticated', '{}'::jsonb
    );
  exception when others then
    if sqlerrm like '%disposable email domain%' then
      v_blocked := true;
    else
      raise;  -- unexpected error: real failure
    end if;
  end;
  if not v_blocked then
    raise exception 'FAIL T3: mailinator.com signup was NOT blocked';
  end if;
  if exists (select 1 from auth.users
             where id = '00000000-0000-0000-0000-0000000000a2') then
    raise exception 'FAIL T3: blocked signup left an auth.users row';
  end if;
  raise notice 'TEST OK T3: mailinator.com signup blocked, no row created';
  insert into pg_temp.test_results values ('T3_disposable_blocked', true);
end $$;

-- T4 — guard exists but is DORMANT while Confirm email is off.
do $$
begin
  if public.email_verification_required('00000000-0000-0000-0000-0000000000a1')
     is distinct from false then
    raise exception 'FAIL T4: guard must be dormant before Confirm email is on';
  end if;
  raise notice 'TEST OK T4: guard dormant (new user can earn exactly as before)';
  insert into pg_temp.test_results values ('T4_guard_dormant', true);
end $$;

-- T6 — once armed (this only happens in the transaction, then rolls back):
-- a new unverified user is blocked, every pre-existing user is not.
update public.verification_guard_config set enabled = true where id = true;
do $$
begin
  if public.email_verification_required('00000000-0000-0000-0000-0000000000a1')
     is distinct from true then
    raise exception 'FAIL T6: armed guard must block new unverified users';
  end if;
  if exists (
    select 1 from auth.users u
    join public.verification_guard_exempt g on g.user_id = u.id
    where public.email_verification_required(u.id) is distinct from false
  ) then
    raise exception 'FAIL T6: an existing user was caught by the armed guard';
  end if;
  raise notice 'TEST OK T6: armed guard hits only post-migration users';
  insert into pg_temp.test_results values ('T6_armed_guard_new_only', true);
end $$;

-- Visible proof for the human partner, then discard everything above.
select * from pg_temp.test_results order by check_name;

-- Always discard every row/flag created above.
rollback;

-- Post-rollback sanity: the 6 real users are exactly as before.
select count(*) as users_still_present,
       count(*) filter (where email_confirmed_at is null) as unverified_still_present
from auth.users;
