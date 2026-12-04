-- =====================================================================
-- StreamX — Supabase schema draft 006: rewarded ads → coins
-- Phase 11. Run in the Supabase SQL editor AFTER 001–005.
--
-- SECURITY MODEL (master rules 23–28):
--   * The client NEVER decides a coin award. Ads complete on the
--     device, but coins are credited ONLY inside the SECURITY DEFINER
--     RPC after a server-side session lifecycle checks out.
--   * Flow: start_ad_session() opens a server-side session (daily
--     limit + cooldown enforced) → the ad plays on the device →
--     claim_ad_reward(session_id) validates the completion window,
--     re-checks the daily limit and only then credits profiles.coins.
--     Unclaimed sessions AUTO-EXPIRE — a dropped ad earns nothing.
--   * Clients CANNOT write ad rows or forged claims: ad_sessions has a
--     select-own policy only; the session id is a server-generated
--     uuid (unpredictable), and every claim is validated + atomic
--     (row locked FOR UPDATE).
--   * All rules (coins per ad, daily limit, cooldown, TTL) live in the
--     singleton `ad_config` — ADMIN-ONLY writes via public.is_admin().
--   * All time math uses server now() (UTC calendar day) — device
--     clocks never influence eligibility.
--   * Link ads have no server-side verification; the min_ad_seconds floor
--     plus the session TTL are the anti-abuse gate. A future verified ad
--     provider can write `completed_at` server-side and tighten this further.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. ad_config — singleton reward rules (admin-editable)
-- ---------------------------------------------------------------------
create table if not exists public.ad_config (
  id smallint primary key default 1 check (id = 1),
  coins_per_ad integer not null default 5 check (coins_per_ad > 0),
  daily_ad_limit smallint not null default 5 check (daily_ad_limit > 0),
  cooldown_seconds integer not null default 60 check (cooldown_seconds >= 0),
  ad_session_ttl_seconds integer not null default 600
    check (ad_session_ttl_seconds > 0),
  min_ad_seconds integer not null default 10 check (min_ad_seconds >= 0),
  updated_at timestamptz not null default now()
);

comment on table public.ad_config is
  'Singleton rewarded-ad rules. coins_per_ad per completed ad, at most '
  'daily_ad_limit per UTC day, cooldown_seconds between completions, '
  'claim window ttl after start, min_ad_seconds sanity floor. '
  'Admin-only writes.';

insert into public.ad_config (id) values (1) on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- 2. ad_sessions — server-opened session ledger (also the audit trail)
-- ---------------------------------------------------------------------
create table if not exists public.ad_sessions (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users (id) on delete cascade,
  nonce         text not null default encode(gen_random_bytes(16), 'hex'),
  started_at    timestamptz not null default now(),
  ttl_seconds   integer not null,
  coins_awarded integer,
  completed_at  timestamptz
);

comment on table public.ad_sessions is
  'Server-opened rewarded-ad sessions. completed_at is set ONLY by the '
  'claim RPC (or, later, an SSV edge function) — clients can never '
  'complete a session, so unclaimed sessions earn nothing.';

create index if not exists ad_sessions_user_recent
  on public.ad_sessions (user_id, started_at desc);

create index if not exists ad_sessions_completed_day
  on public.ad_sessions (
    user_id,
    ((coalesce(completed_at, started_at) at time zone 'utc')::date)
  );

-- ---------------------------------------------------------------------
-- 3. RLS
-- ---------------------------------------------------------------------
alter table public.ad_config enable row level security;
alter table public.ad_config force row level security;

create policy "ad_config_select_authenticated"
  on public.ad_config
  for select
  to authenticated
  using (true);

create policy "ad_config_admin_insert"
  on public.ad_config
  for insert
  to authenticated
  with check (public.is_admin());

create policy "ad_config_admin_update"
  on public.ad_config
  for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "ad_config_admin_delete"
  on public.ad_config
  for delete
  to authenticated
  using (public.is_admin());

revoke all on public.ad_config from anon;
revoke insert, update, delete on public.ad_config from authenticated;
grant select on public.ad_config to authenticated;

-- ad_sessions: memory of what the SERVER opened/completed. Select-own
-- only; NO write policies — the RPCs are the sole write path.
alter table public.ad_sessions enable row level security;
alter table public.ad_sessions force row level security;

create policy "ad_sessions_select_own"
  on public.ad_sessions
  for select
  to authenticated
  using (auth.uid() = user_id);

revoke all on public.ad_sessions from anon;
revoke insert, update, delete on public.ad_sessions from authenticated;
grant select on public.ad_sessions to authenticated;

-- ---------------------------------------------------------------------
-- 4. RPC: start_ad_session()
--    Validates eligibility (daily limit, cooldown) and opens a
--    server-side session. Returns jsonb in every case so the UI can
--    render exact limits rather than a bare exception.
-- ---------------------------------------------------------------------
create or replace function public.start_ad_session()
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user        uuid        := auth.uid();
  v_today       date        := (now() at time zone 'utc')::date;
  v_coins       integer;
  v_limit       smallint;
  v_cooldown    integer;
  v_ttl         integer;
  v_watched     integer;
  v_last        record;
  v_retry_after integer;
  v_session_id  uuid;
begin
  if v_user is null then
    raise exception 'start_ad_session requires an authenticated user';
  end if;

  select coins_per_ad, daily_ad_limit, cooldown_seconds,
         ad_session_ttl_seconds
    into v_coins, v_limit, v_cooldown, v_ttl
  from public.ad_config
  where id = 1;
  v_coins    := coalesce(v_coins, 5);
  v_limit    := coalesce(v_limit, 5);
  v_cooldown := coalesce(v_cooldown, 60);
  v_ttl      := coalesce(coalesce(v_ttl, 600), 600);

  -- Daily limit: completions in this UTC day.
  select count(*) into v_watched
  from public.ad_sessions
  where user_id = v_user
    and completed_at is not null
    and (completed_at at time zone 'utc')::date = v_today;

  if v_watched >= v_limit then
    return jsonb_build_object(
      'status',        'limit_reached'::text,
      'watched_today', v_watched,
      'daily_ad_limit', v_limit,
      'coins_per_ad',  v_coins,
      'new_balance',   (select coins from public.profiles where id = v_user)
    );
  end if;

  -- Cooldown since the last completion.
  select completed_at into v_last
  from public.ad_sessions
  where user_id = v_user
    and completed_at is not null
  order by completed_at desc
  limit 1;

  v_retry_after := v_cooldown - extract(epoch from
    (now() - v_last.completed_at))::integer;
  if v_last.completed_at is not null and v_retry_after > 0 then
    return jsonb_build_object(
      'status',             'cooldown'::text,
      'retry_after_seconds', v_retry_after,
      'watched_today',      v_watched,
      'daily_ad_limit',     v_limit,
      'coins_per_ad',       v_coins,
      'new_balance',        (select coins from public.profiles where id = v_user)
    );
  end if;

  insert into public.ad_sessions (user_id, ttl_seconds)
  values (v_user, v_ttl)
  returning id into v_session_id;

  return jsonb_build_object(
    'status',         'ready'::text,
    'session_id',     v_session_id,
    'coins_per_ad',   v_coins,
    'ttl_seconds',    v_ttl,
    'watched_today',  v_watched,
    'daily_ad_limit', v_limit,
    'new_balance',    (select coins from public.profiles where id = v_user)
  );
end;
$$;

-- ---------------------------------------------------------------------
-- 5. RPC: claim_ad_reward(p_session_id)
--    THE only path that credits coins for ads. Validates:
--      * session exists, belongs to auth.uid(), row-locked;
--      * not already completed (double-claim blocked by the serial
--        update ... where completed_at is null);
--      * session not expired (TTL from server clock);
--      * not claimable faster than min_ad_seconds (sanity floor);
--      * daily limit still open (re-check).
--    Then atomically completes the session and credits the wallet.
-- ---------------------------------------------------------------------
create or replace function public.claim_ad_reward(p_session_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user      uuid   := auth.uid();
  v_today     date   := (now() at time zone 'utc')::date;
  v_coins     integer;
  v_limit     smallint;
  v_cooldown  integer;
  v_ttl       integer;
  v_min_watch integer;
  v_session   record;
  v_watched   integer;
  v_balance   integer;
begin
  if v_user is null then
    raise exception 'claim_ad_reward requires an authenticated user';
  end if;

  select coins_per_ad, daily_ad_limit, cooldown_seconds,
         ad_session_ttl_seconds, min_ad_seconds
    into v_coins, v_limit, v_cooldown, v_ttl, v_min_watch
  from public.ad_config
  where id = 1;
  v_coins     := coalesce(v_coins, 5);
  v_limit     := coalesce(v_limit, 5);
  v_cooldown  := coalesce(v_cooldown, 60);
  v_ttl       := coalesce(v_ttl, 600);
  v_min_watch := coalesce(v_min_watch, 10);

  select id, user_id, started_at, completed_at, coins_awarded
    into v_session
  from public.ad_sessions
  where id = p_session_id
    and user_id = v_user
  for update;

  if v_session.id is null then
    return jsonb_build_object(
      'status', 'invalid_session'::text,
      'new_balance', (select coins from public.profiles where id = v_user)
    );
  end if;
  if v_session.completed_at is not null then
    return jsonb_build_object(
      'status',        'already_claimed'::text,
      'coins_awarded', v_session.coins_awarded,
      'watched_today', (select count(*) from public.ad_sessions
                        where user_id = v_user
                          and completed_at is not null
                          and (completed_at at time zone 'utc')::date = v_today),
      'daily_ad_limit', v_limit,
      'new_balance',   (select coins from public.profiles where id = v_user)
    );
  end if;

  -- TTL + sanity floor vs the SERVER clock.
  if now() > v_session.started_at + make_interval(secs => v_ttl) then
    return jsonb_build_object(
      'status', 'session_expired'::text,
      'new_balance', (select coins from public.profiles where id = v_user)
    );
  end if;
  if extract(epoch from (now() - v_session.started_at))::integer
       < v_min_watch then
    return jsonb_build_object(
      'status', 'too_fast'::text,
      'new_balance', (select coins from public.profiles where id = v_user)
    );
  end if;

  -- Daily limit re-check (the limit could close while the ad played).
  select count(*) into v_watched
  from public.ad_sessions
  where user_id = v_user
    and completed_at is not null
    and (completed_at at time zone 'utc')::date = v_today;
  if v_watched >= v_limit then
    return jsonb_build_object(
      'status',        'limit_reached'::text,
      'watched_today', v_watched,
      'daily_ad_limit', v_limit,
      'new_balance',   (select coins from public.profiles where id = v_user)
    );
  end if;

  -- Complete the session (the unique null-check row lock serializes
  -- racing claims: only the first one sees completed_at IS NULL) and
  -- credit the wallet in the SAME transaction.
  update public.ad_sessions
     set completed_at  = now(),
         coins_awarded = v_coins
     where id = v_session.id
       and completed_at is null
     returning coins_awarded into v_coins;

  if v_coins is null then
    -- Lost a race: another claim for the same session already credited.
    return jsonb_build_object(
      'status',        'already_claimed'::text,
      'new_balance',   (select coins from public.profiles where id = v_user)
    );
  end if;

  update public.profiles
     set coins = coins + v_coins
     where id = v_user
     returning coins into v_balance;

  return jsonb_build_object(
    'status',         'rewarded'::text,
    'coins_awarded',  v_coins,
    'watched_today',  v_watched + 1,
    'daily_ad_limit', v_limit,
    'cooldown_seconds', v_cooldown,
    'new_balance',    v_balance
  );
end;
$$;

-- ---------------------------------------------------------------------
-- 6. RPC: ad_reward_status()
--    Snapshot for the Rewards-tab card: limits, cooldowns, balance.
-- ---------------------------------------------------------------------
create or replace function public.ad_reward_status()
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user     uuid    := auth.uid();
  v_today    date    := (now() at time zone 'utc')::date;
  v_coins    integer;
  v_limit    smallint;
  v_cooldown integer;
  v_watched  integer;
  v_last     record;
  v_retry    integer;
  v_balance  integer;
begin
  if v_user is null then
    raise exception 'ad_reward_status requires an authenticated user';
  end if;

  select coins_per_ad, daily_ad_limit, cooldown_seconds
    into v_coins, v_limit, v_cooldown
  from public.ad_config
  where id = 1;
  v_coins    := coalesce(v_coins, 5);
  v_limit    := coalesce(v_limit, 5);
  v_cooldown := coalesce(v_cooldown, 60);

  select coins into v_balance
    from public.profiles
    where id = v_user;
  if v_balance is null then
    raise exception 'Profile row missing for this account';
  end if;

  select count(*) into v_watched
  from public.ad_sessions
  where user_id = v_user
    and completed_at is not null
    and (completed_at at time zone 'utc')::date = v_today;

  select completed_at into v_last
  from public.ad_sessions
  where user_id = v_user
    and completed_at is not null
  order by completed_at desc
  limit 1;

  v_retry := v_cooldown - extract(epoch from
    (now() - v_last.completed_at))::integer;
  v_retry := greatest(coalesce(v_retry, 0), 0);

  return jsonb_build_object(
    'status',               case when v_watched >= v_limit then 'limit_reached'
                                 when v_retry > 0 then 'cooldown'
                                 else 'available' end::text,
    'coins_per_ad',         v_coins,
    'daily_ad_limit',       v_limit,
    'watched_today',        v_watched,
    'ads_remaining',        greatest(v_limit - v_watched, 0),
    'cooldown_seconds',     v_cooldown,
    'cooldown_remaining',   v_retry,
    'can_watch',            v_watched < v_limit and v_retry = 0,
    'new_balance',          v_balance
  );
end;
$$;

revoke execute on function public.start_ad_session() from anon, public;
grant execute on function public.start_ad_session() to authenticated;

revoke execute on function public.claim_ad_reward(uuid) from anon, public;
grant execute on function public.claim_ad_reward(uuid) to authenticated;

revoke execute on function public.ad_reward_status() from anon, public;
grant execute on function public.ad_reward_status() to authenticated;

-- ---------------------------------------------------------------------
-- 7. updated_at bookkeeping for ad_config
-- ---------------------------------------------------------------------
drop trigger if exists ad_config_touch_updated_at on public.ad_config;
create trigger ad_config_touch_updated_at
  before update on public.ad_config
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- 8. RLS smoke checks (run after applying, as an authenticated user):
--    select ad_reward_status();                      -- snapshot jsonb
--    select start_ad_session();                      -- session id (limit/cooldown aware)
--    select claim_ad_reward(<session_id>);           -- rewarded (+coins)
--    select claim_ad_reward(<session_id>);           -- already_claimed
--    select claim_ad_reward(gen_random_uuid());      -- invalid_session
--    -- wait < 60s, start again                      -- cooldown retry_after
--    -- complete daily_ad_limit times               -- limit_reached
--    update ad_sessions set completed_at = now();    -- DENIED (no policy)
--    update ad_config set daily_ad_limit = 9999;     -- DENIED (non-admin)
-- ---------------------------------------------------------------------

