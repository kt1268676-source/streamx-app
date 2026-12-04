import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/category.dart';
import '../models/content_item.dart';
import '../models/episode.dart';
import '../models/season.dart';
import '../models/video_source.dart';
import '../services/video/video_provider.dart';

/// Read-side data access for the StreamX catalog (anime + movies).
///
/// All queries run through the anon-key client, so Row Level Security
/// (002_content.sql) is the enforcement layer; the repository adds
/// `status = published` client-side as defense in depth. Writing content
/// is exclusively the admin panel's job (Phase 7) — this repository is
/// read-only by design.
///
/// Video playback targets are fetched here provider-neutrally
/// ([VideoSource]); resolving references into playable URLs happens in
/// the player/hosting layer, never in UI or this repository.
class ContentRepository {
  ContentRepository(this._client);

  final SupabaseClient _client;

  static const String _contentEmbed =
      '*, content_categories(categories(id, name, slug, sort_order))';

  /// Catalog list (home rails / category shelves).
  Future<List<ContentItem>> listContent({
    ContentType? type,
    String? categorySlug,
    bool? isVip,
    String orderBy = 'created_at',
    bool ascending = false,
    int limit = 30,
    int offset = 0,
  }) async {
    var query = _client
        .from('content')
        .select(_contentEmbed)
        .eq('status', ContentStatus.published.name);

    if (type != null) {
      query = query.eq('content_type', ContentItem.typeValue(type));
    }
    if (isVip != null) {
      query = query.eq('is_vip', isVip);
    }
    // Filter on the embedded categories table (any matching category).
    if (categorySlug != null && categorySlug.isNotEmpty) {
      query = query.filter(
        'content_categories.categories.slug',
        'eq',
        categorySlug,
      );
    }

    final List<Map<String, dynamic>> rows = await query
        .order(orderBy, ascending: ascending)
        .range(offset, offset + limit - 1);

    return rows.map(ContentItem.fromMap).toList(growable: false);
  }

  /// One title (details screen) — `null` when missing or not published.
  Future<ContentItem?> getContent(String contentId) async {
    final Map<String, dynamic>? row = await _client
        .from('content')
        .select(_contentEmbed)
        .eq('status', ContentStatus.published.name)
        .eq('id', contentId)
        .maybeSingle();

    return row == null ? null : ContentItem.fromMap(row);
  }

  /// Search hook for the Search screen (ilike, case-insensitive).
  Future<List<ContentItem>> searchContent(String query, {int limit = 20}) {
    final String term = query.trim();
    if (term.isEmpty) return Future.value(const []);

    return _client
        .from('content')
        .select(_contentEmbed)
        .eq('status', ContentStatus.published.name)
        .ilike('title', '%$term%')
        .order('rating', ascending: false)
        .limit(limit)
        .then((rows) => rows.map(ContentItem.fromMap).toList(growable: false));
  }

  /// Season picker data for a title.
  Future<List<Season>> getSeasons(String contentId) async {
    final List<Map<String, dynamic>> rows = await _client
        .from('seasons')
        .select()
        .eq('content_id', contentId)
        .order('season_number', ascending: true);

    return rows.map(Season.fromMap).toList(growable: false);
  }

  /// Episode list for a season (or every season of the title).
  Future<List<Episode>> getEpisodes(
    String contentId, {
    String? seasonId,
  }) async {
    var query = _client
        .from('episodes')
        .select()
        .eq(
          'status',
          ContentStatus.published.name,
        )
        .eq('content_id', contentId);

    if (seasonId != null) {
      query = query.eq('season_id', seasonId);
    }

    final List<Map<String, dynamic>> rows = await query
        .order('episode_number', ascending: true);

    return rows.map(Episode.fromMap).toList(growable: false);
  }

  /// Provider-neutral playback targets for an episode (anime) or the
  /// movie itself when [episodeId] is null. Only ACTIVE sources are
  /// returned and ONLY after the SERVER-side VIP gate (Phase 12) —
  /// `list_playable_sources` raises `VIP_REQUIRED` when the title is
  /// VIP-locked and the caller has no live `premium_until > now()`
  /// window, which surfaces here as [VipRequiredException]. The direct
  /// table read this used to do was retired: the RPC is the single
  /// protected route for source rows.
  Future<List<VideoSource>> getVideoSources({
    required String contentId,
    String? episodeId,
  }) async {
    final Object? payload;
    try {
      payload = await _client.rpc(
        'list_playable_sources',
        params: <String, dynamic>{
          'p_content_id': contentId,
          'p_episode_id': ?episodeId,
        },
      );
    } on PostgrestException catch (error) {
      // Authorization failure raised by the backend RPC (rule: the
      // server decides access — never client-side logic alone).
      if (error.message.contains('VIP_REQUIRED')) {
        throw const VipRequiredException(
          'VIP_REQUIRED: active VIP access is required for this title.',
        );
      }
      rethrow;
    }

    if (payload is! List) {
      throw StateError(
        'Unexpected list_playable_sources payload: '
        '${payload.runtimeType}. Is schema 007_premium_access.sql '
        'applied?',
      );
    }

    return payload
        .whereType<Map<String, dynamic>>()
        .map(VideoSource.fromMap)
        .toList(growable: false);
  }

  /// Categories for the filter chips row.
  Future<List<Category>> getCategories() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('categories')
        .select()
        .order('sort_order', ascending: true);

    return rows.map(Category.fromMap).toList(growable: false);
  }
}
