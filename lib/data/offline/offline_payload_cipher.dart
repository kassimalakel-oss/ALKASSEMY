import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal key-store contract allows encryption tests without platform channels.
abstract interface class OfflineKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class _FlutterSecureKeyStore implements OfflineKeyStore {
  const _FlutterSecureKeyStore(this._storage);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

/// Authenticated encryption for queued business payloads at rest.
/// AES-256-CBC is combined with HMAC-SHA256 (encrypt-then-MAC); the two keys
/// are random, independent, and stored only in the platform secure store.
class OfflinePayloadCipher {
  OfflinePayloadCipher._(this._keyStore);

  factory OfflinePayloadCipher.testing({required OfflineKeyStore keyStore}) =>
      OfflinePayloadCipher._(keyStore);

  static OfflinePayloadCipher _instance = OfflinePayloadCipher._(
    const _FlutterSecureKeyStore(FlutterSecureStorage()),
  );

  static OfflinePayloadCipher get instance => _instance;

  /// Replaces secure storage with an in-memory key store in isolated tests.
  static set instanceForTesting(OfflinePayloadCipher value) {
    _instance = value;
  }
  static const String _keyName = 'offline_payload_key_v1';
  final OfflineKeyStore _keyStore;
  Future<List<int>>? _keyFuture;

  Future<List<int>> _loadKey() async {
    final pending = _keyFuture ??= _readOrCreateKey();
    try {
      return await pending;
    } catch (_) {
      // A transient secure-store failure must not poison this cipher instance.
      if (identical(_keyFuture, pending)) _keyFuture = null;
      rethrow;
    }
  }

  Future<List<int>> _readOrCreateKey() async {
    final stored = await _keyStore.read(_keyName);
    if (stored != null && stored.isNotEmpty) {
      final decoded = base64Decode(stored);
      if (decoded.length != 64) {
        throw StateError('Invalid offline payload encryption key length.');
      }
      return decoded;
    }

    final random = Random.secure();
    final generated = List<int>.generate(64, (_) => random.nextInt(256));
    await _keyStore.write(_keyName, base64Encode(generated));
    return generated;
  }

  Future<String> encryptMap(Map<String, dynamic> value) async {
    final key = await _loadKey();
    final random = Random.secure();
    final ivBytes = List<int>.generate(16, (_) => random.nextInt(256));
    final aes = enc.Encrypter(enc.AES(
      enc.Key(Uint8List.fromList(key.sublist(0, 32))),
      mode: enc.AESMode.cbc,
    ));
    final encrypted = aes.encrypt(
      jsonEncode(value),
      iv: enc.IV(Uint8List.fromList(ivBytes)),
    );
    final mac = crypto.Hmac(crypto.sha256, key.sublist(32)).convert([
      ...ivBytes,
      ...encrypted.bytes,
    ]);

    return jsonEncode({
      'version': 1,
      'algorithm': 'A256CBC-HS256',
      'iv': base64Encode(ivBytes),
      'ciphertext': encrypted.base64,
      'mac': base64Encode(mac.bytes),
    });
  }

  Future<Map<String, dynamic>> decryptMap(String stored) async {
    final decoded = jsonDecode(stored);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      // Backward compatibility for rows written before payload encryption.
      if (decoded is Map<String, dynamic>) return decoded;
      throw const FormatException('Invalid offline operation payload.');
    }
    if (decoded['algorithm'] != 'A256CBC-HS256') {
      throw const FormatException('Unsupported offline payload algorithm.');
    }

    final key = await _loadKey();
    final ivBytes = base64Decode(decoded['iv'] as String);
    final ciphertext = base64Decode(decoded['ciphertext'] as String);
    final suppliedMac = base64Decode(decoded['mac'] as String);
    final expectedMac = crypto.Hmac(crypto.sha256, key.sublist(32)).convert([
      ...ivBytes,
      ...ciphertext,
    ]).bytes;
    if (!_constantTimeEquals(suppliedMac, expectedMac)) {
      throw const FormatException('Offline payload authentication failed.');
    }

    final aes = enc.Encrypter(enc.AES(
      enc.Key(Uint8List.fromList(key.sublist(0, 32))),
      mode: enc.AESMode.cbc,
    ));
    final clearText = aes.decrypt(
      enc.Encrypted(ciphertext),
      iv: enc.IV(Uint8List.fromList(ivBytes)),
    );
    final payload = jsonDecode(clearText);
    if (payload is! Map<String, dynamic>) {
      throw const FormatException('Offline payload must be a JSON object.');
    }
    return payload;
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
