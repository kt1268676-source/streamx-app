import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/features/player/application/stream_playability.dart';
import 'package:streamx/models/resolved_video_source.dart';

void main() {
  group('isDirectlyPlayable (Phase 7 engine rules)', () {
    test('hls and mp4 decode directly on the platform engine', () {
      expect(isDirectlyPlayable(StreamType.hls), isTrue);
      expect(isDirectlyPlayable(StreamType.mp4), isTrue);
    });

    test('embed pages are routed to the informative non-playable state', () {
      expect(isDirectlyPlayable(StreamType.embed), isFalse);
    });
  });
}
