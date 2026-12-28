import 'dart:convert';

import 'package:bcrypt/bcrypt.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Device-local unlock cache. Passwords are never persisted; only a salted
/// bcrypt verifier and the minimum authorization snapshot are stored in the
/// platform secure keystore.
class OfflineAuthCache {
  OfflineAuthCache._();
  static final OfflineAuthCache instance = OfflineAuthCache._();

  static const _storage = FlutterSecureStorage();
  static const _key = 'alqasemy.offline_auth.v1';

  static String hashPassword(String password) =>
      BCrypt.hashpw(password, BCrypt.gensalt());

  static bool verifyPassword(String password, String hash) {
    try {
      return BCrypt.checkpw(password, hash);
    } catch (_) {
      return false;
    }
  }

  Future<void> save({
    required String email,
    required String password,
    required String userId,
    required String companyId,
    required Map<String, dynamic> profile,
    required String role,
    required List<String> permissions,
    required bool emailConfirmed,
  }) async {
    final record = <String, dynamic>{
      'version': 1,
      'email': email.trim().toLowerCase(),
      'password_hash': hashPassword(password),
      'user_id': userId,
      'company_id': companyId,
      'profile': profile,
      'role': role,
      'permissions': permissions,
      'email_confirmed': emailConfirmed,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    };
    await _storage.write(key: _key, value: jsonEncode(record));
  }

  Future<void> updateSnapshot({
    required String userId,
    required String companyId,
    required Map<String, dynamic> profile,
    required String role,
    required List<String> permissions,
    required bool emailConfirmed,
  }) async {
    final record = await read();
    if (record == null || record['user_id'] != userId) return;
    record['company_id'] = companyId;
    record['profile'] = profile;
    record['role'] = role;
    record['permissions'] = permissions;
    record['email_confirmed'] = emailConfirmed;
    record['saved_at'] = DateTime.now().toUtc().toIso8601String();
    await _storage.write(key: _key, value: jsonEncode(record));
  }

  Future<Map<String, dynamic>?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return null;
      final value = jsonDecode(raw);
      if (value is! Map) return null;
      final record = Map<String, dynamic>.from(value);
      if (record['version'] != 1 ||
          record['user_id'] is! String ||
          record['email'] is! String ||
          record['password_hash'] is! String ||
          record['profile'] is! Map) {
        return null;
      }
      return record;
    } catch (_) {
      return null;
    }
  }

  Future<bool> verify(String email, String password) async {
    final record = await read();
    if (record == null ||
        record['email'] != email.trim().toLowerCase()) {
      return false;
    }
    return verifyPassword(password, record['password_hash'] as String);
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      // Unsupported secure storage must not prevent in-memory sign-out.
    }
  }
}
