/// Pure decisions for the email-verification gate.
///
/// The server owns the real policy (`email_verification_required_for_me`
/// already accounts for the dormant flag, the grandfather list and
/// `email_confirmed_at`). This class only turns that verdict into a
/// routing decision, so the rule is unit-testable without Supabase.
class VerificationRouting {
  const VerificationRouting._();

  /// A sign-in stops at /verify only when a session was created AND the
  /// server says this account must confirm its email. Grandfathered
  /// users get `false` from the server and continue normally.
  static bool mustVerify({
    required bool serverGuardRequiresVerification,
    required bool hasSession,
  }) {
    return hasSession && serverGuardRequiresVerification;
  }

  /// Plain, actionable copy: what happened and what to do next.
  static String messageFor(String email) =>
      'We sent a verification link to $email. Open it, then sign in again.';
}
