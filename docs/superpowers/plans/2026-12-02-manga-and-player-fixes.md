# Manga & Player Fixes

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan.

**Goal:** Fix Re:Zero episode durations, remove blue play/pause button, add popular manga (Demon Slayer, JJK, Naruto, One Piece) to catalog, fix Qtoon source, add zoom controls to manga reader.

**Architecture:**
1. Player: Remove `_MorphPlayButton` circle, keep only lock control
2. Episodes: Use `duration_seconds` from DB, not placeholder
3. Manga: Fix `content_filters.dart` relevance filter, update adapter defaults
4. Reader: Add pinch-to-zoom via `InteractiveViewer`

**Tech Stack:** Flutter, Supabase

**Spec:** This plan

## Global Constraints

- No new packages
- Keep existing architecture
- `flutter analyze` clean
- `flutter test` pass
- POCO M6 Pro 5G device

## Review Focus

1. **Re:Zero DC merge duration mismatch** — Season 1 episodes should show actual merged manifest duration (1h 15m / 50 min), not arbitrary number
2. **Blue circle removal** — Play/pause should still work, just via Chewie default controls, not StreamX overlay
3. **Manga popular titles missing** — Demon Slayer, JJK, Naruto, One Piece must appear in "Popular" or "Trending" rails
4. **Qtoon low count** — At least 20+ manga must show from Qtoon source
5. **Manga reader no zoom** — User must be able to pinch-zoom to read small text

---

### Task 1: Remove blue play/pause circle

**Files:**
- Modify: `lib/features/player/presentation/player_motion.dart:212-240`

**Interfaces:**
- Consumes: `_MorphPlayButton` currently at L223-227, 48x48 gradient circle
- Produces: Controls stack with only lock pill visible

- [ ] **Step 1: Remove `_MorphPlayButton` from controls**

In `_buildControls()` at L212, remove `Positioned` block at L216-228 that contains `_MorphPlayButton`. Keep only the lock pill at L229-237.

- [ ] **Step 2: Verify build**

```bash
flutter analyze lib/features/player/presentation/player_motion.dart
```
Expected: No new errors

---

### Task 2: Fix episode duration display

**Files:**
- Read: `lib/features/details/application/content_providers.dart`
- Read: `lib/shared_widgets/episode_list_item.dart`

**Interfaces:**
- Consumes: `Episode.duration_seconds` from DB
- Produces: Duration label shows actual seconds, not "—"

- [ ] **Step 1: Verify DB durations are loaded**

Re:Zero S1E13 shows `[2189, 1420, 1622, 1740]` — average ~1793s = ~30 min. User says actual DC duration is longer. DC merge uses 2N-1 and 2N episodes. Check `lib/services/video/stream_resolve_provider.dart` or similar for DC merge logic.

- [ ] **Step 2: If DC merge needed, verify manifest parsing**

Check if DC paths call `manifestDuration()` correctly. Fix if duration calculation uses only one part, not merged result.

- [ ] **Step 3: Verify episode_list_item shows non-null duration**

Read L49-59 in `episode_list_item.dart`: `durationSeconds` is used. If null, shows "—". Ensure DB rows have valid `duration_seconds`.

---

### Task 3: Fix manga popular titles

**Files:**
- Read: `lib/services/content/content_filters.dart:114-139` (`isRelevantToQuery`)
- Read: `lib/features/manga/application/manga_providers.dart:89-108` (`mangaRowProvider`)

**Interfaces:**
- Consumes: `isRelevantToQuery` filters results
- Produces: Popular manga appears in catalog

- [ ] **Step 1: Check `isRelevantToQuery` over-filtering**

Current: filters out titles that don't contain query term exactly. For catalog browse (not search), this should return `true` always.

- [ ] **Step 2: Fix relevance filter for browse vs search**

In `content_filters.dart`, make `isRelevantToQuery(query, title)` return `true` when `query.isEmpty` (catalog browse). For search, keep exact substring match.

- [ ] **Step 3: Verify manga_row_provider uses correct provider**

`mangaRowProvider(kind)` at L89-108 uses `mangaCatalogProvider` for non-MangaDex. Ensure this returns real data when active source is Asura/Webtoons/Qtoon.

---

### Task 4: Fix Qtoon source

**Files:**
- Read: `lib/features/manga/data/qtoon_adapter.dart:131-146`

**Interfaces:**
- Consumes: Qtoon catalog endpoint
- Produces: 20+ manga visible

- [ ] **Step 1: Check search URL returns 404**

Current: `https://qtoon.org/search?q=...&lang=en` returns 404 → falls back to full catalog at L140-146.

- [ ] **Step 2: Remove search fallback if catalog small**

If Qtoon catalog itself has few items, either fix search URL or document as "source has limited content".

- [ ] **Step 3: Verify catalog parsing**

Check if regex at L117-120 matches Qtoon HTML structure. Test live HTML to confirm match count.

---

### Task 5: Add manga reader zoom

**Files:**
- Read: `lib/features/manga/presentation/manga_reader_screen.dart`

**Interfaces:**
- Consumes: Page images in `_loadChapter`
- Produces: Pinch-to-zoom works on images

- [ ] **Step 1: Wrap page view in InteractiveViewer**

In `_loadChapter()` or where pages render, wrap image grid with `InteractiveViewer(maxScale: 4.0)`.

- [ ] **Step 2: Test zoom**

Build and test: pinch should zoom images 1x→4x.

- [ ] **Step 3: Run flutter analyze**

Expected: No errors

---

## Plan Summary

| Task | Files | Change |
|------|-------|--------|
| 1 | `player_motion.dart` | Remove blue play/pause circle |
| 2 | `content_providers.dart`, `episode_list_item.dart` | Ensure `duration_seconds` non-null |
| 3 | `content_filters.dart`, `manga_providers.dart` | Fix relevance filter for browse |
| 4 | `qtoon_adapter.dart` | Fix or document Qtoon limited catalog |
| 5 | `manga_reader_screen.dart` | Add `InteractiveViewer` for zoom |

**Recommended approach:** Native (execute-plans). Tasks are independent, few, and well-scoped. Subagent would add overhead.

**Plan complete. Does it capture what you want? Which execution approach?**
