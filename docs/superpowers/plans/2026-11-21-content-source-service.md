# External Content Source Service Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a provider-neutral external content layer that fetches movie/anime listings, search, category shelves, and playable HLS/embed links from 4movie.in, MovieBoxOnline and 7movies, with typed timeout/retry failure handling and zero UI changes.

**Architecture:** A new `lib/services/content/` package holds a sealed `ContentSourceException` hierarchy, a `ContentSourceAdapter` contract, a shared timeout/retry HTTP client, and one adapter per site. External items are a separate `ExternalContent` model (the DB-backed `ContentItem` stays provider-neutral). 4movie stream resolution is a real `VideoProvider` (`id: '4movie'`) registered in the existing `VideoResolutionService`, so the player layer needs no changes. The two unreachable sites ship best-effort HTML adapters with env-configurable base URLs and typed graceful failure.

**Tech Stack:** Dart 3.13 / Flutter 3.47, `http` ^1.2.2 (already a dependency), `flutter_riverpod` 3.x, `flutter_test`. No new packages.

**Spec:** the user's Step 1 request captured in "Objective & requirements" below.

**Status:** ✅ COMPLETE (2026-11-22) — all 8 tasks implemented test-first. `flutter test` 202/202 green; `flutter analyze` clean except one pre-existing `use_build_context_synchronously` info in `lib/features/manga/presentation/manga_hub_screen.dart` (untouched by this work).

**Delivered:** `lib/models/external_content.dart`; `lib/services/content/` (`content_source.dart`, `content_http_client.dart`, `four_movie_content_adapter.dart`, `html_listing_parser.dart`, `html_content_adapter.dart`, `moviebox_online_content_adapter.dart`, `seven_movies_content_adapter.dart`, `content_source_registry.dart`); `lib/services/video/four_movie_video_provider.dart`; `lib/core/providers/content_providers.dart` + 4movie registration in `video_providers.dart`; five new `AppEnv` fields and `.env.example` keys.


## Objective & requirements (spec)

1. Fetch movie + anime listings: titles, high-resolution posters, categories (Hollywood, Bollywood, Tollywood, Anime), direct video/embed URLs.
2. Clean pagination, search and category filtering.
3. Extract working embed or HLS (`.m3u8`) links dynamically and play them in-app (built-in player / WebView iframe) — no external browser redirects.
4. Broken streams / dead links degrade with clear fallback messages.
5. Clean modular code; timeout/retry network exception handling; no UI jank.
6. Do **not** modify existing UI screens in this step.
7. Match the existing architecture (Riverpod, GoRouter, Supabase, sealed-exception adapter pattern in `lib/services/video/`).

## Global Constraints

- **No UI changes.** Only models, services, config, providers and tests are touched.
- Follow the existing patterns: sealed exception hierarchies, injectable fetcher seams, one Riverpod `Provider` per adapter, and the `VideoResolutionService` registry as the only stream entry point.
- `ContentItem` never carries stream URLs. `ExternalContent` is a separate, source-tagged model; convert only when a UI/import step asks for it.
- Every upstream base URL and the 4movie castle key come from `AppEnv` with built-in safe defaults; a missing `.env` key never breaks runtime.
- 4movie.in was verified live on 2026-11-21 (discover movie/tv, search/multi, detail, `/api/castle`). `movieboxonline.net` and `7movies.ac` return `ERR_CONNECTION_TIMED_OUT` from both webfetch and the user's Chrome — their adapters are best-effort, env-configurable, and must fail with typed exceptions rather than crash.
- **Not a git repo.** There are no commit steps; each task ends with its test file green via `flutter test <path>`.
- Do not log or store signed stream URLs beyond the returned `ResolvedVideoSource`; they expire.

## Review Focus

The failure modes most likely to bite a user of this layer, each pinned to a test:

1. **Expired signed links** — `/api/castle` `rawUrl` carries `Expires=<unix seconds>`; the resolved source must surface `expiresAt` so the service refuses stale links. (Task 5)
2. **Unreachable HTML sites** — network failure must become `ContentSourceUnavailableException`, never an uncaught error. (Task 6)
3. **Pagination past the last page** — `hasMore` false with empty items, no crash. (Task 4)
4. **Blank/whitespace search** — return an empty page without any network call. (Task 4)
5. **Non-JSON upstream bodies** — JSON decode failure becomes `ContentSourceParseException`. (Task 3)

---

## File Structure

**Create**

| Path | Responsibility |
|---|---|
| `lib/models/external_content.dart` | `ExternalContent` + `ExternalContentPage` source-tagged models |
| `lib/services/content/content_source.dart` | sealed exceptions, `ContentShelf`, `ContentSort`, `ContentSourceAdapter` contract |
| `lib/services/content/content_http_client.dart` | shared timeout/retry GET + status→exception mapping + JSON decode |
| `lib/services/content/four_movie_content_adapter.dart` | 4movie TMDB-proxy catalog / search / detail |
| `lib/services/content/html_listing_parser.dart` | best-effort HTML card + stream extraction for the two unreachable sites |
| `lib/services/content/moviebox_online_content_adapter.dart` | MovieBoxOnline adapter |
| `lib/services/content/seven_movies_content_adapter.dart` | 7movies adapter |
| `lib/services/content/content_source_registry.dart` | adapter lookup + failure-tolerant aggregate search |
| `lib/services/video/four_movie_video_provider.dart` | `/api/castle` → `ResolvedVideoSource` (`VideoProvider`) |
| `lib/core/providers/content_providers.dart` | Riverpod wiring for the new layer |
| `test/external_content_test.dart` | model tests |
| `test/content_source_test.dart` | contract / sealed hierarchy tests |
| `test/content_http_client_test.dart` | HTTP mapping / retry / parse tests |
| `test/four_movie_content_adapter_test.dart` | catalog / search / detail tests (live fixtures) |
| `test/four_movie_video_provider_test.dart` | castle resolution / expiry / fallback tests |
| `test/html_listing_parser_test.dart` | HTML card + stream extraction tests |
| `test/moviebox_online_content_adapter_test.dart` | adapter + graceful failure tests |
| `test/seven_movies_content_adapter_test.dart` | adapter + graceful failure tests |
| `test/content_source_registry_test.dart` | lookup + aggregate search tests |
| `test/content_providers_test.dart` | registry/VideoResolutionService wiring tests |

**Modify**

| Path | Change |
|---|---|
| `lib/core/config/app_env.dart` | add `tmdbImageBaseUrl`, `fourMovieBaseUrl`, `fourMovieStreamKey`, `movieBoxOnlineBaseUrl`, `sevenMoviesBaseUrl` + defaults + `load()` parsing |
| `.env.example` | document the five new public keys |
| `lib/core/providers/video_providers.dart` | add `fourMovieVideoAdapterProvider`, register `'4movie'` |
| `test/app_env_test.dart` (create if absent) | assert new defaults |

---

## Task 1: External content model

**Files:**
- Create: `lib/models/external_content.dart`
- Test: `test/external_content_test.dart`

**Interfaces:**
- Consumes: `ContentItem`, `ContentType`, `Category` from `lib/models/`.
- Produces:
  ```dart
  final class ExternalContent {
    const ExternalContent({
      required String sourceId,
      required String externalId,
      required String title,
      required ContentType type,
      String? posterUrl,
      String? backdropUrl,
      String? overview,
      int? releaseYear,
      double? rating,
      List<String> genres = const <String>[],
      String? language,
    });
    String get providerReference; // 'movie:<id>' or 'tv:<id>'
    ContentItem toContentItem();
  }

  final class ExternalContentPage {
    const ExternalContentPage({
      required List<ExternalContent> items,
      required int page,
      required int totalPages,
    });
    bool get hasMore; // page < totalPages
    static const ExternalContentPage empty;
  }
  ```

- [x] **Step 1: Write the failing tests**

`test/external_content_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';

void main() {
  group('ExternalContent', () {
    test('providerReference is movie:<id> for films and tv:<id> for series', () {
      const ExternalContent film = ExternalContent(
        sourceId: '4movie', externalId: '1368337', title: 'The Odyssey',
        type: ContentType.movie,
      );
      const ExternalContent show = ExternalContent(
        sourceId: '4movie', externalId: '37854', title: 'One Piece',
        type: ContentType.anime,
      );
      expect(film.providerReference, 'movie:1368337');
      expect(show.providerReference, 'tv:37854');
    });

    test('toContentItem maps fields and slugs genre categories', () {
      const ExternalContent item = ExternalContent(
        sourceId: '4movie', externalId: '1', title: 'X',
        type: ContentType.movie, posterUrl: 'https://img/x.jpg',
        backdropUrl: 'https://img/b.jpg', overview: 'Plot', releaseYear: 2026,
        rating: 7.5, genres: <String>['Science Fiction', 'Action'],
      );
      final ContentItem mapped = item.toContentItem();
      expect(mapped.id, '4movie:1');
      expect(mapped.title, 'X');
      expect(mapped.posterUrl, 'https://img/x.jpg');
      expect(mapped.releaseYear, 2026);
      expect(mapped.rating, 7.5);
      expect(mapped.categories.map((c) => c.slug), ['science-fiction', 'action']);
    });

    test('hasMore compares page against totalPages', () {
      const ExternalContentPage first = ExternalContentPage(
        items: <ExternalContent>[], page: 1, totalPages: 3,
      );
      const ExternalContentPage last = ExternalContentPage(
        items: <ExternalContent>[], page: 3, totalPages: 3,
      );
      expect(first.hasMore, isTrue);
      expect(last.hasMore, isFalse);
      expect(ExternalContentPage.empty.hasMore, isFalse);
    });
  });
}
```

- [x] **Step 2: Run test to verify it fails**

Run: `flutter test test/external_content_test.dart`
Expected: FAIL — `external_content.dart` does not exist.

- [x] **Step 3: Implement `lib/models/external_content.dart`**

Use `ContentType.webSeries` → `tv` in `providerReference` (same mapping as `ContentItem.typeValue`). `toContentItem()` sets `id: '$sourceId:$externalId'` and maps each genre to `Category(id: slug, name: genre, slug: slug)` where `slug` lowercases, replaces non-alphanumerics with `-`, collapses dashes and trims them.

- [x] **Step 4: Run test to verify it passes**

Run: `flutter test test/external_content_test.dart`
Expected: PASS (3 tests).

---

## Task 2: Content source contract + sealed exceptions

**Files:**
- Create: `lib/services/content/content_source.dart`
- Test: `test/content_source_test.dart`

**Interfaces:**
- Consumes: `ExternalContent`, `ExternalContentPage`.
- Produces:
  ```dart
  sealed class ContentSourceException implements Exception {
    const ContentSourceException(this.message);
    final String message;
  }
  final class ContentSourceUnavailableException extends ContentSourceException { const ...(super.message); }
  final class ContentSourceNotFoundException extends ContentSourceException { const ...(super.message); }
  final class ContentSourceParseException extends ContentSourceException { const ...(super.message); }
  final class ContentSourceUnsupportedException extends ContentSourceException { const ...(super.message); }
  final class ContentSourceCrashedException extends ContentSourceException { const ...(super.message); }

  enum ContentShelf {
    trending('trending', 'Trending'),
    hollywood('hollywood', 'Hollywood'),
    bollywood('bollywood', 'Bollywood'),
    tollywood('tollywood', 'Tollywood'),
    anime('anime', 'Anime'),
    series('series', 'Web Series');
    const ContentShelf(this.slug, this.label);
    final String slug;
    final String label;
  }

  enum ContentSort { popularity, newest, rating }

  abstract base class ContentSourceAdapter {
    const ContentSourceAdapter();
    String get id;
    String get displayName;
    bool get supportsSearch;
    Future<ExternalContentPage> fetchCatalog({
      ContentShelf shelf = ContentShelf.trending,
      int page = 1,
      ContentSort sort = ContentSort.popularity,
    });
    Future<ExternalContentPage> search(String query, {int page = 1});
    Future<ExternalContent> fetchDetail(ExternalContent item);
  }
  ```

- [x] **Step 1: Write the failing test**

`test/content_source_test.dart`: assert `toString()` starts with the runtime type, every subtype is a `ContentSourceException`, a compile-time exhaustive switch covers all five subtypes (same pattern as `test/video_providers_test.dart`), and the six shelf slugs/labels match the spec (Hollywood/Bollywood/Tollywood/Anime included).

- [x] **Step 2: Run test to verify it fails**

Run: `flutter test test/content_source_test.dart`
Expected: FAIL — missing library.

- [x] **Step 3: Implement the contract**

No bodies beyond `toString()` (`'$runtimeType: $message'`). Document in the abstract class that implementations must throw only `ContentSourceException` subtypes and that `fetchDetail` receives the listing item because HTML sources address details by href.

- [x] **Step 4: Run test to verify it passes**

Run: `flutter test test/content_source_test.dart`
Expected: PASS.

---

## Task 3: Shared HTTP client (timeout + retry + status mapping)

**Files:**
- Create: `lib/services/content/content_http_client.dart`
- Test: `test/content_http_client_test.dart`

**Interfaces:**
- Consumes: the sealed exceptions from Task 2.
- Produces:
  ```dart
  final class ContentHttpResponse {
    const ContentHttpResponse({required this.statusCode, required this.body});
    final int statusCode;
    final String body;
  }
  typedef ContentHttpFetcher = Future<ContentHttpResponse> Function(
    Uri url, Map<String, String> headers,
  );

  final class ContentHttpClient {
    ContentHttpClient({
      ContentHttpFetcher? fetcher,
      Duration timeout = const Duration(seconds: 12),
      int retries = 2,
      Duration retryDelay = const Duration(milliseconds: 250),
    });
    set fetcher(ContentHttpFetcher value); // test seam, mirrors AnimeResolverVideoProvider
    Future<String> getText(Uri url, {Map<String, String> headers = const {}});
    Future<Object?> getJson(Uri url, {Map<String, String> headers = const {}});
  }
  ```

**Behavior contract:**
- Default headers: `Accept: application/json, text/html;q=0.9, */*;q=0.8` and a desktop `User-Agent` ending in `StreamX/1.0`.
- Retries **only** thrown network/timeout errors, up to `retries` extra attempts, waiting `retryDelay` between attempts. Never retry HTTP status codes.
- Status mapping: `200–299` → body; `404`/`410` → `ContentSourceNotFoundException`; any other status → `ContentSourceUnavailableException('HTTP <code> from <url>')`.
- Thrown `TimeoutException`/`SocketException`/any `Object` after retries → `ContentSourceUnavailableException`.
- `getJson`: `jsonDecode` failure → `ContentSourceParseException`.

- [x] **Step 1: Write the failing tests**

`test/content_http_client_test.dart` — fake fetcher records calls:
```dart
// 200 returns the body
// 404 -> throwsA(isA<ContentSourceNotFoundException>())
// 500 -> throwsA(isA<ContentSourceUnavailableException>())
// network error twice then success -> succeeds, call count == 3
// always-throwing fetcher -> unavailable after 1 + retries calls
// body 'not json' -> getJson throwsA(isA<ContentSourceParseException>())
// default request headers include Accept + User-Agent (captured by the fake)
```
Use `retryDelay: Duration.zero` in tests.

- [x] **Step 2: Run tests to verify they fail**

Run: `flutter test test/content_http_client_test.dart`
Expected: FAIL — missing library.

- [x] **Step 3: Implement `ContentHttpClient`**

Default fetcher uses `http.get(url, headers: headers).timeout(timeout)` and returns `ContentHttpResponse(statusCode: response.statusCode, body: response.body)`. Retry loop wraps only the fetch call; status handling happens once.

- [x] **Step 4: Run tests to verify they pass**

Run: `flutter test test/content_http_client_test.dart`
Expected: PASS.

---

## Task 4: 4movie content adapter (verified live)

**Files:**
- Create: `lib/services/content/four_movie_content_adapter.dart`
- Test: `test/four_movie_content_adapter_test.dart`

**Interfaces:**
- Consumes: `ContentHttpClient`, `ContentSourceAdapter`, `ExternalContent`.
- Produces:
  ```dart
  final class FourMovieContentAdapter extends ContentSourceAdapter {
    FourMovieContentAdapter({
      required String baseUrl,
      required String imageBaseUrl,
      ContentHttpClient? httpClient,
    });
    static const String kDefaultBaseUrl = 'https://4movie.in';
    static const String kDefaultImageBaseUrl = 'https://image.tmdb.org/t/p';
    @override String get id => '4movie';
    @override String get displayName => '4Movie';
    @override bool get supportsSearch => true;
  }
  ```

**Endpoint map (verified 2026-11-21):**
| Shelf | Path | Extra query |
|---|---|---|
| trending | `/api/tmdb/discover/movie` | — |
| hollywood | `/api/tmdb/discover/movie` | `with_original_language=en` |
| bollywood | `/api/tmdb/discover/movie` | `with_original_language=hi` |
| tollywood | `/api/tmdb/discover/movie` | `with_original_language=te` |
| anime | `/api/tmdb/discover/tv` | `with_genres=16`, `with_original_language=ja` |
| series | `/api/tmdb/discover/tv` | — |

- Every catalog request sends `page` and `sort_by`:
  `popularity` → `popularity.desc`; `rating` → `vote_average.desc`;
  `newest` → `primary_release_date.desc` for movie endpoints, `first_air_date.desc` for tv.
- Search: `/api/tmdb/search/multi?query=<encoded>&page=N`; drop entries whose `media_type` is not `movie`/`tv`; blank query returns `ExternalContentPage.empty` **without** a network call.
- Detail: `/api/tmdb/movie/<id>` for `ContentType.movie`, otherwise `/api/tmdb/tv/<id>`.

**Parsing rules:**
- `title` from `title` ?? `name`; year from the first four chars of `release_date` ?? `first_air_date`.
- movie → `ContentType.movie`; tv → `ContentType.anime` when `genre_ids` contains `16`, else `ContentType.webSeries`.
- `poster_path` → `'$imageBaseUrl/w780$path'`, `backdrop_path` → `'$imageBaseUrl/w1280$path'`. Absolute URLs pass through; an existing `/t/p/<size>/` segment is replaced with the requested size.
- Genres: prefer the `genres` array (`{id,name}`) when present (detail endpoint), otherwise map `genre_ids` through the TMDB id→name table (28 Action, 12 Adventure, 16 Animation, 35 Comedy, 80 Crime, 99 Documentary, 18 Drama, 10751 Family, 14 Fantasy, 36 History, 27 Horror, 10402 Music, 9648 Mystery, 10749 Romance, 878 Science Fiction, 10770 TV Movie, 53 Thriller, 10752 War, 37 Western, 10759 Action & Adventure, 10762 Kids, 10763 News, 10764 Reality, 10765 Sci-Fi & Fantasy, 10766 Soap, 10767 Talk, 10768 War & Politics).
- `rating` = `vote_average` when > 0, else null. `language` = `original_language`.
- Page: `page` from JSON (fallback to requested), `totalPages` from `total_pages` (fallback 1).

- [x] **Step 1: Write the failing tests**

`test/four_movie_content_adapter_test.dart` with inline fixtures (two movie results, two tv results, a search result containing a `person`):

```dart
// trending page 2:
//   - request path == /api/tmdb/discover/movie, query page=2, sort_by=popularity.desc
//   - poster becomes .../w780/abc.jpg, type movie, year parsed, rating parsed
//   - hasMore true when total_pages 3
// bollywood: query with_original_language=hi
// anime shelf: path /api/tmdb/discover/tv, with_genres=16, with_original_language=ja,
//   type anime, title from name, year from first_air_date
// rating sort: sort_by=vote_average.desc
// search 'one piece': path /api/tmdb/search/multi, query one+piece, person filtered out,
//   movie -> movie, tv -> anime/webSeries
// blank search: returns empty page and the fake fetcher was never called
// detail movie: GET /api/tmdb/movie/1368337, genres from genres array, overview/rating/year
// 404: throws ContentSourceNotFoundException
// malformed JSON: throws ContentSourceParseException
```

- [x] **Step 2: Run tests to verify they fail**

Run: `flutter test test/four_movie_content_adapter_test.dart`
Expected: FAIL — missing library.

- [x] **Step 3: Implement `FourMovieContentAdapter`**

Build URLs with `Uri.parse(baseUrl).replace(path: ..., queryParameters: ...)` so encoding is handled. Keep parsing helpers private (`_parseItem`, `_image`, `_year`, `_genres`).

- [x] **Step 4: Run tests to verify they pass**

Run: `flutter test test/four_movie_content_adapter_test.dart`
Expected: PASS.

---

## Task 5: 4movie stream provider + registry wiring

**Files:**
- Create: `lib/services/video/four_movie_video_provider.dart`
- Test: `test/four_movie_video_provider_test.dart`
- Modify: `lib/core/providers/video_providers.dart`

**Interfaces:**
- Consumes: `VideoProvider`, `VideoSource`, `ResolvedVideoSource`, `ContentHttpClient`.
- Produces:
  ```dart
  final class FourMovieVideoProvider extends VideoProvider {
    FourMovieVideoProvider({
      required String baseUrl,
      required String streamKey,
      ContentHttpClient? httpClient,
    });
    static const String kDefaultBaseUrl = 'https://4movie.in';
    static const String kDefaultStreamKey = ''; // Configure via ignored .env/CI secret.
    @override String get id => '4movie';
  }
  ```

**Reference grammar:** `movie:<tmdbId>`, `tv:<tmdbId>`, `tv:<tmdbId>:s<season>:e<episode>`; a bare `<tmdbId>` means `movie` season 1 episode 1. Unknown/malformed references → `MalformedSourceException`.

**Resolution:**
- `GET <base>/api/castle?tmdb=<id>&type=<movie|tv>&season=<n>&episode=<n>&key=<key>`.
- Body `{"ok": true, "streams": [...]}`. `ok != true` or empty `streams` → `SourceUnavailableException`.
- Pick the stream whose `languageName` lowercased equals `source.language`, or whose `language` equals the standardized tag of `source.language`; otherwise the first stream.
- Return `ResolvedVideoSource` with:
  - `sourceId: source.id`
  - `playbackUrl: stream['url']`
  - `streamType: StreamType.ofUrl(url)`
  - `quality: stream['quality'] ?? source.quality`
  - `language: (stream['languageName'] ?? source.language).toLowerCase()`
  - `expiresAt` parsed from the `Expires` query parameter of `stream['rawUrl']` (Unix seconds → `DateTime.fromMillisecondsSinceEpoch(seconds * 1000)`), null when absent/unparsable.
- `ContentSourceNotFoundException`/`Unavailable` → `SourceUnavailableException`; `ContentSourceParseException` → `MalformedSourceException`.

**Wiring** in `lib/core/providers/video_providers.dart`:
```dart
final Provider<FourMovieVideoProvider> fourMovieVideoAdapterProvider =
    Provider<FourMovieVideoProvider>((ref) {
  final AppEnv env = ref.watch(appEnvProvider);
  return FourMovieVideoProvider(
    baseUrl: env.fourMovieBaseUrl,
    streamKey: env.fourMovieStreamKey,
  );
});
```
and add `'4movie': ref.watch(fourMovieVideoAdapterProvider)` to `videoResolutionServiceProvider`'s adapter map.

- [x] **Step 1: Write the failing tests**

`test/four_movie_video_provider_test.dart`:
```dart
// fixture: {"ok":true,"streams":[
//   {"id":"1_hi_0","name":"Castle [Hindi] · 720p","language":"hi","languageName":"Hindi",
//    "quality":"720p","url":"https://proxy.test/hls-proxy?url=x&audio=hi",
//    "rawUrl":"https://img1.test/hls_mps/1/720/index.m3u8?Expires=1795290064&KeyName=Signature&Signature=s"},
//   {"id":"1_en_0","language":"en","languageName":"English","quality":"720p",
//    "url":"https://proxy.test/hls-proxy?url=y&audio=en",
//    "rawUrl":"https://img1.test/hls_mps/1/720/index.m3u8?Expires=1795290064"}]}

// movie:1368337 -> castle URL contains tmdb=1368337, type=movie, season=1, episode=1, key=...
// tv:37854:s2:e5 -> type=tv, season=2, episode=5
// source.language 'hindi' -> picks the Hindi stream
// no language match -> first stream
// resolved.streamType == StreamType.hls
// resolved.expiresAt == DateTime.fromMillisecondsSinceEpoch(1795290064 * 1000)
// ok:false -> SourceUnavailableException
// streams:[] -> SourceUnavailableException
// malformed JSON -> MalformedSourceException
// HTTP 404 -> SourceUnavailableException
// blank reference -> MalformedSourceException
```

- [x] **Step 2: Run tests to verify they fail**

Run: `flutter test test/four_movie_video_provider_test.dart`
Expected: FAIL — missing library.

- [x] **Step 3: Implement the provider + wiring**

Parse the reference with a small private helper; keep the JSON handling tolerant (`streams` may be absent). Register the adapter as described above.

- [x] **Step 4: Run tests to verify they pass**

Run: `flutter test test/four_movie_video_provider_test.dart`
Expected: PASS.

---

## Task 6: HTML parser + MovieBoxOnline / 7movies adapters

**Files:**
- Create: `lib/services/content/html_listing_parser.dart`
- Create: `lib/services/content/moviebox_online_content_adapter.dart`
- Create: `lib/services/content/seven_movies_content_adapter.dart`
- Test: `test/html_listing_parser_test.dart`
- Test: `test/moviebox_online_content_adapter_test.dart`
- Test: `test/seven_movies_content_adapter_test.dart`

**Interfaces:**
- Produces:
  ```dart
  final class HtmlStreamCandidate {
    const HtmlStreamCandidate({required this.url, required this.streamType});
    final String url;
    final StreamType streamType;
  }

  final class HtmlListingParser {
    const HtmlListingParser();
    List<ExternalContent> parseCards(
      String html, {required String sourceId, required Uri baseUri});
    List<HtmlStreamCandidate> extractStreams(String html, {required Uri baseUri});
  }

  final class MovieBoxOnlineContentAdapter extends ContentSourceAdapter {
    MovieBoxOnlineContentAdapter({
      required String baseUrl,
      ContentHttpClient? httpClient,
      HtmlListingParser parser = const HtmlListingParser(),
    });
    static const String kDefaultBaseUrl = 'https://movieboxonline.net';
    @override String get id => 'movieboxonline';
    @override bool get supportsSearch => false;
    Future<List<HtmlStreamCandidate>> extractStreams(ExternalContent item);
  }
  // SevenMoviesContentAdapter: identical shape, id '7movies',
  // kDefaultBaseUrl 'https://7movies.ac', displayName '7Movies'.
  ```

**Parser rules:**
- Cards: scan `<a ... href="...">...</a>`; keep hrefs whose path contains `/movie/`, `/film/`, `/watch/`, `/series/`, `/tv/`, `/anime/`, `/show/`. Deduplicate by absolute URL.
- Title: inner `<img alt>` first, else stripped anchor text. Empty titles are skipped.
- Poster: `src` ?? `data-src` ?? first `srcset` URL; resolve relative against the anchor URL; if the URL contains `image.tmdb.org/t/p/`, replace the size segment with `w780`.
- Type: path contains `/anime/` → `ContentType.anime`; `/series/`, `/tv/`, `/show/` → `ContentType.webSeries`; else `ContentType.movie`.
- `externalId`: the absolute detail URL (HTML sources address details by URL).
- Streams: collect `src` from `<iframe>`, `<video>`, `<source>` and every `.m3u8` string; resolve relative URLs against `baseUri`; deduplicate; HLS candidates first, then embeds.

**Adapter rules:**
- `fetchCatalog`: only `ContentShelf.trending`; other shelves → `ContentSourceUnsupportedException`. Request `'$baseUrl/?page=<n>'` (page 1 omits the query), parse cards.
- `search`: always `ContentSourceUnsupportedException('... search path is unverified upstream')`.
- `fetchDetail`: GET `item.externalId` (absolute), parse cards, return the card whose `externalId` matches; otherwise `ContentSourceNotFoundException`.
- `extractStreams`: GET the item page, run the parser; empty result → `ContentSourceUnavailableException('No playable stream found on <url>')`.
- Network/HTTP errors propagate as the typed exceptions from Task 3.

- [x] **Step 1: Write the failing tests**

`test/html_listing_parser_test.dart` fixture:
```html
<a href="/movie/123"><img src="https://image.tmdb.org/t/p/w300/a.jpg" alt="Alpha"></a>
<a href="/anime/77"><img data-src="/img/p.jpg" alt="Anime X"></a>
<a href="/about">About</a>
```
Assert: 2 cards, `w780` poster, `/img/p.jpg` resolved absolute, types movie/anime, `externalId` absolute. Second test: `extractStreams` with `<iframe src="/embed/1">` + `"file":"https://cdn.test/x.m3u8"` → 2 candidates, HLS first, embed absolute.

Adapter tests (both files): fixture HTML with two cards → parsed page; `?page=2` request for page 2; unsupported shelf/search throw `ContentSourceUnsupportedException`; fetcher throwing `TimeoutException` → `ContentSourceUnavailableException`; `extractStreams` on a page with an iframe returns one embed candidate; page with no stream → `ContentSourceUnavailableException`.

- [x] **Step 2: Run tests to verify they fail**

Run: `flutter test test/html_listing_parser_test.dart test/moviebox_online_content_adapter_test.dart test/seven_movies_content_adapter_test.dart`
Expected: FAIL — missing libraries.

- [x] **Step 3: Implement the parser and both adapters**

Share all extraction logic in `HtmlListingParser`; the adapters differ only in id/display name/base URL. Keep regexes `caseSensitive: false, dotAll: true`.

- [x] **Step 4: Run tests to verify they pass**

Run: `flutter test test/html_listing_parser_test.dart test/moviebox_online_content_adapter_test.dart test/seven_movies_content_adapter_test.dart`
Expected: PASS.

---

## Task 7: Content source registry + aggregate search

**Files:**
- Create: `lib/services/content/content_source_registry.dart`
- Test: `test/content_source_registry_test.dart`

**Interfaces:**
- Produces:
  ```dart
  final class ContentSourceRegistry {
    ContentSourceRegistry({required List<ContentSourceAdapter> adapters});
    List<ContentSourceAdapter> get adapters;
    ContentSourceAdapter? adapterFor(String id);
    Future<List<ExternalContent>> searchAll(String query, {int page = 1});
  }
  ```

**Behavior:**
- `searchAll` trims the query; blank → `const []` without any calls.
- Runs every `supportsSearch` adapter concurrently with `Future.wait`; keeps successful results in adapter order; deduplicates by `'$sourceId:$externalId'`.
- If at least one adapter succeeded, failures are swallowed (partial results are better than none). If every attempted adapter failed, rethrow the first exception. No search-capable adapters → `const []`.

- [x] **Step 1: Write the failing tests**

`test/content_source_registry_test.dart` with small fake adapters:
```dart
// adapterFor returns the matching adapter, null for unknown
// searchAll blank query -> [] and no fake was called
// searchAll merges two adapters' results in adapter order and dedupes duplicates
// searchAll tolerates one failing adapter when another succeeds
// searchAll rethrows when every adapter fails
// searchAll skips adapters with supportsSearch == false
```

- [x] **Step 2: Run tests to verify they fail**

Run: `flutter test test/content_source_registry_test.dart`
Expected: FAIL — missing library.

- [x] **Step 3: Implement `ContentSourceRegistry`**

Use `Future.wait(..., eagerError: false)` over wrapped futures that capture either a value or the error, then decide success/failure after all settle.

- [x] **Step 4: Run tests to verify they pass**

Run: `flutter test test/content_source_registry_test.dart`
Expected: PASS.

---

## Task 8: Config, Riverpod wiring, analyze

**Files:**
- Modify: `lib/core/config/app_env.dart`
- Modify: `.env.example`
- Create: `lib/core/providers/content_providers.dart`
- Test: `test/content_providers_test.dart`
- Test: `test/app_env_test.dart` (create if absent)

**Interfaces:**
- Produces (AppEnv):
  ```dart
  static const String defaultTmdbImageBaseUrl = 'https://image.tmdb.org/t/p';
  static const String defaultFourMovieBaseUrl = 'https://4movie.in';
  static const String defaultFourMovieStreamKey = ''; // Configure via ignored .env/CI secret.
  static const String defaultMovieBoxOnlineBaseUrl = 'https://movieboxonline.net';
  static const String defaultSevenMoviesBaseUrl = 'https://7movies.ac';

  final String tmdbImageBaseUrl;      // TMDB_IMAGE_BASE_URL
  final String fourMovieBaseUrl;      // FOUR_MOVIE_BASE_URL
  final String fourMovieStreamKey;    // FOUR_MOVIE_STREAM_KEY
  final String movieBoxOnlineBaseUrl; // MOVIEBOX_ONLINE_BASE_URL
  final String sevenMoviesBaseUrl;    // SEVEN_MOVIES_BASE_URL
  ```
- Produces (Riverpod, `lib/core/providers/content_providers.dart`):
  ```dart
  final Provider<ContentHttpClient> contentHttpClientProvider;
  final Provider<FourMovieContentAdapter> fourMovieContentAdapterProvider;
  final Provider<MovieBoxOnlineContentAdapter> movieBoxOnlineContentAdapterProvider;
  final Provider<SevenMoviesContentAdapter> sevenMoviesContentAdapterProvider;
  final Provider<ContentSourceRegistry> contentSourceRegistryProvider;
  ```

- [x] **Step 1: Write the failing tests**

`test/app_env_test.dart`: a default `AppEnv(supabaseUrl: '', supabaseAnonKey: '')` exposes the five defaults exactly.

`test/content_providers_test.dart`:
```dart
final container = ProviderContainer(overrides: [
  appEnvProvider.overrideWithValue(const AppEnv(supabaseUrl: '', supabaseAnonKey: '')),
]);
// registry exposes ids 4movie, movieboxonline, 7movies
// registry.adapterFor('4movie') is a FourMovieContentAdapter
// videoResolutionServiceProvider.adapterFor('4movie') is a FourMovieVideoProvider
// adapters use the env base URLs (assert via id/displayName; base URL is private)
```

- [x] **Step 2: Run tests to verify they fail**

Run: `flutter test test/app_env_test.dart test/content_providers_test.dart`
Expected: FAIL — missing fields/providers.

- [x] **Step 3: Implement config + providers**

Extend `AppEnv` constructor defaults and `load()` exactly like the existing fields (`_cleanUrl` with built-in fallback; `fourMovieStreamKey` uses a plain trim + default). Add the keys to `.env.example` under a new "External content sources (Step 1)" comment block. Build the providers from `appEnvProvider`.

- [x] **Step 4: Run the full suite and analyze**

Run: `flutter test`
Expected: PASS (all tests).

Run: `flutter analyze`
Expected: `No issues found!`

- [x] **Step 5: Document the upstream status**

Add a short note at the top of each unreachable-site adapter: "movieboxonline.net / 7movies.ac returned ERR_CONNECTION_TIMED_OUT on 2026-11-21; base URL is env-configurable (`MOVIEBOX_ONLINE_BASE_URL` / `SEVEN_MOVIES_BASE_URL`), listing/search/detail shapes are best-effort and fail typed."

---

## Self-Review

- **Spec coverage:** listings + high-res posters (Task 4), categories/shelves (Task 2 + 4), pagination (Task 4), search (Task 4 + 7), stream/HLS extraction (Task 5 + 6), graceful dead-link handling (Tasks 2–6), modular + Riverpod (Tasks 1–8), no UI changes (Global Constraints). 7movies/MovieBoxOnline stream extraction is implemented best-effort with typed failure because both hosts are unreachable from the target network.
- **Step scan:** every step names a file, a signature or a test assertion; no "handle edge cases" placeholders.
- **Type consistency:** `ExternalContentPage` / `ContentSourceAdapter` / `ContentHttpClient` names and signatures are repeated identically in Tasks 1–8.
- **Review focus:** each of the five failure modes has a named test in its owning task.
