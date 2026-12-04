import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Secure Supabase auth persistence using Android Keystore / iOS Keychain
/// instead of the default SharedPreferences-backed session storage.
final class SecureAuthStorage extends LocalStorage {
  SecureAuthStorage({required this.persistSessionKey});

  final String persistSessionKey;
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async =>
      (await _storage.read(key: persistSessionKey)) != null;

  @override
  Future<String?> accessToken() => _storage.read(key: persistSessionKey);

  @override
  Future<void> removePersistedSession() =>
      _storage.delete(key: persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(
        key: persistSessionKey,
        value: persistSessionString,
      );
}
