import 'package:sqflite/sqflite.dart';

import 'offline_database.dart';
import 'offline_payload_cipher.dart';

class OfflineCacheRecord {
  const OfflineCacheRecord({
    required this.companyId,
    required this.entityType,
    required this.entityId,
    required this.payload,
    required this.fetchedAt,
    this.branchId = '',
    this.serverVersion,
    this.isDeleted = false,
  });

  final String companyId;
  final String branchId;
  final String entityType;
  final String entityId;
  final Map<String, dynamic> payload;
  final DateTime fetchedAt;
  final String? serverVersion;
  final bool isDeleted;

  Map<String, Object?> toRow({required String encryptedPayload}) => {
        'company_id': companyId,
        'branch_id': branchId,
        'entity_type': entityType,
        'entity_id': entityId,
        'payload_json': encryptedPayload,
        'server_version': serverVersion,
        'fetched_at': fetchedAt.toUtc().toIso8601String(),
        'is_deleted': isDeleted ? 1 : 0,
      };

  static Future<OfflineCacheRecord> fromRow(Map<String, Object?> row) async {
    return OfflineCacheRecord(
      companyId: row['company_id']! as String,
      branchId: row['branch_id']! as String,
      entityType: row['entity_type']! as String,
      entityId: row['entity_id']! as String,
      payload: await OfflinePayloadCipher.instance.decryptMap(
        row['payload_json']! as String,
      ),
      fetchedAt: DateTime.parse(row['fetched_at']! as String).toUtc(),
      serverVersion: row['server_version'] as String?,
      isDeleted: (row['is_deleted']! as int) == 1,
    );
  }
}

/// Local reference-data cache, always isolated by company and branch.
class OfflineCacheRepository {
  OfflineCacheRepository({OfflineDatabase? database})
      : _offlineDatabase = database ?? OfflineDatabase.instance;

  final OfflineDatabase _offlineDatabase;

  Future<void> put(
    OfflineCacheRecord record, {
    Transaction? transaction,
  }) async {
    final executor = transaction ?? await _offlineDatabase.database;
    final encrypted = await OfflinePayloadCipher.instance
        .encryptMap(record.payload);
    await executor.insert(
      'offline_cache',
      record.toRow(encryptedPayload: encrypted),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> putAll(
    Iterable<OfflineCacheRecord> records, {
    Transaction? transaction,
  }) async {
    final executor = transaction ?? await _offlineDatabase.database;
    final batch = executor.batch();
    for (final record in records) {
      final encrypted = await OfflinePayloadCipher.instance
          .encryptMap(record.payload);
      batch.insert(
        'offline_cache',
        record.toRow(encryptedPayload: encrypted),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<OfflineCacheRecord>> getAll({
    required String companyId,
    String branchId = '',
    required String entityType,
    bool includeDeleted = false,
  }) async {
    final db = await _offlineDatabase.database;
    final rows = await db.query(
      'offline_cache',
      where: includeDeleted
          ? 'company_id = ? AND branch_id = ? AND entity_type = ?'
          : 'company_id = ? AND branch_id = ? AND entity_type = ? AND is_deleted = 0',
      whereArgs: [companyId, branchId, entityType],
      orderBy: 'entity_id ASC',
    );
    return Future.wait(rows.map(OfflineCacheRecord.fromRow));
  }

  /// Atomically replaces one cached dataset scope after a successful server read.
  Future<void> replaceScope({
    required String companyId,
    String branchId = '',
    required String entityType,
    required Iterable<OfflineCacheRecord> records,
  }) async {
    final db = await _offlineDatabase.database;
    final encryptedRows = <Map<String, Object?>>[];
    for (final record in records) {
      final encrypted = await OfflinePayloadCipher.instance.encryptMap(record.payload);
      encryptedRows.add(record.toRow(encryptedPayload: encrypted));
    }
    await db.transaction((transaction) async {
      await transaction.delete(
        'offline_cache',
        where: 'company_id = ? AND branch_id = ? AND entity_type = ?',
        whereArgs: [companyId, branchId, entityType],
      );
      final batch = transaction.batch();
      for (final row in encryptedRows) {
        batch.insert(
          'offline_cache',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> clearScope({
    required String companyId,
    String branchId = '',
    required String entityType,
  }) async {
    final db = await _offlineDatabase.database;
    await db.delete(
      'offline_cache',
      where: 'company_id = ? AND branch_id = ? AND entity_type = ?',
      whereArgs: [companyId, branchId, entityType],
    );
  }
}
