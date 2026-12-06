import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/backend_providers.dart';
import '../../../repositories/auth_repository.dart';
import '../domain/user_profile.dart';
import '../domain/verification_routing.dart';

/// Email that must be verified before the app lets the user in.
/// Set by the auth layer (never by widgets); the router sends the user
/// to /verify while it is non-null. Existing/grandfathered accounts and
/// verified accounts keep it null and continue normally.
final NotifierProvider<PendingVerificationEmail, String?>
    pendingVerificationEmailProvider =
    NotifierProvider<PendingVerificationEmail, String?>(
  PendingVerificationEmail.new,
);

class PendingVerificationEmail extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? email) => state = email;
}

/// Full auth lifecycle state exposed to the UI.
///
/// Kept separate from the [AuthRepository] (raw Supabase I/O) so widgets
/// never touch the backend directly (separation of concerns).
sealed class AuthStatus {
  const AuthStatus();
}

/// Restoring a persisted session (app restart).
final class AuthUnknown extends AuthStatus {
  const AuthUnknown();
}

final class AuthSignedOut extends AuthStatus {
  const AuthSignedOut();
}

final class AuthSignedIn extends AuthStatus {
  const AuthSignedIn({this.profile});

  /// Non-null once the `profiles` row (or auth metadata fallback) loaded.
  final UserProfile? profile;
}

/// Result state of a one-shot auth action (submit buttons).
sealed class AuthSubmitState {
  const AuthSubmitState();
}

final class AuthSubmitIdle extends AuthSubmitState {
  const AuthSubmitIdle();
}

final class AuthSubmitting extends AuthSubmitState {
  const AuthSubmitting();
}

final class AuthSubmitSuccess extends AuthSubmitState {
  const AuthSubmitSuccess({this.info});
  final String? info;
}

final class AuthSubmitFailure extends AuthSubmitState {
  const AuthSubmitFailure({required this.message});
  final String message;
}

/// Watches Supabase auth changes and mirrors them into [AuthStatus].
///
/// Session persistence is handled by the Supabase client itself (go_true
/// stores the session on the device), so a restart restores the session
/// and the first `initialSession` event produces [AuthSignedIn] again.
class AuthController extends Notifier<AuthStatus> {
  @override
  AuthStatus build() {
    if (!ref.watch(backendReadyProvider)) {
      return const AuthSignedOut();
    }

    final AuthRepository auth = ref.watch(authRepositoryProvider);

    // go_true emits `initialSession` on subscribe — covers session restore.
    final StreamSubscription<AuthStatus> subscription =
        auth.authStateChanges
            .asyncMap((AuthState event) => _resolve(event))
            .listen((AuthStatus status) => state = status);
    ref.onDispose(subscription.cancel);

    return const AuthUnknown();
  }

  Future<AuthStatus> _resolve(AuthState event) async {
    final AuthRepository auth = ref.read(authRepositoryProvider);
    final Session? session = event.session;
    if (session == null) return const AuthSignedOut();

    try {
      // A freshly signed-in post-migration account must confirm its email
      // before it is allowed into the app. The server RPC says whether this
      // account is subject to the rule (grandfathered users are exempt).
      final bool guard = await auth.isEmailVerificationRequired();
      if (VerificationRouting.mustVerify(
        serverGuardRequiresVerification: guard,
        hasSession: true,
      )) {
        ref
            .read(pendingVerificationEmailProvider.notifier)
            .set(session.user.email ?? '');
        await auth.signOut();
        return const AuthSignedOut();
      }
      ref.read(pendingVerificationEmailProvider.notifier).set(null);

      return AuthSignedIn(
        profile: await profiles(session),
      );
    } on Object {
      // Profile row missing/unreachable — still signed in with metadata.
      return AuthSignedIn(profile: UserProfile.fromUser(session.user));
    }
  }

  Future<UserProfile> profiles(Session session) {
    return ref.read(profileRepositoryProvider).getProfile(session.user.id);
  }

  /// Re-fetches the `profiles` row and pushes it app-wide (any screen
  /// watching [authControllerProvider] rebuilds with the fresh coin
  /// balance / premium state). Used after SERVER-SIDE coin mutations
  /// — e.g. the daily-reward claim whose credit happens inside its RPC.
  ///
  /// Failure keeps the current state (never signs the user out).
  Future<void> refreshProfile() async {
    final Session? session = ref.read(authRepositoryProvider).session;
    if (session == null) return;
    try {
      state = AuthSignedIn(profile: await profiles(session));
    } on Object {
      // Server hiccup — keep the previous (possibly stale-cached) state.
    }
  }

  /// Signs the user out; the auth stream flips state to AuthSignedOut and
  /// the router redirects to the auth screen.
  Future<void> signOut() {
    ref.read(pendingVerificationEmailProvider.notifier).set(null);
    return ref.read(authRepositoryProvider).signOut();
  }
}

/// One-shot auth actions (sign in / sign up / password reset) with
/// loading → success/failure state management. Widgets watch this and
/// render spinners/messages; they contain no auth logic.
class AuthSubmitController extends Notifier<AuthSubmitState> {
  @override
  AuthSubmitState build() => const AuthSubmitIdle();

  void reset() => state = const AuthSubmitIdle();

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    state = const AuthSubmitting();
    try {
      final AuthRepository auth = ref.read(authRepositoryProvider);
      final AuthResponse response = await auth.signInWithPassword(
        email: email,
        password: password,
      );
      final bool guard = await auth.isEmailVerificationRequired();
      if (VerificationRouting.mustVerify(
        serverGuardRequiresVerification: guard,
        hasSession: response.session != null,
      )) {
        final String address = response.session?.user.email ?? email;
        ref.read(pendingVerificationEmailProvider.notifier).set(address);
        await auth.signOut();
        state = AuthSubmitSuccess(
          info: VerificationRouting.messageFor(address),
        );
        return true;
      }
      state = const AuthSubmitSuccess();
      return true;
    } on StateError {
      state = const AuthSubmitFailure(
        message:
            'Supabase is not configured yet. Add your project URL and '
            'anon key to .env first.',
      );
      return false;
    } on AuthException catch (error) {
      state = AuthSubmitFailure(message: _friendlyAuthMessage(error));
      return false;
    } on Object {
      state = const AuthSubmitFailure(
        message: 'Sign in failed. Check your connection and try again.',
      );
      return false;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String? displayName,
  }) async {
    state = const AuthSubmitting();
    try {
      final AuthResponse response = await ref.read(authRepositoryProvider).signUp(
            email: email,
            password: password,
            userData: <String, dynamic>{
              if (displayName != null && displayName.isNotEmpty)
                'display_name': displayName,
              'terms_accepted': 'true',
            },
          );

      // Email confirmation enabled: no session yet → park the user on
      // the verify screen instead of dumping them back to sign-in.
      if (response.session == null) {
        ref.read(pendingVerificationEmailProvider.notifier).set(email);
        state = AuthSubmitSuccess(
          info: VerificationRouting.messageFor(email),
        );
      } else {
        state = const AuthSubmitSuccess();
      }
      return true;
    } on StateError {
      state = const AuthSubmitFailure(
        message:
            'Supabase is not configured yet. Add your project URL and '
            'anon key to .env first.',
      );
      return false;
    } on AuthException catch (error) {
      state = AuthSubmitFailure(message: _friendlyAuthMessage(error));
      return false;
    } on Object {
      state = const AuthSubmitFailure(
        message: 'Sign up failed. Check your connection and try again.',
      );
      return false;
    }
  }

  /// Re-sends the signup verification link from the verify screen.
  Future<bool> resendVerification(String email) async {
    state = const AuthSubmitting();
    try {
      await ref.read(authRepositoryProvider).resendVerificationEmail(email);
      state = const AuthSubmitSuccess(
        info: 'Verification link sent again. Check your inbox.',
      );
      return true;
    } on StateError {
      state = const AuthSubmitFailure(
        message:
            'Supabase is not configured yet. Add your project URL and '
            'anon key to .env first.',
      );
      return false;
    } on AuthException catch (error) {
      state = AuthSubmitFailure(message: _friendlyAuthMessage(error));
      return false;
    } on Object {
      state = const AuthSubmitFailure(
        message: 'Could not resend the link. Check your connection and try again.',
      );
      return false;
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    state = const AuthSubmitting();
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(email);
      state = const AuthSubmitSuccess(
        info: 'Password reset link sent to your email.',
      );
      return true;
    } on StateError {
      state = const AuthSubmitFailure(
        message:
            'Supabase is not configured yet. Add your project URL and '
            'anon key to .env first.',
      );
      return false;
    } on AuthException catch (error) {
      state = AuthSubmitFailure(message: _friendlyAuthMessage(error));
      return false;
    } on Object {
      state = const AuthSubmitFailure(
        message: 'Could not send the reset email. Try again.',
      );
      return false;
    }
  }

  String _friendlyAuthMessage(AuthException error) {
    if (kDebugMode) debugPrint('[StreamX][Auth] ${error.message}');
    final String message = error.message.toLowerCase();
    if (message.contains('invalid login credentials')) {
      return 'Wrong email or password.';
    }
    if (message.contains('already registered') ||
        message.contains('already exists')) {
      return 'This email is already registered. Try signing in.';
    }
    if (message.contains('rate limit')) {
      return 'Too many attempts. Please wait a moment.';
    }
    if (message.contains('password') && message.contains('least')) {
      return error.message;
    }
    return error.message;
  }
}

final NotifierProvider<AuthController, AuthStatus> authControllerProvider =
    NotifierProvider<AuthController, AuthStatus>(AuthController.new);

final NotifierProvider<AuthSubmitController, AuthSubmitState>
    authSubmitStateProvider =
    NotifierProvider<AuthSubmitController, AuthSubmitState>(
  AuthSubmitController.new,
);

/// Convenience flag for routing/UI decisions.
final Provider<bool> isSignedInProvider = Provider<bool>((ref) {
  return ref.watch(authControllerProvider) is AuthSignedIn;
});
