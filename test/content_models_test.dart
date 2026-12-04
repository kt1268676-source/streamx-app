import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/category.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/episode.dart';
import 'package:streamx/models/season.dart';
import 'package:streamx/models/video_source.dart';

void main() {
  test(
    'ContentItem.fromMap parses flat columns + embedded categories',
    () {
      final ContentItem item = ContentItem.fromMap(const {
        'id': 'c1',
        'title': 'Cyber Blade: Omega',
        'content_type': 'anime',
        'description': 'Edgerunners Omega run.',
        'poster_url': 'https://cdn.example/poster.png',
        'banner_url': 'https://cdn.example/banner.png',
        'release_year': 2026,
        'rating': 9.2,
        'status': 'published',
        'is_vip': true,
        'content_categories': [
          {
            'content_id': 'c1',
            'category_id': 'k1',
            'categories': {
              'id': 'k1',
              'name': 'Cyberpunk',
              'slug': 'cyberpunk',
              'sort_order': 3,
            },
          },
          {
            'content_id': 'c1',
            'category_id': 'k2',
            'categories': {
              'id': 'k2',
              'name': 'Action',
              'slug': 'action',
              'sort_order': 1,
            },
          },
        ],
      });

      expect(item.type, ContentType.anime);
      expect(item.status, ContentStatus.published);
      expect(item.isVip, isTrue);
      expect(item.releaseYear, 2026);
      expect(item.rating, 9.2);
      expect(item.categories, hasLength(2));
      expect(item.categories[0].slug, 'cyberpunk');
      expect(item.categories[1].name, 'Action');
    },
  );

  test('ContentItem.fromMap parses a movie without categories', () {
    final ContentItem item = ContentItem.fromMap(const {
      'id': 'm1',
      'title': 'Neo Shibuya',
      'content_type': 'movie',
      'rating': 7.5,
      'status': 'published',
    });

    expect(item.type, ContentType.movie);
    expect(item.isVip, isFalse);
    expect(item.categories, isEmpty);
    expect(item.posterUrl, isNull);
  });

  test('ContentItem.fromMap rejects unknown content types / statuses', () {
    expect(
      () => ContentItem.fromMap(const {
        'id': 'c1',
        'title': 'x',
        'content_type': 'meme',
      }),
      throwsArgumentError,
    );
    expect(
      () => ContentItem.fromMap(const {
        'id': 'c1',
        'title': 'x',
        'content_type': 'anime',
        'status': 'draft',
      }),
      throwsArgumentError,
    );
  });

  test('Season.fromMap parses season rows', () {
    final Season season = Season.fromMap(const {
      'id': 's1',
      'content_id': 'c1',
      'season_number': 2,
      'title': 'Season 2 (Current)',
      'poster_url': 'https://cdn.example/s2.png',
    });

    expect(season.seasonNumber, 2);
    expect(season.contentId, 'c1');
  });

  test('Episode.fromMap parses episode rows', () {
    final Episode episode = Episode.fromMap(const {
      'id': 'e1',
      'content_id': 'c1',
      'season_id': 's1',
      'episode_number': 9,
      'title': 'Shadow Monarch: Awakening',
      'thumbnail_url': 'https://cdn.example/ep9.png',
      'duration_seconds': 1420,
    });

    expect(episode.episodeNumber, 9);
    expect(episode.durationSeconds, 1420);
    expect(episode.introEndSeconds, isNull);
  });

  test('Episode.fromMap parses intro_end_seconds when present', () {
    final Episode episode = Episode.fromMap(const {
      'id': 'e2',
      'content_id': 'c1',
      'season_id': 's1',
      'episode_number': 1,
      'title': 'Pilot',
      'duration_seconds': 1440,
      'intro_end_seconds': 95,
    });

    expect(episode.introEndSeconds, 95);
    expect(episode.durationSeconds, 1440);
  });

  test('VideoSource.fromMap parses provider-neutral rows', () {
    final VideoSource source = VideoSource.fromMap(const {
      'id': 'v1',
      'content_id': 'c1',
      'episode_id': 'e1',
      'provider': 'hls_r2',
      'provider_reference': 'catalog/c1/e1/index.m3u8',
      'quality': '1080p',
      'language': 'japanese',
      'status': 'active',
      'sort_order': 1,
    });

    expect(source.provider, 'hls_r2');
    expect(source.providerReference, 'catalog/c1/e1/index.m3u8');
    expect(source.quality, '1080p');
    expect(source.language, 'japanese');
    expect(source.isActive, isTrue);
    expect(source.episodeId, 'e1');
  });

  test('VideoSource.fromMap rejects unknown statuses', () {
    expect(
      () => VideoSource.fromMap(const {
        'id': 'v1',
        'content_id': 'c1',
        'provider': 'hls_r2',
        'provider_reference': 'x',
        'status': 'pending',
      }),
      throwsArgumentError,
    );
  });

  test('Category.fromMap parses category rows', () {
    final Category category = Category.fromMap(const {
      'id': 'k1',
      'name': 'Dark Fantasy',
      'slug': 'dark-fantasy',
      'sort_order': 5,
    });

    expect(category.slug, 'dark-fantasy');
    expect(category.sortOrder, 5);
  });
}
