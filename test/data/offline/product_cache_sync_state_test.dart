import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alqasemysoft/data/offline/offline_cache_repository.dart';
import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';

class _ProductCacheKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('product pending and conflict markers survive cache reads; delete tombstones stay hidden by default', () async {
    final raw = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    final database = OfflineDatabase.testing(raw);
    await database.createSchemaForTesting();
    final cipher = OfflinePayloadCipher.testing(keyStore: _ProductCacheKeyStore());
    final cache = OfflineCacheRepository(
      database: database,
      cipher: cipher,
      userIdResolver: () async => 'user-products',
    );

    await cache.put(OfflineCacheRecord(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'products',
      entityId: 'pending-product',
      payload: {
        'id': 'pending-product',
        'code': 'PRD-001',
        '_offline_pending_sync': true,
        '_offline_operation_id': 'operation-create',
      },
      fetchedAt: DateTime.utc(2027, 1, 2),
    ));
    await cache.put(OfflineCacheRecord(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'products',
      entityId: 'conflict-product',
      payload: {
        'id': 'conflict-product',
        'code': 'PRD-002',
        '_offline_sync_conflict': true,
      },
      fetchedAt: DateTime.utc(2027, 1, 2),
    ));
    await cache.put(OfflineCacheRecord(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'products',
      entityId: 'deleted-product',
      payload: {
        'id': 'deleted-product',
        'code': 'PRD-003',
        'is_active': false,
        '_offline_pending_sync': true,
        '_offline_operation_id': 'operation-delete',
      },
      fetchedAt: DateTime.utc(2027, 1, 2),
      isDeleted: true,
    ));

    final visible = await cache.getAll(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'products',
    );
    expect(visible.map((row) => row.entityId).toSet(),
        {'pending-product', 'conflict-product'});

    final all = await cache.getAll(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'products',
      includeDeleted: true,
    );
    final pending = all.singleWhere((row) => row.entityId == 'pending-product');
    final conflict = all.singleWhere((row) => row.entityId == 'conflict-product');
    final deleted = all.singleWhere((row) => row.entityId == 'deleted-product');
    expect(pending.payload['_offline_pending_sync'], isTrue);
    expect(conflict.payload['_offline_sync_conflict'], isTrue);
    expect(deleted.isDeleted, isTrue);
    expect(deleted.payload['_offline_operation_id'], 'operation-delete');
    expect(
      await cache.getByEntityId(
        entityType: 'products',
        entityId: 'deleted-product',
        companyId: 'company-1',
      ),
      isNull,
    );
    final tombstoneById = await cache.getByEntityId(
      entityType: 'products',
      entityId: 'deleted-product',
      companyId: 'company-1',
      includeDeleted: true,
    );
    expect(tombstoneById?.isDeleted, isTrue);
    expect(tombstoneById?.branchId, 'branch-1');

    await database.close();
  });
}
