import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:sqflite/sqflite.dart';

import 'offline_database.dart';
import 'offline_payload_cipher.dart';
import 'offline_operation_id.dart';
import 'offline_user_scope.dart';
import 'sync_outbox_repository.dart';

/// Immutable retry envelope for a stock transfer queued for atomic sync.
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
        _cipher = cipher ?? OfflinePayloadCipher.instance,
        _outbox = SyncOutboxRepository(
          database: database,
          userIdResolver: currentUserId,
          cipher: cipher,
        );

  final OfflineDatabase _database;
  final Future<String?> Function() _currentUserId;
  final OfflinePayloadCipher _cipher;
  final SyncOutboxRepository _outbox;

  Future<void> _ensureQueued({
    required Transaction transaction,
    required String operationId,
    required String companyId,
    required String userId,
    required String deviceId,
    required String encryptedPayload,
    required DateTime createdAt,
  }) async {
    final outboxRows = await transaction.query(
      'sync_outbox',
      columns: ['operation_id'],
      where: 'operation_id = ?',
      whereArgs: [operationId],
      limit: 1,
    );
    final documentRows = await transaction.query(
      'offline_documents',
      columns: ['document_id', 'operation_id'],
      where: 'document_id = ? AND company_id = ? AND user_id = ?',
      whereArgs: [operationId, companyId, userId],
      limit: 1,
    );
    if (outboxRows.isNotEmpty || documentRows.isNotEmpty) {
      if (outboxRows.isEmpty || documentRows.isEmpty) {
        throw StateError('Stock transfer outbox/document linkage is incomplete.');
      }
      return;
    }

    await _outbox.enqueue(
      SyncOutboxOperation(
        operationId: operationId,
        operationType: 'stock_transfer.apply',
        companyId: companyId,
        userId: userId,
        deviceId: deviceId,
        payload: {'document_id': operationId},
        createdAt: createdAt,
      ),
      transaction: transaction,
    );
    await transaction.insert(
      'offline_documents',
      {
        'document_id': operationId,
        'operation_id': operationId,
        'document_type': 'stock_transfer',
        'company_id': companyId,
        'branch_id': null,
        'user_id': userId,
        'device_id': deviceId,
        'local_number': 'LOCAL-TRF-${operationId.substring(0, 8)}',
        'payload_json': encryptedPayload,
        'status': 'pending',
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': createdAt.toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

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
    final deviceId = await _database.getOrCreateDeviceId();
    return _database.transaction((transaction) async {
      // There may be only one unresolved transfer per user/company. If a
      // response was lost, allowing edited form values to create a second
      // operation could duplicate a transfer that already committed remotely.
      final rows = await transaction.query(
        'stock_transfer_intents',
        columns: ['operation_id', 'fingerprint', 'payload_json', 'created_at'],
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
        final operationId = rows.first['operation_id']! as String;
        await _ensureQueued(
          transaction: transaction,
          operationId: operationId,
          companyId: companyId,
          userId: userId,
          deviceId: deviceId,
          encryptedPayload: rows.first['payload_json']! as String,
          createdAt: DateTime.parse(rows.first['created_at']! as String),
        );
        return StockTransferIntent(
          operationId: operationId,
          payload: Map<String, dynamic>.from(stored),
        );
      }

      final operationId = newOfflineOperationId();
      final createdAt = DateTime.now().toUtc();
      await transaction.insert(
        'stock_transfer_intents',
        {
          'operation_id': operationId,
          'company_id': companyId,
          'user_id': userId,
          'fingerprint': fingerprintDigest,
          'payload_json': encodedPayload,
          'created_at': createdAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      await _ensureQueued(
        transaction: transaction,
        operationId: operationId,
        companyId: companyId,
        userId: userId,
        deviceId: deviceId,
        encryptedPayload: encodedPayload,
        createdAt: createdAt,
      );
      return StockTransferIntent(
        operationId: operationId,
        payload: Map<String, dynamic>.from(payload),
      );
    });
  }

  /// Restores the unresolved transfer for the active user/company so a
  /// process restart cannot lose the exact values required for a safe retry.
  Future<StockTransferIntent?> getPending({
    required String companyId,
    required String userId,
  }) async {
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) {
      throw StateError('Cannot restore a stock transfer outside the authenticated user scope.');
    }
    final db = await _database.database;
    final rows = await db.query(
      'stock_transfer_intents',
      columns: ['operation_id', 'payload_json'],
      where: 'company_id = ? AND user_id = ?',
      whereArgs: [companyId, userId],
      limit: 2,
    );
    if (rows.length > 1) {
      throw StateError('Multiple unresolved stock transfers exist; manual reconciliation is required.');
    }
    if (rows.isEmpty) return null;
    final payload = await _cipher.decryptMap(rows.single['payload_json']! as String);
    if (payload.isEmpty || payload['company_id'] != companyId) {
      throw const FormatException('Stored stock transfer payload is invalid.');
    }
    return StockTransferIntent(
      operationId: rows.single['operation_id']! as String,
      payload: Map<String, dynamic>.from(payload),
    );
  }

  /// Re-queues only a server-rejected insufficient-stock transfer after
  /// stock has been replenished. Transport-uncertain failures stay on the
  /// normal retry schedule and other conflicts require manual reconciliation.
  Future<bool> retryInsufficientStockConflict({
    required String operationId,
    required String companyId,
    required String userId,
  }) async {
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) {
      throw StateError('Cannot retry a stock transfer outside the authenticated user scope.');
    }
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    return db.transaction((transaction) async {
      final rows = await transaction.query(
        'sync_outbox',
        columns: ['status', 'last_error'],
        where: 'operation_id = ? AND company_id = ? AND user_id = ?',
        whereArgs: [operationId, companyId, userId],
        limit: 1,
      );
      if (rows.isEmpty ||
          rows.single['status'] != 'conflict' ||
          !(rows.single['last_error'] as String? ?? '')
              .startsWith('INSUFFICIENT_STOCK:')) {
        return false;
      }
      final outboxChanged = await transaction.update(
        'sync_outbox',
        {
          'status': 'pending',
          'last_error': null,
          'next_attempt_at': null,
          'updated_at': now,
        },
        where: 'operation_id = ? AND company_id = ? AND user_id = ? AND status = ?',
        whereArgs: [operationId, companyId, userId, 'conflict'],
      );
      final documentChanged = await transaction.update(
        'offline_documents',
        {
          'status': 'pending',
          'last_error': null,
          'updated_at': now,
        },
        where: 'operation_id = ? AND company_id = ? AND user_id = ? AND status = ?',
        whereArgs: [operationId, companyId, userId, 'conflict'],
      );
      if (outboxChanged != 1 || documentChanged != 1) {
        throw StateError('Could not atomically requeue the rejected stock transfer.');
      }
      return true;
    });
  }

  /// Releases a transfer retry lock only when the server-confirmed local
  /// document is already synced. Called once when a fresh transfer form opens;
  /// an already-open form retains its operation ID until it acknowledges success.
  Future<void> clearCompletedForScope({
    required String companyId,
    required String userId,
  }) async {
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) {
      throw StateError('Cannot reconcile stock transfers outside the authenticated user scope.');
    }
    final db = await _database.database;
    await db.delete(
      'stock_transfer_intents',
      where: '''
        company_id = ? AND user_id = ? AND operation_id IN (
          SELECT operation_id FROM offline_documents
          WHERE document_type = ? AND company_id = ? AND user_id = ? AND status = ?
        )
      ''',
      whereArgs: [
        companyId,
        userId,
        'stock_transfer',
        companyId,
        userId,
        'synced',
      ],
    );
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
