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
  static const Duration _maxSnapshotAge = Duration(days: 30);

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
    if (companyId.trim().isEmpty ||
        profile['company_id']?.toString() != companyId ||
        profile['is_active'] != true ||
        !emailConfirmed ||
        role.trim().isEmpty) {
      throw ArgumentError('Invalid offline authorization snapshot');
    }
    final record = <String, dynamic>{
      'version': 1,
      'email': email.trim().toLowerCase(),
      'password_hash': hashPassword(password),
      'user_id': userId,
      'company_id': companyId,
      'profile': profile,
      'role': role,
      'permissions': permissions
          .where((value) => value.trim().isNotEmpty && value != 'system.owner')
          .toSet()
          .toList()
        ..sort(),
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
    // This update is called only after a successful online authorization
    // refresh. Read the stored verifier directly so an expired snapshot can
    // be refreshed without requiring the user to sign in again.
    Map<String, dynamic>? record;
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      record = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }
    if (record == null ||
        record['version'] != 1 ||
        record['password_hash'] is! String ||
        record['user_id'] != userId) return;

    // If the server now places this user in another company, invalidate the
    // old tenant snapshot instead of leaving it available for offline unlock.
    if (record['company_id'] != companyId) {
      await _storage.delete(key: _key);
      return;
    }
    if (profile['company_id']?.toString() != companyId ||
        profile['is_active'] != true ||
        !emailConfirmed ||
        role.trim().isEmpty) return;
    record['company_id'] = companyId;
    record['profile'] = profile;
    record['role'] = role;
    record['permissions'] = permissions
        .where((value) => value.trim().isNotEmpty && value != 'system.owner')
        .toSet()
        .toList()
      ..sort();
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
          (record['user_id'] as String).trim().isEmpty ||
          record['email'] is! String ||
          (record['email'] as String).trim().isEmpty ||
          record['password_hash'] is! String ||
          record['profile'] is! Map ||
          record['company_id'] is! String ||
          (record['company_id'] as String).trim().isEmpty ||
          record['role'] is! String ||
          (record['role'] as String).trim().isEmpty ||
          record['email_confirmed'] != true ||
          record['permissions'] is! List) {
        return null;
      }

      final profile = Map<String, dynamic>.from(record['profile'] as Map);
      final companyId = record['company_id'] as String;
      if (profile['is_active'] != true ||
          profile['company_id']?.toString() != companyId) {
        return null;
      }

      final permissions = record['permissions'] as List;
      if (permissions.any((value) =>
          value is! String || value.trim().isEmpty || value == 'system.owner')) {
        return null;
      }

      final savedAt = DateTime.tryParse(record['saved_at']?.toString() ?? '');
      if (savedAt == null) return null;
      final age = DateTime.now().toUtc().difference(savedAt.toUtc());
      if (age.isNegative || age > _maxSnapshotAge) return null;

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
