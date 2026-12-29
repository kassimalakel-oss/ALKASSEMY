import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_document_repository.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
import 'package:alqasemysoft/data/offline/sync_outbox_repository.dart';
import 'package:alqasemysoft/services/offline_sync_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MemoryKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _Harness {
  _Harness(this.database, this.outbox, this.documents, this.worker);
  final OfflineDatabase database;
  final SyncOutboxRepository outbox;
  final OfflineDocumentRepository documents;
  final OfflineSyncService worker;

  static Future<_Harness> create(OfflineSyncRpc rpc) async {
    final raw = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    final database = OfflineDatabase.testing(raw);
    await database.createSchemaForTesting();
    Future<String> userIdResolver() async => 'user-1';
    final outbox = SyncOutboxRepository(
      database: database,
      userIdResolver: userIdResolver,
    );
    final documents = OfflineDocumentRepository(
      database: database,
      outbox: outbox,
      userIdResolver: userIdResolver,
    );
    final worker = OfflineSyncService.testing(
      outbox: outbox,
      documents: documents,
      currentUserId: () => 'user-1',
      companyIdResolver: (_) async => 'company-1',
      rpc: rpc,
    );
    return _Harness(database, outbox, documents, worker);
  }

  Future<OfflineDocumentRecord> queuePurchaseRevision() {
    return documents.saveQueuedDocument(
      documentType: 'purchase_invoice_update',
      operationType: 'purchase_invoice.update',
      companyId: 'company-1',
      branchId: 'branch-1',
      userId: 'user-1',
      deviceId: 'device-1',
      documentId: 'local-purchase-1',
      localNumber: 'LOCAL-PUR-1',
      payload: {
        'operation': 'update',
        'purchase_id': 'server-purchase-1',
        'expected_version': 7,
        'header': {'notes': 'edited offline'},
        'items': [
          {'product_id': 'product-1', 'quantity': 3, 'unit_price': 25}
        ],
      },
    );
  }

  Future<OfflineDocumentRecord> queueSalesInvoiceRevision() {
    return documents.saveQueuedDocument(
      documentType: 'sales_invoice_update',
      operationType: 'sales_invoice.update',
      companyId: 'company-1',
      branchId: 'branch-1',
      userId: 'user-1',
      deviceId: 'device-1',
      documentId: 'local-sales-invoice-update',
      localNumber: 'UPDATE-SAL-1',
      payload: {
        'operation': 'update',
        'invoice_id': 'server-sales-invoice-1',
        'expected_version': 4,
        'header': {'notes': 'sales invoice revision'},
        'items': [
          {'product_id': 'product-1', 'quantity': 2, 'unit_price': 20}
        ],
      },
    );
  }

  Future<OfflineDocumentRecord> queueSalesReturnRevision() {
    return documents.saveQueuedDocument(
      documentType: 'sales_return_update',
      operationType: 'sales_return.update',
      companyId: 'company-1',
      branchId: 'branch-1',
      userId: 'user-1',
      deviceId: 'device-1',
      documentId: 'local-sales-return-update',
      localNumber: 'UPDATE-SR-1',
      payload: {
        'operation': 'update',
        'return_id': 'server-sales-return-1',
        'original_invoice_id': 'server-sales-invoice-1',
        'expected_version': 6,
        'header': {'reason': 'sales return revision'},
        'items': [
          {'source_item_id': 'source-line-1', 'product_id': 'product-1', 'quantity': 1, 'unit_price': 20}
        ],
      },
    );
  }

  Future<Map<String, Object?>> outboxRow(String operationId) async {
    final db = await database.database;
    return (await db.query(
      'sync_outbox',
      where: 'operation_id = ?',
      whereArgs: [operationId],
      limit: 1,
    )).single;
  }

  Future<Map<String, Object?>> documentRow(String documentId) async {
    final db = await database.database;
    return (await db.query(
      'offline_documents',
      where: 'document_id = ?',
      whereArgs: [documentId],
      limit: 1,
    )).single;
  }

  Future<void> makeFailedOperationDue(String operationId) async {
    final db = await database.database;
    await db.update(
      'sync_outbox',
      {'next_attempt_at': DateTime.utc(2000).toIso8601String()},
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  Future<void> close() => database.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  OfflinePayloadCipher.instanceForTesting =
      OfflinePayloadCipher.testing(keyStore: _MemoryKeyStore());

  group('purchase invoice offline replay integration', () {
    test('offline documents and outbox rows are isolated by authenticated user', () async {
      final raw = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      final database = OfflineDatabase.testing(raw);
      await database.createSchemaForTesting();
      var activeUserId = 'user-a';
      Future<String> userIdResolver() async => activeUserId;
      final outbox = SyncOutboxRepository(
        database: database,
        userIdResolver: userIdResolver,
      );
      final documents = OfflineDocumentRepository(
        database: database,
        outbox: outbox,
        userIdResolver: userIdResolver,
      );

      Future<OfflineDocumentRecord> saveFor(String userId) {
        return documents.saveQueuedDocument(
          documentType: 'sales_invoice',
          operationType: 'sales_invoice.create',
          companyId: 'company-1',
          branchId: 'branch-1',
          userId: userId,
          deviceId: 'device-1',
          documentId: 'doc-$userId',
          localNumber: 'LOCAL-$userId',
          payload: {'owner': userId},
        );
      }

      try {
        final userADocument = await saveFor('user-a');
        activeUserId = 'user-b';
        final userBDocument = await saveFor('user-b');

        final userBDocuments = await documents.getByStatus(
          companyId: 'company-1',
          status: OfflineDocumentStatus.pending,
          limit: null,
        );
        expect(userBDocuments.map((record) => record.userId), ['user-b']);
        expect(
          await documents.getById(
            companyId: 'company-1',
            documentId: userADocument.documentId,
          ),
          isNull,
        );
        expect(
          (await outbox.getPending(companyId: 'company-1'))
              .map((operation) => operation.userId),
          ['user-b'],
        );

        activeUserId = 'user-a';
        final userADocuments = await documents.getByStatus(
          companyId: 'company-1',
          status: OfflineDocumentStatus.pending,
          limit: null,
        );
        expect(userADocuments.map((record) => record.userId), ['user-a']);
        expect(
          (await outbox.getPending(companyId: 'company-1'))
              .map((operation) => operation.userId),
          ['user-a'],
        );
        expect(
          await documents.getById(
            companyId: 'company-1',
            documentId: userBDocument.documentId,
          ),
          isNull,
        );
      } finally {
        await database.close();
      }
    });

    test('finds a revision behind more than 200 unrelated local updates', () async {
      final h = await _Harness.create((_, __) async => {
            'success': true,
            'purchase_id': 'server-purchase-1',
            'purchase_number': 'PUR-1',
          });
      try {
        final target = await h.documents.saveQueuedDocument(
          documentType: 'purchase_invoice_update',
          operationType: 'purchase_invoice.update',
          companyId: 'company-1',
          branchId: 'branch-1',
          userId: 'user-1',
          deviceId: 'device-1',
          documentId: 'target-local-update',
          localNumber: 'UPDATE-TARGET',
          payload: {
            'operation': 'update',
            'purchase_id': 'target-purchase',
            'expected_version': 4,
            'header': {
              'id': 'target-purchase',
              'document_version': 5,
              'purchase_number': 'PUR-TARGET',
            },
            'items': [
              {'product_id': 'product-1', 'quantity': 1, 'unit_price': 10}
            ],
          },
        );

        for (var i = 0; i < 205; i++) {
          await h.documents.saveQueuedDocument(
            documentType: 'purchase_invoice_update',
            operationType: 'purchase_invoice.update',
            companyId: 'company-1',
            branchId: 'branch-1',
            userId: 'user-1',
            deviceId: 'device-1',
            documentId: 'unrelated-local-update-$i',
            localNumber: 'UPDATE-OTHER-$i',
            payload: {
              'operation': 'update',
              'purchase_id': 'other-purchase-$i',
              'expected_version': 1,
              'header': {
                'id': 'other-purchase-$i',
                'document_version': 2,
                'purchase_number': 'PUR-OTHER-$i',
              },
              'items': [
                {'product_id': 'product-1', 'quantity': 1, 'unit_price': 10}
              ],
            },
          );
        }

        final allPending = await h.documents.getByStatus(
          companyId: 'company-1',
          status: OfflineDocumentStatus.pending,
          limit: null,
        );
        expect(allPending, hasLength(206));

        final found = await h.documents.getLatestPurchaseUpdate(
          purchaseId: 'target-purchase',
          userId: 'user-1',
        );
        expect(found?.documentId, target.documentId);
      } finally {
        await h.close();
      }
    });

    test('purchase cancellation uses its atomic RPC and stores server references', () async {
      final calls = <({String name, Map<String, dynamic> params})>[];
      final h = await _Harness.create((name, params) async {
        calls.add((name: name, params: Map<String, dynamic>.from(params)));
        return {
          'success': true,
          'purchase_id': 'server-purchase-1',
          'purchase_number': 'PUR-1',
          'cancellation_journal_entry_id': 'journal-cancel-1',
          'cancellation_operation_id': 'operation-cancel-1',
          'duplicate': false,
        };
      });
      try {
        final queued = await h.documents.saveQueuedDocument(
          documentType: 'purchase_invoice_cancel',
          operationType: 'purchase_invoice.cancel',
          companyId: 'company-1',
          branchId: 'branch-1',
          userId: 'user-1',
          deviceId: 'device-1',
          documentId: 'purchase-cancel-server-purchase-1',
          localNumber: 'CANCEL-PUR-1',
          payload: {
            'purchase_id': 'server-purchase-1',
            'local_document_id': 'local-purchase-1',
            'reason': 'integration test cancellation',
          },
        );

        await h.worker.syncPendingNow();

        expect(calls, hasLength(1));
        expect(calls.single.name, 'cancel_purchase_invoice_v1');
        expect(calls.single.params, {
          'p_purchase_id': 'server-purchase-1',
          'p_reason': 'integration test cancellation',
        });
        final outbox = await h.outboxRow(queued.operationId);
        final document = await h.documentRow(queued.documentId);
        expect(outbox['status'], 'synced');
        expect(document['status'], 'synced');
        expect(document['server_id'], 'server-purchase-1');
        expect(document['server_number'], 'PUR-1');
      } finally {
        await h.close();
      }
    });

    test('sales invoice cancellation uses its atomic RPC and stores server references', () async {
      final calls = <({String name, Map<String, dynamic> params})>[];
      final h = await _Harness.create((name, params) async {
        calls.add((name: name, params: Map<String, dynamic>.from(params)));
        return {
          'success': true,
          'invoice_id': 'server-invoice-1',
          'invoice_number': 'SAL-1',
          'cancellation_journal_entry_id': 'journal-cancel-1',
          'duplicate': false,
        };
      });
      try {
        final queued = await h.documents.saveQueuedDocument(
          documentType: 'sales_invoice_cancel',
          operationType: 'sales_invoice.cancel',
          companyId: 'company-1',
          branchId: 'branch-1',
          userId: 'user-1',
          deviceId: 'device-1',
          payload: {
            'invoice_id': 'server-invoice-1',
            'reason': 'integration test cancellation',
          },
        );
        await h.worker.syncPendingNow();

        expect(calls, hasLength(1));
        expect(calls.single.name, 'cancel_sales_invoice_v1');
        expect(calls.single.params, {
          'p_invoice_id': 'server-invoice-1',
          'p_reason': 'integration test cancellation',
        });
        expect((await h.outboxRow(queued.operationId))['status'], 'synced');
        final document = await h.documentRow(queued.documentId);
        expect(document['status'], 'synced');
        expect(document['server_id'], 'server-invoice-1');
        expect(document['server_number'], 'SAL-1');
      } finally {
        await h.close();
      }
    });

    test('sales return cancellation uses the shared atomic return RPC', () async {
      final calls = <({String name, Map<String, dynamic> params})>[];
      final h = await _Harness.create((name, params) async {
        calls.add((name: name, params: Map<String, dynamic>.from(params)));
        return {
          'success': true,
          'return_kind': 'sales',
          'return_id': 'server-return-1',
          'return_number': 'SR-1',
          'cancellation_journal_entry_id': 'journal-return-cancel-1',
          'duplicate': false,
        };
      });
      try {
        final queued = await h.documents.saveQueuedDocument(
          documentType: 'sales_return_cancel',
          operationType: 'sales_return.cancel',
          companyId: 'company-1',
          branchId: 'branch-1',
          userId: 'user-1',
          deviceId: 'device-1',
          payload: {
            'return_id': 'server-return-1',
            'reason': 'integration test return cancellation',
          },
        );
        await h.worker.syncPendingNow();

        expect(calls, hasLength(1));
        expect(calls.single.name, 'cancel_return_v1');
        expect(calls.single.params, {
          'p_return_kind': 'sales',
          'p_return_id': 'server-return-1',
          'p_reason': 'integration test return cancellation',
        });
        expect((await h.outboxRow(queued.operationId))['status'], 'synced');
        final document = await h.documentRow(queued.documentId);
        expect(document['status'], 'synced');
        expect(document['server_id'], 'server-return-1');
        expect(document['server_number'], 'SR-1');
      } finally {
        await h.close();
      }
    });

    test('success calls update RPC once and atomically stores server references', () async {
      final rpcCalls = <Map<String, dynamic>>[];
      final h = await _Harness.create((name, params) async {
        rpcCalls.add({'name': name, ...params});
        return {
          'success': true,
          'purchase_id': 'server-purchase-1',
          'purchase_number': 'PUR-2026-0091',
        };
      });
      try {
        final local = await h.queuePurchaseRevision();
        expect(local.status, OfflineDocumentStatus.pending);

        await h.worker.syncPendingNow();

        final outbox = await h.outboxRow(local.operationId);
        final document = await h.documentRow(local.documentId);
        expect(rpcCalls, hasLength(1));
        expect(rpcCalls.single['name'], 'sync_purchase_invoice_create_v1');
        expect(rpcCalls.single['p_operation_id'], local.operationId);
        expect((rpcCalls.single['p_payload'] as Map)['expected_version'], 7);
        expect(outbox['status'], 'synced');
        expect(outbox['attempts'], 1);
        expect(document['status'], 'synced');
        expect(document['server_id'], 'server-purchase-1');
        expect(document['server_number'], 'PUR-2026-0091');

        await h.worker.syncPendingNow();
        expect(rpcCalls, hasLength(1), reason: 'synced operations must never replay');
      } finally {
        await h.close();
      }
    });

    test('transient connection failure retries the same operation and then syncs', () async {
      var calls = 0;
      final operationIds = <String>[];
      final h = await _Harness.create((name, params) async {
        calls++;
        operationIds.add(params['p_operation_id'] as String);
        if (calls == 1) throw StateError('SocketException: connection lost');
        return {
          'success': true,
          'purchase_id': 'server-purchase-1',
          'purchase_number': 'PUR-2026-0091',
        };
      });
      try {
        final local = await h.queuePurchaseRevision();
        await h.worker.syncPendingNow();
        expect((await h.outboxRow(local.operationId))['status'], 'failed');
        expect((await h.documentRow(local.documentId))['status'], 'failed');
        expect((await h.outboxRow(local.operationId))['attempts'], 1);

        await h.makeFailedOperationDue(local.operationId);
        await h.worker.syncPendingNow();

        expect(calls, 2);
        expect(operationIds, [local.operationId, local.operationId]);
        expect((await h.outboxRow(local.operationId))['status'], 'synced');
        expect((await h.outboxRow(local.operationId))['attempts'], 2);
        expect((await h.documentRow(local.documentId))['server_id'], 'server-purchase-1');
      } finally {
        await h.close();
      }
    });

    test('lost RPC response after server commit replays the same idempotency key', () async {
      var rpcCalls = 0;
      var serverCreates = 0;
      final committed = <String, Map<String, dynamic>>{};
      final seenOperationIds = <String>[];
      final h = await _Harness.create((name, params) async {
        rpcCalls++;
        final operationId = params['p_operation_id'] as String;
        seenOperationIds.add(operationId);
        final result = committed.putIfAbsent(operationId, () {
          serverCreates++;
          return {
            'success': true,
            'purchase_id': 'server-purchase-1',
            'purchase_number': 'PUR-2026-0091',
          };
        });
        if (rpcCalls == 1) throw StateError('SocketException: response lost after commit');
        return result;
      });
      try {
        final local = await h.queuePurchaseRevision();
        await h.worker.syncPendingNow();
        expect((await h.outboxRow(local.operationId))['status'], 'failed');

        await h.makeFailedOperationDue(local.operationId);
        await h.worker.syncPendingNow();

        expect(rpcCalls, 2);
        expect(serverCreates, 1, reason: 'server idempotency must suppress duplicate posting');
        expect(seenOperationIds, [local.operationId, local.operationId]);
        expect((await h.documentRow(local.documentId))['status'], 'synced');
      } finally {
        await h.close();
      }
    });

    test('recovers a process interrupted while syncing and resumes the same event', () async {
      var calls = 0;
      final h = await _Harness.create((name, params) async {
        calls++;
        return {
          'success': true,
          'purchase_id': 'server-purchase-1',
          'purchase_number': 'PUR-2026-0091',
        };
      });
      try {
        final local = await h.queuePurchaseRevision();
        final claimed = await h.outbox.claimPending(
          companyId: 'company-1',
          userId: 'user-1',
        );
        expect(claimed, hasLength(1));
        expect((await h.outboxRow(local.operationId))['status'], 'syncing');
        expect((await h.documentRow(local.documentId))['status'], 'syncing');

        await h.outbox.recoverInterruptedSyncs();
        expect((await h.outboxRow(local.operationId))['status'], 'pending');
        expect((await h.documentRow(local.documentId))['status'], 'pending');

        await h.worker.syncPendingNow();
        expect(calls, 1);
        expect((await h.outboxRow(local.operationId))['status'], 'synced');
        expect((await h.outboxRow(local.operationId))['attempts'], 2);
        expect((await h.documentRow(local.documentId))['server_number'], 'PUR-2026-0091');
      } finally {
        await h.close();
      }
    });

    test('stale document version becomes a durable conflict and is not retried', () async {
      var calls = 0;
      final h = await _Harness.create((name, params) async {
        calls++;
        throw const PostgrestException(
          message: 'STALE_DOCUMENT_VERSION: current version is newer',
          code: '40001',
        );
      });
      try {
        final local = await h.queuePurchaseRevision();
        await h.worker.syncPendingNow();

        final outbox = await h.outboxRow(local.operationId);
        final document = await h.documentRow(local.documentId);
        final db = await h.database.database;
        final conflicts = await db.query(
          'sync_conflicts',
          where: 'operation_id = ? AND status = ?',
          whereArgs: [local.operationId, 'open'],
        );
        expect(calls, 1);
        expect(outbox['status'], 'conflict');
        expect(outbox['attempts'], 1);
        expect(document['status'], 'conflict');
        expect(document['server_id'], isNull);
        expect(conflicts, hasLength(1));

        await h.worker.syncPendingNow();
        expect(calls, 1, reason: 'conflicts must not be automatically replayed');
        expect((await db.query('sync_conflicts')), hasLength(1));
      } finally {
        await h.close();
      }
    });
  });

  group('sales document revision offline replay', () {
    test('dispatches invoice and return revisions with stable operation IDs and expected versions', () async {
      final calls = <({String name, Map<String, dynamic> params})>[];
      final h = await _Harness.create((name, params) async {
        calls.add((name: name, params: Map<String, dynamic>.from(params)));
        if (name == 'sync_sales_invoice_update_v1') {
          return {
            'success': true,
            'invoice_id': 'server-sales-invoice-1',
            'invoice_number': 'SAL-1',
          };
        }
        return {
          'success': true,
          'return_id': 'server-sales-return-1',
          'return_number': 'SR-1',
        };
      });
      try {
        final invoice = await h.queueSalesInvoiceRevision();
        final salesReturn = await h.queueSalesReturnRevision();
        await h.worker.syncPendingNow();

        expect(calls.map((call) => call.name).toSet(), {
          'sync_sales_invoice_update_v1',
          'sync_sales_return_update_v1',
        });
        final invoiceCall = calls.singleWhere((call) => call.name == 'sync_sales_invoice_update_v1');
        final returnCall = calls.singleWhere((call) => call.name == 'sync_sales_return_update_v1');
        expect(invoiceCall.params['p_operation_id'], invoice.operationId);
        expect((invoiceCall.params['p_payload'] as Map)['expected_version'], 4);
        expect(returnCall.params['p_operation_id'], salesReturn.operationId);
        expect((returnCall.params['p_payload'] as Map)['expected_version'], 6);

        expect((await h.outboxRow(invoice.operationId))['status'], 'synced');
        expect((await h.documentRow(invoice.documentId))['server_id'], 'server-sales-invoice-1');
        expect((await h.outboxRow(salesReturn.operationId))['status'], 'synced');
        expect((await h.documentRow(salesReturn.documentId))['server_id'], 'server-sales-return-1');
      } finally {
        await h.close();
      }
    });

    test('stale invoice and return revisions become conflicts without automatic replay', () async {
      var calls = 0;
      final h = await _Harness.create((name, params) async {
        calls++;
        throw const PostgrestException(
          message: 'STALE_DOCUMENT_VERSION: current version is newer',
          code: '40001',
        );
      });
      try {
        final invoice = await h.queueSalesInvoiceRevision();
        final salesReturn = await h.queueSalesReturnRevision();
        await h.worker.syncPendingNow();

        expect(calls, 2);
        expect((await h.outboxRow(invoice.operationId))['status'], 'conflict');
        expect((await h.documentRow(invoice.documentId))['status'], 'conflict');
        expect((await h.outboxRow(salesReturn.operationId))['status'], 'conflict');
        expect((await h.documentRow(salesReturn.documentId))['status'], 'conflict');

        await h.worker.syncPendingNow();
        expect(calls, 2, reason: 'stale revisions must not be retried automatically');
      } finally {
        await h.close();
      }
    });
  });
}
