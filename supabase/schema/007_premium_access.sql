-- =====================================================================
-- StreamX — Supabase schema draft 007: premium (VIP) access control
-- Phase 12. Run in the Supabase SQL editor AFTER 001–006.
--
-- SECURITY MODEL (master rules 23–28):
--   * VIP enforcement is SERVER-SIDE. Non-VIP users get a hard
--     authorization failure at the backend layer before ANY playback
--     metadata (video source rows) leaves the database — hiding UI
--     buttons in Flutter is never trusted.
--   * content.is_vip (from 002) is the single VIP flag. An item is
--     unlocked only while profiles.premium_until > now() for the
--     calling user — window/heartbeat comparisons happen on SERVER
--     time, never the device clock.
--   * Two defense layers:
--       1) `list_playable_sources` RPC — the OFFICIAL source route:
--          raises a recognizable 'VIP_REQUIRED' authorization error
--          for non-VIP users on VIP titles;
--       2) hardened `video_sources` RLS select policy — even the raw
--          table read is gated, so a VIP title's sources can NEVER be
--          enumerated by a non-VIP row-level query.
--   * Free (is_vip = false) content keeps its default rules: everyone
--     (anon + authenticated) can browse it exactly as in 002.
--   * All checks use auth.uid() / now() — no client-supplied identity,
--     no client-supplied clock (anti time-tamper).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. RPC: list_playable_sources(p_content_id, p_episode_id)
--    The protected replacement for raw video_sources reads. Returns the
--    same provider-neutral rows (never raw URLs) or FAILS with
--    'VIP_REQUIRED' when the title is VIP-locked and the caller has no
--    active VIP window.
-- ---------------------------------------------------------------------
create or replace function public.list_playable_sources(
  p_content_id uuid,
  p_episode_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user       uuid    := auth.uid();
  v_content    record;
  v_vip_active boolean;
begin
  if p_content_id is null then
    raise exception 'CONTENT_UNAVAILABLE: content_id is required';
  end if;

  select id, is_vip, status
    into v_content
  from public.content
  where id = p_content_id;

  -- Browseability stays as in 002: published (or admin).
  if v_content.id is null
     or (v_content.status <> 'published' and not public.is_admin()) then
    raise exception 'CONTENT_UNAVAILABLE: the requested title is not available';
  end if;

  -- THE server-side access gate (before any source row is returned).
  if v_content.is_vip and not public.is_admin() then
    select
      (premium_until is not null and premium_until > now())
      into v_vip_active
    from public.profiles
    where id = v_user;

    if not coalesce(v_vip_active, false) then
      raise exception
        'VIP_REQUIRED: this title needs ACTIVE VIP access — unlock it in the VIP tab';
    end if;
  end if;

  -- ACTIVE sources only, sorted by the admin's display order; the
  -- episode scope matches exactly (movie = episode_id IS NULL).
  return coalesce((
    select jsonb_agg(
             jsonb_build_object(
               'id',                vs.id,
               'content_id',        vs.content_id,
               'episode_id',        vs.episode_id,
               'provider',          vs.provider,
               'provider_reference',vs.provider_reference,
               'quality',           vs.quality,
               'language',          vs.language,
               'status',            vs.status,
               'sort_order',        vs.sort_order
             )
             order by vs.sort_order, vs.created_at
           )
    from public.video_sources vs
    where vs.content_id = p_content_id
      and vs.status = 'active'
      and (p_episode_id is null and vs.episode_id is null
           or p_episode_id is not null and vs.episode_id = p_episode_id)
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.list_playable_sources(uuid, uuid)
  from anon, public;
grant execute on function public.list_playable_sources(uuid, uuid)
  to authenticated;

-- ---------------------------------------------------------------------
-- 2. Harden video_sources RLS (defense in depth)
--    Same published/active rules as 002, PLUS: sources under a VIP
--    title are visible ONLY to users with a live premium window
--    (checked server-side against their OWN profiles row — RLS of
--    profiles applies naturally, so anon and free users see nothing).
-- ---------------------------------------------------------------------
drop policy if exists "video_sources_read_active" on public.video_sources;

create policy "video_sources_read_active"
  on public.video_sources
  for select
  to anon, authenticated
  using (
    status = 'active'
    and exists (
      select 1 from public.content c
      where c.id = video_sources.content_id
        and (c.status = 'published' or public.is_admin())
    )
    and (
      episode_id is null
      or exists (
        select 1 from public.episodes e
        where e.id = video_sources.episode_id
          and e.status = 'published'
      )
    )
    and (
      not exists (
        select 1 from public.content c
        where c.id = video_sources.content_id
          and c.is_vip
      )
      or exists (
        select 1 from public.profiles p
        where p.id = auth.uid()
          and p.premium_until is not null
          and p.premium_until > now()
      )
      or public.is_admin()
    )
  );

-- ---------------------------------------------------------------------
-- 3. RLS smoke checks (after applying):
--    -- as a FREE user, on a VIP title:
--    select list_playable_sources('<vip-content-id>'::uuid);
--    -- -> exception: VIP_REQUIRED ...    (authorization error)
--    select * from video_sources where content_id = '<vip-content-id>';
--    -- -> 0 rows                        (RLS silently filters)
--    select redeem then claim daily rewards until premium_until > now(),
--    select list_playable_sources('<vip-content-id>'::uuid);
--    -- -> jsonb array of ACTIVE sources  (seamless unlock)
--    -- free content unchanged: anon/authenticated direct reads OK.
-- ---------------------------------------------------------------------
