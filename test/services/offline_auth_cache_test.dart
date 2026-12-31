import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/offline_auth_cache.dart';

class _MemoryOfflineAuthStorage implements OfflineAuthStorage {
  String? value;

  @override
  Future<String?> read({required String key}) async => value;

  @override
  Future<void> write({required String key, required String value}) async {
    this.value = value;
  }

  @override
  Future<void> delete({required String key}) async {
    value = null;
  }

  void ageSnapshot(Duration age) {
    final record = Map<String, dynamic>.from(jsonDecode(value!) as Map);
    record['saved_at'] =
        DateTime.now().toUtc().subtract(age).toIso8601String();
    value = jsonEncode(record);
  }
}

const _email = 'owner@example.com';
const _userId = 'user-1';
const _companyId = 'company-1';
const _profile = <String, dynamic>{
  'id': _userId,
  'company_id': _companyId,
  'is_active': true,
  'role_id': 'role-1',
};

Future<void> _save(
  OfflineAuthCache cache, {
  String password = 'old-password',
}) {
  return cache.save(
    email: _email,
    password: password,
    userId: _userId,
    companyId: _companyId,
    profile: _profile,
    role: 'admin',
    permissions: const ['dashboard.view', 'sales.create', 'system.owner'],
    emailConfirmed: true,
  );
}

void main() {
  group('OfflineAuthCache identity and lifecycle', () {
    late _MemoryOfflineAuthStorage storage;
    late OfflineAuthCache cache;

    setUp(() {
      storage = _MemoryOfflineAuthStorage();
      cache = OfflineAuthCache.forTesting(storage);
    });

    test('restores the snapshot for the same user and company', () async {
      await _save(cache);

      final restored = await cache.readForIdentity(
        expectedUserId: _userId,
        expectedEmail: _email,
        expectedCompanyId: _companyId,
      );

      expect(restored, isNotNull);
      expect(restored!['user_id'], _userId);
      expect(restored['company_id'], _companyId);
      expect(restored['permissions'], ['dashboard.view', 'sales.create']);
      expect(await cache.verify(_email, 'old-password'), isTrue);
    });

    test('rejects a profile whose user id differs from the snapshot user', () async {
      await _save(cache);
      final record = Map<String, dynamic>.from(jsonDecode(storage.value!) as Map);
      final profile = Map<String, dynamic>.from(record['profile'] as Map);
      profile['id'] = 'different-user';
      record['profile'] = profile;
      storage.value = jsonEncode(record);

      expect(await cache.read(), isNull);
      expect(
        await cache.readForIdentity(
          expectedUserId: _userId,
          expectedEmail: _email,
          expectedCompanyId: _companyId,
        ),
        isNull,
      );
    });

    test('rejects another user and another company', () async {
      await _save(cache);

      expect(
        await cache.readForIdentity(
          expectedUserId: 'different-user',
          expectedEmail: _email,
          expectedCompanyId: _companyId,
        ),
        isNull,
      );
      expect(
        await cache.readForIdentity(
          expectedUserId: _userId,
          expectedEmail: _email,
          expectedCompanyId: 'different-company',
        ),
        isNull,
      );
    });

    test('rejects an online snapshot update with a mismatched profile user', () async {
      await _save(cache);

      await cache.updateSnapshot(
        userId: _userId,
        companyId: _companyId,
        profile: const {
          'id': 'different-user',
          'company_id': _companyId,
          'is_active': true,
        },
        role: 'admin',
        permissions: const ['dashboard.view'],
        emailConfirmed: true,
      );

      final restored = await cache.read();
      expect(restored, isNotNull);
      expect(restored!['permissions'], ['dashboard.view', 'sales.create']);
      expect(await cache.verify(_email, 'old-password'), isTrue);
    });

    test('rejects expired snapshots and renews them after online refresh',
        () async {
      await _save(cache);
      storage.ageSnapshot(OfflineAuthCache.maxSnapshotAge +
          const Duration(seconds: 1));

      expect(await cache.read(), isNull);
      expect(await cache.verify(_email, 'old-password'), isFalse);

      // AuthService calls updateSnapshot only after server revalidation has
      // succeeded. This must renew the timestamp without changing the verifier.
      await cache.updateSnapshot(
        userId: _userId,
        companyId: _companyId,
        profile: _profile,
        role: 'admin',
        permissions: const ['dashboard.view', 'sales.create'],
        emailConfirmed: true,
      );

      expect(await cache.read(), isNotNull);
      expect(await cache.verify(_email, 'old-password'), isTrue);
    });

    test('successful online sign-in rotates the verifier to the new password',
        () async {
      await _save(cache);
      expect(await cache.verify(_email, 'old-password'), isTrue);

      // AuthService.signIn persists the password supplied to the successful
      // Supabase sign-in via save(password: password).
      await _save(cache, password: 'new-password');

      expect(await cache.verify(_email, 'new-password'), isTrue);
      expect(await cache.verify(_email, 'old-password'), isFalse);
    });

    test('does not move a verifier into a different company', () async {
      await _save(cache);

      await cache.updateSnapshot(
        userId: _userId,
        companyId: 'different-company',
        profile: const {
          'id': _userId,
          'company_id': 'different-company',
          'is_active': true,
        },
        role: 'admin',
        permissions: const ['dashboard.view'],
        emailConfirmed: true,
      );

      expect(await cache.read(), isNull);
      expect(await cache.verify(_email, 'old-password'), isFalse);
    });
  });
}
