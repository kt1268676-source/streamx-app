/// Shared validation helpers for the auth feature.
///
/// Pure functions so the screens stay logic-free and both screens use the
/// exact same rules (single source of truth, no duplication).
library;

const String _emailSource = r'^[^@\s]+@[^@\s]+\.[^@\s]+$';

final RegExp emailPattern = RegExp(_emailSource);

String? validateEmail(String? value) {
  if (value == null || !emailPattern.hasMatch(value.trim())) {
    return 'Enter a valid email address';
  }
  return null;
}

String? validatePassword(String? value, {int minLength = 12}) {
  if (value == null || value.length < minLength) {
    return 'Password must be at least $minLength characters';
  }
  // SECURITY (SA-017): enforce complexity client-side as UX; the Supabase
  // auth provider must be configured with the same minimum server-side.
  if (!value.contains(RegExp(r'[a-z]'))) {
    return 'Include a lowercase letter';
  }
  if (!value.contains(RegExp(r'[A-Z]'))) {
    return 'Include an uppercase letter';
  }
  if (!value.contains(RegExp(r'[0-9]'))) {
    return 'Include a number';
  }
  if (!value.contains(RegExp(r'[^A-Za-z0-9]'))) {
    return 'Include a special character';
  }
  return null;
}

String? validatePasswordConfirmation(String? value, String password) {
  if (value == null || value != password) {
    return 'Passwords do not match';
  }
  return null;
}
