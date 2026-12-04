import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/player/application/watch_progress_recorder.dart';
import '../../repositories/watch_history_repository.dart';
import 'backend_providers.dart';

/// Throttled, offline-tolerant progress recorder wired to the repository.
/// Fails fast+silently when the backend is off (the repository factory
/// throws; the recorder coalesces & swallows per its contract).
final Provider<WatchProgressRecorder> watchProgressRecorderProvider =
    Provider<WatchProgressRecorder>((ref) {
  return WatchProgressRecorder(
    (WatchProgressSave save) async {
      final WatchHistoryRepository repository =
          ref.read(watchHistoryRepositoryProvider);
      await repository.saveProgress(
        contentId: save.contentId,
        episodeId: save.episodeId,
        positionSeconds: save.positionSeconds,
        durationSeconds: save.durationSeconds,
        completed: save.completed,
      );
    },
  );
});
