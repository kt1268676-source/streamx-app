import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/rating/imdb_rating_repository.dart';
import '../../services/rating/imdb_rating_service.dart';
import 'backend_providers.dart';

/// Supabase cache for IMDb ratings. `null` when the backend is not linked —
/// the service then works from its in-memory cache / live fetch only.
final Provider<ImdbRatingRepository?> imdbRatingRepositoryProvider =
    Provider<ImdbRatingRepository?>((ref) {
  if (!ref.watch(backendReadyProvider)) return null;
  try {
    return ImdbRatingRepository(client: ref.watch(supabaseClientProvider));
  } on Object catch (error, stackTrace) {
    debugPrint('[StreamX] IMDb cache disabled: $error\n$stackTrace');
    return null;
  }
});

/// Live ratings client pointed at the public `imdb-ratings` Edge Function.
final Provider<ImdbRatingService> imdbRatingServiceProvider =
    Provider<ImdbRatingService>((ref) {
  final String base = ref.watch(appEnvProvider).supabaseUrl.replaceFirst(
        RegExp(r'/+$'),
        '',
      );
  final String url = base.isEmpty
      ? ''
      : '$base/functions/v1/imdb-ratings';
  return ImdbRatingService(
    functionUrl: url,
    cache: ref.watch(imdbRatingRepositoryProvider),
    cacheOnly: true,
  );
});

/// Identity of one rating lookup. `contentId` keeps per-card provider
/// instances distinct even when two shelves show the same title.
@immutable
class ImdbRatingKey {
  const ImdbRatingKey({
    required this.contentId,
    required this.title,
    this.year,
    this.imdbId,
  });

  final String contentId;
  final String title;
  final int? year;
  final String? imdbId;

  @override
  bool operator ==(Object other) =>
      other is ImdbRatingKey &&
      other.contentId == contentId &&
      other.title == title &&
      other.year == year &&
      other.imdbId == imdbId;

  @override
  int get hashCode => Object.hash(contentId, title, year, imdbId);
}

/// IMDb rating for one title, or `null` when it cannot be resolved.
///
/// Order: in-memory TTL → Supabase `imdb_ratings` cache → Edge Function.
/// Failures degrade to `null` so a missing rating never breaks a shelf.
final imdbRatingProvider =
    FutureProvider.autoDispose.family<ImdbRating?, ImdbRatingKey>(
  (ref, key) async {
    // No Supabase URL in tests / unlinked builds: stay completely offline.
    if (!ref.watch(backendReadyProvider)) return null;
    final ImdbRatingService service = ref.watch(imdbRatingServiceProvider);
    if (!service.isConfigured) return null;
    if (key.title.trim().isEmpty &&
        (key.imdbId == null || key.imdbId!.isEmpty)) {
      return null;
    }

    try {
      return await service.fetch(
        imdbId: key.imdbId,
        title: key.title,
        year: key.year,
      );
    } on Object catch (error) {
      debugPrint('[StreamX] IMDb rating unavailable for ${key.title}: $error');
      return null;
    }
  },
);
