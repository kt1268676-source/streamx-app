import 'package:supabase_flutter/supabase_flutter.dart';

/// Server-persisted reading progress (one row per user per manga).
/// "Continue Reading" reads this back; RLS scopes everything to the
/// signed-in user.
class ReadingProgressRepository {
  const ReadingProgressRepository(this._client);

  final SupabaseClient _client;

  Future<void> delete(String mangaId) async {
    final String? userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('reading_progress')
        .delete()
        .eq('user_id', userId)
        .eq('manga_id', mangaId);
  }

  Future<void> clear() async {
    final String? userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.from('reading_progress').delete().eq('user_id', userId);
  }

  Future<void> save({
    required String mangaId,
    required String mangaTitle,
    required String chapterId,
    required String chapterLabel,
    required int page,
    required int totalPages,
    String? mangaCover,
  }) async {
    final String? userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    // The unique index is (user_id, manga_id), not the row id: without an
    // explicit onConflict Postgres upserts against the PK and every repeat
    // save fails with 23505.
    await _client.from('reading_progress').upsert(
      <String, dynamic>{
        'user_id': userId,
        'manga_id': mangaId,
        'manga_title': mangaTitle,
        'manga_cover': mangaCover,
        'chapter_id': chapterId,
        'chapter_label': chapterLabel,
        'page': page,
        'total_pages': totalPages,
        'updated_at': DateTime.now().toIso8601String(),
      },
      onConflict: 'user_id,manga_id',
    );
  }

  Future<List<Map<String, dynamic>>> recent({int limit = 12}) async {
    final String? userId = _client.auth.currentUser?.id;
    if (userId == null) return const <Map<String, dynamic>>[];
    final List<dynamic> rows = await _client
        .from('reading_progress')
        .select()
        .eq('user_id', userId)
        .order('updated_at', ascending: false)
        .limit(limit);
    return rows
        .map<Map<String, dynamic>>(
          (row) => Map<String, dynamic>.from(row as Map<dynamic, dynamic>),
        )
        .toList(growable: false);
  }

  Future<Map<String, dynamic>?> forManga(String mangaId) async {
    final String? userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final List<dynamic> rows = await _client
        .from('reading_progress')
        .select()
        .eq('user_id', userId)
        .eq('manga_id', mangaId)
        .limit(1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first as Map<dynamic, dynamic>);
  }
}
