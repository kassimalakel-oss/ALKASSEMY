import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
import 'package:alqasemysoft/data/offline/offline_operation_id.dart';
import 'package:alqasemysoft/data/offline/offline_device_identity.dart';
import 'package:alqasemysoft/data/offline/sync_outbox_repository.dart';
import 'package:alqasemysoft/services/offline_sync_service.dart';


class _MemoryKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

class _FlakyKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};
  bool failFirstRead = true;

  @override
  Future<String?> read(String key) async {
    if (failFirstRead) {
      failFirstRead = false;
      throw StateError('temporary secure-store failure');
    }
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  group('offline operation identifiers', () {
    test('creates RFC 4122 version-4 UUIDs', () {
      final id = newOfflineOperationId();
      expect(
        id,
        matches(RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        )),
      );
    });

    test('does not repeat identifiers in a batch', () {
      final ids = List.generate(1000, (_) => newOfflineOperationId());
      expect(ids.toSet(), hasLength(1000));
    });
  });

  group('offline device identity', () {
    test('coalesces concurrent initialization into one persisted device id', () async {
      SharedPreferences.setMockInitialValues({});
      final ids = await Future.wait(
        List.generate(20, (_) => OfflineDeviceIdentity.id),
      );

      expect(ids.toSet(), hasLength(1));
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('offline_device_id'), ids.first);
    });
  });

  group('offline payload encryption', () {
    test('round-trips payloads without storing readable values', () async {
      final cipher = OfflinePayloadCipher.testing(
        keyStore: _MemoryKeyStore(),
      );
      final payload = {
        'document': 'sales_invoice',
        'amount': 1250.75,
        'notes': 'confidential invoice note',
      };

      final encrypted = await cipher.encryptMap(payload);
      expect(encrypted, isNot(contains('confidential invoice note')));
      expect(await cipher.decryptMap(encrypted), equals(payload));
    });

    test('rejects modified ciphertext before decryption', () async {
      final cipher = OfflinePayloadCipher.testing(
        keyStore: _MemoryKeyStore(),
      );
      final encrypted = await cipher.encryptMap({'amount': 50});
      final envelope = jsonDecode(encrypted) as Map<String, dynamic>;
      final bytes = base64Decode(envelope['ciphertext'] as String);
      envelope['ciphertext'] = base64Encode([...bytes, 0]);

      await expectLater(
        cipher.decryptMap(jsonEncode(envelope)),
        throwsA(isA<FormatException>()),
      );
    });

    test('reads legacy plaintext rows during migration', () async {
      final cipher = OfflinePayloadCipher.testing(
        keyStore: _MemoryKeyStore(),
      );
      expect(
        await cipher.decryptMap(jsonEncode({'legacy': true})),
        equals({'legacy': true}),
      );
    });

    test('initializes one key for concurrent encryptions', () async {
      final store = _MemoryKeyStore();
      final cipher = OfflinePayloadCipher.testing(keyStore: store);
      final encrypted = await Future.wait(
        List.generate(12, (index) => cipher.encryptMap({'index': index})),
      );

      expect(store.values, hasLength(1));
      for (var index = 0; index < encrypted.length; index++) {
        expect(
          await cipher.decryptMap(encrypted[index]),
          equals({'index': index}),
        );
      }
    });

    test('recovers after a transient secure key-store failure', () async {
      final cipher = OfflinePayloadCipher.testing(
        keyStore: _FlakyKeyStore(),
      );

      await expectLater(
        cipher.encryptMap({'amount': 10}),
        throwsA(isA<StateError>()),
      );

      final encrypted = await cipher.encryptMap({'amount': 10});
      expect(await cipher.decryptMap(encrypted), equals({'amount': 10}));
    });
  });

  group('offline sync server error classification', () {
    test('retries an in-progress serialization response', () {
      expect(
        isPermanentOfflineSyncFailure('40001', 'العملية قيد المعالجة؛ أعد المحاولة لاحقاً'),
        isFalse,
      );
    });

    test('keeps a reused operation id with changed payload as a conflict', () {
      expect(
        isPermanentOfflineSyncFailure('40001', 'CONFLICT: معرّف العملية مستخدم مسبقاً'),
        isTrue,
      );
    });

    test('does not retry permanent validation and authorization errors', () {
      expect(isPermanentOfflineSyncFailure('22023', 'بيانات غير صالحة'), isTrue);
      expect(isPermanentOfflineSyncFailure('23502', 'حقل مطلوب مفقود'), isTrue);
      expect(isPermanentOfflineSyncFailure('23503', 'مرجع غير موجود'), isTrue);
      expect(isPermanentOfflineSyncFailure('23505', 'قيمة مكررة'), isTrue);
      expect(isPermanentOfflineSyncFailure('23514', 'قيد تحقق غير محقق'), isTrue);
      expect(isPermanentOfflineSyncFailure('22001', 'قيمة أطول من الحقل'), isTrue);
      expect(isPermanentOfflineSyncFailure('42501', 'غير مخول'), isTrue);
      expect(isPermanentOfflineSyncFailure('55P03', 'قفل قيد الانتظار'), isFalse);
    });
  });

  group('offline server result mapping', () {
    test('stores the official sales invoice identifier and number', () {
      expect(
        offlineServerIdFromResult({'invoice_id': 'sales-1'}),
        'sales-1',
      );
      expect(
        offlineServerNumberFromResult({'invoice_number': 'INV-100'}),
        'INV-100',
      );
    });

    test('stores the official purchase invoice identifier and number', () {
      expect(
        offlineServerIdFromResult({'purchase_id': 'purchase-1'}),
        'purchase-1',
      );
      expect(
        offlineServerNumberFromResult({'purchase_number': 'PUR-100'}),
        'PUR-100',
      );
    });

    test('stores the official sales and purchase return references', () {
      expect(
        offlineServerIdFromResult({'return_id': 'return-1'}),
        'return-1',
      );
      expect(
        offlineServerNumberFromResult({'return_number': 'RET-100'}),
        'RET-100',
      );
    });

    test('stores official receipt and payment voucher references', () {
      expect(
        offlineServerIdFromResult({'voucher_id': 'voucher-1'}),
        'voucher-1',
      );
      expect(
        offlineServerNumberFromResult({'voucher_number': 'RC-100'}),
        'RC-100',
      );
    });

    test('returns null instead of inventing a server reference', () {
      expect(offlineServerIdFromResult({'success': true}), isNull);
      expect(offlineServerNumberFromResult({'success': true}), isNull);
    });
  });

  group('sync retry backoff', () {
    test('uses bounded exponential delays', () {
      expect(syncRetryDelayForAttempt(0), const Duration(seconds: 2));
      expect(syncRetryDelayForAttempt(1), const Duration(seconds: 2));
      expect(syncRetryDelayForAttempt(2), const Duration(seconds: 4));
      expect(syncRetryDelayForAttempt(3), const Duration(seconds: 8));
      expect(syncRetryDelayForAttempt(15), const Duration(hours: 6));
      expect(syncRetryDelayForAttempt(100), const Duration(hours: 6));
    });
  });
}
