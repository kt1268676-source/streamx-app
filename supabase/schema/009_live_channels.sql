-- =====================================================================
-- StreamX — Supabase schema draft 009: live_channels table
-- Live TV channels for HLS/RTMP streams. Admin-managed, public-readable.
-- Apply AFTER 001–008.
--
-- SECURITY MODEL:
--   * RLS forced ON. Anonymous + authenticated users can SELECT active
--     channels only.
--   * Only admins (is_admin() = true) can INSERT/UPDATE/DELETE.
--   * Streams are HLS/RTMP URLs; the Flutter video_player resolves them
--     directly (no backend proxy required).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. live_channels table
-- ---------------------------------------------------------------------
create table if not exists public.live_channels (
  id              uuid primary key default gen_random_uuid(),
  name            text not null,
  stream_url      text not null,
  channel_group   text not null default 'Live',
  description     text,
  poster_url      text,
  language        text,
  is_active       boolean not null default true,
  sort_order      integer not null default 0,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

create index if not exists live_channels_active_idx
  on public.live_channels (is_active, sort_order);

create index if not exists live_channels_group_idx
  on public.live_channels (channel_group);

-- ---------------------------------------------------------------------
-- 2. RLS policies
-- ---------------------------------------------------------------------
alter table public.live_channels enable row level security;

-- Public read: active channels only (non-admins)
drop policy if exists "live_channels_read_active" on public.live_channels;
create policy "live_channels_read_active"
  on public.live_channels
  for select
  to anon, authenticated
  using (
    public.is_admin()
    or is_active = true
  );

-- Admin write: all operations
drop policy if exists "live_channels_admin_write" on public.live_channels;
create policy "live_channels_admin_write"
  on public.live_channels
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- ---------------------------------------------------------------------
-- 3. Admin RPC: delete live channel (soft-delete via is_active toggle)
-- ---------------------------------------------------------------------
create or replace function public.admin_delete_live_channel(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if not public.is_admin() then
    raise exception 'ADMIN_REQUIRED: admin role required to delete live channels';
  end if;

  update public.live_channels
  set is_active = false, updated_at = now()
  where id = p_id;
end;
$$;

revoke all on function public.admin_delete_live_channel(uuid)
  from anon, public;
grant execute on function public.admin_delete_live_channel(uuid)
  to authenticated;

-- ---------------------------------------------------------------------
-- 4. Trigger: auto-update updated_at on modification
-- ---------------------------------------------------------------------
create or replace function public.update_live_channel_timestamp()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists live_channels_updated_at on public.live_channels;
create trigger live_channels_updated_at
  before update on public.live_channels
  for each row
  execute function public.update_live_channel_timestamp();

-- ---------------------------------------------------------------------
-- 5. Smoke checks (run after applying):
--    * as ADMIN:
--        insert into public.live_channels (name, stream_url, channel_group)
--          values ('Test Channel', 'https://example.com/stream.m3u8', 'Reality TV');
--        select * from public.live_channels;  -- see all channels
--    * as authenticated user or anon:
--        select * from public.live_channels;  -- see active channels only
--        insert into public.live_channels (name, stream_url)
--          values ('Hacker', 'bad');  -- denied (RLS)
-- ---------------------------------------------------------------------
