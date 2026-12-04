# External Content UI Wiring — Design

**Date:** 2026-11-22
**Status:** Approved by user ("A chalao"); approach A + defaults from the brainstorming exchange.
**Depends on:** Step 1 content/stream layer (2026-11-21 plan, complete).

## Intent

Step 1 delivered a verified external content + playback layer (4movie catalog,
HLS castle API, typed failures) but no UI used it. This change wires that layer
into the existing Home, Explore, Details and Player screens so users can browse
and play 4movie titles without any Supabase catalog rows, while DB-backed
content keeps working exactly as today.

## Goals

- Home shows real 4movie shelves (Trending, Hollywood, Bollywood, Tollywood, Anime).
- Explore search returns DB + 4movie results in one grid, external cards badged.
- Tapping an external card opens the existing details screen; Watch Now opens the
  existing player and plays the 4movie HLS stream in-app.
- Typed, human fallbacks for dead links (row retry, player "Source Offline").
- External browsing/playback works even when Supabase is unconfigured.
- Existing providers (`anime_hls`, `animesalt`, `animeworldindia`, `vidsrc`) and
  their env keys stay untouched.

## Non-goals

- External season/episode picker (4movie exposes no episode list) — series/anime
  play S1E1 directly.
- Importing external items into Supabase.
- Admin/editor changes.
- MovieBoxOnline / 7movies UI rails (upstream unreachable today; adapters stay
  registered for when the sites return).

## Anti-goals

- Changing DB-backed content behaviour or ids.
- Provider-specific code in the player.
- Writing external ids into Supabase tables (watch history, mini-player resume).

## Constraints

- Existing Riverpod + GoRouter + provider-neutral `VideoSource` architecture.
- No new packages. TDD per task. `flutter analyze` must stay clean.

## Approaches considered

- **A. Transparent external ids (chosen).** External ids flow through the existing
  `contentDetailProvider` / `videoSourcesProvider` seams; screens are reused.
  Smallest change, player untouched, no duplicate UI.
- **B. Dedicated external routes/screens.** Cleaner isolation but duplicates
  details/player UI and doubles maintenance.
- **C. Explore-only search.** Smallest but leaves the Home shelf requirement unmet.

## Design

### 1. Identity

`ExternalContent.toContentItem()` uses
`'<sourceId>:<providerReference>'` as the card id, e.g.
`4movie:movie:1368337`, `4movie:tv:37854`.

`ExternalContentRef.tryParse(id)` splits on the first `:` and requires the rest to
start with `movie:` or `tv:`; otherwise returns `null` (a DB UUID or junk id).
Colons are legal in URI path segments; route builders URL-encode ids so HTML
source URLs stay safe.

### 2. Data seams

- `contentDetailProvider(id)`: external ref → registry adapter `fetchDetail(...)`
  → `toContentItem()`; otherwise the existing repository call.
- `videoSourcesProvider((id, episode))`: external ref → one synthetic active
  `VideoSource(provider: sourceId, providerReference: providerReference,
  quality: 'Auto', language: 'auto')`; otherwise the repository call.
  `auto` makes the 4movie adapter return the first castle stream (original audio).
- `externalShelfProvider(ContentShelf)`: 4movie adapter `fetchCatalog` →
  `ContentItem`s.
- `externalSearchProvider(query)`: registry `searchAll` → `ContentItem`s.
- Pure `mergeCatalogResults(db, external)` dedupes by lowercased
  `title|releaseYear`, DB first.

### 3. Screens

- **Home:** external rails replace the three "Coming Soon" placeholders in All
  (Hollywood, Bollywood, South Indian/Tollywood); add "Trending on 4Movie" after
  Top 10 and an Anime rail; append rails in the Anime/Movies/Series filters.
  Empty/failed rails hide or show the existing retry card.
- **Explore:** when a query is submitted, merge DB + external results; when the
  backend is off, external results still render. Empty query keeps the existing
  DB browse, except when the backend is off — then show external trending.
- **Details:** backend gate becomes `backendReady || isExternal`; external
  series/anime render the movie-style Watch Now card (no season list).
- **Player:** backend gate becomes `backendReady || isExternal`; progress
  recording and the next-episode strip are skipped for external ids; everything
  else (resolution, engine, error panels, mini-player) is unchanged.
- **MediaCard:** external ids show a small source badge ("4MOVIE") top-left.

### 4. Failure handling

`ContentSourceException` subtypes already normalise every adapter failure.
Rows use `ContentRow`'s retry card; details/player use the existing
`ErrorView` / "Source Offline" panel. No new error UI.

## Left to the builder

- Exact rail titles/order, badge copy, and merge tie-breaks (taken as above).
- Test fixtures for the new providers (fake adapter, no network).
