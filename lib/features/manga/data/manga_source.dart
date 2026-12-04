import '../application/mangadex_client.dart';

/// Common interface for manga sources (MangaDex, Webtoons, Qtoon).
/// Adapters normalize external catalogs into the existing [MangaEntry]
/// and [MangaChapter] types so the reader UI requires no changes.
abstract class MangaSource {
  /// Source identifier for routing and display.
  String get sourceId;
  
  /// Display name shown in UI tabs.
  String get displayName;

  /// Fetch popular/trending titles (catalog browsing).
  Future<List<MangaEntry>> popular({
    required bool safeSearch,
    int limit = 18,
  });

  /// Search by title.
  Future<List<MangaEntry>> search(
    String query, {
    required bool safeSearch,
    int limit = 24,
  });

  /// Fetch chapter list for a given manga ID.
  Future<List<MangaChapter>> chapters(String mangaId);

  /// Fetch page image URLs for a given chapter ID.
  Future<List<String>> pages(String chapterId);

  /// Fetch single entry metadata by ID (optional, for reader header).
  Future<MangaEntry?> byId(String mangaId);
}
