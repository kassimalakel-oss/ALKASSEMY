import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_document_repository.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
import 'package:alqasemysoft/data/offline/stock_transfer_intent_repository.dart';
import 'package:alqasemysoft/data/offline/sync_outbox_repository.dart';
import 'package:alqasemysoft/services/offline_sync_service.dart';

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
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('queued stock transfer syncs atomically and clears its retry intent only after confirmation',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('stock-transfer-sync-');
    final connection = await databaseFactoryFfi.openDatabase(
      '${directory.path}/offline.db',
    );
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();

    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(
      keyStore: _MemoryKeyStore(),
    );
    OfflinePayloadCipher.instanceForTesting = cipher;

    try {
      final repository = StockTransferIntentRepository(
        database: database,
        currentUserId: () async => 'user-1',
        cipher: cipher,
      );
      final intent = await repository.getOrCreate(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: 'company-1|product-1|warehouse-a|warehouse-b|2.5|memo',
        payload: {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'from_warehouse_id': 'warehouse-a',
          'to_warehouse_id': 'warehouse-b',
          'quantity': 2.5,
          'period_id': 'period-2026',
          'notes': 'memo',
        },
      );

      final calls = <Map<String, dynamic>>[];
      final service = OfflineSyncService.testing(
        outbox: SyncOutboxRepository(
          database: database,
          userIdResolver: () async => 'user-1',
          cipher: cipher,
        ),
        documents: OfflineDocumentRepository(
          database: database,
          userIdResolver: () async => 'user-1',
        ),
        currentUserId: () => 'user-1',
        companyIdResolver: (userId) async {
          expect(userId, 'user-1');
          return 'company-1';
        },
        rpc: (functionName, params) async {
          expect(functionName, 'sync_stock_transfer_v1');
          calls.add(params);
          return {
            'success': true,
            'transfer_id': 'transfer-1',
            'from_movement_id': 'movement-out-1',
            'to_movement_id': 'movement-in-1',
          };
        },
      );

      await service.syncPendingNow();

      expect(calls, hasLength(1));
      expect(calls.single['p_operation_id'], intent.operationId);
      expect(
        calls.single['p_payload'],
        {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'from_warehouse_id': 'warehouse-a',
          'to_warehouse_id': 'warehouse-b',
          'quantity': 2.5,
          'period_id': 'period-2026',
          'notes': 'memo',
        },
      );

      final outboxRows = await connection.query('sync_outbox');
      final documentRows = await connection.query('offline_documents');
      expect(outboxRows.single['status'], 'synced');
      expect(documentRows.single['status'], 'synced');
      expect(await connection.query('stock_transfer_intents'), hasLength(1));
      await repository.clearCompletedForScope(
        companyId: 'company-1',
        userId: 'user-1',
      );
      expect(await connection.query('stock_transfer_intents'), isEmpty);

      await service.syncPendingNow();
      expect(calls, hasLength(1));
    } finally {
      OfflinePayloadCipher.instanceForTesting = previousCipher;
      await database.close();
      await directory.delete(recursive: true);
    }
  });
}
