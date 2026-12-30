import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/company_backup_crypto.dart';

void main() {
  group('CompanyBackupCrypto', () {
    test('encrypts and decrypts a backup payload', () {
      final plaintext = utf8.encode('{"companyId":"company-a","rows":[1,2,3]}');
      final encrypted = CompanyBackupCrypto.encryptBytes(
        plaintext,
        passphrase: 'correct horse battery staple',
      );

      expect(utf8.decode(encrypted), isNot(contains('company-a')));
      expect(
        CompanyBackupCrypto.decryptBytes(
          encrypted,
          passphrase: 'correct horse battery staple',
        ),
        orderedEquals(plaintext),
      );
    });

    test('rejects a wrong passphrase before decryption', () {
      final encrypted = CompanyBackupCrypto.encryptBytes(
        utf8.encode('sensitive archive'),
        passphrase: 'correct horse battery staple',
      );

      expect(
        () => CompanyBackupCrypto.decryptBytes(
          encrypted,
          passphrase: 'incorrect password phrase',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects modified ciphertext or authentication metadata', () {
      final encrypted = CompanyBackupCrypto.encryptBytes(
        utf8.encode('sensitive archive'),
        passphrase: 'correct horse battery staple',
      );
      final envelope = jsonDecode(utf8.decode(encrypted)) as Map<String, dynamic>;
      final ciphertext = base64Decode(envelope['ciphertext'] as String);
      ciphertext[0] ^= 1;
      envelope['ciphertext'] = base64Encode(ciphertext);

      expect(
        () => CompanyBackupCrypto.decryptBytes(
          utf8.encode(jsonEncode(envelope)),
          passphrase: 'correct horse battery staple',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unsupported or malformed envelope versions', () {
      final encrypted = CompanyBackupCrypto.encryptBytes(
        utf8.encode('archive'),
        passphrase: 'correct horse battery staple',
      );
      final envelope = jsonDecode(utf8.decode(encrypted)) as Map<String, dynamic>;
      envelope['version'] = 99;

      expect(
        () => CompanyBackupCrypto.decryptBytes(
          utf8.encode(jsonEncode(envelope)),
          passphrase: 'correct horse battery staple',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('requires a strong minimum passphrase length', () {
      expect(
        () => CompanyBackupCrypto.encryptBytes(
          utf8.encode('archive'),
          passphrase: 'short',
        ),
        throwsArgumentError,
      );
    });
  });
}
