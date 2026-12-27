import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/offline_auth_cache.dart';

void main() {
  group('OfflineAuthCache password verifier', () {
    test('accepts the same password without storing plaintext', () {
      const password = 'Correct-Horse-Battery-42!';
      final hash = OfflineAuthCache.hashPassword(password);

      expect(hash, isNot(contains(password)));
      expect(OfflineAuthCache.verifyPassword(password, hash), isTrue);
    });

    test('rejects an incorrect password', () {
      final hash = OfflineAuthCache.hashPassword('first-password');

      expect(OfflineAuthCache.verifyPassword('wrong-password', hash), isFalse);
    });

    test('rejects malformed hashes safely', () {
      expect(OfflineAuthCache.verifyPassword('any-password', 'not-a-bcrypt-hash'), isFalse);
    });
  });
}
