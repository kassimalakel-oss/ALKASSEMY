import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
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

  test('offline cache records and scope replacement are isolated by user', () async {
    final raw = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    final database = OfflineDatabase.testing(raw);
    await database.createSchemaForTesting();
    final cipher = OfflinePayloadCipher.testing(keyStore: _MemoryKeyStore());
    var currentUserId = 'user-a';
    final cache = OfflineCacheRepository(
      database: database,
      cipher: cipher,
      userIdResolver: () async => currentUserId,
    );

    OfflineCacheRecord record(String id, String owner) => OfflineCacheRecord(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'customers',
      entityId: id,
      payload: {'owner': owner},
      fetchedAt: DateTime.utc(2026, 12, 27),
    );

    await cache.put(record('same-record', 'user-a'));
    expect(
      await cache.getLatestFetchedAt(companyId: 'company-1'),
      DateTime.utc(2026, 12, 27),
    );
    currentUserId = 'user-b';
    await cache.put(record('same-record', 'user-b'));

    final userBRows = await cache.getAll(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'customers',
    );
    expect(userBRows.map((row) => row.payload['owner']), ['user-b']);

    final userBById = await cache.getByEntityId(
      entityType: 'customers',
      entityId: 'same-record',
    );
    expect(userBById?.payload['owner'], 'user-b');

    currentUserId = 'user-a';
    final userARows = await cache.getAll(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'customers',
    );
    expect(userARows.map((row) => row.payload['owner']), ['user-a']);

    final userAById = await cache.getByEntityId(
      entityType: 'customers',
      entityId: 'same-record',
    );
    expect(userAById?.payload['owner'], 'user-a');

    currentUserId = 'user-b';
    await cache.replaceScope(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'customers',
      records: [record('replacement', 'user-b')],
    );

    final replacedUserBRows = await cache.getAll(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'customers',
    );
    expect(replacedUserBRows.map((row) => row.entityId), ['replacement']);

    currentUserId = 'user-a';
    final preservedUserARows = await cache.getAll(
      companyId: 'company-1',
      branchId: 'branch-1',
      entityType: 'customers',
    );
    expect(preservedUserARows.map((row) => row.entityId), ['same-record']);

    await database.close();
  });
}
