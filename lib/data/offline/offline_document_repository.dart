import 'package:sqflite/sqflite.dart';

import 'offline_database.dart';
import 'offline_device_identity.dart';
import 'offline_operation_id.dart';
import 'offline_payload_cipher.dart';
import 'sync_outbox_repository.dart';
import 'offline_user_scope.dart';

enum OfflineDocumentStatus {
  pending,
  syncing,
  synced,
  failed,
  conflict,
  rejected,
}

class OfflineDocumentRecord {
  const OfflineDocumentRecord({
    required this.documentId,
    required this.operationId,
    required this.documentType,
    required this.companyId,
    required this.userId,
    required this.deviceId,
    required this.localNumber,
    required this.payload,
    required this.createdAt,
    required this.updatedAt,
    this.branchId,
    this.status = OfflineDocumentStatus.pending,
    this.serverId,
    this.serverNumber,
    this.lastError,
  });

  final String documentId;
  final String operationId;
  final String documentType;
  final String companyId;
  final String? branchId;
  final String userId;
  final String deviceId;
  final String localNumber;
  final Map<String, dynamic> payload;
  final OfflineDocumentStatus status;
  final String? serverId;
  final String? serverNumber;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;

  static Future<OfflineDocumentRecord> fromRow(
    Map<String, Object?> row,
  ) async {
    return OfflineDocumentRecord(
      documentId: row['document_id']! as String,
      operationId: row['operation_id']! as String,
      documentType: row['document_type']! as String,
      companyId: row['company_id']! as String,
      branchId: row['branch_id'] as String?,
      userId: row['user_id']! as String,
      deviceId: row['device_id']! as String,
      localNumber: row['local_number']! as String,
      payload: await OfflinePayloadCipher.instance.decryptMap(
        row['payload_json']! as String,
      ),
      status: OfflineDocumentStatus.values.byName(row['status']! as String),
      serverId: row['server_id'] as String?,
      serverNumber: row['server_number'] as String?,
      lastError: row['last_error'] as String?,
      createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
      updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
    );
  }
}

/// Saves a local business document and its outbox event in one SQLite commit.
/// The payload is encrypted before it is persisted.
class OfflineDocumentRepository {
  OfflineDocumentRepository({
    OfflineDatabase? database,
    SyncOutboxRepository? outbox,
    Future<String?> Function()? userIdResolver,
  })  : _database = database ?? OfflineDatabase.instance,
        _outbox = outbox ??
            SyncOutboxRepository(
              database: database,
              userIdResolver: userIdResolver,
            ),
        _userIdResolver = userIdResolver;

  final OfflineDatabase _database;
  final SyncOutboxRepository _outbox;
  final Future<String?> Function()? _userIdResolver;

  Future<String?> _currentUserId() =>
      _userIdResolver?.call() ?? OfflineUserScope.currentUserId();

  Future<OfflineDocumentRecord> saveQueuedDocument({
    required String documentType,
    required String operationType,
    required String companyId,
    required String userId,
    required String deviceId,
    required Map<String, dynamic> payload,
    String? branchId,
    String? documentId,
    String? localNumber,
    int schemaVersion = 1,
  }) async {
    if (documentType.trim().isEmpty || operationType.trim().isEmpty) {
      throw ArgumentError('Document and operation types are required.');
    }
    if (companyId.isEmpty || userId.isEmpty || deviceId.isEmpty) {
      throw ArgumentError('Company, user, and device identifiers are required.');
    }
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) {
      throw StateError('Cannot queue a document outside the authenticated user scope.');
    }

    final now = DateTime.now().toUtc();
    // Match the installation identity enforced by the outbox on every document row.
    final stableDeviceId = await OfflineDeviceIdentity.id;
    final stableDocumentId = documentId ?? newOfflineOperationId();
    final operationId = newOfflineOperationId();
    final localLabel = localNumber ??
        'LOCAL-${deviceId.substring(0, deviceId.length < 8 ? deviceId.length : 8)}-'
            '${now.microsecondsSinceEpoch}';
    final encryptedPayload =
        await OfflinePayloadCipher.instance.encryptMap(payload);

    final operation = SyncOutboxOperation(
      operationId: operationId,
      operationType: operationType,
      companyId: companyId,
      branchId: branchId,
      userId: userId,
      deviceId: stableDeviceId,
      schemaVersion: schemaVersion,
      payload: {'document_id': stableDocumentId},
      createdAt: now,
    );

    await _database.transaction((transaction) async {
      await _outbox.enqueue(operation, transaction: transaction);
      await transaction.insert(
        'offline_documents',
        {
          'document_id': stableDocumentId,
          'operation_id': operationId,
          'document_type': documentType,
          'company_id': companyId,
          'branch_id': branchId,
          'user_id': userId,
          'device_id': stableDeviceId,
          'local_number': localLabel,
          'payload_json': encryptedPayload,
          'status': OfflineDocumentStatus.pending.name,
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    });

    return OfflineDocumentRecord(
      documentId: stableDocumentId,
      operationId: operationId,
      documentType: documentType,
      companyId: companyId,
      branchId: branchId,
      userId: userId,
      deviceId: stableDeviceId,
      localNumber: localLabel,
      payload: payload,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<OfflineDocumentRecord?> getById({
    required String companyId,
    required String documentId,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) return null;
    final db = await _database.database;
    final rows = await db.query(
      'offline_documents',
      where: 'document_id = ? AND company_id = ? AND user_id = ?',
      whereArgs: [documentId, companyId, userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return OfflineDocumentRecord.fromRow(rows.first);
  }

  Future<List<OfflineDocumentRecord>> getByStatus({
    required String companyId,
    required OfflineDocumentStatus status,
    String? branchId,
    int? limit = 100,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) return [];
    final db = await _database.database;
    final where = StringBuffer('user_id = ? AND company_id = ? AND status = ?');
    final args = <Object?>[userId, companyId, status.name];
    if (branchId != null) {
      where.write(' AND branch_id = ?');
      args.add(branchId);
    }
    final rows = await db.query(
      'offline_documents',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return Future.wait(rows.map(OfflineDocumentRecord.fromRow));
  }

  /// Lists locally persisted documents of one type, including every sync state.
  Future<List<OfflineDocumentRecord>> getByDocumentType({
    required String companyId,
    required String documentType,
    String? branchId,
    int? limit = 500,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) return [];
    final where = StringBuffer('user_id = ? AND company_id = ? AND document_type = ?');
    final args = <Object?>[userId, companyId, documentType];
    if (branchId != null) {
      where.write(' AND branch_id = ?');
      args.add(branchId);
    }
    final db = await _database.database;
    final rows = await db.query(
      'offline_documents',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return Future.wait(rows.map(OfflineDocumentRecord.fromRow));
  }

  /// Finds the newest locally queued revision for a purchase owned by
  /// the currently authenticated user. The payload is encrypted, so the
  /// purchase ID is matched after decrypting candidate rows.
  /// Finds a local document by its globally unique document ID while
  /// enforcing the authenticated user scope. Useful when the caller does not
  /// yet know the server company/ID mapping for a locally-created document.
  Future<OfflineDocumentRecord?> getByDocumentId({
    required String documentId,
    String? documentType,
  }) async {
    final userId = await _currentUserId();
    if (userId == null || userId.isEmpty) return null;
    final where = StringBuffer('document_id = ? AND user_id = ?');
    final args = <Object?>[documentId, userId];
    if (documentType != null && documentType.isNotEmpty) {
      where.write(' AND document_type = ?');
      args.add(documentType);
    }
    final db = await _database.database;
    final rows = await db.query(
      'offline_documents',
      where: where.toString(),
      whereArgs: args,
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return OfflineDocumentRecord.fromRow(rows.first);
  }

  /// Finds the latest local create/update operation for a product unit.
  /// Product-unit IDs live inside the encrypted payload, so candidates are
  /// scanned within the authenticated company/user scope.
  Future<OfflineDocumentRecord?> getLatestProductUomOperation({
    required String companyId,
    required String unitId,
  }) async {
    final userId = await _currentUserId();
    if (userId == null || userId.isEmpty) return null;
    final db = await _database.database;
    final rows = await db.query(
      'offline_documents',
      where: 'document_type = ? AND company_id = ? AND user_id = ?',
      whereArgs: ['product_uom', companyId, userId],
      orderBy: 'created_at DESC',
    );
    for (final row in rows) {
      final record = await OfflineDocumentRecord.fromRow(row);
      if (record.payload['id']?.toString() == unitId) return record;
    }
    return null;
  }

  Future<OfflineDocumentRecord?> getLatestPurchaseUpdate({
    required String purchaseId,
    required String userId,
  }) async {
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) return null;
    final db = await _database.database;
    final rows = await db.query(
      'offline_documents',
      where: "document_type = ? AND user_id = ? AND status IN (?, ?, ?, ?)",
      whereArgs: [
        'purchase_invoice_update',
        userId,
        OfflineDocumentStatus.pending.name,
        OfflineDocumentStatus.syncing.name,
        OfflineDocumentStatus.failed.name,
        OfflineDocumentStatus.synced.name,
      ],
      // The purchase ID lives inside the encrypted payload, so a fixed limit
      // can hide an older invoice behind unrelated recent revisions. Scan all
      // candidate revisions for this user and select the matching newest one.
      orderBy: 'updated_at DESC',
    );

    for (final row in rows) {
      final record = await OfflineDocumentRecord.fromRow(row);
      if (record.payload['purchase_id']?.toString() == purchaseId) {
        return record;
      }
    }
    return null;
  }

  Future<void> updateStatus({
    required String companyId,
    required String documentId,
    required OfflineDocumentStatus status,
    String? error,
    String? serverId,
    String? serverNumber,
  }) async {
    final userId = await _currentUserId();
    if (userId == null) {
      throw StateError('Cannot update a local document outside the authenticated user scope.');
    }
    final db = await _database.database;
    await db.update(
      'offline_documents',
      {
        'status': status.name,
        'last_error': error,
        if (serverId != null) 'server_id': serverId,
        if (serverNumber != null) 'server_number': serverNumber,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'document_id = ? AND company_id = ? AND user_id = ?',
      whereArgs: [documentId, companyId, userId],
    );
  }
}
