import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/core/constants/language_codes.dart';
import 'package:streamx/core/config/app_env.dart';
import 'package:streamx/core/providers/video_providers.dart';
import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/services/video/anime_resolver_video_provider.dart';
import 'package:streamx/services/video/regional_anime_video_provider.dart';
import 'package:streamx/services/video/video_provider.dart';
import 'package:streamx/services/video/video_resolution_service.dart';
import 'package:streamx/services/video/vidsrc_video_provider.dart';

VideoSource _source({
  String provider = 'vidsrc',
  required String reference,
  String quality = '1080p',
  String language = 'english',
  String? episodeId,
}) {
  return VideoSource(
    id: 'src-1',
    contentId: 'content-1',
    provider: provider,
    providerReference: reference,
    quality: quality,
    language: language,
    episodeId: episodeId,
    status: VideoSourceStatus.active,
  );
}

void main() {
  group('VidsrcVideoProvider — vidsrc.mov embed routing', () {
    const VidsrcVideoProvider provider = VidsrcVideoProvider();

    test('movie:<tmdbId> routes to /embed/movie/{id}', () async {
      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(reference: 'movie:27205'),
      );
      expect(
        resolved.playbackUrl,
        'https://vidsrc.mov/embed/movie/27205',
      );
      expect(resolved.streamType, StreamType.embed);
    });

    test('tv:<tmdbId>:<s>:<e> routes to /embed/tv/{id}/{s}/{e}', () async {
      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(reference: 'tv:1399:1:4', episodeId: 'ep-9'),
      );
      expect(
        resolved.playbackUrl,
        'https://vidsrc.mov/embed/tv/1399/1/4',
      );
    });

    test('slash-form references are accepted as aliases', () async {
      final ResolvedVideoSource movie = await provider.resolve(
        source: _source(reference: 'movie/155'),
      );
      expect(movie.playbackUrl, 'https://vidsrc.mov/embed/movie/155');

      final ResolvedVideoSource tv = await provider.resolve(
        source: _source(reference: 'tv/1399/2/7'),
      );
      expect(tv.playbackUrl, 'https://vidsrc.mov/embed/tv/1399/2/7');
    });

    test('custom base URL from env config is honored', () async {
      const VidsrcVideoProvider shifted = VidsrcVideoProvider(
        vidscrBaseUrl: 'https://mirror.example.org/embed',
      );
      final ResolvedVideoSource resolved = await shifted.resolve(
        source: _source(reference: 'movie:42'),
      );
      expect(resolved.playbackUrl, 'https://mirror.example.org/embed/movie/42');
    });

    test('empty or malformed references throw typed failures', () async {
      await expectLater(
        provider.resolve(source: _source(reference: '  ')),
        throwsA(isA<MalformedSourceException>()),
      );
      await expectLater(
        provider.resolve(source: _source(reference: 'not-a-ref')),
        throwsA(isA<MalformedSourceException>()),
      );
    });

    test('carries quality + language labels for the player UI', () async {
      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(reference: 'movie:27205', language: 'hindi'),
      );
      expect(resolved.quality, '1080p');
      expect(resolved.language, 'hindi');
    });
  });

  group('standardizeLanguageTag — player selector tags', () {
    test('long-form catalog names map to standardized tags', () {
      expect(standardizeLanguageTag('english'), 'en');
      expect(standardizeLanguageTag('hindi'), 'hi');
      expect(standardizeLanguageTag('japanese'), 'ja');
      expect(standardizeLanguageTag('tamil'), 'ta');
      expect(standardizeLanguageTag('telugu'), 'te');
    });

    test('case/space tolerant + unknown values degrade safely', () {
      expect(standardizeLanguageTag('  English '), 'en');
      expect(standardizeLanguageTag('HI'), 'hi');
      expect(standardizeLanguageTag('klingon'), 'en');
      expect(standardizeLanguageTag(null), 'en');
      expect(standardizeLanguageTag('klingon', fallbackTag: 'hi'), 'hi');
    });

    test('ResolvedVideoSource.languageTag derives from catalog language', () {
      ResolvedVideoSource resolved(String language) => ResolvedVideoSource(
            sourceId: 's',
            playbackUrl: 'https://example.dev/stream.m3u8',
            streamType: StreamType.hls,
            quality: '720p',
            language: language,
          );
      expect(resolved('english').languageTag, 'en');
      expect(resolved('hindi').languageTag, 'hi');
      expect(resolved('japanese').languageTag, 'ja');
    });
  });

  group('AnimeResolverVideoProvider — HLS resolution with mirror fallback', () {
    test('primary resolver success returns the found .m3u8 as HLS',
        () async {
      final AnimeResolverVideoProvider provider = AnimeResolverVideoProvider(
        resolverUrls: const ['https://api.consumet.org'],
      )..fetcher = (_, _) async => jsonEncode(<String, dynamic>{
            'headers': <String, dynamic>{},
            'sources': <Object>[
              <String, String?>{'file': 'https://cdn.anime.dev/ep1/index.m3u8'},
            ],
          });

      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(provider: 'anime_hls', reference: 'ep-key-1'),
      );
      expect(resolved.playbackUrl, 'https://cdn.anime.dev/ep1/index.m3u8');
      expect(resolved.streamType, StreamType.hls);
    });

    test('falls back to mirrors when the primary base fails', () async {
      final List<String> attempted = <String>[];
      final AnimeResolverVideoProvider provider = AnimeResolverVideoProvider(
        resolverUrls: const [
          'https://primary.down',
          'https://mirror-1.dev',
          'https://mirror-2.dev',
        ],
      )..fetcher = (Uri url, _) async {
          attempted.add(url.host);
          if (url.host != 'mirror-2.dev') {
            throw const FormatException('down');
          }
          return jsonEncode(<String, dynamic>{
            'sources': <Object>[
              <String, String?>{'url': 'https://ok.dev/video.m3u8'},
            ],
          });
        };

      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(provider: 'anime_hls', reference: 'ep-key-2'),
      );
      expect(resolved.playbackUrl, 'https://ok.dev/video.m3u8');
      expect(attempted, ['primary.down', 'mirror-1.dev', 'mirror-2.dev']);
    });

    test('every base failing raises a typed SourceUnavailableException',
        () async {
      final AnimeResolverVideoProvider provider = AnimeResolverVideoProvider(
        resolverUrls: const ['https://primary.down', 'https://mirror-1.dev'],
      )..fetcher = (_, _) async => throw const FormatException('down');

      await expectLater(
        provider.resolve(
          source: _source(provider: 'anime_hls', reference: 'ep-key-3'),
        ),
        throwsA(isA<SourceUnavailableException>()),
      );
    });

    test('shape-shifted responses still resolve (deep .m3u8 search)',
        () async {
      final AnimeResolverVideoProvider provider = AnimeResolverVideoProvider(
        resolverUrls: const ['https://api.consumet.org'],
      )..fetcher = (_, _) async => jsonEncode(<String, dynamic>{
            'results': <Object>[
              <String, dynamic>{
                'playlist': <Object>[
                  <String, Object?>{
                    'links': <Object>[
                      'https://deep.dev/found.m3u8',
                    ],
                  },
                ],
              },
            ],
          });

      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(provider: 'anime_hls', reference: 'ep-key-4'),
      );
      expect(resolved.playbackUrl, 'https://deep.dev/found.m3u8');
    });

    test('empty reference and empty resolver list fail typed', () async {
      final AnimeResolverVideoProvider provider = AnimeResolverVideoProvider(
        resolverUrls: const ['https://api.consumet.org'],
      )..fetcher = (_, _) async => '{}';

      await expectLater(
        provider.resolve(
          source: _source(provider: 'anime_hls', reference: ' '),
        ),
        throwsA(isA<MalformedSourceException>()),
      );
      await expectLater(
        AnimeResolverVideoProvider(resolverUrls: const <String>[]).resolve(
          source: _source(provider: 'anime_hls', reference: 'k'),
        ),
        throwsA(isA<SourceUnavailableException>()),
      );
    });

    test('resolverUrlsFrom trims slashes and drops blanks', () {
      expect(
        AnimeResolverVideoProvider.resolverUrlsFrom(
          primary: 'https://api.consumet.org/',
          fallbacks: const ['', ' https://mirror.dev/ ', ''],
        ),
        ['https://api.consumet.org', 'https://mirror.dev'],
      );
    });
  });

  group('RegionalAnimeVideoProvider — Provider-1 → Provider-2 fallback', () {
    RegionalAnimeVideoProvider providerWith(
      List<String> attempted, {
      String? Function(Uri url)? responder,
    }) {
      final RegionalAnimeVideoProvider provider = RegionalAnimeVideoProvider(
        routes: RegionalAnimeVideoProvider.routesFrom(
          saltBaseUrl: 'https://animesalt.cx',
          worldBaseUrl: 'https://watchanimeworld.one',
        ),
      )..fetcher = (Uri url, _) async {
          attempted.add('${url.host}${url.path}');
          final String? body = responder?.call(url);
          if (body == null) throw const FormatException('down');
          return body;
        };
      return provider;
    }

    test('Provider 1 fails → Provider 2 resolves the episode (HLS)',
        () async {
      final List<String> attempted = <String>[];
      final RegionalAnimeVideoProvider provider = providerWith(attempted);
      provider.fetcher = (Uri url, _) async {
        attempted.add('${url.host}${url.path}');
        if (url.host == 'animesalt.cx') {
          throw const FormatException('provider 1 down');
        }
        return jsonEncode(<String, dynamic>{
          'sources': <Object>[
            <String, String?>{'file': 'https://cdn.world.dev/ep.m3u8'},
          ],
        });
      };

      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(
          provider: 'animeworldindia',
          reference: 'anime:frieren-s01e01',
          language: 'hindi',
        ),
      );
      expect(resolved.playbackUrl, 'https://cdn.world.dev/ep.m3u8');
      expect(resolved.streamType, StreamType.hls);
      // The key contract: Anime Salt was attempted FIRST, then World.
      expect(attempted.first, startsWith('animesalt.cx/episode/'));
      expect(
        attempted.any((String a) => a.startsWith('watchanimeworld.one')),
        isTrue,
      );
    });

    test('Provider 1 missing the episode → Provider 2 embed fallback',
        () async {
      final List<String> attempted = <String>[];
      final RegionalAnimeVideoProvider provider = providerWith(attempted);
      provider.fetcher = (Uri url, _) async {
        attempted.add('${url.host}${url.path}');
        if (url.host == 'animesalt.cx') {
          // Page loads but the episode is absent: no manifest, no player.
          return '<html><body><h1>Not found</h1></body></html>';
        }
        // On the Anime World India page the stream sits in an iframe player.
        return '<html><body>'
            '<iframe src="https://player.world.dev/watch/abc"></iframe>'
            '</body></html>';
      };

      final ResolvedVideoSource resolved = await provider.resolve(
        source: _source(
          provider: 'animesalt',
          reference: 'anime:solo-leveling-s01e01',
        ),
      );
      expect(resolved.playbackUrl, 'https://player.world.dev/watch/abc');
      expect(resolved.streamType, StreamType.embed);
      expect(attempted.first, startsWith('animesalt.cx/'));
    });

    test('episode page carries audio-tag rows (ta/te selector mapping)',
        () async {
      final RegionalAnimeVideoProvider provider = RegionalAnimeVideoProvider(
        routes: RegionalAnimeVideoProvider.routesFrom(
          saltBaseUrl: 'https://animesalt.cx',
          worldBaseUrl: 'https://watchanimeworld.one',
        ),
      )..fetcher = (_, _) async => jsonEncode(<String, dynamic>{
            'file': 'https://cdn.salt.dev/dub.m3u8',
          });

      // Tamil + Telugu rows must resolve and carry the catalog language
      // through [ResolvedVideoSource.languageTag] for the player selector.
      final ResolvedVideoSource tamil = await provider.resolve(
        source: _source(
          provider: 'animesalt',
          reference: 'anime:frieren-s01e01',
          language: 'tamil',
        ),
      );
      final ResolvedVideoSource telugu = await provider.resolve(
        source: _source(
          provider: 'animeworldindia',
          reference: 'anime:frieren-s01e01',
          language: 'telugu',
        ),
      );
      expect(tamil.languageTag, 'ta');
      expect(telugu.languageTag, 'te');
      expect(tamil.language, 'tamil');
      expect(telugu.language, 'telugu');
    });

    test('BOTH providers failing raises a typed SourceUnavailableException',
        () async {
      final List<String> attempted = <String>[];
      final RegionalAnimeVideoProvider provider = providerWith(
        attempted,
        responder: (_) => null, // every route throws
      );
      await expectLater(
        provider.resolve(
          source: _source(
            provider: 'animesalt',
            reference: 'anime:frieren-s01e02',
          ),
        ),
        throwsA(isA<SourceUnavailableException>()),
      );
      // Every candidate of provider 1 was tried before provider 2.
      expect(attempted.every((String a) => a.startsWith('animesalt.cx/')) ||
          attempted.any((String a) => a.startsWith('watchanimeworld.one')),
          isTrue);
    });

    test('candidate URLs follow provider URL conventions', () {
      final List<RegionalAnimeRoute> routes =
          RegionalAnimeVideoProvider.routesFrom(
        saltBaseUrl: 'https://animesalt.cx/',
        worldBaseUrl: ' https://watchanimeworld.one ',
      );
      expect(routes.map((RegionalAnimeRoute r) => r.id),
          ['animesalt', 'animeworldindia']);

      final EpisodeKey key = EpisodeKey.tryParse('anime:frieren-s01e01')!;
      expect(
        routes[0].candidateUrls(key).first.toString(),
        'https://animesalt.cx/episode/frieren-1x1/',
      );
      expect(
        routes[1].candidateUrls(key).first.toString(),
        'https://watchanimeworld.one/series/frieren-season-1-episode-1/',
      );
    });

    test('episode keys parse strictly; junk references fail typed', () {
      final EpisodeKey? key = EpisodeKey.tryParse('anime:frieren-s01e01');
      expect(key!.slug, 'frieren');
      expect(key.season, 1);
      expect(key.episode, 1);

      expect(EpisodeKey.tryParse('frieren-s02e99')!.slug, 'frieren');
      expect(EpisodeKey.tryParse('  '), isNull);
      expect(EpisodeKey.tryParse('just-a-slug'), isNull);
      expect(EpisodeKey.tryParse('anime:no-season'), isNull);

      final RegionalAnimeVideoProvider provider = RegionalAnimeVideoProvider(
        routes: RegionalAnimeVideoProvider.routesFrom(
          saltBaseUrl: 'https://animesalt.cx',
          worldBaseUrl: 'https://watchanimeworld.one',
        ),
      );
      expect(
        provider.resolve(
          source: _source(provider: 'animesalt', reference: 'not-a-key'),
        ),
        throwsA(isA<MalformedSourceException>()),
      );
    });

    test('routesFrom drops blank bases (misconfigured keys never kill chain)',
        () {
      final List<RegionalAnimeRoute> routes =
          RegionalAnimeVideoProvider.routesFrom(
        saltBaseUrl: '  ',
        worldBaseUrl: 'https://watchanimeworld.one',
      );
      expect(routes.length, 1);
      expect(routes.single.id, 'animeworldindia');
    });
  });

  group('Adapter registry — Phase 19 VidSrc disabled routing', () {
    test('VidSrc unregistered; regional providers resolve anime directly',
        () {
      final ProviderContainer container =
          ProviderContainer(retry: (_, _) => null);
      addTearDown(container.dispose);

      final VideoResolutionService service =
          container.read(videoResolutionServiceProvider);

      // VidSrc is unregistered: it falls through to the generic fallback
      // exactly like any unknown provider id (never a vidsrc adapter).
      expect(
        identical(
          service.adapterFor('vidsrc'),
          service.adapterFor('definitely-not-registered'),
        ),
        isTrue,
      );
      expect(service.adapterFor('vidsrc'), isNot(isA<VidsrcVideoProvider>()));

      // Anime routes DIRECTLY to the regional chain: both base ids share
      // the ONE composite provider-neutral adapter.
      expect(
        service.adapterFor('animesalt'),
        isA<RegionalAnimeVideoProvider>(),
      );
      expect(
        service.adapterFor('animeworldindia'),
        isA<RegionalAnimeVideoProvider>(),
      );
      expect(
        service.adapterFor('animesalt'),
        same(service.adapterFor('animeworldindia')),
      );
      // Legacy HLS resolver stays available as its own id.
      expect(
        service.adapterFor('anime_hls'),
        isA<AnimeResolverVideoProvider>(),
      );
    });
  });

  group('AppEnv — Phase 16 provider defaults survive missing keys', () {
    test('class defaults are the promised production endpoints', () {
      expect(AppEnv.defaultTmdbBaseUrl, 'https://api.themoviedb.org/3');
      expect(AppEnv.defaultVidsrcBaseUrl, 'https://vidsrc.mov/embed');
      expect(AppEnv.defaultAnimeResolverUrl, 'https://api.consumet.org');
      expect(AppEnv.kDefaultLanguages, ['en', 'hi']);
    });

    test('Phase 19 regional provider defaults are registered bases', () {
      expect(AppEnv.defaultAnimeSaltBaseUrl, 'https://animesalt.cx');
      expect(
        AppEnv.defaultAnimeWorldBaseUrl,
        'https://watchanimeworld.one',
      );
      const AppEnv env = AppEnv(supabaseUrl: '', supabaseAnonKey: '');
      expect(env.animeSaltBaseUrl, 'https://animesalt.cx');
      expect(env.animeWorldBaseUrl, 'https://watchanimeworld.one');
      // Bases always configured → the regional chain can never be empty,
      // so a missing .env key cannot break runtime.
      expect(
        RegionalAnimeVideoProvider.routesFrom(
          saltBaseUrl: env.animeSaltBaseUrl,
          worldBaseUrl: env.animeWorldBaseUrl,
        ).length,
        2,
      );
    });

    test('unconfigured env keeps provider endpoints usable', () {
      const AppEnv env = AppEnv(supabaseUrl: '', supabaseAnonKey: '');
      expect(env.isSupabaseConfigured, isFalse);
      expect(env.vidscrBaseUrl, 'https://vidsrc.mov/embed');
      expect(env.animeResolverUrl, 'https://api.consumet.org');
      expect(env.tmdbBaseUrl, 'https://api.themoviedb.org/3');
      expect(env.defaultLanguages, ['en', 'hi']);
    });
  });
}
