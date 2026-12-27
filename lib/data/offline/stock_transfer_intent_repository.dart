import 'package:sqflite/sqflite.dart';

import 'offline_database.dart';
import 'offline_operation_id.dart';
import 'offline_user_scope.dart';

/// Persists only the idempotency key and canonical form fingerprint for a
/// stock transfer. It deliberately does not enqueue offline stock writes.
/// Keeping the key after an uncertain network result lets the client safely
/// replay the exact RPC after an app restart and receive the server's cached
/// idempotent result.
class StockTransferIntentRepository {
  StockTransferIntentRepository({
    OfflineDatabase? database,
    Future<String?> Function()? currentUserId,
  })  : _database = database ?? OfflineDatabase.instance,
        _currentUserId = currentUserId ?? OfflineUserScope.currentUserId;

  final OfflineDatabase _database;
  final Future<String?> Function() _currentUserId;

  Future<String> getOrCreate({
    required String companyId,
    required String userId,
    required String fingerprint,
  }) async {
    if (companyId.trim().isEmpty ||
        userId.trim().isEmpty ||
        fingerprint.isEmpty) {
      throw ArgumentError('Company, user and transfer fingerprint are required.');
    }
    final activeUserId = await _currentUserId();
    if (activeUserId == null || activeUserId != userId) {
      throw StateError('Cannot persist a stock transfer outside the authenticated user scope.');
    }

    return _database.transaction((transaction) async {
      final rows = await transaction.query(
        'stock_transfer_intents',
        columns: ['operation_id'],
        where: 'company_id = ? AND user_id = ? AND fingerprint = ?',
        whereArgs: [companyId, userId, fingerprint],
        limit: 1,
      );
      if (rows.isNotEmpty) return rows.first['operation_id']! as String;

      final operationId = newOfflineOperationId();
      await transaction.insert(
        'stock_transfer_intents',
        {
          'operation_id': operationId,
          'company_id': companyId,
          'user_id': userId,
          'fingerprint': fingerprint,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      return operationId;
    });
  }

  Future<void> complete({
    required String operationId,
    required String companyId,
    required String userId,
  }) async {
    final activeUserId = await OfflineUserScope.currentUserId();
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
