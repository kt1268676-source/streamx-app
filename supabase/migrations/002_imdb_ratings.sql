-- StreamX IMDb ratings cache + optional per-content IMDb ID.
-- The edge function (supabase/functions/imdb-ratings) is public; this table
-- holds only public IMDb aggregate values, so anon clients may read and
-- refresh the cache. RLS is enabled — never leave a public table unprotected.

create table if not exists public.imdb_ratings (
  tconst text primary key,
  average_rating numeric(3,1) not null,
  num_votes integer not null,
  source text not null default 'jina_imdb_html',
  matched_title text,
  matched_year integer,
  fetched_at timestamptz not null default now(),
  expires_at timestamptz
);

create index if not exists imdb_ratings_title_year_idx
  on public.imdb_ratings (matched_title, matched_year);

alter table public.content add column if not exists imdb_id text;

create index if not exists content_imdb_id_idx
  on public.content (imdb_id);

alter table public.imdb_ratings enable row level security;

drop policy if exists "imdb_ratings public read" on public.imdb_ratings;
create policy "imdb_ratings public read"
  on public.imdb_ratings for select
  using (true);

drop policy if exists "imdb_ratings public cache refresh" on public.imdb_ratings;
create policy "imdb_ratings public cache refresh"
  on public.imdb_ratings for all
  to anon, authenticated
  using (true)
  with check (true);
