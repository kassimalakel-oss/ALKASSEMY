import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_document_repository.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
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

  test('offline journal uses the atomic journal RPC and stores the confirmed server identity', () async {
    final directory = await Directory.systemTemp.createTemp('offline-journal-sync-');
    final connection = await databaseFactoryFfi.openDatabase(
      '${directory.path}/offline.db',
    );
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();

    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(keyStore: _MemoryKeyStore());
    OfflinePayloadCipher.instanceForTesting = cipher;

    try {
      final outbox = SyncOutboxRepository(
        database: database,
        userIdResolver: () async => 'user-1',
        cipher: cipher,
      );
      final documents = OfflineDocumentRepository(
        database: database,
        outbox: outbox,
        userIdResolver: () async => 'user-1',
      );
      const idempotencyKey = 'journal-idempotency-001';
      final saved = await documents.saveQueuedDocument(
        documentType: 'journal_entry',
        operationType: 'journal_entry.create',
        companyId: 'company-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'local-journal-1',
        localNumber: 'LOCAL-001',
        payload: {
          'company_id': 'company-1',
          'period_id': 'period-1',
          'date': '2026-12-29',
          'description': 'Offline journal test',
          'created_by': 'user-1',
          'entry_type': 'MANUAL',
          'details': [
            {'account_id': 'cash-account', 'debit': 100, 'credit': 0},
            {'account_id': 'capital-account', 'debit': 0, 'credit': 100},
          ],
          'currency_code': 'YER',
          'exchange_rate': 1,
          'idempotency_key': idempotencyKey,
        },
      );

      // The queued journal must remain readable from SQLite before and
      // after synchronization, including its complete accounting lines.
      final localBeforeSync = await documents.getByDocumentType(
        companyId: 'company-1',
        documentType: 'journal_entry',
      );
      expect(localBeforeSync, hasLength(1));
      expect(localBeforeSync.single.documentId, saved.documentId);
      expect(
        (await documents.getByIdOrServerId(saved.documentId))?.documentId,
        saved.documentId,
      );
      expect(localBeforeSync.single.status, OfflineDocumentStatus.pending);
      expect(
        localBeforeSync.single.payload['details'],
        hasLength(2),
      );

      String? dispatchedFunction;
      Map<String, dynamic>? dispatchedParams;
      final service = OfflineSyncService.testing(
        outbox: outbox,
        documents: documents,
        currentUserId: () => 'user-1',
        companyIdResolver: (userId) async {
          expect(userId, 'user-1');
          return 'company-1';
        },
        rpc: (functionName, params) async {
          dispatchedFunction = functionName;
          dispatchedParams = params;
          return {
            'success': true,
            'entry_id': 'server-entry-42',
            'entry_number': 42,
          };
        },
      );

      await service.syncPendingNow();

      expect(dispatchedFunction, 'post_journal_entry_v3');
      expect(dispatchedParams?['p_company_id'], 'company-1');
      expect(dispatchedParams?['p_period_id'], 'period-1');
      expect(dispatchedParams?['p_idempotency_key'], idempotencyKey);
      expect(dispatchedParams?['p_details'], hasLength(2));

      final outboxRows = await connection.query(
        'sync_outbox',
        where: 'operation_id = ?',
        whereArgs: [saved.operationId],
      );
      final documentRows = await connection.query(
        'offline_documents',
        where: 'document_id = ?',
        whereArgs: [saved.documentId],
      );
      expect(outboxRows.single['status'], 'synced');
      expect(documentRows.single['status'], 'synced');
      expect(documentRows.single['server_id'], 'server-entry-42');
      expect(documentRows.single['server_number'], '42');

      final localAfterSync = await documents.getByDocumentType(
        companyId: 'company-1',
        documentType: 'journal_entry',
      );
      expect(localAfterSync, hasLength(1));
      expect(localAfterSync.single.status, OfflineDocumentStatus.synced);
      expect(localAfterSync.single.serverId, 'server-entry-42');
      expect(localAfterSync.single.serverNumber, '42');
      expect(
        (await documents.getByIdOrServerId('server-entry-42'))?.documentId,
        saved.documentId,
      );
    } finally {
      OfflinePayloadCipher.instanceForTesting = previousCipher;
      await database.close();
      await directory.delete(recursive: true);
    }
  });
}
