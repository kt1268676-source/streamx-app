-- =====================================================================
-- StreamX — Supabase schema draft 004: daily login rewards
-- Phase 9. Run in the Supabase SQL editor AFTER 001/002/003.
--
-- SECURITY MODEL (master rules 23–28):
--   * RLS ON everywhere; the anon key can never bypass it.
--   * Reward amounts live in `reward_config` — ADMIN-ONLY writes via
--     public.is_admin() (server-configurable base + streak bonus).
--   * A user can NEVER directly insert/edit a claim row or forge their
--     coin balance: reward_claims has only a SELECT policy, and the
--     coins credit happens exclusively inside the SECURITY DEFINER RPC.
--   * ALL time math uses server time (now() at time zone 'utc'), so the
--     mobile clock can NEVER influence eligibility (anti time-tamper).
--   * Duplicate claims for the same UTC calendar day are impossible:
--     atomic INSERT ... ON CONFLICT DO NOTHING gated by a PK unique
--     index across (user_id, claim_date), serialized on the profile row.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. reward_config — singleton knobs (admin-editable)
-- ---------------------------------------------------------------------
create table if not exists public.reward_config (
  id smallint primary key default 1 check (id = 1),
  base_coins integer not null default 10 check (base_coins >= 0),
  streak_bonus_coins integer not null default 5
    check (streak_bonus_coins >= 0),
  min_streak_for_bonus smallint not null default 2
    check (min_streak_for_bonus >= 2),
  updated_at timestamptz not null default now()
);

comment on table public.reward_config is
  'Singleton reward settings. base coins per day + streak bonus '
  '(applied once streak >= min_streak_for_bonus). Admin-only writes.';

-- Seed once; re-running the migration keeps existing values.
insert into public.reward_config (id) values (1) on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- 2. reward_claims — one immutable row per (user, UTC calendar day)
-- ---------------------------------------------------------------------
create table if not exists public.reward_claims (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  claim_date date not null,
  coins_awarded integer not null check (coins_awarded >= 0),
  streak integer not null check (streak >= 1),
  created_at timestamptz not null default now()
);

comment on table public.reward_claims is
  'One row per claimed day. claim_date is computed server-side '
  '((now() at time zone utc)::date) — the client can never write here.';

-- THE duplicate-claim gate: exactly one row per user per UTC day.
create unique index if not exists reward_claims_user_day_uniq
  on public.reward_claims (user_id, claim_date);

create index if not exists reward_claims_user_recent
  on public.reward_claims (user_id, claim_date desc);

-- ---------------------------------------------------------------------
-- 3. RLS
-- ---------------------------------------------------------------------
-- reward_claims: users may ONLY read their own rows. There are NO
-- insert/update/delete policies on purpose — the claim RPC (security
-- definer, owner privileges) is the sole write path.
alter table public.reward_claims enable row level security;
alter table public.reward_claims force row level security;

create policy "reward_claims_select_own"
  on public.reward_claims
  for select
  to authenticated
  using (auth.uid() = user_id);

revoke all on public.reward_claims from anon;
revoke insert, update, delete on public.reward_claims from authenticated;
grant select on public.reward_claims to authenticated;

-- reward_config: readable by any signed-in user (UI constants),
-- writable ONLY by admins.
alter table public.reward_config enable row level security;
alter table public.reward_config force row level security;

create policy "reward_config_select_authenticated"
  on public.reward_config
  for select
  to authenticated
  using (true);

create policy "reward_config_admin_insert"
  on public.reward_config
  for insert
  to authenticated
  with check (public.is_admin());

create policy "reward_config_admin_update"
  on public.reward_config
  for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "reward_config_admin_delete"
  on public.reward_config
  for delete
  to authenticated
  using (public.is_admin());

revoke all on public.reward_config from anon;
revoke insert, update, delete on public.reward_config from authenticated;
grant select on public.reward_config to authenticated;

-- ---------------------------------------------------------------------
-- 4. RPC: claim_daily_reward()
--    * user/time NEVER taken from the client (auth.uid(), now()).
--    * SECURITY DEFINER is required: profiles.coins is column-locked
--      away from clients (migration 001) — only a definer function may
--      credit it. Auth still gated inside via auth.uid().
--    * Calendar day = UTC ((now() at time zone 'utc')::date).
--    * Streak = consecutive UTC calendar days, computed from the last
--      claim: yesterday -> last_streak + 1, otherwise 1.
--    * Atomic: profile row locked FOR UPDATE, then INSERT ON CONFLICT
--      DO NOTHING — exactly one claim can ever win a given day.
-- ---------------------------------------------------------------------
create or replace function public.claim_daily_reward()
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user      uuid          := auth.uid();
  v_today     date          := (now() at time zone 'utc')::date;
  v_next_at   timestamptz   :=
    ((v_today + interval '1 day') at time zone 'utc');
  v_base      integer;
  v_bonus     integer;
  v_min       smallint;
  v_last      record;
  v_streak    integer;
  v_coins     integer;
  v_balance   integer;
begin
  if v_user is null then
    raise exception 'claim_daily_reward requires an authenticated user';
  end if;

  -- Server-configurable amounts (defaults defend against an absent row).
  select base_coins, streak_bonus_coins, min_streak_for_bonus
    into v_base, v_bonus, v_min
  from public.reward_config
  where id = 1;
  v_base  := coalesce(v_base, 10);
  v_bonus := coalesce(v_bonus, 5);
  v_min   := coalesce(v_min, 2);

  -- Serialize concurrent claims from the same account...
  select coins into v_balance
    from public.profiles
    where id = v_user
    for update;
  if v_balance is null then
    raise exception 'Profile row missing for this account';
  end if;

  -- (the profile lock above also guarantees this read sees any JUST
  -- committed claim, so the race resolves here, before the insert.)
  select claim_date, coins_awarded, streak
    into v_last
  from public.reward_claims
  where user_id = v_user
  order by claim_date desc
  limit 1;

  if v_last.claim_date is not null and v_last.claim_date = v_today then
    return jsonb_build_object(
      'status',        'already_claimed'::text,
      'claim_date',    v_today::text,
      'coins_awarded', v_last.coins_awarded,
      'streak',        v_last.streak,
      'new_balance',   v_balance,
      'next_claim_at', v_next_at::text
    );
  end if;

  -- Consecutive-UTC-days streak.
  v_streak := case
    when v_last.claim_date = v_today - 1 then v_last.streak + 1
    else 1
  end;

  v_coins := v_base
           + (case when v_streak >= v_min then v_bonus else 0 end);

  -- Atomic duplicate-proof insert: the unique(user, day) index is the
  -- final gate; a racing transaction loses here, never double-credits.
  insert into public.reward_claims (user_id, claim_date, coins_awarded, streak)
  values (v_user, v_today, v_coins, v_streak)
  on conflict (user_id, claim_date) do nothing
  returning coins_awarded into v_coins;

  if v_coins is null then
    -- Defensive: re-read what the racing claim granted.
    select coins into v_balance from public.profiles where id = v_user;
    select coins_awarded, streak into v_coins, v_streak
      from public.reward_claims
      where user_id = v_user and claim_date = v_today;
    return jsonb_build_object(
      'status',        'already_claimed'::text,
      'claim_date',    v_today::text,
      'coins_awarded', v_coins,
      'streak',        v_streak,
      'new_balance',   v_balance,
      'next_claim_at', v_next_at::text
    );
  end if;

  -- Credit the wallet (definer-only capability) and report the new total.
  update public.profiles
     set coins = coins + v_coins
     where id = v_user
     returning coins into v_balance;

  return jsonb_build_object(
    'status',        'claimed'::text,
    'claim_date',    v_today::text,
    'coins_awarded', v_coins,
    'streak',        v_streak,
    'new_balance',   v_balance,
    'next_claim_at', v_next_at::text
  );
end;
$$;

revoke execute on function public.claim_daily_reward()
  from anon, public;
grant execute on function public.claim_daily_reward()
  to authenticated;

-- ---------------------------------------------------------------------
-- 5. RPC: daily_reward_status()
--    Read-only snapshot the Rewards tab renders BEFORE any claim:
--    claimed state, streaks, configurable amounts, server balance and
--    the exact moment of the next UTC day (next-claim window).
-- ---------------------------------------------------------------------
create or replace function public.daily_reward_status()
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user    uuid        := auth.uid();
  v_today   date        := (now() at time zone 'utc')::date;
  v_next_at timestamptz :=
    ((v_today + interval '1 day') at time zone 'utc');
  v_base    integer;
  v_bonus   integer;
  v_min     smallint;
  v_last    record;
  v_balance integer;
  v_claimed boolean;
  v_current_streak integer;
  v_next_streak    integer;
  v_next_coins     integer;
begin
  if v_user is null then
    raise exception 'daily_reward_status requires an authenticated user';
  end if;

  select base_coins, streak_bonus_coins, min_streak_for_bonus
    into v_base, v_bonus, v_min
  from public.reward_config
  where id = 1;
  v_base  := coalesce(v_base, 10);
  v_bonus := coalesce(v_bonus, 5);
  v_min   := coalesce(v_min, 2);

  select coins into v_balance
    from public.profiles
    where id = v_user;
  if v_balance is null then
    raise exception 'Profile row missing for this account';
  end if;

  select claim_date, streak
    into v_last
  from public.reward_claims
  where user_id = v_user
  order by claim_date desc
  limit 1;

  v_claimed := v_last.claim_date = v_today;

  -- Current streak: today's chain if claimed; alive-yesterday chain
  -- otherwise; broken chains count as 0 until a fresh claim restarts.
  v_current_streak := case
    when v_claimed then v_last.streak
    when v_last.claim_date = v_today - 1 then v_last.streak
    else 0
  end;

  -- What claiming TODAY would produce.
  v_next_streak := case
    when v_claimed then v_last.streak
    when v_last.claim_date = v_today - 1 then v_last.streak + 1
    else 1
  end;
  v_next_coins := v_base + (case when v_next_streak >= v_min then v_bonus else 0 end);

  return jsonb_build_object(
    'status',              case when v_claimed then 'already_claimed' else 'available' end::text,
    'claimed_today',       v_claimed,
    'server_date',         v_today::text,
    'current_streak',      v_current_streak,
    'next_streak',         v_next_streak,
    'next_coins',          v_next_coins,
    'base_coins',          v_base,
    'streak_bonus_coins',  v_bonus,
    'min_streak_for_bonus',v_min,
    'new_balance',         v_balance,
    'next_claim_at',       v_next_at::text
  );
end;
$$;

revoke execute on function public.daily_reward_status()
  from anon, public;
grant execute on function public.daily_reward_status()
  to authenticated;

-- ---------------------------------------------------------------------
-- 6. RLS smoke checks (run after applying, as an authenticated user):
--    select daily_reward_status();                       -- snapshot jsonb
--    select claim_daily_reward();                        -- once/day
--    select claim_daily_reward();                        -- 2nd call: already_claimed
--    insert into reward_claims ...                        -- DENIED (no insert policy)
--    update profiles set coins = 999999;                 -- DENIED (column grant)
--    -- as admin: update reward_config set base_coins = 25;
-- ---------------------------------------------------------------------
