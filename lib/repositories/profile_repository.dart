import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/domain/user_profile.dart';
import 'base_repository.dart';

/// Reads/updates the signed-in user's `profiles` row.
///
/// Creation is handled server-side (trigger on `auth.users`), so this
/// repository only reads and later phases will add narrow user-owned
/// updates — enforcing the anti-abuse rules (rule 23–28).
class ProfileRepository {
  ProfileRepository({required SupabaseClient client})
      : _client = client,
        _base = BaseRepository(client);

  final SupabaseClient _client;
  final BaseRepository _base;

  static const String table = 'profiles';

  /// Loads the profile row for [userId]. Throws (e.g. when the SQL schema
  /// is not applied yet) so callers can fall back to auth metadata.
  Future<UserProfile> getProfile(String userId) async {
    final Map<String, dynamic>? row = await _base.first(
      table,
      filters: {'id': userId},
    );

    if (row == null) {
      // Row missing (trigger not applied?). Derive from auth metadata.
      final User? user = _client.auth.currentUser;
      if (user == null || user.id != userId) {
        throw StateError('Profile $userId not found and no matching session.');
      }
      return UserProfile.fromUser(user);
    }
    return UserProfile.fromMap(row);
  }
}
