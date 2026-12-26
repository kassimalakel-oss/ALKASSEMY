// lib/services/encryption_service.dart
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class EncryptionService {
  static final EncryptionService _instance = EncryptionService._internal();
  factory EncryptionService() => _instance;
  EncryptionService._internal();

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  late final encrypt.Key _key;
  late final encrypt.IV _iv;

  static const String _keyStorageKey = 'encryption_key';
  static const String _ivStorageKey = 'encryption_iv';

  Future<void> initialize() async {
    String? storedKey = await _secureStorage.read(key: _keyStorageKey);
    String? storedIv = await _secureStorage.read(key: _ivStorageKey);

    if (storedKey == null || storedIv == null) {
      _key = encrypt.Key.fromSecureRandom(32);
      _iv = encrypt.IV.fromSecureRandom(16);

      await _secureStorage.write(key: _keyStorageKey, value: _key.base64);
      await _secureStorage.write(key: _ivStorageKey, value: _iv.base64);
    } else {
      _key = encrypt.Key.fromBase64(storedKey);
      _iv = encrypt.IV.fromBase64(storedIv);
    }
  }

  String encryptText(String plainText) {
    final encrypter = encrypt.Encrypter(encrypt.AES(_key));
    final encrypted = encrypter.encrypt(plainText, iv: _iv);
    return encrypted.base64;
  }

  String decryptText(String encryptedText) {
    final encrypter = encrypt.Encrypter(encrypt.AES(_key));
    final encrypted = encrypt.Encrypted.fromBase64(encryptedText);
    final decrypted = encrypter.decrypt(encrypted, iv: _iv);
    return decrypted;
  }

  Map<String, dynamic> encryptSensitiveData(Map<String, dynamic> data) {
    final sensitiveFields = [
      'card_number',
      'bank_account',
      'iban',
      'passport',
      'national_id'
    ];
    final encryptedData = <String, dynamic>{};

    for (var entry in data.entries) {
      if (sensitiveFields.contains(entry.key) && entry.value is String) {
        encryptedData[entry.key] = encryptText(entry.value);
      } else {
        encryptedData[entry.key] = entry.value;
      }
    }
    return encryptedData;
  }

  Map<String, dynamic> decryptSensitiveData(Map<String, dynamic> data) {
    final sensitiveFields = [
      'card_number',
      'bank_account',
      'iban',
      'passport',
      'national_id'
    ];
    final decryptedData = <String, dynamic>{};

    for (var entry in data.entries) {
      if (sensitiveFields.contains(entry.key) && entry.value is String) {
        try {
          decryptedData[entry.key] = decryptText(entry.value);
        } catch (e) {
          decryptedData[entry.key] = entry.value;
        }
      } else {
        decryptedData[entry.key] = entry.value;
      }
    }
    return decryptedData;
  }

  String hashPassword(String password) {
    final salt = _generateSalt();
    final saltedPassword = password + salt;
    final bytes = utf8.encode(saltedPassword);
    final hash = sha256.convert(bytes);
    return '${hash.toString()}:$salt';
  }

  bool verifyPassword(String password, String hashedPassword) {
    final parts = hashedPassword.split(':');
    if (parts.length != 2) return false;

    final hash = parts[0];
    final salt = parts[1];
    final saltedPassword = password + salt;
    final bytes = utf8.encode(saltedPassword);
    final computedHash = sha256.convert(bytes);

    return computedHash.toString() == hash;
  }

  String _generateSalt() {
    final random = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Url.encode(saltBytes);
  }

  String encryptObject(Map<String, dynamic> object) {
    final jsonString = jsonEncode(object);
    return encryptText(jsonString);
  }

  Map<String, dynamic> decryptObject(String encryptedObject) {
    final jsonString = decryptText(encryptedObject);
    return jsonDecode(jsonString);
  }

  String generateOTP({int length = 6}) {
    final random = Random.secure();
    String otp = '';
    for (int i = 0; i < length; i++) {
      otp += random.nextInt(10).toString();
    }
    return otp;
  }

  String generateAppToken(String userId, String companyId) {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final data = '$userId:$companyId:$timestamp';
    final bytes = utf8.encode(data);
    final signature = Hmac(sha256, utf8.encode('ALQASEMYSOFT_SECRET_KEY_2024'))
        .convert(bytes);
    final token =
        '${base64Url.encode(bytes)}.${base64Url.encode(signature.bytes)}';
    return token;
  }

  bool verifyAppToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 2) return false;

      final dataBytes = base64Url.decode(parts[0]);
      final signatureBytes = base64Url.decode(parts[1]);

      final expectedSignature =
          Hmac(sha256, utf8.encode('ALQASEMYSOFT_SECRET_KEY_2024'))
              .convert(dataBytes);

      return signatureBytes.join() == expectedSignature.bytes.join();
    } catch (e) {
      return false;
    }
  }
}
