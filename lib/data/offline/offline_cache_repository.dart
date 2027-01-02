import 'package:sqflite/sqflite.dart';

import 'offline_database.dart';
import 'offline_user_scope.dart';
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

  Map<String, Object?> toRow({
    required String encryptedPayload,
    required String userId,
  }) => {
    'user_id': userId,
    'company_id': companyId,
    'branch_id': branchId,
    'entity_type': entityType,
    'entity_id': entityId,
    'payload_json': encryptedPayload,
    'server_version': serverVersion,
    'fetched_at': fetchedAt.toUtc().toIso8601String(),
    'is_deleted': isDeleted ? 1 : 0,
  };

  static Future<OfflineCacheRecord> fromRow(
    Map<String, Object?> row, {
    OfflinePayloadCipher? cipher,
  }) async {
    return OfflineCacheRecord(
      companyId: row['company_id']! as String,
      branchId: row['branch_id']! as String,
      entityType: row['entity_type']! as String,
      entityId: row['entity_id']! as String,
      payload: await (cipher ?? OfflinePayloadCipher.instance).decryptMap(
        row['payload_json']! as String,
      ),
      fetchedAt: DateTime.parse(row['fetched_at']! as String).toUtc(),
      serverVersion: row['server_version'] as String?,
      isDeleted: (row['is_deleted']! as int) == 1,
    );
  }
}

class OfflineCacheDatasetFreshness {
  const OfflineCacheDatasetFreshness({
    required this.companyId,
    required this.branchId,
    required this.entityType,
    required this.latestFetchedAt,
    required this.recordCount,
  });

  final String companyId;
  final String branchId;
  final String entityType;
  final DateTime latestFetchedAt;
  final int recordCount;
}

/// Local reference-data cache, isolated by user, company, and branch.
class OfflineCacheRepository {
  OfflineCacheRepository({
    OfflineDatabase? database,
    this._userIdResolver,
    OfflinePayloadCipher? cipher,
  }) : _offlineDatabase = database ?? OfflineDatabase.instance,
       _cipher = cipher ?? OfflinePayloadCipher.instance;

  final OfflineDatabase _offlineDatabase;
  final Future<String?> Function()? _userIdResolver;
  final OfflinePayloadCipher _cipher;

  Future<String?> _resolveUserId() =>
      _userIdResolver?.call() ?? OfflineUserScope.currentUserId();

  Future<String> _requireUserId() async {
    final userId = await _resolveUserId();
    if (userId == null || userId.isEmpty) {
      throw StateError('Offline cache access requires a verified user scope.');
    }
    return userId;
  }

  Future<void> put(
    OfflineCacheRecord record, {
    Transaction? transaction,
  }) async {
    final userId = await _requireUserId();
    final executor = transaction ?? await _offlineDatabase.database;
    final encrypted = await _cipher.encryptMap(record.payload);
    await executor.insert(
      'offline_cache',
      record.toRow(encryptedPayload: encrypted, userId: userId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> putAll(
    Iterable<OfflineCacheRecord> records, {
    Transaction? transaction,
  }) async {
    final userId = await _requireUserId();
    final executor = transaction ?? await _offlineDatabase.database;
    final batch = executor.batch();
    for (final record in records) {
      final encrypted = await _cipher.encryptMap(record.payload);
      batch.insert(
        'offline_cache',
        record.toRow(encryptedPayload: encrypted, userId: userId),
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
    final userId = await _resolveUserId();
    if (userId == null || userId.isEmpty) return [];
    final db = await _offlineDatabase.database;
    final rows = await db.query(
      'offline_cache',
      where: includeDeleted
          ? 'user_id = ? AND company_id = ? AND branch_id = ? AND entity_type = ?'
          : 'user_id = ? AND company_id = ? AND branch_id = ? AND entity_type = ? AND is_deleted = 0',
      whereArgs: [userId, companyId, branchId, entityType],
      orderBy: 'entity_id ASC',
    );
    return Future.wait(
      rows.map((row) => OfflineCacheRecord.fromRow(row, cipher: _cipher)),
    );
  }

  /// Retrieves one cached entity by its globally unique identifier.
  /// The authenticated user is always part of the lookup predicate.
  Future<OfflineCacheRecord?> getByEntityId({
    required String entityType,
    required String entityId,
    String? companyId,
    String? branchId,
    bool includeDeleted = false,
  }) async {
    final userId = await _resolveUserId();
    if (userId == null || userId.isEmpty) return null;
    final where = StringBuffer(
      'user_id = ? AND entity_type = ? AND entity_id = ?',
    );
    final args = <Object?>[userId, entityType, entityId];
    if (companyId != null) {
      where.write(' AND company_id = ?');
      args.add(companyId);
    }
    if (branchId != null) {
      where.write(' AND branch_id = ?');
      args.add(branchId);
    }
    if (!includeDeleted) {
      where.write(' AND is_deleted = 0');
    }
    final db = await _offlineDatabase.database;
    final rows = await db.query(
      'offline_cache',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'fetched_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return OfflineCacheRecord.fromRow(rows.first, cipher: _cipher);
  }

  /// Latest successful server-fetch timestamp for the current user's cache.
  Future<DateTime?> getLatestFetchedAt({String? companyId}) async {
    final userId = await _resolveUserId();
    if (userId == null || userId.isEmpty) return null;
    final db = await _offlineDatabase.database;
    final where = StringBuffer('user_id = ?');
    final args = <Object?>[userId];
    if (companyId != null && companyId.isNotEmpty) {
      where.write(' AND company_id = ?');
      args.add(companyId);
    }
    final rows = await db.rawQuery(
      'SELECT MAX(fetched_at) AS latest_fetched_at FROM offline_cache WHERE $where',
      args,
    );
    final value = rows.isEmpty
        ? null
        : rows.first['latest_fetched_at']?.toString();
    return value == null ? null : DateTime.tryParse(value)?.toUtc();
  }

  /// Returns freshness per cached dataset, never mixing users, companies,
  /// branches, or entity types. Deleted/tombstone rows are excluded from count,
  /// but still contribute to freshness because they are part of the sync state.
  Future<List<OfflineCacheDatasetFreshness>> getDatasetFreshness({
    String? companyId,
  }) async {
    final userId = await _resolveUserId();
    if (userId == null || userId.isEmpty) return [];
    final db = await _offlineDatabase.database;
    final where = StringBuffer('user_id = ?');
    final args = <Object?>[userId];
    if (companyId != null && companyId.isNotEmpty) {
      where.write(' AND company_id = ?');
      args.add(companyId);
    }
    final rows = await db.rawQuery(
      'SELECT company_id, branch_id, entity_type, '
      'MAX(fetched_at) AS latest_fetched_at, '
      'SUM(CASE WHEN is_deleted = 0 THEN 1 ELSE 0 END) AS record_count '
      'FROM offline_cache WHERE $where '
      'GROUP BY company_id, branch_id, entity_type '
      'ORDER BY entity_type ASC, branch_id ASC',
      args,
    );
    return rows.map((row) {
      final fetchedAt = DateTime.tryParse(
        row['latest_fetched_at']?.toString() ?? '',
      );
      if (fetchedAt == null) {
        throw const FormatException(
          'Invalid offline cache timestamp for dataset',
        );
      }
      return OfflineCacheDatasetFreshness(
        companyId: row['company_id']! as String,
        branchId: row['branch_id']! as String,
        entityType: row['entity_type']! as String,
        latestFetchedAt: fetchedAt.toUtc(),
        recordCount: (row['record_count'] as num?)?.toInt() ?? 0,
      );
    }).toList();
  }

  /// Atomically replaces one cached dataset scope after a successful server read.
  Future<void> replaceScope({
    required String companyId,
    String branchId = '',
    required String entityType,
    required Iterable<OfflineCacheRecord> records,
  }) async {
    final userId = await _requireUserId();
    final db = await _offlineDatabase.database;
    final encryptedRows = <Map<String, Object?>>[];
    for (final record in records) {
      final encrypted = await _cipher.encryptMap(record.payload);
      encryptedRows.add(
        record.toRow(encryptedPayload: encrypted, userId: userId),
      );
    }
    await db.transaction((transaction) async {
      await transaction.delete(
        'offline_cache',
        where:
            'user_id = ? AND company_id = ? AND branch_id = ? AND entity_type = ?',
        whereArgs: [userId, companyId, branchId, entityType],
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
    final userId = await _resolveUserId();
    if (userId == null || userId.isEmpty) return;
    final db = await _offlineDatabase.database;
    await db.delete(
      'offline_cache',
      where:
          'user_id = ? AND company_id = ? AND branch_id = ? AND entity_type = ?',
      whereArgs: [userId, companyId, branchId, entityType],
    );
  }
}
