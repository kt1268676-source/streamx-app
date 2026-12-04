import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/watch_history_item.dart';

/// Read/write access to the user's watch progress (`watch_history`).
///
/// Security: every query also filters `user_id = session uid` client-side
/// in addition to the RLS policies that actually enforce it server-side.
/// Row ownership can never be spoofed — the save RPC derives the user id
/// from `auth.uid()` and completion state server-side.
///
/// Playback independence: this repository knows nothing about video
/// providers or URLs — only positions, durations and display metadata.
class WatchHistoryRepository {
  WatchHistoryRepository(this._client);

  final SupabaseClient _client;

  /// Aliased embeds keep the raw FK columns alongside display metadata.
  static const String _embed = '*, '
      'content:content_id(title, poster_url, banner_url, content_type), '
      'episode:episode_id(title, episode_number)';

  String? get _userId {
    final String? id = _client.auth.currentUser?.id;
    return id;
  }

  /// "Continue Watching" rail: in-progress checkpoints with movement.
  Future<List<WatchHistoryItem>> getContinueWatching({int limit = 12}) async {
    final String? userId = _userId;
    if (userId == null) {
      return const <WatchHistoryItem>[];
    }

    final List<Map<String, dynamic>> rows = await _client
        .from('watch_history')
        .select(_embed)
        .eq('user_id', userId)
        .eq('completion_state', 'watching')
        .gt('current_position_seconds', 0)
        .order('last_watched_at', ascending: false)
        .limit(limit);

    return rows.map(WatchHistoryItem.fromMap).toList(growable: false);
  }

  /// Full recent history (profile screen), completed entries included.
  Future<List<WatchHistoryItem>> getRecentHistory({int limit = 30}) async {
    final String? userId = _userId;
    if (userId == null) {
      return const <WatchHistoryItem>[];
    }

    final List<Map<String, dynamic>> rows = await _client
        .from('watch_history')
        .select(_embed)
        .eq('user_id', userId)
        .order('last_watched_at', ascending: false)
        .limit(limit);

    return rows.map(WatchHistoryItem.fromMap).toList(growable: false);
  }

  /// The resume checkpoint for one title (+ optional episode). Used by
  /// the player to seek seamlessly before starting playback.
  Future<WatchHistoryItem?> getProgressFor(
    String contentId, {
    String? episodeId,
  }) async {
    final String? userId = _userId;
    if (userId == null) {
      return null;
    }

    var query = _client
        .from('watch_history')
        .select(_embed)
        .eq('user_id', userId)
        .eq('content_id', contentId);

    query = episodeId == null
        ? query.isFilter('episode_id', null)
        : query.eq('episode_id', episodeId);

    final Map<String, dynamic>? row = await query.maybeSingle();
    return row == null ? null : WatchHistoryItem.fromMap(row);
  }

  /// Saves a progress checkpoint via the atomic server RPC. Completion
  /// state is decided server-side (auto-mark at >=95%) unless the caller
  /// passes [completed] explicitly.
  Future<void> saveProgress({
    required String contentId,
    String? episodeId,
    required int positionSeconds,
    int? durationSeconds,
    bool? completed,
  }) async {
    await _client.rpc(
      'save_watch_progress',
      params: <String, dynamic>{
        'p_content_id': contentId,
        'p_episode_id': episodeId,
        'p_position_seconds': positionSeconds,
        'p_duration_seconds': durationSeconds,
        'p_completed': completed,
      },
    );
  }

  /// Removes one checkpoint (matches exactly, including NULL episode).
  Future<void> deleteProgress(String contentId, {String? episodeId}) async {
    final String? userId = _userId;
    if (userId == null) {
      return;
    }

    var query = _client
        .from('watch_history')
        .delete()
        .eq('user_id', userId)
        .eq('content_id', contentId);

    query = episodeId == null
        ? query.isFilter('episode_id', null)
        : query.eq('episode_id', episodeId);

    await query;
  }

  /// V4.3 "Clear All": wipes every history row of the signed-in user
  /// (RLS still scopes the delete server-side).
  Future<void> deleteAllProgress() async {
    final String? userId = _userId;
    if (userId == null) {
      return;
    }
    await _client.from('watch_history').delete().eq('user_id', userId);
  }
}
