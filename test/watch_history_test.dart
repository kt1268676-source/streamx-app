import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/features/player/application/watch_progress_recorder.dart';
import 'package:streamx/models/watch_history_item.dart';

WatchHistoryItem _item({
  bool completed = false,
  String? episodeId,
  int position = 300,
  int? duration = 600,
  Map<String, dynamic>? episode,
}) {
  return WatchHistoryItem.fromMap(<String, dynamic>{
    'id': 'wh-1',
    'user_id': 'user-1',
    'content_id': 'content-1',
    'episode_id': episodeId,
    'current_position_seconds': position,
    'total_duration_seconds': duration,
    'completion_state': completed ? 'completed' : 'watching',
    'last_watched_at': '2026-11-07T10:00:00.000Z',
    'content': <String, dynamic>{
      'title': 'Attack on Titan',
      'poster_url': 'https://img.test/poster.jpg',
      'banner_url': null,
      'content_type': 'anime',
    },
    'episode': episode ?? const <String, dynamic>{},
  });
}

void main() {
  group('WatchHistoryItem.fromMap', () {
    test('parses flat columns + aliased content/episode embeds', () {
      final WatchHistoryItem item = _item(
        episodeId: 'ep-2',
        episode: <String, dynamic>{
          'title': 'Beginning',
          'episode_number': 2,
        },
      );

      expect(item.id, 'wh-1');
      expect(item.userId, 'user-1');
      expect(item.contentId, 'content-1');
      expect(item.episodeId, 'ep-2');
      expect(item.isEpisode, isTrue);
      expect(item.positionSeconds, 300);
      expect(item.durationSeconds, 600);
      expect(item.isCompleted, isFalse);
      expect(item.contentTitle, 'Attack on Titan');
      expect(item.contentPosterUrl, 'https://img.test/poster.jpg');
      expect(item.contentKind, 'anime');
      expect(item.episodeNumber, 2);
      expect(item.lastWatchedAt.year, 2026);
    });

    test('movie rows (no episode) + progress fraction clamps to 0..1', () {
      final WatchHistoryItem movie = _item(
        episodeId: null,
        position: 620,
        duration: 600,
        completed: false,
      );

      expect(movie.isEpisode, isFalse);
      expect(movie.progressFraction, 1.0);
    });

    test('progressFraction null when duration unknown', () {
      final WatchHistoryItem item = _item(duration: null);
      expect(item.progressFraction, isNull);
    });

    test('completed rows carry the completed state from the server', () {
      expect(_item(completed: true).isCompleted, isTrue);
    });

    test('unknown completion state is rejected', () {
      expect(
        () => WatchHistoryItem.fromMap(<String, dynamic>{
          'id': 'wh-1',
          'user_id': 'user-1',
          'content_id': 'content-1',
          'episode_id': null,
          'current_position_seconds': 0,
          'total_duration_seconds': 0,
          'completion_state': 'finished-forged-by-client',
          'last_watched_at': '2026-11-07T10:00:00.000Z',
        }),
        throwsArgumentError,
      );
    });
  });

  group('WatchProgressRecorder (throttled + offline graceful)', () {
    test('first record saves; movement below delta is throttled', () async {
      final List<WatchProgressSave> saved = <WatchProgressSave>[];
      final WatchProgressRecorder recorder = WatchProgressRecorder(
        (WatchProgressSave save) async => saved.add(save),
        minPositionDeltaSeconds: 15,
      );

      await recorder.record(
        contentId: 'c1',
        positionSeconds: 100,
        durationSeconds: 600,
      );
      expect(saved, hasLength(1));

      await recorder.record(
        contentId: 'c1',
        positionSeconds: 108,
        durationSeconds: 600,
      );
      expect(saved, hasLength(1), reason: '8s movement must not write');

      await recorder.record(
        contentId: 'c1',
        positionSeconds: 120,
        durationSeconds: 600,
      );
      expect(saved, hasLength(2), reason: '20s movement must write');
    });

    test('force bypasses throttling (exit flush path)', () async {
      final List<WatchProgressSave> saved = <WatchProgressSave>[];
      final WatchProgressRecorder recorder = WatchProgressRecorder(
        (WatchProgressSave save) async => saved.add(save),
        minPositionDeltaSeconds: 15,
      );

      await recorder.record(
        contentId: 'c1',
        positionSeconds: 100,
        durationSeconds: 600,
      );
      await recorder.record(
        contentId: 'c1',
        positionSeconds: 101,
        durationSeconds: 600,
        force: true,
      );

      expect(saved, hasLength(2));
      expect(saved.last.positionSeconds, 101);
    });

    test('network failure coalesces (latest wins) and replays once', () async {
      final List<int> savedPositions = <int>[];
      bool offline = true;

      final WatchProgressRecorder recorder = WatchProgressRecorder(
        (WatchProgressSave save) async {
          if (offline) {
            throw StateError('network gone');
          }
          savedPositions.add(save.positionSeconds);
        },
        minPositionDeltaSeconds: 15,
      );

      await recorder.record(
        contentId: 'c1',
        positionSeconds: 40,
        durationSeconds: 600,
      );
      expect(recorder.hasPending, isTrue);

      await recorder.record(
        contentId: 'c1',
        positionSeconds: 55,
        durationSeconds: 600,
      );
      // latest state coalesced — only one pending checkpoint remains.
      expect(recorder.hasPending, isTrue);

      offline = false;
      await recorder.record(
        contentId: 'c1',
        positionSeconds: 70,
        durationSeconds: 600,
      );

      // Coalesced replay (55) + the fresh save (70) — no lost progress,
      // no duplicate stale writes.
      expect(savedPositions, <int>[55, 70]);
      expect(recorder.hasPending, isFalse);
    });

    test('completed marker saves immediately (server still decides)', () async {
      final List<WatchProgressSave> saved = <WatchProgressSave>[];
      final WatchProgressRecorder recorder = WatchProgressRecorder(
        (WatchProgressSave save) async => saved.add(save),
        minPositionDeltaSeconds: 15,
      );

      await recorder.record(
        contentId: 'c1',
        positionSeconds: 5,
        durationSeconds: 600,
        completed: true,
        force: true,
      );

      expect(saved, hasLength(1));
      expect(saved.single.completed, isTrue);
    });
  });
}
