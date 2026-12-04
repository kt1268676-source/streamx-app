-- Public-source hardening: redeem codes are never stored in plaintext.
create extension if not exists pgcrypto;

alter table public.redeem_codes add column if not exists expires_at timestamptz;
alter table public.redeem_codes add column if not exists code_hash text;
update public.redeem_codes
set code_hash = encode(digest(upper(trim(code)), 'sha256'), 'hex')
where code_hash is null;

alter table public.user_redemptions add column if not exists code_hash text;
update public.user_redemptions
set code_hash = encode(digest(upper(trim(code)), 'sha256'), 'hex')
where code_hash is null;

alter table public.redeem_codes drop column if exists code;
alter table public.user_redemptions drop column if exists code;
alter table public.redeem_codes alter column code_hash set not null;
alter table public.user_redemptions alter column code_hash set not null;

alter table public.redeem_codes drop constraint if exists redeem_codes_code_hash_key;
alter table public.redeem_codes add constraint redeem_codes_code_hash_key unique (code_hash);
alter table public.user_redemptions drop constraint if exists user_redemptions_user_id_code_key;
alter table public.user_redemptions add constraint user_redemptions_user_id_code_hash_key unique (user_id, code_hash);

create table if not exists public.redeem_attempts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_started_at timestamptz not null default now(),
  failed_attempts integer not null default 0 check (failed_attempts >= 0),
  locked_until timestamptz
);
alter table public.redeem_attempts enable row level security;
alter table public.redeem_attempts force row level security;
revoke all on public.redeem_attempts from anon, authenticated, public;

revoke all on public.redeem_codes from anon, authenticated, public;
revoke insert, update, delete, truncate on public.user_redemptions from anon, authenticated, public;
grant select on public.user_redemptions to authenticated;

create or replace function public.redeem_code(p_code text)
returns jsonb language plpgsql security definer set search_path to 'public','auth','extensions'
as $fn$
declare
  v_user uuid := auth.uid(); v_code public.redeem_codes;
  v_attempt public.redeem_attempts; v_grant text;
  v_normalized text := upper(trim(coalesce(p_code, '')));
  v_hash text; v_now timestamptz := now();
begin
  if v_user is null then return jsonb_build_object('error','auth'); end if;
  if length(v_normalized) < 3 or length(v_normalized) > 128
     or v_normalized !~ '^[A-Z0-9][A-Z0-9_-]*$' then
    return jsonb_build_object('error','invalid');
  end if;

  insert into public.redeem_attempts(user_id) values (v_user)
    on conflict (user_id) do nothing;
  select * into v_attempt from public.redeem_attempts
    where user_id = v_user for update;
  if v_attempt.locked_until is not null and v_attempt.locked_until > v_now then
    return jsonb_build_object('error','temporarily_locked');
  end if;
  if v_attempt.window_started_at <= v_now - interval '15 minutes' then
    update public.redeem_attempts
    set window_started_at=v_now, failed_attempts=0, locked_until=null
    where user_id=v_user;
  end if;

  v_hash := encode(extensions.digest(v_normalized, 'sha256'), 'hex');
  -- Row lock closes concurrent max-uses and double-redeem races.
  select * into v_code from public.redeem_codes
    where code_hash=v_hash for update;
  if not found or not v_code.active or v_code.uses >= v_code.max_uses
     or (v_code.expires_at is not null and v_code.expires_at <= v_now) then
    update public.redeem_attempts
    set failed_attempts=failed_attempts+1,
        locked_until=case when failed_attempts+1 >= 5
          then v_now + interval '15 minutes' else null end
    where user_id=v_user;
    return jsonb_build_object('error',
      case when v_attempt.failed_attempts+1 >= 5
        then 'temporarily_locked' else 'invalid' end);
  end if;

  if exists (select 1 from public.user_redemptions
             where user_id=v_user and code_hash=v_code.code_hash) then
    return jsonb_build_object('error','already_used');
  end if;

  if random() < 0.01 then
    v_grant := 'lifetime';
    update public.profiles set premium_until='infinity', updated_at=v_now
      where id=v_user;
  else
    v_grant := 'premium3';
    update public.profiles
    set premium_until=greatest(coalesce(premium_until,v_now),v_now)+interval '3 days',
        updated_at=v_now
    where id=v_user;
  end if;

  update public.redeem_codes set uses=uses+1 where code_hash=v_code.code_hash;
  insert into public.user_redemptions(user_id,code_hash,granted)
    values(v_user,v_code.code_hash,v_grant);
  update public.redeem_attempts
  set failed_attempts=0, locked_until=null, window_started_at=v_now
  where user_id=v_user;
  return jsonb_build_object('granted',v_grant);
end $fn$;

revoke all on function public.redeem_code(text) from anon, public;
grant execute on function public.redeem_code(text) to authenticated;
