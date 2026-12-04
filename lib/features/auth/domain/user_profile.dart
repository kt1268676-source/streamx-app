import 'package:supabase_flutter/supabase_flutter.dart';

/// Basic user account/profile structure for StreamX.
///
/// Source of truth is the `profiles` table (see supabase/schema/
/// 001_profiles.sql). The row is created server-side by a trigger when a
/// user signs up, so the client never inserts profiles directly and can
/// never grant itself coins or premium time (RLS + column grants).
class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    this.displayName,
    this.avatarUrl,
    this.coins = 0,
    this.premiumUntil,
    required this.createdAt,
  });

  final String id;
  final String email;
  final String? displayName;
  final String? avatarUrl;

  /// Wallet balance (Supabase-backed: coins and daily rewards live
  /// server-side, never in local storage).
  final int coins;

  /// Premium access window — `isPremium` is the single gate used across
  /// the app (Phase 6 consumes this).
  final DateTime? premiumUntil;

  final DateTime createdAt;

  bool get isPremium {
    final DateTime? until = premiumUntil;
    return until != null && until.isAfter(DateTime.now());
  }

  String get initials {
    final String source = displayName?.trim().isNotEmpty == true
        ? displayName!.trim()
        : email;
    return source
        .split(RegExp(r'[\s@._]+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
  }

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'] as String,
      email: (map['email'] as String?) ?? '',
      displayName: map['display_name'] as String?,
      avatarUrl: map['avatar_url'] as String?,
      coins: (map['coins'] as int?) ?? 0,
      premiumUntil: _parseDate(map['premium_until']),
      createdAt: _parseDate(map['created_at']) ?? DateTime.now(),
    );
  }

  /// Fallback when the `profiles` row does not exist yet (e.g. SQL trigger
  /// not applied): derive the basics from Supabase auth metadata.
  factory UserProfile.fromUser(User user) {
    final Map<String, dynamic> meta = user.userMetadata ?? const {};
    return UserProfile(
      id: user.id,
      email: user.email ?? '',
      displayName: meta['display_name'] as String?,
      avatarUrl: meta['avatar_url'] as String?,
      createdAt: DateTime.parse(
        user.createdAt.isEmpty ? DateTime.now().toIso8601String() : user.createdAt,
      ),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
