-- =====================================================================
-- StreamX — 2026-12-06: explicit email guard INSIDE every coin/VIP RPC.
--
-- Why: all these functions are SECURITY DEFINER and owned by `postgres`,
-- which has BYPASSRLS = true. FORCE RLS on public.profiles therefore does
-- NOT stop them, so the RLS-policy guard from 20261206_signup_guards.sql
-- alone is not sufficient. The check below runs in the function body and
-- calls public.email_verification_required(), which:
--   * returns false while verification_guard_config.enabled = false,
--   * returns false for anyone in verification_guard_exempt (all 6
--     pre-migration users, including the 3 unverified ones),
--   * returns false when auth.users.email_confirmed_at is set,
--   * true only for a post-migration unverified user AFTER the guard
--     is armed.
--
-- No existing user, profile, coin balance or VIP window is changed.
-- Test: 20261206_rpc_email_guard_test.sql (rolled back).
-- Manual rollback SQL is at the END of this file.
-- =====================================================================

-- ---------------------------------------------------------------------
-- claim_daily_reward()
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.claim_daily_reward()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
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

  if public.email_verification_required(v_user) then
    raise exception 'Email confirmation required before earning coins' using errcode = '42501';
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
    where id = v_user
    for update;
  if v_balance is null then
    raise exception 'Profile row missing for this account';
  end if;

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

  v_streak := case
    when v_last.claim_date = v_today - 1 then v_last.streak + 1
    else 1
  end;

  v_coins := v_base
           + (case when v_streak >= v_min then v_bonus else 0 end);

  insert into public.reward_claims (user_id, claim_date, coins_awarded, streak)
  values (v_user, v_today, v_coins, v_streak)
  on conflict (user_id, claim_date) do nothing
  returning coins_awarded into v_coins;

  if v_coins is null then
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
$function$;

-- ---------------------------------------------------------------------
-- claim_ad_reward(uuid)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.claim_ad_reward(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_coins integer; v_limit smallint; v_cooldown integer; v_ttl integer; v_min_watch integer;
  v_session record; v_watched integer; v_balance integer;
  v_last_completed timestamptz; v_retry integer;
begin
  if v_user is null then raise exception 'claim_ad_reward requires an authenticated user'; end if;
  if public.email_verification_required(v_user) then
    raise exception 'Email confirmation required before earning coins' using errcode = '42501';
  end if;
  select coins_per_ad, daily_ad_limit, cooldown_seconds, ad_session_ttl_seconds, min_ad_seconds
    into v_coins, v_limit, v_cooldown, v_ttl, v_min_watch from public.ad_config where id = 1;
  v_coins := coalesce(v_coins,5); v_limit := coalesce(v_limit,5);
  v_cooldown := coalesce(v_cooldown,60); v_ttl := coalesce(v_ttl,600); v_min_watch := coalesce(v_min_watch,10);
  select id, user_id, started_at, completed_at, coins_awarded into v_session
  from public.ad_sessions where id = p_session_id and user_id = v_user for update;
  if v_session.id is null then
    return jsonb_build_object('status','invalid_session','new_balance',(select coins from public.profiles where id=v_user));
  end if;
  if v_session.completed_at is not null then
    return jsonb_build_object('status','already_claimed','coins_awarded',v_session.coins_awarded,
      'watched_today',(select count(*) from public.ad_sessions where user_id=v_user and completed_at is not null
        and (completed_at at time zone 'utc')::date=v_today),
      'daily_ad_limit',v_limit,'new_balance',(select coins from public.profiles where id=v_user));
  end if;
  if now() > v_session.started_at + make_interval(secs => v_ttl) then
    return jsonb_build_object('status','session_expired','new_balance',(select coins from public.profiles where id=v_user));
  end if;
  if extract(epoch from (now() - v_session.started_at))::integer < v_min_watch then
    return jsonb_build_object('status','too_fast','new_balance',(select coins from public.profiles where id=v_user));
  end if;
  select count(*) into v_watched from public.ad_sessions where user_id=v_user and completed_at is not null
    and (completed_at at time zone 'utc')::date=v_today;
  if v_watched >= v_limit then
    return jsonb_build_object('status','limit_reached','watched_today',v_watched,
      'daily_ad_limit',v_limit,'new_balance',(select coins from public.profiles where id=v_user));
  end if;
  select completed_at into v_last_completed from public.ad_sessions
    where user_id=v_user and completed_at is not null order by completed_at desc limit 1;
  if v_last_completed is not null then
    v_retry := v_cooldown - extract(epoch from (now() - v_last_completed))::integer;
    if v_retry > 0 then
      return jsonb_build_object('status','cooldown','retry_after_seconds',v_retry,
        'watched_today',v_watched,'daily_ad_limit',v_limit,
        'new_balance',(select coins from public.profiles where id=v_user));
    end if;
  end if;
  update public.ad_sessions set completed_at=now(), coins_awarded=v_coins
    where id=v_session.id and completed_at is null returning coins_awarded into v_coins;
  if v_coins is null then
    return jsonb_build_object('status','already_claimed','new_balance',(select coins from public.profiles where id=v_user));
  end if;
  update public.profiles set coins = coins + v_coins where id=v_user returning coins into v_balance;
  return jsonb_build_object('status','rewarded','coins_awarded',v_coins,'watched_today',v_watched+1,
    'daily_ad_limit',v_limit,'cooldown_seconds',v_cooldown,'new_balance',v_balance);
end $function$;

-- ---------------------------------------------------------------------
-- spin_wheel(text)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.spin_wheel(p_cost_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_user uuid := auth.uid(); v_today integer;
        v_roll double precision := random(); v_tier text; v_coins integer := 0;
begin
  if v_user is null then return jsonb_build_object('error','auth'); end if;
  if public.email_verification_required(v_user) then
    raise exception 'Email confirmation required before earning coins' using errcode = '42501';
  end if;
  select count(*) into v_today from spin_history where user_id = v_user and created_at >= current_date;
  if v_today >= 5 then return jsonb_build_object('error','daily_limit'); end if;
  if p_cost_mode = 'coins' then
    if not exists(select 1 from profiles where id = v_user and coins >= 20)
      then return jsonb_build_object('error','no_coins'); end if;
    update profiles set coins = coins - 20, updated_at = now() where id = v_user;
  elsif p_cost_mode = 'ad' then
    if not exists(select 1 from reward_claims where user_id = v_user and created_at >= now() - interval '10 minutes')
      then return jsonb_build_object('error','no_ad_proof'); end if;
  else return jsonb_build_object('error','bad_cost'); end if;
  if v_roll < 0.20 then v_tier := 'none';
  elsif v_roll < 0.55 then v_tier := 'c5'; v_coins := 5;
  elsif v_roll < 0.80 then v_tier := 'c10'; v_coins := 10;
  elsif v_roll < 0.90 then v_tier := 'c20'; v_coins := 20;
  elsif v_roll < 0.97 then v_tier := 'c50'; v_coins := 50;
  elsif v_roll < 0.99 then v_tier := 'c100'; v_coins := 100;
  else v_tier := 'c500'; v_coins := 500;
  end if;
  insert into spin_history(user_id, tier, coins, cost_mode) values (v_user, v_tier, v_coins, p_cost_mode);
  if v_coins > 0 then
    update profiles set coins = coins + v_coins, updated_at = now() where id = v_user;
  end if;
  return jsonb_build_object('tier', v_tier, 'coins', v_coins);
end $function$;

-- ---------------------------------------------------------------------
-- spin_wheel(text, boolean)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.spin_wheel(p_cost_mode text, p_fallback boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_today integer;
  v_roll double precision := random();
  v_tier text;
  v_coins integer := 0;
begin
  if v_user is null then return jsonb_build_object('error','auth'); end if;
  if public.email_verification_required(v_user) then
    raise exception 'Email confirmation required before earning coins' using errcode = '42501';
  end if;
  select count(*) into v_today from spin_history where user_id = v_user and created_at >= current_date;
  if v_today >= 5 then return jsonb_build_object('error','daily_limit'); end if;
  if p_cost_mode = 'coins' then
    if not exists(select 1 from profiles where id = v_user and coins >= 20)
      then return jsonb_build_object('error','no_coins'); end if;
    update profiles set coins = coins - 20, updated_at = now() where id = v_user;
  elsif p_cost_mode = 'ad' then
    if not exists(select 1 from ad_sessions where user_id = v_user and completed_at is not null
                  and completed_at >= now() - interval '10 minutes') then
      return jsonb_build_object('error','no_ad_proof');
    end if;
  else return jsonb_build_object('error','bad_cost'); end if;
  if v_roll < 0.20 then v_tier := 'none';
  elsif v_roll < 0.55 then v_tier := 'c5'; v_coins := 5;
  elsif v_roll < 0.80 then v_tier := 'c10'; v_coins := 10;
  elsif v_roll < 0.90 then v_tier := 'c20'; v_coins := 20;
  elsif v_roll < 0.97 then v_tier := 'c50'; v_coins := 50;
  elsif v_roll < 0.99 then v_tier := 'c100'; v_coins := 100;
  else v_tier := 'c500'; v_coins := 500; end if;
  insert into spin_history(user_id, tier, coins, cost_mode) values (v_user, v_tier, v_coins, p_cost_mode);
  if v_coins > 0 then update profiles set coins = coins + v_coins, updated_at = now() where id = v_user; end if;
  return jsonb_build_object('tier', v_tier, 'coins', v_coins);
end $function$;

-- ---------------------------------------------------------------------
-- daily_checkin()
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.daily_checkin()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_user uuid := auth.uid(); v_last daily_checkins;
        v_day integer; v_coins integer;
        v_rewards integer[] := array[5,10,15,20,30,50,100];
begin
  if v_user is null then return jsonb_build_object('error','auth'); end if;
  if public.email_verification_required(v_user) then
    raise exception 'Email confirmation required before earning coins' using errcode = '42501';
  end if;
  if exists(select 1 from daily_checkins where user_id = v_user and checkin_date = current_date)
    then return jsonb_build_object('error','already'); end if;
  select * into v_last from daily_checkins where user_id = v_user order by checkin_date desc limit 1;
  if found and v_last.checkin_date = current_date - 1 then
    v_day := (v_last.streak_day % 7) + 1;
  else v_day := 1; end if;
  v_coins := v_rewards[v_day];
  insert into daily_checkins(user_id, checkin_date, streak_day, coins) values (v_user, current_date, v_day, v_coins);
  update profiles set coins = coins + v_coins, updated_at = now() where id = v_user;
  return jsonb_build_object('streak_day', v_day, 'coins', v_coins);
end $function$;

-- ---------------------------------------------------------------------
-- redeem_vip(text)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.redeem_vip(p_package_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user       uuid        := auth.uid();
  v_pkg        record;
  v_balance    integer;
  v_until      timestamptz;
  v_starts_from timestamptz;
  v_new_until  timestamptz;
begin
  if v_user is null then
    raise exception 'redeem_vip requires an authenticated user';
  end if;

  if public.email_verification_required(v_user) then
    raise exception 'Email confirmation required before redeeming VIP' using errcode = '42501';
  end if;

  select id, title, coin_cost, vip_days
    into v_pkg
  from public.vip_packages
  where id = p_package_id
    and is_active;

  if v_pkg.id is null then
    raise exception 'Unknown or inactive VIP package: %', p_package_id;
  end if;

  select coins, premium_until
    into v_balance, v_until
  from public.profiles
  where id = v_user
  for update;

  if v_balance is null then
    raise exception 'Profile row missing for this account';
  end if;

  if v_balance < v_pkg.coin_cost then
    return jsonb_build_object(
      'status',        'insufficient_coins'::text,
      'package_id',    v_pkg.id::text,
      'coin_cost',     v_pkg.coin_cost,
      'missing_coins', v_pkg.coin_cost - v_balance,
      'new_balance',   v_balance
    );
  end if;

  v_starts_from := greatest(coalesce(v_until, now()), now());
  v_new_until   := v_starts_from + make_interval(days => v_pkg.vip_days);

  update public.profiles
     set coins         = coins - v_pkg.coin_cost,
         premium_until = v_new_until
     where id = v_user
     returning coins into v_balance;

  insert into public.vip_redemptions (
    user_id, package_id, coins_spent, vip_days,
    vip_starts_from, vip_until
  ) values (
    v_user, v_pkg.id, v_pkg.coin_cost, v_pkg.vip_days,
    v_starts_from, v_new_until
  );

  return jsonb_build_object(
    'status',        'redeemed'::text,
    'package_id',    v_pkg.id::text,
    'title',         v_pkg.title,
    'coins_spent',   v_pkg.coin_cost,
    'vip_days',      v_pkg.vip_days,
    'new_balance',   v_balance,
    'premium_until', v_new_until::text
  );
end;
$function$;

-- ---------------------------------------------------------------------
-- redeem_code(text)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.redeem_code(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare
  v_user uuid := auth.uid();
  v_code public.redeem_codes;
  v_attempt public.redeem_attempts;
  v_grant text;
  v_normalized text := upper(trim(coalesce(p_code, '')));
  v_hash text;
  v_now timestamptz := now();
begin
  if v_user is null then return jsonb_build_object('error','auth'); end if;
  if public.email_verification_required(v_user) then
    raise exception 'Email confirmation required before redeeming a code' using errcode = '42501';
  end if;
  if length(v_normalized) < 3 or length(v_normalized) > 128
     or v_normalized !~ '^[A-Z0-9][A-Z0-9_-]*$' then
    return jsonb_build_object('error','invalid');
  end if;

  insert into public.redeem_attempts(user_id) values (v_user)
  on conflict (user_id) do nothing;
  select * into v_attempt from public.redeem_attempts where user_id=v_user for update;
  if v_attempt.locked_until is not null and v_attempt.locked_until > v_now then
    return jsonb_build_object('error','temporarily_locked');
  end if;
  if v_attempt.window_started_at <= v_now - interval '15 minutes' then
    update public.redeem_attempts set window_started_at=v_now, failed_attempts=0, locked_until=null where user_id=v_user;
  end if;

  v_hash := encode(extensions.digest(v_normalized, 'sha256'), 'hex');
  select * into v_code from public.redeem_codes where code_hash=v_hash for update;
  if not found or not v_code.active or v_code.uses >= v_code.max_uses
     or (v_code.expires_at is not null and v_code.expires_at <= v_now) then
    update public.redeem_attempts
    set failed_attempts=failed_attempts+1,
        locked_until=case when failed_attempts+1 >= 5 then v_now + interval '15 minutes' else null end
    where user_id=v_user;
    return jsonb_build_object('error',case when v_attempt.failed_attempts+1 >= 5 then 'temporarily_locked' else 'invalid' end);
  end if;

  if exists(select 1 from public.user_redemptions where user_id=v_user and code_hash=v_code.code_hash) then
    return jsonb_build_object('error','already_used');
  end if;

  if random() < 0.01 then
    v_grant := 'lifetime';
    update public.profiles set premium_until='infinity', updated_at=v_now where id=v_user;
  else
    v_grant := 'premium3';
    update public.profiles set premium_until=greatest(coalesce(premium_until,v_now),v_now)+interval '3 days', updated_at=v_now where id=v_user;
  end if;
  update public.redeem_codes set uses=uses+1 where code_hash=v_code.code_hash;
  insert into public.user_redemptions(user_id,code_hash,granted) values(v_user,v_code.code_hash,v_grant);
  update public.redeem_attempts set failed_attempts=0, locked_until=null, window_started_at=v_now where user_id=v_user;
  return jsonb_build_object('granted',v_grant);
end $function$;

-- =====================================================================
-- MANUAL ROLLBACK (only if required): re-run the original bodies from
-- the repository's supabase/schema/*.sql files. This file adds no data,
-- grants, tables or triggers — it only replaces function bodies, so
-- rolling back is a controlled re-apply of the prior definitions.
-- =====================================================================
