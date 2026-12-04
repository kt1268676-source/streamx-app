-- =====================================================================
-- StreamX — Supabase schema draft 008: admin system & content management
-- Phase 13. Run in the Supabase SQL editor AFTER 001–007.
--
-- SECURITY MODEL:
--   * The admin identity stays SERVER-MANAGED (002): app_metadata.role =
--     'admin' via the JWT claim, checked by public.is_admin(). The client
--     can never grant itself the role — nothing here trusts a boolean
--     from Flutter; every write is RLS-gated server-side.
--   * The admin PANEL is a convenience UI on top of the exact same RLS
--     rules that have protected the catalog since 002. The dashboard
--     asks the server "am I admin?" (current_is_admin) — it is a UX
--     signal only; a non-admin who somehow reached the editor would
--     still fail every write at the database level.
--   * Admin stats are exposed through one security-definer RPC that
--     re-raises ADMIN_REQUIRED server-side for non-admin callers.
--   * Read policies for episodes and video_sources gain an explicit
--     admin branch so admins can manage drafts/unpublished/inactive
--     rows that end users must never see (002/007 were reader-shaped).
--   * The admin-only write policies from 002 are re-created here
--     (idempotent drop+create) to keep the enforcement contract
--     explicit in the admin phase.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. RPC: current_is_admin() — the UI gate signal for the panel
--    Server-authenticated answer to "may this caller manage content?".
--    Cheap, cacheable, and TRUSTWORTHY (evaluated from the JWT claim;
--    never from a client-sent role).
-- ---------------------------------------------------------------------
create or replace function public.current_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select public.is_admin();
$$;

revoke execute on function public.current_is_admin()
  from anon, public;
grant execute on function public.current_is_admin()
  to authenticated;

-- ---------------------------------------------------------------------
-- 2. RPC: admin_content_stats() — dashboard counters
--    Counts over the whole catalog (including drafts). Non-admins are
--    refused AT THE RPC LEVEL with a recognizable ADMIN_REQUIRED error —
--    the numbers never leave the database for them.
-- ---------------------------------------------------------------------
create or replace function public.admin_content_stats()
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if not public.is_admin() then
    raise exception
      'ADMIN_REQUIRED: admin role required for catalog statistics';
  end if;

  return jsonb_build_object(
    'titles',        (select count(*) from public.content),
    'movies',        (select count(*) from public.content
                       where content_type = 'movie'),
    'anime',         (select count(*) from public.content
                       where content_type = 'anime'),
    'published',     (select count(*) from public.content
                       where status = 'published'),
    'unpublished',   (select count(*) from public.content
                       where status = 'unpublished'),
    'vip_titles',    (select count(*) from public.content where is_vip),
    'seasons',       (select count(*) from public.seasons),
    'episodes',      (select count(*) from public.episodes),
    'sources',       (select count(*) from public.video_sources),
    'categories',    (select count(*) from public.categories)
  );
end;
$$;

revoke all on function public.admin_content_stats()
  from anon, public;
grant execute on function public.admin_content_stats()
  to authenticated;

-- ---------------------------------------------------------------------
-- 3. Admin-shaped READ policies (drafts must be manageable)
--    002/007 select policies are reader-shaped (published/active only).
--    Admins need the SAME tables including unpublished/inactive rows.
--    Recreate with an admin short-circuit; end-user rules unchanged.
-- ---------------------------------------------------------------------

-- 3a. episodes: admins see every episode (draft episodes included).
drop policy if exists "episodes_read_published" on public.episodes;
create policy "episodes_read_published"
  on public.episodes
  for select
  to anon, authenticated
  using (
    public.is_admin()
    or (
      status = 'published'
      and exists (
        select 1 from public.content c
        where c.id = episodes.content_id
          and (c.status = 'published' or public.is_admin())
      )
    )
  );

-- 3b. video_sources: admins manage inactive sources and sources under
--     unpublished content/episodes. The NON-admin branch is byte-for-byte
--     equivalent to the hardened 007 policy (active + published parents +
--     VIP premium-window gate), so Phase 12 visibility is untouched.
drop policy if exists "video_sources_read_active" on public.video_sources;
create policy "video_sources_read_active"
  on public.video_sources
  for select
  to anon, authenticated
  using (
    public.is_admin()
    or (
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
    )
  );

-- ---------------------------------------------------------------------
-- 4. Re-affirm STRICT admin-only writes (rule 27, now explicit for the
--    admin phase). These already exist from 002; the drop+create keeps
--    this file idempotent and the contract auditable in one place.
-- ---------------------------------------------------------------------
drop policy if exists "content_admin_write" on public.content;
create policy "content_admin_write"
  on public.content
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "seasons_admin_write" on public.seasons;
create policy "seasons_admin_write"
  on public.seasons
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "episodes_admin_write" on public.episodes;
create policy "episodes_admin_write"
  on public.episodes
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "video_sources_admin_write" on public.video_sources;
create policy "video_sources_admin_write"
  on public.video_sources
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "categories_admin_write" on public.categories;
create policy "categories_admin_write"
  on public.categories
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "content_categories_admin_write"
  on public.content_categories;
create policy "content_categories_admin_write"
  on public.content_categories
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- ---------------------------------------------------------------------
-- 5. Smoke checks (run each after applying):
--    * as ADMIN (app_metadata.role = 'admin'):
--        select public.current_is_admin();        -- true
--        select public.admin_content_stats();     -- jsonb counters
--        insert into public.content (title, content_type, status)
--          values ('Draft Title', 'anime', 'unpublished');   -- OK (RLS)
--        update public.episodes set status = 'unpublished' where true;
--          -- OK; draft rows readable through the admin branch above
--    * as a NORMAL authenticated user:
--        select public.current_is_admin();        -- false
--        select public.admin_content_stats();
--          -- exception: ADMIN_REQUIRED ...      (RPC-level refusal)
--        insert into public.content (title, content_type)
--          values ('Sneaky', 'movie');           -- denied (RLS)
--        select * from public.episodes
--          where status = 'unpublished';         -- 0 rows (RLS filters)
--    * anon: both RPCs revoked — permission denied on execute.
-- ---------------------------------------------------------------------
