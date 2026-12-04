import 'package:supabase_flutter/supabase_flutter.dart';

/// Authentication foundation for StreamX.
///
/// This is the single seam every feature uses for auth. It never leaks the
/// raw `GoTrueClient` into feature code, so the backing provider (Supabase)
/// can evolve without touching UI or business logic.
///
/// No auth UI / routing decisions are wired yet — those arrive with the
/// auth feature phase. This repository only exposes the foundation.
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  /// `true` when a session exists locally (also valid while offline —
  /// go_true persists the session on the device).
  bool get isSignedIn => _client.auth.currentSession != null;

  Session? get session => _client.auth.currentSession;

  User? get user => _client.auth.currentUser;

  /// Emits every auth event: signed in, signed out, token refreshed, etc.
  /// The auth feature phase will map this to a `AuthState` controller.
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  /// Signs in with email + password.
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) {
    return _client.auth
        .signInWithPassword(email: email, password: password);
  }

  // SECURITY: dead OAuth/deep-link path removed. Social login is disabled;
  // re-enable only with verified App Links / Universal Links and PKCE review.

  /// Registers a new account. [userData] is stored as `user_metadata`
  /// (e.g. display name for the Profile screen later).
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    Map<String, dynamic>? userData,
  }) {
    return _client.auth.signUp(
      email: email,
      password: password,
      data: userData,
    );
  }

  /// Sends the password-reset email through Supabase Auth.
  Future<void> sendPasswordReset(String email) {
    return _client.auth.resetPasswordForEmail(email);
  }

  /// Signs out and clears the stored session from the device.
  Future<void> signOut() {
    return _client.auth.signOut();
  }
}
