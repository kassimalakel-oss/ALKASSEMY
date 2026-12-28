import 'dart:convert';

import 'package:bcrypt/bcrypt.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal storage contract so the authorization cache can be tested without
/// depending on a platform keystore or method channel.
abstract interface class OfflineAuthStorage {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

class _FlutterSecureAuthStorage implements OfflineAuthStorage {
  const _FlutterSecureAuthStorage(this.storage);

  final FlutterSecureStorage storage;

  @override
  Future<String?> read({required String key}) => storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => storage.delete(key: key);
}

/// Device-local unlock cache. Passwords are never persisted; only a salted
/// bcrypt verifier and the minimum authorization snapshot are stored in the
/// platform secure keystore.
class OfflineAuthCache {
  OfflineAuthCache._(this._storage);

  /// Test-only constructor accepting an in-memory storage implementation.
  OfflineAuthCache.forTesting(OfflineAuthStorage storage) : _storage = storage;

  static final OfflineAuthCache instance = OfflineAuthCache._(
    const _FlutterSecureAuthStorage(FlutterSecureStorage()),
  );

  static const _key = 'alqasemy.offline_auth.v1';
  static const Duration maxSnapshotAge = Duration(days: 30);

  final OfflineAuthStorage _storage;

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
    if (userId.trim().isEmpty ||
        profile['id']?.toString() != userId ||
        companyId.trim().isEmpty ||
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
    // Called after successful online authorization. It deliberately reads the
    // raw record so an expired snapshot can be renewed without changing the
    // existing password verifier.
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
        record['user_id'] != userId) {
      return;
    }

    // A tenant change invalidates the old snapshot; never carry its verifier
    // or permissions into another company.
    if (record['company_id'] != companyId) {
      await _storage.delete(key: _key);
      return;
    }
    if (profile['id']?.toString() != userId ||
        profile['company_id']?.toString() != companyId ||
        profile['is_active'] != true ||
        !emailConfirmed ||
        role.trim().isEmpty) {
      return;
    }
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
      if (profile['id']?.toString() != record['user_id'] ||
          profile['is_active'] != true ||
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
      if (age.isNegative || age > maxSnapshotAge) return null;

      return record;
    } catch (_) {
      return null;
    }
  }

  /// Returns a snapshot only when all supplied identity constraints match.
  Future<Map<String, dynamic>?> readForIdentity({
    String? expectedUserId,
    String? expectedEmail,
    String? expectedCompanyId,
  }) async {
    final record = await read();
    if (record == null ||
        (expectedUserId != null && record['user_id'] != expectedUserId) ||
        (expectedEmail != null &&
            record['email'] != expectedEmail.trim().toLowerCase()) ||
        (expectedCompanyId != null &&
            record['company_id'] != expectedCompanyId)) {
      return null;
    }
    return record;
  }

  Future<bool> verify(String email, String password) async {
    final record = await readForIdentity(expectedEmail: email);
    if (record == null) return false;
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
