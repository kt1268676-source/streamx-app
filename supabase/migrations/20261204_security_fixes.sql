-- StreamX security remediation (audit 2026-12-04).
-- Applied to the owned Supabase project via MCP; see SECURITY_AUDIT_REPORT.md.

-- SA-002: IMDb cache — anon gets SELECT only; validated definer RPC for writes.
drop policy if exists "imdb_ratings public cache refresh" on public.imdb_ratings;
revoke insert, update, delete, truncate on public.imdb_ratings from anon, authenticated;

create or replace function public.save_imdb_rating(
  p_tconst text, p_average_rating numeric, p_num_votes integer,
  p_source text, p_fetched_at timestamptz, p_expires_at timestamptz,
  p_matched_title text default null, p_matched_year integer default null
) returns void language plpgsql security definer set search_path to 'public','auth' as $fn$
begin
  if p_tconst is null or p_tconst !~ '^tt[0-9]{7,10}$' then raise exception 'invalid_imdb_id'; end if;
  if p_average_rating is null or p_average_rating < 0 or p_average_rating > 10 then raise exception 'invalid_rating'; end if;
  if p_num_votes is null or p_num_votes < 0 then raise exception 'invalid_votes'; end if;
  if p_source is null or p_source not in ('jina_imdb_html') then raise exception 'invalid_source'; end if;
  if p_expires_at is null or p_expires_at > now() + interval '30 days' then raise exception 'invalid_expiry'; end if;
  if p_matched_title is not null and length(p_matched_title) > 300 then raise exception 'invalid_title'; end if;
  if p_matched_year is not null and (p_matched_year < 1800 or p_matched_year > 2100) then raise exception 'invalid_year'; end if;
  insert into public.imdb_ratings
    (tconst, average_rating, num_votes, source, fetched_at, expires_at, matched_title, matched_year)
  values
    (p_tconst, p_average_rating, p_num_votes, p_source, p_fetched_at, p_expires_at, p_matched_title, p_matched_year)
  on conflict (tconst) do update set
    average_rating = excluded.average_rating,
    num_votes = excluded.num_votes,
    source = excluded.source,
    fetched_at = excluded.fetched_at,
    expires_at = excluded.expires_at,
    matched_title = coalesce(excluded.matched_title, public.imdb_ratings.matched_title),
    matched_year = coalesce(excluded.matched_year, public.imdb_ratings.matched_year);
end $fn$;
revoke all on function public.save_imdb_rating(text,numeric,integer,text,timestamptz,timestamptz,text,integer) from anon, public;
grant execute on function public.save_imdb_rating(text,numeric,integer,text,timestamptz,timestamptz,text,integer) to anon, authenticated;

-- SA-004: ignore client fallback flag; require real ad proof.
create or replace function public.spin_wheel(p_cost_mode text, p_fallback boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public','auth' as $fn$
declare
  v_user uuid := auth.uid(); v_today integer;
  v_roll double precision := random(); v_tier text; v_coins integer := 0;
begin
  if v_user is null then return jsonb_build_object('error','auth'); end if;
  select count(*) into v_today from spin_history where user_id = v_user and created_at >= current_date;
  if v_today >= 5 then return jsonb_build_object('error','daily_limit'); end if;
  if p_cost_mode = 'coins' then
    if not exists(select 1 from profiles where id = v_user and coins >= 20) then return jsonb_build_object('error','no_coins'); end if;
    update profiles set coins = coins - 20, updated_at = now() where id = v_user;
  elsif p_cost_mode = 'ad' then
    -- SECURITY: p_fallback is accepted for API compatibility but NEVER trusted.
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
end $fn$;

-- SA-005: server-computed completion only; RPC-only writes.
create or replace function public.save_watch_progress(
  p_content_id uuid, p_episode_id uuid, p_position_seconds integer,
  p_duration_seconds integer, p_completed boolean default null
) returns void language plpgsql security definer set search_path to 'public','auth' as $fn$
declare
  v_user uuid := auth.uid(); v_completed boolean;
  v_sentinel uuid := '00000000-0000-0000-0000-000000000000';
begin
  if v_user is null then raise exception 'save_watch_progress requires an authenticated user'; end if;
  if p_position_seconds < 0 then raise exception 'watch position cannot be negative'; end if;
  -- SECURITY: p_completed is ignored; the server decides from duration/position.
  v_completed := p_duration_seconds is not null and p_duration_seconds > 0
                 and p_position_seconds >= (p_duration_seconds * 0.95);
  insert into watch_history
    (user_id, content_id, episode_id, current_position_seconds, total_duration_seconds,
     completion_state, last_watched_at, updated_at)
  values
    (v_user, p_content_id, p_episode_id, p_position_seconds, p_duration_seconds,
     case when v_completed then 'completed' else 'watching' end, now(), now())
  on conflict (user_id, content_id, (coalesce(episode_id, v_sentinel)))
  do update set
    current_position_seconds = excluded.current_position_seconds,
    total_duration_seconds = coalesce(excluded.total_duration_seconds, watch_history.total_duration_seconds),
    completion_state = case when v_completed then 'completed' else 'watching' end,
    last_watched_at = now(), updated_at = now();
end $fn$;
revoke insert, update on public.watch_history from authenticated;
grant execute on function public.save_watch_progress(uuid,uuid,integer,integer,boolean) to authenticated;

-- SA-006: published-episode gate in the definer RPC.
create or replace function public.list_playable_sources(p_content_id uuid, p_episode_id uuid default null)
returns jsonb language plpgsql security definer set search_path to 'public','auth' as $fn$
declare
  v_user uuid := auth.uid(); v_content record; v_vip_active boolean;
begin
  if p_content_id is null then raise exception 'CONTENT_UNAVAILABLE: content_id is required'; end if;
  select id, is_vip, status into v_content from public.content where id = p_content_id;
  if v_content.id is null or (v_content.status <> 'published' and not public.is_admin()) then
    raise exception 'CONTENT_UNAVAILABLE: the requested title is not available';
  end if;
  if v_content.is_vip and not public.is_admin() then
    select (premium_until is not null and premium_until > now()) into v_vip_active
    from public.profiles where id = v_user;
    if not coalesce(v_vip_active, false) then raise exception 'VIP_REQUIRED: this title needs ACTIVE VIP access'; end if;
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', vs.id, 'content_id', vs.content_id, 'episode_id', vs.episode_id,
      'provider', vs.provider, 'provider_reference', vs.provider_reference,
      'quality', vs.quality, 'language', vs.language, 'status', vs.status,
      'sort_order', vs.sort_order) order by vs.sort_order, vs.created_at)
    from public.video_sources vs
    where vs.content_id = p_content_id and vs.status = 'active'
      and (p_episode_id is null and vs.episode_id is null
           or (p_episode_id is not null and vs.episode_id = p_episode_id
               and exists (select 1 from public.episodes e
                           where e.id = vs.episode_id and e.content_id = p_content_id
                             and e.status = 'published')))
  ), '[]'::jsonb);
end $fn$;

-- SA-007: enforce cooldown at claim time, not only at session open.
create or replace function public.claim_ad_reward(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public','auth' as $fn$
declare
  v_user uuid := auth.uid(); v_today date := (now() at time zone 'utc')::date;
  v_coins integer; v_limit smallint; v_cooldown integer; v_ttl integer; v_min_watch integer;
  v_session record; v_watched integer; v_balance integer;
  v_last_completed timestamptz; v_retry integer;
begin
  if v_user is null then raise exception 'claim_ad_reward requires an authenticated user'; end if;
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
  -- SECURITY: no back-to-back stockpiled claims.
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
end $fn$;

-- SA-012: append-only admin audit log.
create table if not exists public.admin_audit_log (
  id bigint generated always as identity primary key,
  table_name text not null,
  operation text not null,
  record_id text,
  actor uuid,
  created_at timestamptz not null default now(),
  details jsonb
);
alter table public.admin_audit_log enable row level security;
alter table public.admin_audit_log force row level security;
revoke all on public.admin_audit_log from anon, authenticated;

create or replace function public.log_admin_write() returns trigger
language plpgsql security definer set search_path to 'public','auth' as $fn$
declare v_id text;
begin
  if not public.is_admin() then return null; end if;
  v_id := coalesce((to_jsonb(coalesce(NEW, OLD)) ->> 'id'),
                   (to_jsonb(coalesce(NEW, OLD)) ->> 'key'), 'unknown');
  insert into public.admin_audit_log(table_name, operation, record_id, actor, details)
  values (TG_TABLE_NAME, TG_OP, v_id, auth.uid(),
          case when TG_OP = 'DELETE' then to_jsonb(OLD) else to_jsonb(NEW) end);
  return null;
end $fn$;

drop trigger if exists admin_audit_content on public.content;
create trigger admin_audit_content after insert or update or delete on public.content
  for each row execute function public.log_admin_write();
drop trigger if exists admin_audit_seasons on public.seasons;
create trigger admin_audit_seasons after insert or update or delete on public.seasons
  for each row execute function public.log_admin_write();
drop trigger if exists admin_audit_episodes on public.episodes;
create trigger admin_audit_episodes after insert or update or delete on public.episodes
  for each row execute function public.log_admin_write();
drop trigger if exists admin_audit_video_sources on public.video_sources;
create trigger admin_audit_video_sources after insert or update or delete on public.video_sources
  for each row execute function public.log_admin_write();
drop trigger if exists admin_audit_categories on public.categories;
create trigger admin_audit_categories after insert or update or delete on public.categories
  for each row execute function public.log_admin_write();
drop trigger if exists admin_audit_live_channels on public.live_channels;
create trigger admin_audit_live_channels after insert or update or delete on public.live_channels
  for each row execute function public.log_admin_write();
drop trigger if exists admin_audit_app_settings on public.app_settings;
create trigger admin_audit_app_settings after insert or update or delete on public.app_settings
  for each row execute function public.log_admin_write();
drop trigger if exists admin_audit_content_requests on public.content_requests;
create trigger admin_audit_content_requests after update or delete on public.content_requests
  for each row execute function public.log_admin_write();

-- SA-015: force RLS on live_channels.
alter table public.live_channels force row level security;
