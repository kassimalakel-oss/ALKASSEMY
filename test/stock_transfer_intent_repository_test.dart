import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/stock_transfer_intent_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late String databasePath;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('stock-transfer-intent-');
    databasePath = '${directory.path}/offline.db';
  });

  tearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('reuses the same operation ID after database close and reopen', () async {
    final firstConnection = await databaseFactoryFfi.openDatabase(databasePath);
    final firstDatabase = OfflineDatabase.testing(firstConnection);
    await firstDatabase.createSchemaForTesting();

    final firstRepository = StockTransferIntentRepository(
      database: firstDatabase,
      currentUserId: () async => 'user-1',
    );

    final firstId = await firstRepository.getOrCreate(
      companyId: 'company-1',
      userId: 'user-1',
      fingerprint: 'canonical-transfer-payload-v1',
    );

    // Simulate the process being terminated while the server result is uncertain.
    await firstDatabase.close();

    final reopenedConnection = await databaseFactoryFfi.openDatabase(databasePath);
    final reopenedDatabase = OfflineDatabase.testing(reopenedConnection);
    final reopenedRepository = StockTransferIntentRepository(
      database: reopenedDatabase,
      currentUserId: () async => 'user-1',
    );

    final recoveredId = await reopenedRepository.getOrCreate(
      companyId: 'company-1',
      userId: 'user-1',
      fingerprint: 'canonical-transfer-payload-v1',
    );

    expect(recoveredId, firstId);

    await expectLater(
      StockTransferIntentRepository(
        database: reopenedDatabase,
        currentUserId: () async => 'user-2',
      ).getOrCreate(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: 'canonical-transfer-payload-v1',
      ),
      throwsA(isA<StateError>()),
    );

    await reopenedRepository.complete(
      operationId: recoveredId,
      companyId: 'company-1',
      userId: 'user-1',
    );

    final nextId = await reopenedRepository.getOrCreate(
      companyId: 'company-1',
      userId: 'user-1',
      fingerprint: 'canonical-transfer-payload-v1',
    );
    expect(nextId, isNot(recoveredId));

    await reopenedDatabase.close();
  });

  test('returns one ID for concurrent requests with the same fingerprint', () async {
    final connection = await databaseFactoryFfi.openDatabase(databasePath);
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final repository = StockTransferIntentRepository(
      database: database,
      currentUserId: () async => 'user-1',
    );

    final ids = await Future.wait(List.generate(
      8,
      (_) => repository.getOrCreate(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: 'same-payload',
      ),
    ));

    expect(ids.toSet(), hasLength(1));
    await database.close();
  });
}
