import 'package:supabase_flutter/supabase_flutter.dart';

import 'imdb_rating_service.dart';

/// Supabase-backed cache for public IMDb aggregate ratings.
///
/// Every operation is best-effort: RLS/network problems are swallowed by
/// [ImdbRatingService], and this repository simply returns `null` when no
/// usable row is available.
class ImdbRatingRepository implements ImdbRatingCache {
  ImdbRatingRepository({required this._client});

  static const String table = 'imdb_ratings';
  static const Duration cacheLifetime = Duration(days: 7);

  static const String _columns =
      'tconst, average_rating, num_votes, matched_title, matched_year, expires_at';

  final SupabaseClient _client;

  @override
  Future<ImdbRating?> read({
    String? imdbId,
    String? title,
    int? year,
  }) async {
    if (imdbId != null && imdbId.isNotEmpty) {
      final Map<String, dynamic>? row = await _client
          .from(table)
          .select(_columns)
          .eq('tconst', imdbId)
          .limit(1)
          .maybeSingle();
      return _fromRow(row);
    }

    final String name = ImdbRatingService.normalizeTitle(title ?? '');
    if (name.isEmpty) return null;

    final List<Map<String, dynamic>> rows = await _client
        .from(table)
        .select(_columns)
        .ilike('matched_title', '%$name%')
        .limit(10);

    Map<String, dynamic>? best;
    int bestScore = -1;
    for (final Map<String, dynamic> row in rows) {
      final String rowTitle = ImdbRatingService.normalizeTitle(
        (row['matched_title'] as String?) ?? '',
      );
      final int? rowYear = (row['matched_year'] as num?)?.toInt();
      int score = 0;
      if (rowTitle == name) score += 10;
      if (year != null && rowYear == year) score += 5;
      if (score > bestScore) {
        bestScore = score;
        best = row;
      }
    }
    return _fromRow(best);
  }

  ImdbRating? _fromRow(Map<String, dynamic>? row) {
    if (row == null) return null;

    final Object? expires = row['expires_at'];
    if (expires is String) {
      final DateTime? expiry = DateTime.tryParse(expires);
      if (expiry != null && expiry.isBefore(DateTime.now().toUtc())) {
        return null;
      }
    }

    final Object? rawScore = row['average_rating'];
    final Object? rawVotes = row['num_votes'];
    final Object? rawId = row['tconst'];
    if (rawId is! String || rawId.isEmpty) return null;
    if (rawScore is! num || rawVotes is! num) return null;

    return ImdbRating(
      imdbId: rawId,
      score: rawScore.toDouble(),
      votes: rawVotes.toInt(),
    );
  }

  @override
  Future<void> write(
    ImdbRating rating, {
    String? title,
    int? year,
  }) async {
    final Map<String, dynamic> row = <String, dynamic>{
      'p_tconst': rating.imdbId,
      'p_average_rating': rating.score,
      'p_num_votes': rating.votes,
      'p_source': 'jina_imdb_html',
      'p_fetched_at': DateTime.now().toUtc().toIso8601String(),
      'p_expires_at': DateTime.now()
          .toUtc()
          .add(cacheLifetime)
          .toIso8601String(),
    };
    // Only overwrite match metadata when we actually have it — an id-only
    // lookup must not erase a title match written by an earlier request.
    if (title != null && title.trim().isNotEmpty) {
      row['p_matched_title'] = title.trim();
    }
    if (year != null) row['p_matched_year'] = year;

    // SECURITY: direct table writes are revoked for anon/authenticated.
    // The definer RPC validates IMDb id, score, source and expiry before
    // touching the shared cache.
    await _client.rpc('save_imdb_rating', params: row);
  }
}
