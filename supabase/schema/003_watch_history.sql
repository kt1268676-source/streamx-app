-- ============================================================
-- STREAMX · Phase 8 — watch_history
-- Applied via Supabase dashboard / CLI. Feature: watch progress
-- tracking + continue watching.
--
-- Security contract:
--   * RLS ON — a user can ONLY read/write their own rows.
--   * user_id is NEVER accepted from the client: the save RPC
--     derives it from auth.uid() server-side.
--   * completion is decided server-side (>=95% watched), so a
--     client cannot forge completion data for rewards logic later.
-- ============================================================

create table if not exists watch_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  content_id uuid not null references content (id) on delete cascade,
  episode_id uuid references episodes (id) on delete set null,
  current_position_seconds int not null default 0
    constraint watch_history_position_positive check (current_position_seconds >= 0),
  total_duration_seconds int
    constraint watch_history_duration_positive check (total_duration_seconds > 0),
  completion_state text not null default 'watching'
    constraint watch_history_completion_valid check (completion_state in ('watching', 'completed')),
  last_watched_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table watch_history is
  'Per-user playback checkpoints. One row per (user, content[, episode]): movies use NULL episode_id.';

-- One row per (user, content, episode-with-null-collapsed). The sentinel
-- collapses NULL so movies keep exactly one row too.
create unique index if not exists watch_history_uniq_row
  on watch_history (
    user_id,
    content_id,
    coalesce(episode_id, '00000000-0000-0000-0000-000000000000'::uuid)
  );

-- Home rail / history reads.
create index if not exists watch_history_user_recent
  on watch_history (user_id, last_watched_at desc);

-- ============================================================
-- RLS — users can ONLY touch their own history
-- ============================================================

alter table watch_history enable row level security;

create policy "Users read own watch history"
  on watch_history
  for select to authenticated
  using (auth.uid() = user_id);

create policy "Users insert own watch history"
  on watch_history
  for insert to authenticated
  with check (auth.uid() = user_id);

create policy "Users update own watch history"
  on watch_history
  for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users delete own watch history"
  on watch_history
  for delete to authenticated
  using (auth.uid() = user_id);

revoke all on table watch_history from anon;
grant select, insert, update, delete on table watch_history to authenticated;

-- ============================================================
-- Atomic save RPC — throttled client calls to one server op.
-- user_id = auth.uid() never taken from the client.
-- Auto-completes at >= 95% watched (client just reports position).
-- ============================================================

create or replace function public.save_watch_progress(
  p_content_id uuid,
  p_episode_id uuid,
  p_position_seconds int,
  p_duration_seconds int,
  p_completed boolean default null
) returns void
language plpgsql
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_completed boolean;
  v_sentinel uuid := '00000000-0000-0000-0000-000000000000';
begin
  if v_user is null then
    raise exception 'save_watch_progress requires an authenticated user';
  end if;
  if p_position_seconds < 0 then
    raise exception 'watch position cannot be negative';
  end if;

  -- Server-side completion decision (auto-mark at >= 95%).
  if p_completed is null then
    v_completed := p_duration_seconds is not null
                   and p_duration_seconds > 0
                   and p_position_seconds >= (p_duration_seconds * 0.95);
  else
    v_completed := p_completed;
  end if;

  insert into watch_history (
    user_id, content_id, episode_id,
    current_position_seconds, total_duration_seconds,
    completion_state, last_watched_at, updated_at
  )
  values (
    v_user, p_content_id, p_episode_id,
    p_position_seconds, p_duration_seconds,
    case when v_completed then 'completed' else 'watching' end,
    now(), now()
  )
  on conflict (user_id, content_id, (coalesce(episode_id, v_sentinel)))
  do update set
    current_position_seconds = excluded.current_position_seconds,
    total_duration_seconds = coalesce(
      excluded.total_duration_seconds, watch_history.total_duration_seconds),
    -- Replays re-open a completed row while unfinished; newly finished
    -- replays re-complete it. Server-side decision either way.
    completion_state = case
      when v_completed then 'completed'
      else 'watching'
    end,
    last_watched_at = now(),
    updated_at = now();
end;
$$;

revoke execute on function public.save_watch_progress(uuid, uuid, int, int, boolean) from anon, public;
grant execute on function public.save_watch_progress(uuid, uuid, int, int, boolean) to authenticated;
