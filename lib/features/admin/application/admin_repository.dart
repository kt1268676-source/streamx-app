import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/admin_stats.dart';
import '../domain/content_draft.dart';
import '../../../models/category.dart';
import '../../../models/content_item.dart';
import '../../../models/episode.dart';
import '../../../models/season.dart';
import '../../../models/video_source.dart';

/// Raised when the SERVER refuses an admin operation — the client-side
/// panel is convenience only, the database is the authority (rule 27).
class AdminRequiredException implements Exception {
  const AdminRequiredException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Quality options mirroring the `quality` CHECK in 002_content.sql.
const List<String> kSourceQualities = <String>[
  '360p',
  '480p',
  '720p',
  '1080p',
  '2160p',
];

/// Language options mirroring the `language` CHECK in 002_content.sql.
const List<String> kSourceLanguages = <String>[
  'hindi',
  'english',
  'japanese',
  'tamil',
  'telugu',
];

/// Write-side + admin-read data access for the StreamX catalog.
///
/// Every statement runs through the anon-key Supabase client, so ROW
/// LEVEL SECURITY (002_content.sql, hardened by 008) is the actual
/// enforcement layer: a normal user calling any mutate here fails
/// instantly with a PostgrestException, surfaced as
/// [AdminRequiredException]. This repository NEVER hand-runs SQL — it
/// uses the typed query builder and the two admin RPCs
/// (`current_is_admin`, `admin_content_stats` — schema 008).
class AdminRepository {
  AdminRepository(this._client);

  final SupabaseClient _client;

  static const String _contentEmbed =
      '*, content_categories(categories(id, name, slug, sort_order))';

  // -- Admin gate + stats ------------------------------------------------

  /// Server answer for "may this caller use the admin panel?" — a UX
  /// signal only; the server keeps enforcing on every single request.
  Future<bool> isCurrentUserAdmin() async {
    try {
      return await _client.rpc<bool>('current_is_admin');
    } on PostgrestException catch (error) {
      if (error.message.contains('ADMIN_REQUIRED')) {
        throw const AdminRequiredException(
          'ADMIN_REQUIRED: admin role required for the admin panel.',
        );
      }
      rethrow;
    }
  }

  Future<AdminStats> fetchStats() async {
    final Object? payload;
    try {
      payload = await _client.rpc('admin_content_stats');
    } on PostgrestException catch (error) {
      if (error.message.contains('ADMIN_REQUIRED')) {
        throw const AdminRequiredException(
          'ADMIN_REQUIRED: admin role required for catalog statistics.',
        );
      }
      rethrow;
    }
    if (payload is! Map<String, dynamic>) {
      throw StateError(
        'Unexpected admin_content_stats payload: ${payload.runtimeType}. '
        'Is schema 008_admin_system.sql applied?',
      );
    }
    return AdminStats.fromMap(payload);
  }

  // -- Titles ------------------------------------------------------------

  /// Every title, drafts included (admin RLS branch in 002/008).
  Future<List<ContentItem>> listAllTitles() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('content')
        .select(_contentEmbed)
        .order('created_at', ascending: false);
    return rows.map(ContentItem.fromMap).toList(growable: false);
  }

  /// One title regardless of publication state (admin visibility).
  /// `null` only when the id does not exist.
  Future<ContentItem?> getTitle(String contentId) async {
    final Map<String, dynamic>? row = await _client
        .from('content')
        .select(_contentEmbed)
        .eq('id', contentId)
        .maybeSingle();
    return row == null ? null : ContentItem.fromMap(row);
  }

  Future<ContentItem> createTitle(ContentDraft draft) async {
    final Map<String, dynamic> row =
        await _client.from('content').insert(draft.toMap()).select(
              _contentEmbed,
            ).single();
    return ContentItem.fromMap(row);
  }

  Future<void> updateTitle(String contentId, ContentDraft draft) async {
    await _client
        .from('content')
        .update(draft.toMap())
        .eq('id', contentId);
  }

  Future<void> deleteTitle(String contentId) async {
    await _client.from('content').delete().eq('id', contentId);
  }

  // -- Seasons / episodes ------------------------------------------------

  Future<List<Season>> listAllSeasons(String contentId) async {
    final List<Map<String, dynamic>> rows = await _client
        .from('seasons')
        .select()
        .eq('content_id', contentId)
        .order('season_number', ascending: true);
    return rows.map(Season.fromMap).toList(growable: false);
  }

  Future<Season> createSeason({
    required String contentId,
    required int seasonNumber,
    String? title,
    String? posterUrl,
  }) async {
    final Map<String, dynamic> row = await _client.from('seasons').insert(
      <String, dynamic>{
        'content_id': contentId,
        'season_number': seasonNumber,
        'title': title,
        'poster_url': posterUrl,
      },
    ).select().single();
    return Season.fromMap(row);
  }

  Future<void> updateSeason({
    required String seasonId,
    required String title,
    required String? posterUrl,
  }) async {
    await _client.from('seasons').update(<String, dynamic>{
      'title': title,
      'poster_url': posterUrl,
    }).eq('id', seasonId);
  }

  Future<void> deleteSeason(String seasonId) async {
    await _client.from('seasons').delete().eq('id', seasonId);
  }

  Future<List<Episode>> listAllEpisodes(String contentId) async {
    final List<Map<String, dynamic>> rows = await _client
        .from('episodes')
        .select()
        .eq('content_id', contentId)
        .order('season_id', ascending: true)
        .order('episode_number', ascending: true);
    return rows.map(Episode.fromMap).toList(growable: false);
  }

  Future<Episode> createEpisode({
    required String contentId,
    required String seasonId,
    required int episodeNumber,
    required String title,
    String? thumbnailUrl,
    int? durationSeconds,
    int? introEndSeconds,
    bool published = false,
  }) async {
    final Map<String, dynamic> row = await _client.from('episodes').insert(
      <String, dynamic>{
        'content_id': contentId,
        'season_id': seasonId,
        'episode_number': episodeNumber,
        'title': title,
        'thumbnail_url': thumbnailUrl,
        'duration_seconds': durationSeconds,
        'intro_end_seconds': introEndSeconds,
        'status': published
            ? ContentStatus.published.name
            : ContentStatus.unpublished.name,
      },
    ).select().single();
    return Episode.fromMap(row);
  }

  Future<void> updateEpisode({
    required String episodeId,
    required String title,
    required String? thumbnailUrl,
    required int? durationSeconds,
    required int? introEndSeconds,
    required bool published,
  }) async {
    await _client.from('episodes').update(<String, dynamic>{
      'title': title,
      'thumbnail_url': thumbnailUrl,
      'duration_seconds': durationSeconds,
      'intro_end_seconds': introEndSeconds,
      'status': published
          ? ContentStatus.published.name
          : ContentStatus.unpublished.name,
    }).eq('id', episodeId);
  }

  Future<void> deleteEpisode(String episodeId) async {
    await _client.from('episodes').delete().eq('id', episodeId);
  }

  // -- Provider-neutral video sources ------------------------------------

  Future<List<VideoSource>> listAllSources(String contentId) async {
    final List<Map<String, dynamic>> rows = await _client
        .from('video_sources')
        .select()
        .eq('content_id', contentId)
        .order('sort_order', ascending: true);
    return rows.map(VideoSource.fromMap).toList(growable: false);
  }

  /// Attach an ACTIVE/INACTIVE provider reference. Raw URLs never enter
  /// the table — only the provider's opaque [VideoSource].
  Future<void> createVideoSource({
    required String contentId,
    required String provider,
    required String providerReference,
    required String quality,
    required String language,
    required String? episodeId,
    required bool active,
    int sortOrder = 0,
  }) async {
    await _client.from('video_sources').insert(<String, dynamic>{
      'content_id': contentId,
      'episode_id': episodeId,
      'provider': provider,
      'provider_reference': providerReference,
      'quality': quality,
      'language': language,
      'status': active ? VideoSourceStatus.active.name : VideoSourceStatus.inactive.name,
      'sort_order': sortOrder,
    });
  }

  Future<void> updateVideoSource({
    required String sourceId,
    required String provider,
    required String providerReference,
    required String quality,
    required String language,
    required String? episodeId,
    required bool active,
  }) async {
    await _client.from('video_sources').update(<String, dynamic>{
      'provider': provider,
      'provider_reference': providerReference,
      'quality': quality,
      'language': language,
      'episode_id': episodeId,
      'status': active
          ? VideoSourceStatus.active.name
          : VideoSourceStatus.inactive.name,
    }).eq('id', sourceId);
  }

  Future<void> deleteVideoSource(String sourceId) async {
    await _client.from('video_sources').delete().eq('id', sourceId);
  }

  // -- Categories / genre mapping ----------------------------------------

  Future<List<Category>> listCategories() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('categories')
        .select()
        .order('sort_order', ascending: true);
    return rows.map(Category.fromMap).toList(growable: false);
  }

  Future<Category> createCategory({
    required String name,
    required String slug,
    int sortOrder = 0,
  }) async {
    final Map<String, dynamic> row = await _client.from('categories').insert(
      <String, dynamic>{
        'name': name,
        'slug': slug,
        'sort_order': sortOrder,
      },
    ).select().single();
    return Category.fromMap(row);
  }

  Future<void> deleteCategory(String categoryId) async {
    await _client.from('categories').delete().eq('id', categoryId);
  }

  Future<List<String>> attachedCategoryIds(String contentId) async {
    final List<Map<String, dynamic>> rows = await _client
        .from('content_categories')
        .select('category_id')
        .eq('content_id', contentId);
    return rows
        .map((Map<String, dynamic> row) => row['category_id'] as String)
        .toList(growable: false);
  }

  /// Replaces the full genre mapping of a title (admin-selected set).
  Future<void> setCategoriesForContent({
    required String contentId,
    required List<String> categoryIds,
  }) async {
    await _client
        .from('content_categories')
        .delete()
        .eq('content_id', contentId);
    if (categoryIds.isEmpty) return;

    await _client.from('content_categories').insert(<Map<String, dynamic>>[
      for (final String categoryId in categoryIds)
        <String, dynamic>{'content_id': contentId, 'category_id': categoryId},
    ]);
  }
}
