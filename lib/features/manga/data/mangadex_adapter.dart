import '../application/mangadex_client.dart';
import 'manga_source.dart';

/// MangaDex adapter (wraps existing MangadexClient to conform to MangaSource).
class MangadexAdapter implements MangaSource {
  MangadexAdapter(this._client);

  final MangadexClient _client;

  @override
  String get sourceId => 'mangadex';

  @override
  String get displayName => 'MangaDex';

  @override
  Future<List<MangaEntry>> popular({
    required bool safeSearch,
    int limit = 18,
  }) {
    return _client.popular(safeSearch: safeSearch, limit: limit);
  }

  @override
  Future<List<MangaEntry>> search(
    String query, {
    required bool safeSearch,
    int limit = 24,
  }) {
    return _client.search(query, safeSearch: safeSearch, limit: limit);
  }

  @override
  Future<List<MangaChapter>> chapters(String mangaId) {
    return _client.chapters(mangaId);
  }

  @override
  Future<List<String>> pages(String chapterId) {
    return _client.pages(chapterId);
  }

  @override
  Future<MangaEntry?> byId(String mangaId) {
    return _client.byId(mangaId);
  }
}
