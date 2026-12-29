import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'offline_database.dart';
import 'offline_device_identity.dart';
import 'offline_operation_id.dart';
import 'offline_payload_cipher.dart';
import 'offline_user_scope.dart';

/// Extracts the canonical server record ID returned by invoice and return RPCs.
/// The RPC contracts intentionally use entity-specific keys.
String? offlineServerIdFromResult(Map<String, dynamic> result) {
  for (final key in const [
    'document_id',
    'entry_id',
    'invoice_id',
    'purchase_id',
    'return_id',
    'voucher_id',
    'movement_id',
    'id',
  ]) {
    final value = result[key];
    if (value != null && value.toString().isNotEmpty) return value.toString();
  }
  return null;
}

/// Extracts the official server number returned by invoice and return RPCs.
String? offlineServerNumberFromResult(Map<String, dynamic> result) {
  for (final key in const [
    'document_number',
    'entry_number',
    'invoice_number',
    'purchase_number',
    'return_number',
    'voucher_number',
    'server_number',
  ]) {
    final value = result[key];
    if (value != null && value.toString().isNotEmpty) return value.toString();
  }
  return null;
}

/// Exponential retry delay with a two-second floor and six-hour ceiling.
Duration syncRetryDelayForAttempt(int attempts) {
  final exponent = attempts.clamp(1, 15).toInt();
  final seconds = (1 << exponent).clamp(2, 21600).toInt();
  return Duration(seconds: seconds);
}

enum SyncOperationStatus {
  pending,
  syncing,
  synced,
  conflict,
  failed,
}

class SyncOutboxOperation {
  const SyncOutboxOperation({
    required this.operationId,
    required this.operationType,
    required this.companyId,
    required this.userId,
    required this.deviceId,
    required this.payload,
    required this.createdAt,
    this.branchId,
    this.schemaVersion = 1,
    this.status = SyncOperationStatus.pending,
    this.attempts = 0,
    this.nextAttemptAt,
    this.lastError,
  });

  final String operationId;
  final String operationType;
  final String companyId;
  final String? branchId;
  final String userId;
  final String deviceId;
  final int schemaVersion;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final SyncOperationStatus status;
  final int attempts;
  final DateTime? nextAttemptAt;
  final String? lastError;

  Map<String, Object?> toRow({required String encryptedPayload}) => {
        'operation_id': operationId,
        'operation_type': operationType,
        'company_id': companyId,
        'branch_id': branchId,
        'user_id': userId,
        'device_id': deviceId,
        'schema_version': schemaVersion,
        'payload_json': encryptedPayload,
        'status': status.name,
        'attempts': attempts,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': createdAt.toUtc().toIso8601String(),
        'next_attempt_at': nextAttemptAt?.toUtc().toIso8601String(),
        'last_error': lastError,
      };

  static Future<SyncOutboxOperation> fromRow(Map<String, Object?> row) async {
    return SyncOutboxOperation(
      operationId: row['operation_id']! as String,
      operationType: row['operation_type']! as String,
      companyId: row['company_id']! as String,
      branchId: row['branch_id'] as String?,
      userId: row['user_id']! as String,
      deviceId: row['device_id']! as String,
      schemaVersion: row['schema_version']! as int,
      payload: await OfflinePayloadCipher.instance.decryptMap(
          row['payload_json']! as String,
        ),
      createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
      status: SyncOperationStatus.values.byName(row['status']! as String),
      attempts: row['attempts']! as int,
      nextAttemptAt: row['next_attempt_at'] == null
          ? null
          : DateTime.parse(row['next_attempt_at']! as String).toUtc(),
      lastError: row['last_error'] as String?,
    );
  }
}

/// Durable outbox. Enqueue with the same SQLite transaction used to save the
/// business document, so neither can be committed without the other.
class SyncOutboxRepository {
  SyncOutboxRepository({
    OfflineDatabase? database,
    Future<String?> Function()? userIdResolver,
    OfflinePayloadCipher? cipher,
    Future<String> Function()? deviceIdResolver,
  })  : _offlineDatabase = database ?? OfflineDatabase.instance,
        _userIdResolver = userIdResolver,
        _cipher = cipher ?? OfflinePayloadCipher.instance,
        _deviceIdResolver = deviceIdResolver ?? (() => OfflineDeviceIdentity.id);

  final OfflineDatabase _offlineDatabase;
  final Future<String?> Function()? _userIdResolver;
  final OfflinePayloadCipher _cipher;
  final Future<String> Function() _deviceIdResolver;

  Future<String?> _currentUserId() =>
      _userIdResolver?.call() ?? OfflineUserScope.currentUserId();

  Future<void> enqueue(
    SyncOutboxOperation operation, {
    Transaction? transaction,
  }) async {
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != operation.userId) {
      throw StateError('Cannot enqueue an operation outside the authenticated user scope.');
    }
    final executor = transaction ?? await _offlineDatabase.database;
    final deviceId = await _deviceIdResolver();
    if (deviceId.trim().isEmpty) {
      throw StateError('Cannot enqueue an operation without a stable device identity.');
    }
    final encryptedPayload =
        await _cipher.encryptMap(operation.payload);
    final row = operation.toRow(encryptedPayload: encryptedPayload);
    // The installation identity is stable across all operations and survives
    // offline restarts; caller-provided per-operation IDs must not replace it.
    row['device_id'] = deviceId;
    await executor.insert(
      'sync_outbox',
      row,
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<List<SyncOutboxOperation>> getPending({
    int limit = 100,
    String? companyId,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) return [];
    final db = await _offlineDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final where = StringBuffer(
      "user_id = ? AND (status = 'pending' OR (status = 'failed' AND "
      "(next_attempt_at IS NULL OR next_attempt_at <= ?)))",
    );
    final args = <Object?>[userId, now];
    if (companyId != null) {
      where.write(' AND company_id = ?');
      args.add(companyId);
    }

    final rows = await db.query(
      'sync_outbox',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return Future.wait(rows.map(SyncOutboxOperation.fromRow));
  }

  /// Lists recent operations for the current authenticated user, including
  /// pending, syncing, failed, conflict and synced states.
  Future<List<SyncOutboxOperation>> getRecentOperations({
    int limit = 100,
    String? companyId,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) return [];
    final db = await _offlineDatabase.database;
    final where = StringBuffer('user_id = ?');
    final args = <Object?>[userId];
    if (companyId != null && companyId.isNotEmpty) {
      where.write(' AND company_id = ?');
      args.add(companyId);
    }
    final rows = await db.query(
      'sync_outbox',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return Future.wait(rows.map(SyncOutboxOperation.fromRow));
  }

  /// Re-queues work interrupted by an app/process termination.
  /// Re-sending is safe only because the server must deduplicate operation_id.
  Future<void> recoverInterruptedSyncs() async {
    final userId = await _currentUserId();
    if (userId == null) return;
    final db = await _offlineDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((transaction) async {
      final interrupted = await transaction.query(
        'sync_outbox',
        columns: ['operation_id'],
        where: 'user_id = ? AND status = ?',
        whereArgs: [userId, SyncOperationStatus.syncing.name],
      );
      await transaction.update(
        'sync_outbox',
        {
          'status': SyncOperationStatus.pending.name,
          'updated_at': now,
          'next_attempt_at': null,
        },
        where: 'user_id = ? AND status = ?',
        whereArgs: [userId, SyncOperationStatus.syncing.name],
      );
      for (final row in interrupted) {
        await transaction.update(
          'offline_documents',
          {
            'status': 'pending',
            'last_error': null,
            'updated_at': now,
          },
          where: 'operation_id = ? AND user_id = ? AND status = ?',
          whereArgs: [row['operation_id'], userId, 'syncing'],
        );
      }
    });
  }

  /// Atomically claims due operations so two local workers cannot send the
  /// same pending row concurrently. The transaction serializes SQLite writers.
  Future<List<SyncOutboxOperation>> claimPending({
    int limit = 20,
    String? companyId,
    String? userId,
  }) async {
    final activeUserId = await _currentUserId();
    if (activeUserId == null || (userId != null && userId != activeUserId)) {
      return [];
    }
    final resolvedUserId = activeUserId;
    final db = await _offlineDatabase.database;
    final now = DateTime.now().toUtc();

    final claimedRows = await db.transaction((transaction) async {
      final where = StringBuffer(
        "user_id = ? AND (status = 'pending' OR (status = 'failed' AND "
        "(next_attempt_at IS NULL OR next_attempt_at <= ?)))",
      );
      final args = <Object?>[resolvedUserId, now.toIso8601String()];
      if (companyId != null) {
        where.write(' AND company_id = ?');
        args.add(companyId);
      }
      final rows = await transaction.query(
        'sync_outbox',
        where: where.toString(),
        whereArgs: args,
        orderBy: 'created_at ASC',
        limit: limit,
      );
      final claimed = <Map<String, Object?>>[];
      final timestamp = now.toIso8601String();

      for (final row in rows) {
        final operationId = row['operation_id']! as String;
        final changed = await transaction.update(
          'sync_outbox',
          {
            'status': SyncOperationStatus.syncing.name,
            'attempts': (row['attempts']! as int) + 1,
            'updated_at': timestamp,
            'last_error': null,
          },
          where: "operation_id = ? AND user_id = ? AND status IN ('pending', 'failed')",
          whereArgs: [operationId, resolvedUserId],
        );
        if (changed == 1) {
          final claimedRow = Map<String, Object?>.from(row)
            ..['status'] = SyncOperationStatus.syncing.name
            ..['attempts'] = (row['attempts']! as int) + 1
            ..['updated_at'] = timestamp
            ..['last_error'] = null;
          final documentChanged = await transaction.update(
            'offline_documents',
            {
              'status': 'syncing',
              'last_error': null,
              'updated_at': timestamp,
            },
            where: 'operation_id = ? AND user_id = ? AND status IN (?, ?)',
            whereArgs: [
              operationId,
              resolvedUserId,
              'pending',
              'failed',
            ],
          );
          if (documentChanged != 1) {
            throw StateError(
              'Outbox operation $operationId has no claimable local document.',
            );
          }
          claimed.add(claimedRow);
        }
      }
      return claimed;
    });
    final operations = <SyncOutboxOperation>[];
    for (final row in claimedRows) {
      try {
        operations.add(await SyncOutboxOperation.fromRow(row));
      } catch (error) {
        final operationId = row['operation_id']! as String;
        await markFailed(
          operationId,
          error: 'تعذر قراءة بيانات العملية المشفرة: $error',
        );
      }
    }
    return operations;
  }

  Future<void> markSyncing(String operationId) async {
    final userId = await _currentUserId();
    if (userId == null) return;
    final db = await _offlineDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((transaction) async {
      final changed = await transaction.rawUpdate(
        '''
        UPDATE sync_outbox
        SET status = ?, attempts = attempts + 1, updated_at = ?,
            last_error = NULL, next_attempt_at = NULL
        WHERE operation_id = ? AND user_id = ? AND status IN (?, ?)
        ''',
        [
          SyncOperationStatus.syncing.name,
          now,
          operationId,
          userId,
          SyncOperationStatus.pending.name,
          SyncOperationStatus.failed.name,
        ],
      );
      if (changed == 1) {
        await transaction.update(
          'offline_documents',
          {
            'status': 'syncing',
            'last_error': null,
            'updated_at': now,
          },
          where: 'operation_id = ? AND user_id = ? AND status IN (?, ?)',
          whereArgs: [operationId, userId, 'pending', 'failed'],
        );
      }
    });
  }

  Future<void> markSynced(
    String operationId, {
    required Map<String, dynamic> serverResult,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) throw StateError('No authenticated user for outbox completion.');
    final db = await _offlineDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((transaction) async {
      final changed = await transaction.update(
        'sync_outbox',
        {
          'status': SyncOperationStatus.synced.name,
          'server_result_json': jsonEncode(serverResult),
          'synced_at': now,
          'updated_at': now,
          'last_error': null,
          'next_attempt_at': null,
        },
        where: 'operation_id = ? AND user_id = ? AND status = ?',
        whereArgs: [operationId, userId, SyncOperationStatus.syncing.name],
      );
      if (changed != 1) {
        throw StateError(
          'Cannot mark operation $operationId as synced: it is not in syncing state.',
        );
      }

      final serverId = offlineServerIdFromResult(serverResult);
      final serverNumber = offlineServerNumberFromResult(serverResult);
      final documentChanged = await transaction.update(
        'offline_documents',
        {
          'status': 'synced',
          'last_error': null,
          if (serverId is String) 'server_id': serverId,
          if (serverNumber is String) 'server_number': serverNumber,
          'updated_at': now,
        },
        where: 'operation_id = ? AND user_id = ?',
        whereArgs: [operationId, userId],
      );
      if (documentChanged != 1) {
        throw StateError(
          'Cannot finalize operation $operationId: local document is missing.',
        );
      }
    });
  }

  Future<void> markFailed(
    String operationId, {
    required String error,
    DateTime? retryAt,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) return;
    final db = await _offlineDatabase.database;
    final now = DateTime.now().toUtc();
    await db.transaction((transaction) async {
      final rows = await transaction.query(
        'sync_outbox',
        columns: ['attempts'],
        where: 'operation_id = ? AND user_id = ?',
        whereArgs: [operationId, userId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final attempts = rows.first['attempts'] as int? ?? 1;
      final scheduledRetry =
          retryAt?.toUtc() ?? now.add(syncRetryDelayForAttempt(attempts));

      final timestamp = now.toIso8601String();
      final changed = await transaction.update(
        'sync_outbox',
        {
          'status': SyncOperationStatus.failed.name,
          'last_error': error,
          'next_attempt_at': scheduledRetry.toIso8601String(),
          'updated_at': timestamp,
        },
        where: 'operation_id = ? AND user_id = ? AND status = ?',
        whereArgs: [operationId, userId, SyncOperationStatus.syncing.name],
      );
      if (changed != 1) return;
      final documentChanged = await transaction.update(
        'offline_documents',
        {
          'status': 'failed',
          'last_error': error,
          'updated_at': timestamp,
        },
        where: 'operation_id = ? AND user_id = ?',
        whereArgs: [operationId, userId],
      );
      if (documentChanged != 1) {
        throw StateError('Cannot fail operation $operationId: local document is missing.');
      }
    });
  }

  Future<void> markConflict(
    String operationId, {
    required String error,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) return;
    final db = await _offlineDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();

    await db.transaction((transaction) async {
      final rows = await transaction.query(
        'sync_outbox',
        columns: ['company_id'],
        where: 'operation_id = ? AND user_id = ?',
        whereArgs: [operationId, userId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final operation = rows.first;
      final changed = await transaction.update(
        'sync_outbox',
        {
          'status': SyncOperationStatus.conflict.name,
          'last_error': error,
          'next_attempt_at': null,
          'updated_at': now,
        },
        where: 'operation_id = ? AND user_id = ? AND status = ?',
        whereArgs: [operationId, userId, SyncOperationStatus.syncing.name],
      );
      if (changed != 1) return;

      final documents = await transaction.query(
        'offline_documents',
        columns: ['document_id', 'document_type', 'payload_json'],
        where: 'operation_id = ? AND user_id = ?',
        whereArgs: [operationId, userId],
        limit: 1,
      );
      if (documents.isEmpty) {
        throw StateError(
          'Cannot record conflict $operationId: local document is missing.',
        );
      }
      final localDocument = documents.first;

      final documentChanged = await transaction.update(
        'offline_documents',
        {
          'status': 'conflict',
          'last_error': error,
          'updated_at': now,
        },
        where: 'operation_id = ? AND user_id = ?',
        whereArgs: [operationId, userId],
      );
      if (documentChanged != 1) {
        throw StateError('Cannot record conflict $operationId: local document is missing.');
      }

      final existing = await transaction.query(
        'sync_conflicts',
        columns: ['conflict_id'],
        where: "operation_id = ? AND status = 'open'",
        whereArgs: [operationId],
        limit: 1,
      );
      if (existing.isEmpty) {
        await transaction.insert(
          'sync_conflicts',
          {
            'conflict_id': newOfflineOperationId(),
            'operation_id': operationId,
            'company_id': operation['company_id'],
            'entity_type': localDocument['document_type'] as String,
            'entity_id': localDocument['document_id'] as String,
            // Preserve the complete encrypted business document for conflict
            // review and resolution. The outbox payload only contains the
            // local document reference and is not sufficient to resolve it.
            'local_payload_json': localDocument['payload_json'],
            'conflict_reason': error,
            'status': 'open',
            'created_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });
  }
}
