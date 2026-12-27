import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:sqflite/sqflite.dart';

import 'offline_database.dart';
import 'offline_payload_cipher.dart';
import 'offline_operation_id.dart';
import 'offline_user_scope.dart';

/// Immutable retry envelope for an online stock transfer.
class StockTransferIntent {
  const StockTransferIntent({
    required this.operationId,
    required this.payload,
  });

  final String operationId;
  final Map<String, dynamic> payload;
}

/// Persists the idempotency key and the exact server payload for an online
/// stock transfer. It deliberately does not enqueue offline stock writes.
/// If the process dies after the server commits but before the response is
/// received, reopening the same form reuses the original payload and key.
class StockTransferIntentRepository {
  StockTransferIntentRepository({
    OfflineDatabase? database,
    Future<String?> Function()? currentUserId,
    OfflinePayloadCipher? cipher,
  })  : _database = database ?? OfflineDatabase.instance,
        _currentUserId = currentUserId ?? OfflineUserScope.currentUserId,
        _cipher = cipher ?? OfflinePayloadCipher.instance;

  final OfflineDatabase _database;
  final Future<String?> Function() _currentUserId;
  final OfflinePayloadCipher _cipher;

  Future<StockTransferIntent> getOrCreate({
    required String companyId,
    required String userId,
    required String fingerprint,
    required Map<String, dynamic> payload,
  }) async {
    if (companyId.trim().isEmpty ||
        userId.trim().isEmpty ||
        fingerprint.isEmpty ||
        payload.isEmpty) {
      throw ArgumentError('Company, user, fingerprint and transfer payload are required.');
    }
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) {
      throw StateError('Cannot persist a stock transfer outside the authenticated user scope.');
    }
    if (payload['company_id'] != companyId) {
      throw ArgumentError('Transfer payload company does not match its local scope.');
    }

    final fingerprintDigest = sha256.convert(utf8.encode(fingerprint)).toString();
    final encodedPayload = await _cipher.encryptMap(payload);
    return _database.transaction((transaction) async {
      // There may be only one unresolved transfer per user/company. If a
      // response was lost, allowing edited form values to create a second
      // operation could duplicate a transfer that already committed remotely.
      final rows = await transaction.query(
        'stock_transfer_intents',
        columns: ['operation_id', 'fingerprint', 'payload_json'],
        where: 'company_id = ? AND user_id = ?',
        whereArgs: [companyId, userId],
      );
      if (rows.length > 1) {
        throw StateError('Multiple unresolved stock transfers exist; manual reconciliation is required.');
      }
      if (rows.isNotEmpty) {
        if (rows.first['fingerprint'] != fingerprintDigest) {
          throw StateError('A previous stock transfer has an uncertain result. Retry it with the original values before starting another transfer.');
        }
        final stored = await _cipher.decryptMap(rows.first['payload_json']! as String);
        if (stored.isEmpty) {
          throw StateError('Stored transfer retry payload is invalid; refusing to create a new operation.');
        }
        return StockTransferIntent(
          operationId: rows.first['operation_id']! as String,
          payload: Map<String, dynamic>.from(stored),
        );
      }

      final operationId = newOfflineOperationId();
      await transaction.insert(
        'stock_transfer_intents',
        {
          'operation_id': operationId,
          'company_id': companyId,
          'user_id': userId,
          'fingerprint': fingerprintDigest,
          'payload_json': encodedPayload,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      return StockTransferIntent(
        operationId: operationId,
        payload: Map<String, dynamic>.from(payload),
      );
    });
  }

  Future<void> complete({
    required String operationId,
    required String companyId,
    required String userId,
  }) async {
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) {
      throw StateError('Cannot complete a stock transfer outside the authenticated user scope.');
    }
    final db = await _database.database;
    await db.delete(
      'stock_transfer_intents',
      where: 'operation_id = ? AND company_id = ? AND user_id = ?',
      whereArgs: [operationId, companyId, userId],
    );
  }
}
