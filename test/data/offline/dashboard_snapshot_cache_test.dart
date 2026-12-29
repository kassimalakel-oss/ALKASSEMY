import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alqasemysoft/data/offline/dashboard_snapshot_cache.dart';
import 'package:alqasemysoft/data/offline/offline_cache_repository.dart';
import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';

class _MemoryKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('dashboard snapshots are isolated by user, company and filter scope',
      () async {
    final raw = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    final database = OfflineDatabase.testing(raw);
    await database.createSchemaForTesting();
    var currentUserId = 'user-a';
    final cache = DashboardSnapshotCache(
      repository: OfflineCacheRepository(
        database: database,
        cipher: OfflinePayloadCipher.testing(
          keyStore: _MemoryKeyStore(),
        ),
        userIdResolver: () async => currentUserId,
      ),
    );

    await cache.write(
      entityType: 'dashboard_summary_v1',
      companyId: 'company-a',
      periodId: 'period-a',
      payload: {'cash_balance': 10000.0},
    );

    expect(
      (await cache.read(
        entityType: 'dashboard_summary_v1',
        companyId: 'company-a',
        periodId: 'period-a',
      ))?['cash_balance'],
      10000.0,
    );
    currentUserId = 'user-b';
    expect(
      await cache.read(
        entityType: 'dashboard_summary_v1',
        companyId: 'company-a',
        periodId: 'period-a',
      ),
      isNull,
    );
    currentUserId = 'user-a';
    expect(
      await cache.read(
        entityType: 'dashboard_summary_v1',
        companyId: 'company-a',
        periodId: 'period-b',
      ),
      isNull,
    );
    expect(
      await cache.read(
        entityType: 'dashboard_summary_v1',
        companyId: 'company-b',
        periodId: 'period-a',
      ),
      isNull,
    );

    await cache.write(
      entityType: 'dashboard_inventory_v1',
      companyId: 'company-a',
      warehouseId: 'warehouse-a',
      payload: {'total_stock_value': 70000.0},
    );
    expect(
      (await cache.read(
        entityType: 'dashboard_inventory_v1',
        companyId: 'company-a',
        warehouseId: 'warehouse-a',
      ))?['total_stock_value'],
      70000.0,
    );
    expect(
      await cache.read(
        entityType: 'dashboard_inventory_v1',
        companyId: 'company-a',
        warehouseId: 'warehouse-b',
      ),
      isNull,
    );

    await database.close();
  });
}
