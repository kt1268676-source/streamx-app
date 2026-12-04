import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/community_models.dart';

class CommunityRepository {
  CommunityRepository(this._client);

  final SupabaseClient _client;

  Future<List<StreamXComment>> listComments(String contentId) async {
    final rows = await _client
        .from('comments')
        .select()
        .eq('content_id', contentId)
        .order('created_at', ascending: false);
    return rows
        .map(StreamXComment.fromMap)
        .toList(growable: false);
  }

  Future<StreamXComment> addComment({
    required String contentId,
    required String text,
    String? parentId,
  }) async {
    final row = await _client.rpc(
      'create_comment',
      params: <String, dynamic>{
        'p_content_id': contentId,
        'p_comment_text': text,
        'p_parent_id': parentId,
      },
    );
    return StreamXComment.fromMap(Map<String, dynamic>.from(row as Map));
  }

  Future<List<StreamXNotification>> listNotifications() async {
    final rows = await _client
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(StreamXNotification.fromMap).toList(growable: false);
  }

  Future<void> markNotificationRead(String id) => _client.rpc(
        'mark_notification_read',
        params: <String, dynamic>{'p_id': id},
      );

  Future<void> submitRequest({
    required String title,
    required String category,
    String? notes,
  }) async {
    await _client.from('content_requests').insert(<String, dynamic>{
      'title': title.trim(),
      'category': category,
      'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
    });
  }

  Future<List<ContentRequest>> listMyRequests() async {
    final rows = await _client
        .from('content_requests')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(ContentRequest.fromMap).toList(growable: false);
  }

  Future<List<LiveChannel>> listLiveChannels() async {
    final rows = await _client
        .from('live_channels')
        .select()
        .eq('is_active', true)
        .order('sort_order', ascending: true);
    return rows.map(LiveChannel.fromMap).toList(growable: false);
  }

  Future<void> addLiveChannel({
    required String name,
    required String streamUrl,
    required String group,
    String? description,
    String? posterUrl,
    String? language,
  }) async {
    await _client.from('live_channels').insert(<String, dynamic>{
      'name': name.trim(),
      'stream_url': streamUrl.trim(),
      'channel_group': group.trim().isEmpty ? 'Live' : group.trim(),
      'description': description,
      'poster_url': posterUrl,
      'language': language,
    });
  }

  Future<void> deleteLiveChannel(String id) => _client.rpc(
        'admin_delete_live_channel',
        params: <String, dynamic>{'p_id': id},
      );

  Future<String?> telegramSupportUrl() async {
    final row = await _client
        .from('app_settings')
        .select('value')
        .eq('key', 'telegram_support_url')
        .maybeSingle();
    return row?['value'] as String?;
  }

  Future<void> setTelegramSupportUrl(String value) => _client.rpc(
        'admin_set_setting',
        params: <String, dynamic>{
          'p_key': 'telegram_support_url',
          'p_value': value.trim(),
        },
      );

  Future<List<ContentRequest>> listAllRequests() async {
    final rows = await _client
        .from('content_requests')
        .select()
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(ContentRequest.fromMap).toList(growable: false);
  }

  Future<void> updateRequest({
    required String id,
    required String status,
    String? adminNote,
  }) =>
      _client.rpc(
        'admin_update_request',
        params: <String, dynamic>{
          'p_id': id,
          'p_status': status,
          'p_admin_note': adminNote,
        },
      );
}
