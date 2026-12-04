# External Content UI Wiring Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Wire the Step 1 external content/stream layer into Home, Explore, Details and Player without touching DB-backed content.

**Architecture:** External cards carry a self-describing id `'<sourceId>:<providerReference>'` (e.g. `4movie:movie:1368337`). The existing `contentDetailProvider` / `videoSourcesProvider` seams detect that id and serve adapter data or a synthetic provider-neutral `VideoSource`; the existing screens and player then work unchanged. Home/Explore get adapter-backed rails and merged search.

**Tech Stack:** Dart 3.13 / Flutter 3.47, flutter_riverpod 3.x, GoRouter, flutter_test. No new packages.

**Spec:** `docs/superpowers/specs/2026-11-22-external-content-ui-wiring-design.md`

## Global Constraints

- Existing providers `anime_hls`, `animesalt`, `animeworldindia` (and the parked `vidsrc`) stay registered; their env keys stay in `AppEnv` / `.env.example`.
- No raw stream URLs in UI or DB; playback only through `VideoSource` → `VideoResolutionService`.
- External ids must never be written to Supabase (watch history, mini-player persistence).
- No new dependencies. `flutter test` and `flutter analyze` must pass at the end (analyze may keep only the pre-existing `manga_hub_screen.dart` info).
- Project is not a git repo: no commit steps.

## Review Focus

- External id containing colons/URLs survives routing and parsing (`4movie:movie:1`, `movieboxonline:movie:https://host/movie/1`).
- DB UUID ids never take the external branch (no behaviour change, no accidental adapter call).
- External playback still works with Supabase unconfigured (details + player gates).
- Dead/expired 4movie stream shows the existing "Source Offline" panel, never a hang.
- Watch-history writes are skipped for external ids (no Supabase errors in logs).

---

### Task 1: External id + ref parsing

**Files:**
- Modify: `lib/models/external_content.dart`
- Test: `test/external_content_test.dart`, `test/external_content_ref_test.dart` (create)

**Interfaces:**
- Produces: `ExternalContent.toContentItem()` id = `'$sourceId:$providerReference'`.
- Produces: `final class ExternalContentRef { const ExternalContentRef({required this.sourceId, required this.providerReference}); final String sourceId; final String providerReference; bool get isMovie; String get externalId; ContentType get contentType; static ExternalContentRef? tryParse(String id); }`

- [ ] **Step 1: Write the failing ref test**

```dart
test('parses a movie ref', () {
  final ExternalContentRef ref =
      ExternalContentRef.tryParse('4movie:movie:1368337')!;
  expect(ref.sourceId, '4movie');
  expect(ref.providerReference, 'movie:1368337');
  expect(ref.externalId, '1368337');
  expect(ref.isMovie, isTrue);
  expect(ref.contentType, ContentType.movie);
});

test('parses a tv ref', () {
  final ExternalContentRef ref =
      ExternalContentRef.tryParse('4movie:tv:37854')!;
  expect(ref.externalId, '37854');
  expect(ref.isMovie, isFalse);
  expect(ref.contentType, ContentType.webSeries);
});

test('keeps colon-bearing HTML ids intact', () {
  final ExternalContentRef ref = ExternalContentRef.tryParse(
    'movieboxonline:movie:https://movieboxonline.net/movie/1',
  )!;
  expect(ref.externalId, 'https://movieboxonline.net/movie/1');
});

test('returns null for DB ids and junk', () {
  expect(ExternalContentRef.tryParse('5f0c1a52-0000-4000-8000-000000000000'),
      isNull);
  expect(ExternalContentRef.tryParse('4movie'), isNull);
  expect(ExternalContentRef.tryParse('4movie:1368337'), isNull);
  expect(ExternalContentRef.tryParse(':movie:1'), isNull);
});
```

Update `test/external_content_test.dart`: `expect(mapped.id, '4movie:movie:1')`, plus a series case expecting `'4movie:tv:1'`.

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/external_content_ref_test.dart`
Expected: compile error — `ExternalContentRef` not defined.

- [ ] **Step 3: Implement**

In `lib/models/external_content.dart`:
- `toContentItem()` id becomes `'$sourceId:$providerReference'`.
- Add `ExternalContentRef`; split at the first `:`; require the remainder to start with `movie:` or `tv:`; `externalId` = remainder after that second `:`; `contentType` = movie → `ContentType.movie`, else `ContentType.webSeries`.

- [ ] **Step 4: Run to verify pass**

Run: `flutter test test/external_content_test.dart test/external_content_ref_test.dart`
Expected: all pass.

---

### Task 2: Detail + video source providers

**Files:**
- Modify: `lib/features/details/application/content_providers.dart`
- Test: `test/external_playback_providers_test.dart` (create)

**Interfaces:**
- Consumes: `ExternalContentRef.tryParse`, `contentSourceRegistryProvider`.
- Produces: `contentDetailProvider` external branch → `ContentItem`; unknown source → `null`.
- Produces: `videoSourcesProvider` external branch → one active `VideoSource(provider: sourceId, providerReference: providerReference, quality: 'Auto', language: 'auto')`; unknown source → `SourceUnavailableException`.

- [ ] **Step 1: Write the failing tests**

```dart
// Fake adapter: fetchDetail returns a fixed ExternalContent.
final container = ProviderContainer(overrides: [
  contentSourceRegistryProvider.overrideWithValue(
    ContentSourceRegistry(adapters: [fakeAdapter]),
  ),
]);
addTearDown(container.dispose);

test('external detail resolves through the adapter', () async {
  final ContentItem? item =
      await container.read(contentDetailProvider('4movie:movie:1368337').future);
  expect(item!.title, 'The Odyssey');
  expect(item.id, '4movie:movie:1368337');
});

test('external sources are provider-neutral and active', () async {
  final List<VideoSource> sources = await container
      .read(videoSourcesProvider(('4movie:movie:1368337', null)).future);
  expect(sources.single.provider, '4movie');
  expect(sources.single.providerReference, 'movie:1368337');
  expect(sources.single.status, VideoSourceStatus.active);
  expect(sources.single.quality, 'Auto');
  expect(sources.single.language, 'auto');
});

test('tv refs keep the tv provider reference', () async { ... 'tv:37854' ... });

test('unknown source fails typed for playback', () {
  expect(
    container.read(videoSourcesProvider(('nope:movie:1', null)).future),
    throwsA(isA<SourceUnavailableException>()),
  );
});

test('unknown source detail is null', () async {
  expect(
    await container.read(contentDetailProvider('nope:movie:1').future),
    isNull,
  );
});
```

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/external_playback_providers_test.dart`
Expected: FAIL — external ids hit Supabase / return null.

- [ ] **Step 3: Implement**

In `contentDetailProvider` and `videoSourcesProvider`, parse the id first; external refs never touch `contentRepositoryProvider`. `videoSourcesProvider` id = `'ext:${ref.sourceId}:${ref.providerReference}'`, `contentId` = the incoming id, `episodeId` = incoming episode id.

- [ ] **Step 4: Run to verify pass**

Run: `flutter test test/external_playback_providers_test.dart test/premium_access_test.dart test/language_tag_tap_test.dart`
Expected: all pass.

---

### Task 3: Screen guards + card badge

**Files:**
- Modify: `lib/features/details/presentation/details_screen.dart`
- Modify: `lib/features/player/presentation/player_screen.dart`
- Modify: `lib/features/player/presentation/next_episode_strip.dart`
- Modify: `lib/shared_widgets/media_card.dart`
- Test: `test/media_card_external_badge_test.dart` (create)

**Interfaces:**
- Consumes: `ExternalContentRef.tryParse`.
- Produces: details/player gates `backendReady || isExternal`; external series/anime use the movie Watch Now card; progress/next-episode skipped for external; MediaCard shows `'4MOVIE'` badge for external ids.

- [ ] **Step 1: Write the failing badge test**

```dart
testWidgets('external cards show the source badge', (tester) async {
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(
      body: MediaCard(
        content: ContentItem(
          id: '4movie:movie:1',
          title: 'The Odyssey',
          type: ContentType.movie,
        ),
      ),
    ),
  ));
  expect(find.text('4MOVIE'), findsOneWidget);
});

testWidgets('DB cards do not show a source badge', (tester) async {
  // id: 'uuid' → expect(find.text('4MOVIE'), findsNothing)
});
```

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/media_card_external_badge_test.dart`
Expected: FAIL — badge not found.

- [ ] **Step 3: Implement**

- MediaCard: if `ExternalContentRef.tryParse(content.id) != null`, render a top-left `StreamXBadge(text: sourceId.toUpperCase(), filled: true)` (VIP badge stays top-right).
- DetailsScreen: `final bool isExternal = ExternalContentRef.tryParse(contentId) != null;` use `!backendReady && !isExternal`; `_BodySection` treats external as movie-style.
- PlayerScreen: `final bool isExternal = ...; final bool canPlay = backendReady || isExternal;` use for `ref.listen` and the body gate; early-return in `_recordTick` / `_flushProgressOnExit` / `_nextEpisodeId` when external.
- NextEpisodeStrip: return `SizedBox.shrink()` for external ids before watching `allEpisodesProvider`.

- [ ] **Step 4: Run to verify pass**

Run: `flutter test test/media_card_external_badge_test.dart test/streamx_app_test.dart`
Expected: pass.

---

### Task 4: Home external rails

**Files:**
- Create: `lib/features/home/application/external_home_providers.dart`
- Modify: `lib/features/home/presentation/home_screen.dart`
- Test: `test/external_home_providers_test.dart` (create)

**Interfaces:**
- Produces: `final externalShelfProvider = FutureProvider.family<List<ContentItem>, ContentShelf>` using the 4movie adapter from the registry (first adapter when `'4movie'` is absent).

- [ ] **Step 1: Write the failing test**

```dart
test('maps adapter catalog items to ContentItems', () async {
  // registry override with a fake adapter returning one item for hollywood
  final items = await container.read(externalShelfProvider(ContentShelf.hollywood).future);
  expect(items.single.id, '4movie:movie:1');
  expect(items.single.title, 'The Odyssey');
});
```

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/external_home_providers_test.dart`
Expected: compile error — provider missing.

- [ ] **Step 3: Implement**

Create the provider; add `_ExternalRow` to `home_screen.dart`:
- All: replace the Hollywood / Bollywood / South Indian `isComingSoon` placeholders with `hollywood`, `bollywood`, `tollywood` rails; add `trending` after Top 10 and `anime` before Donghua.
- Anime: append `anime`; Movies: append hollywood/bollywood/tollywood; Series: append `series`.
- Rail copy: "Trending on 4Movie" / "Hollywood Hits" / "Bollywood Blockbusters" / "South Indian Cinema" / "Anime Spotlight" / "Web Series on 4Movie"; subtitles end with `4MOVIE`.

- [ ] **Step 4: Run to verify pass**

Run: `flutter test test/external_home_providers_test.dart test/streamx_app_test.dart`
Expected: pass.

---

### Task 5: Explore external search merge

**Files:**
- Create: `lib/features/search/application/external_search_providers.dart`
- Modify: `lib/features/search/presentation/search_screen.dart`
- Test: `test/external_search_merge_test.dart` (create)

**Interfaces:**
- Produces: `List<ContentItem> mergeCatalogResults(List<ContentItem> db, List<ContentItem> external)` — DB first, dedupe key `'${title.toLowerCase()}|${releaseYear ?? ''}'`.
- Produces: `final externalSearchProvider = FutureProvider.family<List<ContentItem>, String>`; blank query → `const []` without network.

- [ ] **Step 1: Write the failing tests**

```dart
test('merges with DB priority and dedupes by title+year', () {
  final merged = mergeCatalogResults(
    [ContentItem(id: 'db-1', title: 'The Odyssey', type: ContentType.movie, releaseYear: 2026)],
    [
      ContentItem(id: '4movie:movie:1368337', title: 'the odyssey', type: ContentType.movie, releaseYear: 2026),
      ContentItem(id: '4movie:movie:2', title: 'Other', type: ContentType.movie),
    ],
  );
  expect(merged.map((i) => i.id), ['db-1', '4movie:movie:2']);
});

test('blank query does not call the adapter', () async {
  final items = await container.read(externalSearchProvider('   ').future);
  expect(items, isEmpty);
  expect(fake.searchCalls, 0);
});
```

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/external_search_merge_test.dart`
Expected: compile error — missing functions.

- [ ] **Step 3: Implement**

Create the merge helper + provider (`registry.searchAll(query)` → `toContentItem`). In `SearchScreen`:
- Query non-empty: watch DB results (when `backendReady`) and `externalSearchProvider(query)`; render `mergeCatalogResults`; loading while either is unresolved; error only when merged is empty and external failed; retry invalidates both.
- Query empty + `!backendReady`: render `externalSearchProvider`? No — browse mode uses `externalShelfProvider(ContentShelf.trending)` and title "Trending on 4Movie".
- Keep the existing category chips and DB browse unchanged when the backend is ready.

- [ ] **Step 4: Run to verify pass**

Run: `flutter test test/external_search_merge_test.dart test/streamx_app_test.dart`
Expected: pass.

---

### Task 6: Full verification + docs

- [x] **Step 1: Full suite**

  Run: `flutter test`
  Expected: all pass (202 existing + new).
  Actual: **221/221 pass** (202 Step-1 baseline + 19 new external-wiring tests).

- [x] **Step 2: Analyzer**

  Run: `flutter analyze`
  Expected: only the pre-existing `manga_hub_screen.dart` `use_build_context_synchronously` info.
  Actual: unchanged — only that single pre-existing info remains. ✅

- [x] **Step 3: Record completion**

  Add a `Status: COMPLETE` line + delivered-files list to this plan.

---

**Status: COMPLETE — 2026-11-22**

**Delivered files (Step 2 — external content UI wiring):**

- `lib/models/external_content.dart` — `toContentItem()` id is now `'<sourceId>:<providerReference>'`; `ExternalContentRef.tryParse` parser added.
- `lib/features/details/application/content_providers.dart` — `contentDetailProvider` + `videoSourcesProvider` external branches.
- `lib/features/home/application/external_home_providers.dart` — `externalShelfProvider` (new; now fans out + merges across all registered adapters).
- `lib/features/search/application/external_search_providers.dart` — `mergeCatalogResults` + `externalSearchProvider` (new).
- `lib/features/home/presentation/home_screen.dart` — external shelves (Trending/Hollywood/Bollywood/South-Indian/Anime/Web-Series) + backend-off external browse.
- `lib/features/search/presentation/search_screen.dart` — DB + external search merge; backend-off external search/trending.
- `lib/features/details/presentation/details_screen.dart` — external details gate + movie-style Watch Now for external series/anime.
- `lib/features/player/presentation/player_screen.dart` — external playback gate, no progress writes, no resume for external.
- `lib/features/player/presentation/next_episode_strip.dart` — skipped for external ids.
- `lib/shared_widgets/media_card.dart` — `4MOVIE` source badge.

**Verification:** `flutter test` → **223/223 pass**. `flutter analyze` → clean except the single pre-existing `manga_hub_screen.dart` info.

---

### Task 7: HTML playback providers (movieboxonline, 7movies) — follow-up wave

**Goal:** Make the two HTML-hosted sources playable in-app, like 4movie.

- [x] **Step 1: Failing test** — `test/html_video_provider_test.dart` (HLS candidate resolution + typed no-stream failure).
- [x] **Step 2: GREEN** — implemented `lib/services/video/html_video_provider.dart` (`HtmlVideoProvider` → watch page GET → `HtmlListingParser.extractStreams` → first (HLS) candidate → `ResolvedVideoSource`).
- [x] **Step 3: Register** — `lib/core/providers/video_providers.dart` registers `'movieboxonline'` + `'7movies'` in the `VideoResolutionService` adapter map (from `AppEnv` base URLs).

### Task 8: Browse aggregation across adapters

- [x] **Step 1: Failing test** — `test/external_home_providers_test.dart` (multi-adapter merge).
- [x] **Step 2: GREEN** — `externalShelfProvider` now fans out across all registered adapters and merges (typed failures skipped).

**Final status: ✅ COMPLETE (external content wave 2 — 2026-11-22).**
