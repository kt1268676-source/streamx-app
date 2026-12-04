class StreamXComment {
  const StreamXComment({
    required this.id,
    required this.contentId,
    required this.userId,
    required this.userName,
    required this.isAdmin,
    required this.commentText,
    required this.createdAt,
    this.parentId,
  });

  final String id;
  final String contentId;
  final String userId;
  final String userName;
  final bool isAdmin;
  final String commentText;
  final DateTime createdAt;
  final String? parentId;

  factory StreamXComment.fromMap(Map<String, dynamic> map) => StreamXComment(
        id: map['id'] as String,
        contentId: map['content_id'] as String,
        userId: map['user_id'] as String,
        userName: map['user_name'] as String? ?? 'StreamX User',
        isAdmin: map['is_admin'] as bool? ?? false,
        commentText: map['comment_text'] as String? ?? '',
        parentId: map['parent_id'] as String?,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

class StreamXNotification {
  const StreamXNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.kind,
    required this.isRead,
    required this.createdAt,
    this.contentId,
  });

  final String id;
  final String title;
  final String message;
  final String kind;
  final bool isRead;
  final DateTime createdAt;
  final String? contentId;

  factory StreamXNotification.fromMap(Map<String, dynamic> map) =>
      StreamXNotification(
        id: map['id'] as String,
        title: map['title'] as String? ?? 'StreamX',
        message: map['message'] as String? ?? '',
        kind: map['kind'] as String? ?? 'system',
        isRead: map['is_read'] as bool? ?? false,
        contentId: map['content_id'] as String?,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

class ContentRequest {
  const ContentRequest({
    required this.id,
    required this.title,
    required this.category,
    required this.status,
    required this.createdAt,
    this.notes,
    this.adminNote,
  });

  final String id;
  final String title;
  final String category;
  final String status;
  final String? notes;
  final String? adminNote;
  final DateTime createdAt;

  factory ContentRequest.fromMap(Map<String, dynamic> map) => ContentRequest(
        id: map['id'] as String,
        title: map['title'] as String? ?? '',
        category: map['category'] as String? ?? 'anime',
        status: map['status'] as String? ?? 'pending',
        notes: map['notes'] as String?,
        adminNote: map['admin_note'] as String?,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

class LiveChannel {
  const LiveChannel({
    required this.id,
    required this.name,
    required this.streamUrl,
    required this.channelGroup,
    required this.isActive,
    required this.sortOrder,
    this.description,
    this.posterUrl,
    this.language,
  });

  final String id;
  final String name;
  final String streamUrl;
  final String channelGroup;
  final bool isActive;
  final int sortOrder;
  final String? description;
  final String? posterUrl;
  final String? language;

  factory LiveChannel.fromMap(Map<String, dynamic> map) => LiveChannel(
        id: map['id'] as String,
        name: map['name'] as String? ?? '',
        streamUrl: map['stream_url'] as String? ?? '',
        channelGroup: map['channel_group'] as String? ?? 'Live',
        isActive: map['is_active'] as bool? ?? true,
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
        description: map['description'] as String?,
        posterUrl: map['poster_url'] as String?,
        language: map['language'] as String?,
      );
}
