import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/backend_providers.dart';

/// One official YouTube stream (legal uploads from licensed channels
/// like Muse Asia / Ani-One — served by the `youtube-official` edge
/// function that proxies each channel's RSS feed, so the list is always
/// the CURRENT official catalogue, never a stale pinned table).
class OfficialStream {
  const OfficialStream({
    required this.videoId,
    required this.title,
    required this.channel,
    this.published,
  });

  final String videoId;
  final String title;
  final String channel;
  final String? published;

  factory OfficialStream.fromMap(Map<String, dynamic> map) {
    return OfficialStream(
      videoId: map['videoId'] as String,
      title: map['title'] as String? ?? 'Official upload',
      channel: map['channel'] as String? ?? 'YouTube',
      published: map['published'] as String?,
    );
  }
}

/// Fresh official-uploads list (shorts/PVs filtered server-side).
final FutureProvider<List<OfficialStream>> officialStreamsProvider =
    FutureProvider<List<OfficialStream>>((ref) async {
      final Object result =
          await ref.watch(supabaseClientProvider).functions.invoke(
                'youtube-official',
              );
      final List<dynamic> items = (result as Map<dynamic, dynamic>)['items']
              as List<dynamic>? ??
          const <dynamic>[];
      return items
          .map<OfficialStream>(
            (item) => OfficialStream.fromMap(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false);
    });
