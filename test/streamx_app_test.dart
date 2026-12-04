import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:streamx/app/streamx_app.dart';
import 'package:streamx/core/providers/backend_providers.dart';
import 'package:streamx/features/auth/application/auth_controller.dart';
import 'package:streamx/features/auth/domain/user_profile.dart';
import 'package:streamx/features/auth/presentation/auth_screen.dart';
import 'package:streamx/features/auth/presentation/sign_up_screen.dart';
import 'package:streamx/features/premium/presentation/premium_screen.dart';
import 'package:streamx/features/rewards/presentation/rewards_screen.dart';
import 'package:streamx/features/splash/presentation/splash_screen.dart';

/// Root [AuthController] replacement for tests: always signed-in with a
/// fixed profile so shell flows can be tested without a live backend.
class _FixedSignedInController extends AuthController {
  @override
  AuthStatus build() {
    return AuthSignedIn(
      profile: UserProfile(
        id: 'test-user-id',
        email: 'keshav@streamx.test',
        displayName: 'Keshav',
        createdAt: DateTime(2026, 11, 1),
      ),
    );
  }

  @override
  Future<void> signOut() async {}
}

ProviderScope _app({required bool signedIn}) {
  return ProviderScope(
    overrides: [
      backendReadyProvider.overrideWithValue(false),
      if (signedIn)
        authControllerProvider.overrideWith(_FixedSignedInController.new),
    ],
    child: const StreamXApp(),
  );
}

void main() {
  testWidgets(
    'Unauthenticated flow: splash gates into the Sign In screen',
    (WidgetTester tester) async {
      await tester.pumpWidget(_app(signedIn: false));

      // Splash is the initial route.
      expect(find.byType(SplashScreen), findsOneWidget);

      // Let the brand animation play and the splash navigate; the auth
      // redirect must land on the sign-in area.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign In'), findsWidgets);
      expect(find.text('Create account'), findsOneWidget);

      // Invalid credentials show inline validation errors, no submit.
      await tester.enterText(
        find.byType(TextFormField).first,
        'not-an-email',
      );
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address'), findsOneWidget);
    },
  );

  testWidgets(
    'Authenticated flow: shell with 5 tabs renders, tabs switch, details push works',
    (WidgetTester tester) async {
      await tester.pumpWidget(_app(signedIn: true));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Bottom-nav shell labels (Stitch nav: Home/Manga/Explore/Rewards/
      // Profile — Home is also the placeholder title).
      expect(find.text('Home'), findsWidgets);
      expect(find.text('Manga'), findsWidgets);
      expect(find.text('Explore'), findsWidgets);
      expect(find.text('Rewards'), findsWidgets);
      expect(find.text('Profile'), findsWidgets);

      // Real home screen with the backend-not-configured banner (the
      // test suite runs with the Supabase project unlinked).
      expect(find.textContaining('Backend not configured'), findsWidgets);

      // Tab switching keeps the shell alive.
      await tester.tap(find.text('Rewards').last);
      await tester.pumpAndSettle();
      // Real Rewards screen (Phase 9): wallet card renders the signed-in
      // profile balance and, with the backend off, the setup panel.
      expect(find.byType(RewardsScreen), findsOneWidget);
      expect(find.text('KuroCoins'), findsWidgets);
      expect(find.text('Daily rewards need a backend'), findsOneWidget);

      // Explore tab renders the browse hub (Stitch explore design).
      await tester.tap(find.text('Explore').last);
      await tester.pumpAndSettle();
      expect(find.text('Browse by Dimension'), findsOneWidget);

      // Premium is no longer a shell tab — it is pushed from the VIP
      // banners. Verify the standalone route still renders.
      final BuildContext exploreContext =
          tester.element(find.text('Browse by Dimension'));
      // ignore: use_build_context_synchronously
      exploreContext.push('/premium');
      // Premium renders looping motion (crown float + gold shimmer) that
      // never settles — pump a fixed duration instead of pumpAndSettle.
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PremiumScreen), findsOneWidget);
      expect(find.text('KuroCoins'), findsWidgets);
      expect(find.text('VIP needs a connected backend'), findsOneWidget);

      // Details route renders the real screen; with the backend off it
      // degrades to the setup banner for /title/some-title-id.
      final BuildContext context = tester.element(find.byType(PremiumScreen));
      // ignore: use_build_context_synchronously
      context.push('/title/some-title-id');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('to load details'),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'Authenticated profile tab shows account panel with sign out',
    (WidgetTester tester) async {
      await tester.pumpWidget(_app(signedIn: true));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();

      expect(find.text('Keshav'), findsOneWidget);
      expect(find.text('KuroCoins'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    },
  );

  testWidgets(
    'Sign up screen validates passwords before any backend call',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SignUpScreen()),
        ),
      );

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'keshav@streamx.test',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'hunter2',
      );
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'hunter3',
      );
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      expect(find.text('Passwords do not match'), findsOneWidget);
    },
  );
}
