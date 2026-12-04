import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/features/player/application/stream_selection.dart';
import 'package:streamx/models/video_source.dart';

VideoSource _src({
  required String id,
  required String quality,
  required String language,
  int order = 0,
}) {
  return VideoSource(
    id: id,
    contentId: 'content-1',
    provider: 'direct_hls',
    providerReference: 'ref-$id',
    quality: quality,
    language: language,
    status: VideoSourceStatus.active,
    sortOrder: order,
  );
}

void main() {
  group('pickSource', () {
    final List<VideoSource> rows = <VideoSource>[
      _src(id: 'a', quality: '1080p', language: 'hindi'),
      _src(id: 'b', quality: '720p', language: 'hindi'),
      _src(id: 'c', quality: '1080p', language: 'english'),
      _src(id: 'd', quality: '720p', language: 'english'),
    ];

    test('Auto returns the first row (catalog priority)', () {
      expect(pickSource(rows).id, 'a');
    });

    test('exact quality match switches rows', () {
      expect(pickSource(rows, quality: '720p').id, 'b');
    });

    test('quality stays inside the selected language', () {
      expect(
        pickSource(rows, selectedSourceId: 'c', quality: '720p').id,
        'd',
      );
    });

    test('missing quality falls back to the current row instead of '
        'silently serving a different one', () {
      expect(pickSource(rows, quality: '480p').id, 'a');
    });

    test('explicit source id wins when quality is Auto', () {
      expect(pickSource(rows, selectedSourceId: 'c').id, 'c');
    });

    test('unknown source id degrades to the primary row', () {
      expect(pickSource(rows, selectedSourceId: 'nope').id, 'a');
    });
  });

  group('qualitiesFor', () {
    final List<VideoSource> rows = <VideoSource>[
      _src(id: 'a', quality: '1080p', language: 'hindi'),
      _src(id: 'b', quality: '720p', language: 'hindi'),
      _src(id: 'c', quality: '480p', language: 'hindi'),
      _src(id: 'd', quality: '1080p', language: 'english'),
    ];

    test('lists only qualities that actually exist for the language', () {
      expect(qualitiesFor(rows), <String>['1080p', '720p', '480p']);
    });

    test('scopes to the active language', () {
      expect(qualitiesFor(rows, selectedSourceId: 'd'), <String>['1080p']);
    });

    test('orders high to low', () {
      final List<VideoSource> shuffled = <VideoSource>[
        _src(id: 'x', quality: '480p', language: 'hindi'),
        _src(id: 'y', quality: '1080p', language: 'hindi'),
        _src(id: 'z', quality: '720p', language: 'hindi'),
      ];
      expect(qualitiesFor(shuffled), <String>['1080p', '720p', '480p']);
    });

    test('collapses duplicates', () {
      final List<VideoSource> dupes = <VideoSource>[
        _src(id: 'p', quality: '1080p', language: 'hindi'),
        _src(id: 'q', quality: '1080p', language: 'hindi'),
      ];
      expect(qualitiesFor(dupes), <String>['1080p']);
    });
  });

  group('hasPlaybackDetail', () {
    test('hides the default/unknown badges', () {
      expect(hasPlaybackDetail('Auto'), isFalse);
      expect(hasPlaybackDetail('auto'), isFalse);
      expect(hasPlaybackDetail('  AUTO '), isFalse);
      expect(hasPlaybackDetail(''), isFalse);
    });

    test('keeps badges that carry real information', () {
      expect(hasPlaybackDetail('1080p'), isTrue);
      expect(hasPlaybackDetail('720p'), isTrue);
      expect(hasPlaybackDetail('hindi'), isTrue);
    });
  });
}
