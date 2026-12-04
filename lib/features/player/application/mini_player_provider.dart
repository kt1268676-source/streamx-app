import 'package:flutter_riverpod/legacy.dart';

/// The last playback session. The shell renders a persistent mini-player
/// bar above the bottom nav while this is set, so the user can hop
/// across tabs and resume with one tap.
class MiniPlayerSession {
  const MiniPlayerSession({required this.contentId, this.episodeId});

  final String contentId;
  final String? episodeId;
}

final StateProvider<MiniPlayerSession?> miniPlayerProvider =
    StateProvider<MiniPlayerSession?>((ref) => null);
