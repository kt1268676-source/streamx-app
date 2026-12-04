-- =====================================================================
-- StreamX — Supabase schema draft 002: content catalog
-- Anime + Movies, categories, seasons, episodes, provider-neutral
-- video sources. Apply AFTER 001_profiles.sql.
--
-- SECURITY MODEL:
--   * RLS forced ON everywhere. Readers (anon + authenticated) only see
--     PUBLISHED content; admins (server-managed role claim) see all.
--   * Only admins can insert/update/delete content. Normal users can
--     never write to the catalog (master rule 27).
--   * video_sources NEVER stores raw stream URLs: provider + reference
--     only. The player layer resolves references to playable streams in
--     a later phase (hosting infra), keeping tables provider-neutral.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Admin check (server-managed role claim; a profiles-based lookup can
--    replace this during the admin phase if preferred).
-- ---------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
stable
set search_path = public, auth
as $$
  select coalesce(
    (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin',
    false
  );
$$;

-- EXECUTE is PUBLIC by default for this INVOKER-rights function: every
-- role may ask its own admin truth during RLS policy evaluation (011/011b).

-- ---------------------------------------------------------------------
-- 1. categories (genres/categories)
-- ---------------------------------------------------------------------
create table if not exists public.categories (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  slug       text not null unique,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists categories_sort_idx
  on public.categories (sort_order);

-- ---------------------------------------------------------------------
-- 2. content (anime + movies)
-- ---------------------------------------------------------------------
create table if not exists public.content (
  id           uuid primary key default gen_random_uuid(),
  title        text not null,
  content_type text not null check (content_type in ('anime', 'movie')),
  description  text,
  poster_url   text,
  banner_url   text,
  release_year integer check (release_year between 1900 and 2100),
  rating       numeric(3, 1) check (rating between 0 and 10),
  status       text not null default 'unpublished'
               check (status in ('published', 'unpublished')),
  is_vip       boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create index if not exists content_type_status_idx
  on public.content (content_type, status, created_at desc);
create index if not exists content_release_year_idx
  on public.content (release_year);

-- content <-> categories
create table if not exists public.content_categories (
  content_id  uuid not null references public.content (id) on delete cascade,
  category_id uuid not null references public.categories (id) on delete cascade,
  primary key (content_id, category_id)
);

create index if not exists content_categories_category_idx
  on public.content_categories (category_id);

-- ---------------------------------------------------------------------
-- 3. seasons (anime & tv only; movies skip this level entirely)
-- ---------------------------------------------------------------------
create table if not exists public.seasons (
  id            uuid primary key default gen_random_uuid(),
  content_id    uuid not null references public.content (id) on delete cascade,
  season_number integer not null check (season_number >= 1),
  title         text,
  poster_url    text,
  created_at    timestamptz not null default now(),
  unique (content_id, season_number)
);

create index if not exists seasons_content_idx
  on public.seasons (content_id, season_number);

-- ---------------------------------------------------------------------
-- 4. episodes (attached to seasons)
-- ---------------------------------------------------------------------
create table if not exists public.episodes (
  id              uuid primary key default gen_random_uuid(),
  content_id      uuid not null references public.content (id) on delete cascade,
  season_id       uuid not null references public.seasons (id) on delete cascade,
  episode_number  integer not null check (episode_number >= 1),
  title           text not null,
  thumbnail_url   text,
  duration_seconds integer check (duration_seconds > 0),
  status          text not null default 'unpublished'
                  check (status in ('published', 'unpublished')),
  created_at      timestamptz not null default now(),
  unique (season_id, episode_number)
);

create index if not exists episodes_content_idx
  on public.episodes (content_id, episode_number);
create index if not exists episodes_season_idx
  on public.episodes (season_id, episode_number);

-- ---------------------------------------------------------------------
-- 5. video_sources (PROVIDER-NEUTRAL — never raw URLs)
--    provider        e.g. 'hls_r2', 'mux', 'telegram_mtproto' (future)
--    provider_reference  opaque id/path key owned by that provider
--    quality / language / status per project requirements
-- ---------------------------------------------------------------------
create table if not exists public.video_sources (
  id                 uuid primary key default gen_random_uuid(),
  content_id         uuid not null references public.content (id) on delete cascade,
  episode_id         uuid references public.episodes (id) on delete cascade,
  provider           text not null,
  provider_reference text not null,
  quality            text not null check (quality in ('360p', '480p', '720p', '1080p', '2160p')),
  language           text not null check (language in ('hindi', 'english', 'japanese', 'tamil', 'telugu')),
  status             text not null default 'inactive'
                     check (status in ('active', 'inactive')),
  sort_order         integer not null default 0,
  created_at         timestamptz not null default now()
);

create index if not exists video_sources_content_idx
  on public.video_sources (content_id);
create index if not exists video_sources_episode_idx
  on public.video_sources (episode_id);
create index if not exists video_sources_status_idx
  on public.video_sources (status, sort_order);

-- Integrity: an episode-attached source must belong to the same content.
create or replace function public.validate_video_source_parent()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.episode_id is not null and (
    not exists (
      select 1 from public.episodes
      where id = new.episode_id and content_id = new.content_id
    )
  ) then
    raise exception 'video_source episode_id does not belong to content_id';
  end if;
  return new;
end;
$$;

drop trigger if exists video_sources_parent_check on public.video_sources;
create trigger video_sources_parent_check
  before insert or update on public.video_sources
  for each row execute function public.validate_video_source_parent();

-- ---------------------------------------------------------------------
-- 6. Row Level Security
-- ---------------------------------------------------------------------
alter table public.categories enable row level security;
alter table public.categories force row level security;
alter table public.content enable row level security;
alter table public.content force row level security;
alter table public.content_categories enable row level security;
alter table public.content_categories force row level security;
alter table public.seasons enable row level security;
alter table public.seasons force row level security;
alter table public.episodes enable row level security;
alter table public.episodes force row level security;
alter table public.video_sources enable row level security;
alter table public.video_sources force row level security;

-- ---- Read: everyone can browse PUBLISHED content ----
create policy "categories_read_all"
  on public.categories for select
  to anon, authenticated
  using (true);

create policy "content_read_published"
  on public.content for select
  to anon, authenticated
  using (status = 'published' or public.is_admin());

create policy "content_categories_read_published"
  on public.content_categories for select
  to anon, authenticated
  using (
    exists (
      select 1 from public.content c
      where c.id = content_categories.content_id
        and (c.status = 'published' or public.is_admin())
    )
  );

create policy "seasons_read_published"
  on public.seasons for select
  to anon, authenticated
  using (
    exists (
      select 1 from public.content c
      where c.id = seasons.content_id
        and (c.status = 'published' or public.is_admin())
    )
  );

create policy "episodes_read_published"
  on public.episodes for select
  to anon, authenticated
  using (
    status = 'published'
    and exists (
      select 1 from public.content c
      where c.id = episodes.content_id
        and (c.status = 'published' or public.is_admin())
    )
  );

-- Sources must be active AND under published parents to be readable.
create policy "video_sources_read_active"
  on public.video_sources for select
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
  );

-- ---- Write: admins only (rule 27) ----
create policy "categories_admin_write"
  on public.categories for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "content_admin_write"
  on public.content for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "content_categories_admin_write"
  on public.content_categories for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "seasons_admin_write"
  on public.seasons for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "episodes_admin_write"
  on public.episodes for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "video_sources_admin_write"
  on public.video_sources for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- ---------------------------------------------------------------------
-- 7. Bookkeeping + smoke checks
-- ---------------------------------------------------------------------
create or replace function public.touch_content_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists content_touch_updated_at on public.content;
create trigger content_touch_updated_at
  before update on public.content
  for each row execute function public.touch_content_updated_at();

-- Smoke checks (as admin after setting app_metadata.role = 'admin'):
--   insert into public.categories (name, slug) values ('Action', 'action');
--   insert into public.content (title, content_type, status)
--     values ('Cyber Blade: Omega', 'anime', 'published');
-- Smoke checks (as normal user):
--   select * from public.content;                       -- only published
--   insert into public.content (...) values (...);      -- denied (RLS)
--   update public.video_sources set status = 'active';  -- denied (RLS)
