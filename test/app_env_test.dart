import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/config/app_env.dart';

void main() {
  group('AppEnv content-source defaults', () {
    const AppEnv env = AppEnv(supabaseUrl: '', supabaseAnonKey: '');

    test('TMDB image CDN base defaults to the public path root', () {
      expect(env.tmdbImageBaseUrl, 'https://image.tmdb.org/t/p');
    });

    test('4movie endpoint has no published credential fallback', () {
      expect(env.fourMovieBaseUrl, 'https://4movie.in');
      expect(env.fourMovieStreamKey, isEmpty);
    });

    test('HTML source bases default to the requested sites', () {
      expect(env.movieBoxOnlineBaseUrl, 'https://movieboxonline.net');
      expect(env.sevenMoviesBaseUrl, 'https://7movies.ac');
    });

    test('static defaults match the instance defaults', () {
      expect(AppEnv.defaultTmdbImageBaseUrl, env.tmdbImageBaseUrl);
      expect(AppEnv.defaultFourMovieBaseUrl, env.fourMovieBaseUrl);
      expect(AppEnv.defaultFourMovieStreamKey, env.fourMovieStreamKey);
      expect(AppEnv.defaultMovieBoxOnlineBaseUrl, env.movieBoxOnlineBaseUrl);
      expect(AppEnv.defaultSevenMoviesBaseUrl, env.sevenMoviesBaseUrl);
    });
  });
}
