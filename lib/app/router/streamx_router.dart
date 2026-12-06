import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/admin_screen.dart';
import '../../features/admin/presentation/content_editor_screen.dart';
import '../../features/admin/presentation/title_manager_screen.dart';
import '../../features/admin/presentation/admin_v2_tools_screen.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/sign_up_screen.dart';
import '../../features/auth/presentation/verify_screen.dart';
import '../../features/details/presentation/details_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/player/presentation/player_screen.dart';
import '../../features/live/presentation/live_screen.dart';
import '../../features/manga/presentation/manga_hub_screen.dart';
import '../../features/manga/presentation/manga_reader_screen.dart';
import '../../features/youtube/presentation/official_streams_screen.dart';
import '../../features/youtube/presentation/youtube_player_screen.dart';
import '../../features/community/presentation/request_screen.dart';
import '../../features/community/presentation/notifications_screen.dart';
import '../../features/premium/presentation/premium_screen.dart';
import '../../features/profile/presentation/legal_document_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/rewards/presentation/rewards_screen.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/shell/presentation/shell_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';

/// go_router setup for StreamX with Supabase-auth gating.
///
/// Route map:
///   /splash          → branding splash
///   /auth            → sign in   (public)
///   /signup          → sign up   (public)
///   /home | /search | /rewards | /premium | /profile → bottom nav shell
///   /title/:titleId  → anime/movie details (protected)
///   /watch/:titleId  → video player (protected)
///   /admin           → admin panel (Phase 7; admin-role guarded there)
///
/// Redirect rules: unauthenticated users are kept in the auth area,
/// authenticated users are pushed out of it. While the session is being
/// restored ([AuthUnknown]) the router stays put to avoid flicker.
class StreamXRouter {
  StreamXRouter._();

  static const String splash = '/splash';
  static const String authRoute = '/auth';
  static const String signUpRoute = '/signup';
  static const String verifyRoute = '/verify';
  static const String home = '/home';
  static const String search = '/search';
  static const String rewards = '/rewards';
  static const String premium = '/premium';
  static const String profile = '/profile';
  static const String details = '/title/:titleId';
  static const String player = '/watch/:titleId';
  static const String admin = '/admin';
  static const String adminEditor = '/admin/edit';
  static const String adminManager = '/admin/manage/:contentId';
  static const String adminV2 = '/admin/v2-tools';
  static const String live = '/live';
  static const String request = '/request';
  static const String notifications = '/notifications';
  static const String manga = '/manga';
  static const String mangaReader = '/manga-reader/:mangaId';
  static const String officialStreams = '/official-streams';
  static const String youtubePlayer = '/youtube/:videoId';
  static const String privacy = '/privacy-policy';
  static const String terms = '/terms-of-service';

  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'root');

  /// Path builders for feature code (never hand-assemble in widgets).
  static String detailsRoute(String contentId) => '/title/$contentId';

  static String adminEditorRoute(String? contentId) =>
      contentId == null ? '/admin/edit' : '/admin/edit/$contentId';

  static String adminManageRoute(String contentId) =>
      '/admin/manage/$contentId';

  static String watchRoute(String contentId, {String? episodeId}) {
    return episodeId == null ? '/watch/$contentId' : '/watch/$contentId?ep=$episodeId';
  }

  /// Push a fresh player route. A short guard absorbs the double tap that
  /// can land while an ad gate is awaiting. `push` is required here: `go`
  /// reuses the existing PlayerScreen for a new series, so its engine keeps
  /// the old title until the app is restarted.
  static DateTime? _lastWatchNavigation;
  static void goWatch(
    BuildContext context,
    String contentId, {
    String? episodeId,
  }) {
    final DateTime now = DateTime.now();
    if (_lastWatchNavigation != null &&
        now.difference(_lastWatchNavigation!).inMilliseconds < 800) {
      return;
    }
    _lastWatchNavigation = now;
    context.push(watchRoute(contentId, episodeId: episodeId));
  }
}

/// Riverpod router provider with an auth-aware redirect.
///
/// The router is refreshed whenever the auth status changes so redirect
/// decisions always act on fresh state (redirects watch the auth layer
/// never from widgets).
final Provider<GoRouter> streamXRouterProvider = Provider<GoRouter>((ref) {
  final ValueNotifier<int> refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);

  final GoRouter router = GoRouter(
    navigatorKey: StreamXRouter.rootNavigatorKey,
    initialLocation: StreamXRouter.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final AuthStatus status = ref.read(authControllerProvider);
      final String path = state.uri.path;

      // Splash navigates itself; never bounce from it.
      if (path == StreamXRouter.splash) return null;

      // Session still restoring — keep the current route.
      if (status is AuthUnknown) return null;

      // A gated account stays on /verify until the server guard stops
      // asking for confirmation (or the user goes back to sign-in).
      final String? pendingEmail =
          ref.read(pendingVerificationEmailProvider);
      final bool inVerify = path == StreamXRouter.verifyRoute;
      if (pendingEmail != null && !inVerify) return StreamXRouter.verifyRoute;
      if (pendingEmail == null && inVerify) return StreamXRouter.authRoute;

      final bool isAuthed = status is AuthSignedIn;
      final bool inAuthArea =
          path == StreamXRouter.authRoute ||
          path == StreamXRouter.signUpRoute ||
          inVerify;
      // Legal documents are public (SA-018).
      final bool isPublic =
          path == StreamXRouter.privacy || path == StreamXRouter.terms;

      if (isAuthed && inAuthArea) return StreamXRouter.home;
      if (!isAuthed && !inAuthArea && !isPublic) return StreamXRouter.authRoute;
      return null;
    },
    routes: [
      GoRoute(
        path: StreamXRouter.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: StreamXRouter.authRoute,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: StreamXRouter.signUpRoute,
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: StreamXRouter.verifyRoute,
        builder: (context, state) => VerifyScreen(
          email: state.uri.queryParameters['email'],
        ),
      ),
      GoRoute(
        path: StreamXRouter.admin,
        builder: (context, state) => const AdminScreen(),
      ),
      GoRoute(
        path: StreamXRouter.adminV2,
        builder: (context, state) => const AdminV2ToolsScreen(),
      ),
      GoRoute(
        path: StreamXRouter.live,
        builder: (context, state) => const LiveScreen(),
      ),
      GoRoute(
        path: StreamXRouter.request,
        builder: (context, state) => const RequestScreen(),
      ),
      GoRoute(
        path: StreamXRouter.notifications,
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: StreamXRouter.mangaReader,
        builder: (context, state) => MangaReaderScreen(
          mangaId: state.pathParameters['mangaId']!,
        ),
      ),
      GoRoute(
        path: StreamXRouter.officialStreams,
        builder: (context, state) => const OfficialStreamsScreen(),
      ),
      GoRoute(
        path: StreamXRouter.youtubePlayer,
        builder: (context, state) => YouTubePlayerScreen(
          videoId: state.pathParameters['videoId']!,
        ),
      ),
      GoRoute(
        path: StreamXRouter.adminEditor,
        builder: (context, state) => const ContentEditorScreen(),
      ),
      GoRoute(
        path: '/admin/edit/:contentId',
        builder: (context, state) => ContentEditorScreen(
          contentId: state.pathParameters['contentId']!,
        ),
      ),
      GoRoute(
        path: StreamXRouter.adminManager,
        builder: (context, state) => TitleManagerScreen(
          contentId: state.pathParameters['contentId']!,
        ),
      ),
      GoRoute(
        path: StreamXRouter.details,
        builder: (context, state) =>
            DetailsScreen(contentId: state.pathParameters['titleId']!),
      ),
      GoRoute(
        path: StreamXRouter.player,
        builder: (context, state) => PlayerScreen(
          key: ValueKey<String>(state.uri.toString()),
          titleId: state.pathParameters['titleId']!,
          episodeId: state.uri.queryParameters['ep'],
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            ShellScreen(shell: navigationShell),
        // Stitch nav structure: Home, Manga, Explore, Rewards, Profile.
        // Premium is no longer a tab — the VIP banners push /premium.
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: StreamXRouter.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: StreamXRouter.manga,
                builder: (context, state) => const MangaHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: StreamXRouter.search,
                builder: (context, state) => const SearchScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: StreamXRouter.rewards,
                builder: (context, state) => const RewardsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: StreamXRouter.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: StreamXRouter.premium,
        builder: (context, state) => const PremiumScreen(),
      ),
      GoRoute(
        path: StreamXRouter.privacy,
        builder: (context, state) =>
            const LegalDocumentScreen(documentType: LegalDocumentType.privacy),
      ),
      GoRoute(
        path: StreamXRouter.terms,
        builder: (context, state) =>
            const LegalDocumentScreen(documentType: LegalDocumentType.terms),
      ),
    ],
  );

  ref.onDispose(refresh.dispose);
  return router;
});
