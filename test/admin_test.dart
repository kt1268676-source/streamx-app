import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/core/providers/backend_providers.dart';
import 'package:streamx/features/admin/application/admin_providers.dart';
import 'package:streamx/features/admin/application/admin_repository.dart';
import 'package:streamx/features/admin/application/content_form_rules.dart';
import 'package:streamx/features/admin/domain/admin_stats.dart';
import 'package:streamx/features/admin/domain/content_draft.dart';
import 'package:streamx/features/admin/presentation/admin_screen.dart';
import 'package:streamx/features/admin/presentation/content_editor_screen.dart';
import 'package:streamx/models/content_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final SupabaseClient _offlineClient = SupabaseClient(
  'https://example.test',
  'anon',
  // GoTrue's session auto-refresh timer would otherwise leak into the
  // testWidgets binding ("A Timer is still pending" assertion).
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

AdminStats _fullStats() => const AdminStats(
      titles: 12,
      movies: 5,
      anime: 7,
      published: 9,
      unpublished: 3,
      vipTitles: 4,
      seasons: 11,
      episodes: 132,
      sources: 40,
      categories: 6,
    );

ContentItem _title({required String id, required String title}) =>
    ContentItem(id: id, title: title, type: ContentType.anime);

/// Admin seam: fake with an always-granted (or refused) role and static
/// data, standing in for the 008 RPCs during UI gating tests.
class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository({
    required this.admin,
    this.titles = const <ContentItem>[],
  }) : super(_offlineClient);

  final bool admin;
  final List<ContentItem> titles;

  @override
  Future<bool> isCurrentUserAdmin() async => admin;

  @override
  Future<AdminStats> fetchStats() async => _fullStats();

  @override
  Future<List<ContentItem>> listAllTitles() async => titles;
}

ProviderScope _scope({required AdminRepository repository, Widget? child}) {
  return ProviderScope(
    overrides: [
      backendReadyProvider.overrideWithValue(true),
      adminRepositoryProvider.overrideWithValue(repository),
    ],
    child: child ?? const ColoredBox(color: Colors.black),
  );
}

void main() {
  group('AdminStats (008 admin_content_stats payload)', () {
    test('parses every counter from the RPC json', () {
      final AdminStats stats = AdminStats.fromMap(<String, dynamic>{
        'titles': 12,
        'movies': 5,
        'anime': 7,
        'published': 9,
        'unpublished': 3,
        'vip_titles': 4,
        'seasons': 11,
        'episodes': 132,
        'sources': 40,
        'categories': 6,
      });

      expect(stats.titles, 12);
      expect(stats.movies, 5);
      expect(stats.anime, 7);
      expect(stats.published, 9);
      expect(stats.unpublished, 3);
      expect(stats.vipTitles, 4);
      expect(stats.seasons, 11);
      expect(stats.episodes, 132);
      expect(stats.sources, 40);
      expect(stats.categories, 6);
    });

    test('missing counters default to zero (tolerant parsing)', () {
      final AdminStats stats = AdminStats.fromMap(<String, dynamic>{
        'titles': 3,
      });

      expect(stats.titles, 3);
      expect(stats.episodes, 0);
      expect(stats.vipTitles, 0);
      expect(stats.categories, 0);
    });
  });

  group('ContentDraft (admin editor payload)', () {
    test('maps to the content table columns', () {
      const ContentDraft draft = ContentDraft(
        title: 'Cyber Blade: Omega',
        type: ContentType.anime,
        description: 'A neon-samurai saga.',
        posterUrl: 'https://cdn.test/poster.jpg',
        bannerUrl: 'https://cdn.test/banner.jpg',
        releaseYear: 2026,
        status: ContentStatus.published,
        isVip: true,
      );

      final Map<String, dynamic> map = draft.toMap();
      expect(map['title'], 'Cyber Blade: Omega');
      expect(map['content_type'], 'anime');
      expect(map['description'], 'A neon-samurai saga.');
      expect(map['poster_url'], 'https://cdn.test/poster.jpg');
      expect(map['banner_url'], 'https://cdn.test/banner.jpg');
      expect(map['release_year'], 2026);
      expect(map['status'], 'published');
      expect(map['is_vip'], true);
      expect(map.containsKey('id'), isFalse);
    });

    test('defaults are safe (draft, movie, free)', () {
      const ContentDraft draft = ContentDraft(title: 'T', type: ContentType.movie);
      final Map<String, dynamic> map = draft.toMap();

      expect(map['status'], 'unpublished');
      expect(map['is_vip'], false);
      expect(map['content_type'], 'movie');
      expect(map['description'], isNull);
    });
  });

  group('ContentFormRules (pure editor validation)', () {
    test('blank title is rejected', () {
      expect(ContentFormRules.validateTitle('   '), isNotNull);
      expect(ContentFormRules.validateTitle('Naruto Shippuden'), isNull);
    });

    test('release year optional but range-checked', () {
      expect(ContentFormRules.validateReleaseYear(''), isNull);
      expect(ContentFormRules.validateReleaseYear('2026'), isNull);
      expect(ContentFormRules.validateReleaseYear('1800'), isNotNull);
      expect(ContentFormRules.validateReleaseYear('9999'), isNotNull);
      expect(ContentFormRules.validateReleaseYear('twenty'), isNotNull);
    });
  });

  group('AdminScreen dashboard (server-answered role gate)', () {
    testWidgets('non-admin callers never see management tools',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        _scope(
          repository: _FakeAdminRepository(admin: false),
          child: const MaterialApp(home: AdminScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Admin access required'), findsOneWidget);
      expect(find.text('Catalog'), findsNothing);
      expect(find.text('New Title'), findsNothing);
    });

    testWidgets('admin callers get stats + catalog + tools',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        _scope(
          repository: _FakeAdminRepository(
            admin: true,
            titles: <ContentItem>[_title(id: 't-1', title: 'Cyber Blade')],
          ),
          child: const MaterialApp(home: AdminScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Admin access required'), findsNothing);
      expect(find.text('Catalog'), findsOneWidget);
      expect(find.text('New Title'), findsOneWidget);
      expect(find.text('Cyber Blade'), findsOneWidget);
      // Stat card numbers from admin_content_stats.
      expect(find.text('12'), findsOneWidget);
    });
  });

  group('ContentEditorScreen (typed repository writes)', () {
    testWidgets('non-admin gets the denied panel instead of the form',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        _scope(
          repository: _FakeAdminRepository(admin: false),
          child: const MaterialApp(home: ContentEditorScreen()),
        ),
      );
      await tester.pump();

      expect(find.text('Admin access required'), findsOneWidget);
      expect(find.byKey(const Key('admin_editor_title')), findsNothing);
    });

    testWidgets('admin create saves a draft through the repository',
        (WidgetTester tester) async {
      ContentDraft? savedDraft;

      final _CapturingAdminRepository repository =
          _CapturingAdminRepository(onCreate: (ContentDraft draft) {
        savedDraft = draft;
      });

      await tester.pumpWidget(
        _scope(
          repository: repository,
          child: const MaterialApp(home: ContentEditorScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('admin_editor_title')),
        'Cyber Blade',
      );
      await tester.pumpAndSettle();

      // The save pill sits below the fold in the test viewport.
      await tester.ensureVisible(find.byKey(const Key('admin_editor_save')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('admin_editor_save')));
      await tester.pumpAndSettle();

      expect(savedDraft, isNotNull);
      expect(savedDraft!.title, 'Cyber Blade');
      expect(find.text('Title created.'), findsOneWidget);
    });
  });
}

class _CapturingAdminRepository extends _FakeAdminRepository {
  _CapturingAdminRepository({required this.onCreate})
      : super(admin: true);

  final void Function(ContentDraft draft) onCreate;

  @override
  Future<List<ContentItem>> listAllTitles() async => const <ContentItem>[];

  @override
  Future<ContentItem> createTitle(ContentDraft draft) {
    onCreate(draft);
    return Future<ContentItem>.value(
      ContentItem(id: 'new-1', title: draft.title, type: draft.type),
    );
  }
}
