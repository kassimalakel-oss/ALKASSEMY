import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;

/// Versioned, password-recoverable archive encryption.
///
/// AES-256-CBC is combined with HMAC-SHA256 using Encrypt-then-MAC.
/// PBKDF2-HMAC-SHA256 derives independent encryption and authentication keys.
/// The passphrase is never persisted by this class.
class CompanyBackupCrypto {
  CompanyBackupCrypto._();

  static const String format = 'alqasemy-company-backup-encrypted';
  static const int version = 1;
  static const int iterations = 210000;
  static const int _saltLength = 16;
  static const int _ivLength = 16;
  static const int _keyLength = 64;

  static Uint8List encryptBytes(
    List<int> plaintext, {
    required String passphrase,
  }) {
    _validatePassphrase(passphrase);
    final random = Random.secure();
    final salt = List<int>.generate(_saltLength, (_) => random.nextInt(256));
    final ivBytes = List<int>.generate(_ivLength, (_) => random.nextInt(256));
    final keys = _pbkdf2(utf8.encode(passphrase), salt, iterations, _keyLength);
    final encryptionKey = encrypt.Key(Uint8List.fromList(keys.sublist(0, 32)));
    final iv = encrypt.IV(Uint8List.fromList(ivBytes));
    final ciphertext = encrypt.Encrypter(
      encrypt.AES(encryptionKey, mode: encrypt.AESMode.cbc),
    ).encryptBytes(plaintext, iv: iv).bytes;

    final saltText = base64Encode(salt);
    final ivText = base64Encode(ivBytes);
    final ciphertextText = base64Encode(ciphertext);
    final macInput = _macInput(saltText, ivText, ciphertextText);
    final mac = Hmac(sha256, keys.sublist(32, 64))
        .convert(macInput)
        .bytes;

    final envelope = <String, Object>{
      'format': format,
      'version': version,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': iterations,
      'cipher': 'AES-256-CBC-PKCS7',
      'salt': saltText,
      'iv': ivText,
      'ciphertext': ciphertextText,
      'mac': base64Encode(mac),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  static Uint8List decryptBytes(
    List<int> encryptedBytes, {
    required String passphrase,
  }) {
    _validatePassphrase(passphrase);
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(encryptedBytes));
    } on FormatException {
      throw const FormatException('ملف النسخة المشفرة غير صالح.');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != format ||
        decoded['version'] != version ||
        decoded['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        decoded['iterations'] != iterations ||
        decoded['cipher'] != 'AES-256-CBC-PKCS7') {
      throw const FormatException('صيغة النسخة المشفرة أو إصدارها غير مدعوم.');
    }

    late final List<int> salt;
    late final List<int> ivBytes;
    late final List<int> ciphertext;
    late final List<int> suppliedMac;
    try {
      salt = base64Decode(decoded['salt'] as String);
      ivBytes = base64Decode(decoded['iv'] as String);
      ciphertext = base64Decode(decoded['ciphertext'] as String);
      suppliedMac = base64Decode(decoded['mac'] as String);
    } on Object {
      throw const FormatException('بيانات التشفير داخل الملف غير صالحة.');
    }
    if (salt.length != _saltLength ||
        ivBytes.length != _ivLength ||
        ciphertext.isEmpty ||
        ciphertext.length % 16 != 0 ||
        suppliedMac.length != 32) {
      throw const FormatException('أطوال بيانات التشفير غير صالحة.');
    }

    final keys = _pbkdf2(utf8.encode(passphrase), salt, iterations, _keyLength);
    final macInput = _macInput(
      base64Encode(salt),
      base64Encode(ivBytes),
      base64Encode(ciphertext),
    );
    final expectedMac = Hmac(sha256, keys.sublist(32, 64))
        .convert(macInput)
        .bytes;
    if (!_constantTimeEquals(expectedMac, suppliedMac)) {
      throw const FormatException(
        'تعذر التحقق من النسخة: كلمة المرور خاطئة أو الملف تم تعديله.',
      );
    }

    try {
      final encrypter = encrypt.Encrypter(
        encrypt.AES(
          encrypt.Key(Uint8List.fromList(keys.sublist(0, 32))),
          mode: encrypt.AESMode.cbc,
        ),
      );
      return Uint8List.fromList(
        encrypter.decryptBytes(
          encrypt.Encrypted(Uint8List.fromList(ciphertext)),
          iv: encrypt.IV(Uint8List.fromList(ivBytes)),
        ),
      );
    } on Object {
      throw const FormatException('فشل فك تشفير النسخة بعد التحقق من سلامتها.');
    }
  }

  static void _validatePassphrase(String passphrase) {
    if (passphrase.length < 12) {
      throw ArgumentError('يجب أن تتكون كلمة مرور النسخة من 12 محرفًا على الأقل.');
    }
  }

  static List<int> _macInput(String salt, String iv, String ciphertext) =>
      utf8.encode('$format|$version|$iterations|$salt|$iv|$ciphertext');

  static List<int> _pbkdf2(
    List<int> password,
    List<int> salt,
    int rounds,
    int outputLength,
  ) {
    final hmac = Hmac(sha256, password);
    final output = <int>[];
    final blocks = (outputLength / 32).ceil();
    for (var block = 1; block <= blocks; block++) {
      final counter = [
        (block >> 24) & 0xff,
        (block >> 16) & 0xff,
        (block >> 8) & 0xff,
        block & 0xff,
      ];
      var u = hmac.convert([...salt, ...counter]).bytes;
      final accumulator = List<int>.from(u);
      for (var round = 1; round < rounds; round++) {
        u = hmac.convert(u).bytes;
        for (var i = 0; i < accumulator.length; i++) {
          accumulator[i] ^= u[i];
        }
      }
      output.addAll(accumulator);
    }
    return output.sublist(0, outputLength);
  }

  static bool _constantTimeEquals(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    var difference = 0;
    for (var i = 0; i < left.length; i++) {
      difference |= left[i] ^ right[i];
    }
    return difference == 0;
  }
}
