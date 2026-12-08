import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/config/app_env.dart';
import 'package:streamx/core/providers/backend_providers.dart';
import 'package:streamx/core/providers/content_providers.dart';
import 'package:streamx/core/providers/video_providers.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/content_source_registry.dart';
import 'package:streamx/services/content/four_movie_content_adapter.dart';
import 'package:streamx/services/content/moviebox_online_content_adapter.dart';
import 'package:streamx/services/content/seven_movies_content_adapter.dart';
import 'package:streamx/services/video/four_movie_video_provider.dart';
import 'package:streamx/services/video/video_resolution_service.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        appEnvProvider.overrideWithValue(
          const AppEnv(supabaseUrl: '', supabaseAnonKey: ''),
        ),
      ],
    );
  });

  tearDown(() => container.dispose());

  group('content source providers', () {
    test('registry wires the adapters in preferred order', () {
      final ContentSourceRegistry registry =
          container.read(contentSourceRegistryProvider);

      // KissKH is first: its native streams are playback-authoritative, so
      // search and merged rails lead with cards that actually play.
      expect(
        registry.adapters.map((ContentSourceAdapter adapter) => adapter.id),
        <String>[
          'kisskh',
          '4movie',
          'movieboxonline',
          '7movies',
          'myanimes',
          'myasiantv',
          'cinejoy',
          'atlantic'
        ],
      );
      expect(
        registry.adapterFor('4movie'),
        isA<FourMovieContentAdapter>(),
      );
      expect(
        registry.adapterFor('movieboxonline'),
        isA<MovieBoxOnlineContentAdapter>(),
      );
      expect(
        registry.adapterFor('7movies'),
        isA<SevenMoviesContentAdapter>(),
      );
    });

    test('adapters that advertise search', () {
      final ContentSourceRegistry registry =
          container.read(contentSourceRegistryProvider);

      expect(
        registry.adapters
            .where((ContentSourceAdapter adapter) => adapter.supportsSearch)
            .map((ContentSourceAdapter adapter) => adapter.id),
        <String>['kisskh', '4movie', 'myanimes'],
      );
    });
  });

  group('video resolution wiring', () {
    test('4movie is registered as a real video adapter', () {
      final VideoResolutionService service =
          container.read(videoResolutionServiceProvider);

      expect(service.adapterFor('4movie'), isA<FourMovieVideoProvider>());
    });
  });
}
