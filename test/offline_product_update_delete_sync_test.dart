import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_document_repository.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
import 'package:alqasemysoft/data/offline/sync_outbox_repository.dart';
import 'package:alqasemysoft/services/offline_sync_service.dart';

class _ProductMutationMemoryKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

void main() {
  SharedPreferences.setMockInitialValues({});
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('offline product update then soft delete sync in order with optimistic versions', () async {
    final directory = await Directory.systemTemp.createTemp('product-mutation-sync-');
    final connection = await databaseFactoryFfi.openDatabase('${directory.path}/offline.db');
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(keyStore: _ProductMutationMemoryKeyStore());
    OfflinePayloadCipher.instanceForTesting = cipher;
    HttpServer? server;
    http.Client? transport;
    SupabaseClient? supabase;

    try {
      final documents = OfflineDocumentRepository(
        database: database,
        userIdResolver: () async => 'user-1',
      );
      final update = await documents.saveQueuedDocument(
        documentType: 'product_update',
        operationType: 'product.update',
        companyId: 'company-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'product-update-doc-1',
        localNumber: 'PRD-001',
        payload: {
          'product_id': 'product-1',
          'company_id': 'company-1',
          'expected_version': 1,
          'changes': {'name': 'Updated offline name'},
        },
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final deletion = await documents.saveQueuedDocument(
        documentType: 'product_delete',
        operationType: 'product.delete',
        companyId: 'company-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'product-delete-doc-1',
        localNumber: 'PRD-001',
        payload: {
          'product_id': 'product-1',
          'company_id': 'company-1',
          'expected_version': 2,
        },
      );

      final requests = <Map<String, dynamic>>[];
      var offlineAttemptsRemaining = 2;
      final localServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server = localServer;
      localServer.listen((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>;
        requests.add(body);
        if (offlineAttemptsRemaining > 0) {
          offlineAttemptsRemaining--;
          request.response
            ..headers.contentType = ContentType.json
            ..statusCode = HttpStatus.serviceUnavailable
            ..write(jsonEncode({
              'code': 'PGRST000',
              'message': 'temporary network unavailable',
            }));
          await request.response.close();
          return;
        }
        final payload = Map<String, dynamic>.from(body['p_payload'] as Map);
        final expectedVersion = (payload['expected_version'] as num).toInt();
        final isDelete = expectedVersion == 2;
        request.response
          ..headers.contentType = ContentType.json
          ..statusCode = HttpStatus.ok
          ..write(jsonEncode({
            'success': true,
            'duplicate': false,
            'product_id': 'product-1',
            'product_code': 'PRD-001',
            'product': {
              'id': 'product-1',
              'code': 'PRD-001',
              'company_id': 'company-1',
              'document_version': isDelete ? 3 : 2,
              'is_active': !isDelete,
            },
          }));
        await request.response.close();
      });

      final localTransport = http.Client();
      transport = localTransport;
      final localSupabase = SupabaseClient(
        'http://127.0.0.1:${localServer.port}',
        'test-anon-key',
        headers: const {'Authorization': 'Bearer test-user-token'},
        httpClient: localTransport,
      );
      supabase = localSupabase;
      final outbox = SyncOutboxRepository(
        database: database,
        userIdResolver: () async => 'user-1',
        cipher: cipher,
      );
      final service = OfflineSyncService.testingWithSupabase(
        supabase: localSupabase,
        outbox: outbox,
        documents: documents,
        currentUserId: () => 'user-1',
        companyIdResolver: (userId) async {
          expect(userId, 'user-1');
          return 'company-1';
        },
      );

      // First pass simulates airplane mode / an unreachable API. Both
      // mutations must remain durable and retryable in their original order.
      await service.syncPendingNow();

      expect(requests, hasLength(2));
      expect(requests[0]['p_operation_id'], update.operationId);
      expect(requests[1]['p_operation_id'], deletion.operationId);
      var outboxRows = await connection.query('sync_outbox', orderBy: 'created_at ASC');
      var documentRows = await connection.query('offline_documents', orderBy: 'created_at ASC');
      expect(outboxRows, hasLength(2));
      expect(outboxRows.every((row) => row['status'] == 'failed'), isTrue);
      expect(documentRows, hasLength(2));
      expect(documentRows.every((row) => row['status'] == 'failed'), isTrue);

      await connection.update(
        'sync_outbox',
        {'next_attempt_at': DateTime.now().toUtc().subtract(const Duration(minutes: 1)).toIso8601String()},
        where: 'operation_id IN (?, ?)',
        whereArgs: [update.operationId, deletion.operationId],
      );
      offlineAttemptsRemaining = 0;
      await service.syncPendingNow();

      expect(requests, hasLength(4));
      expect(requests[2]['p_operation_id'], update.operationId);
      expect(requests[3]['p_operation_id'], deletion.operationId);
      expect(requests[2]['p_payload'], requests[0]['p_payload']);
      expect(requests[3]['p_payload'], requests[1]['p_payload']);
      expect((requests[2]['p_payload'] as Map)['expected_version'], 1);
      expect((requests[3]['p_payload'] as Map)['expected_version'], 2);
      outboxRows = await connection.query('sync_outbox', orderBy: 'created_at ASC');
      documentRows = await connection.query('offline_documents', orderBy: 'created_at ASC');
      expect(outboxRows.every((row) => row['status'] == 'synced'), isTrue);
      expect(documentRows.every((row) => row['status'] == 'synced'), isTrue);
    } finally {
      if (supabase != null) await supabase.dispose();
      transport?.close();
      if (server != null) await server.close(force: true);
      OfflinePayloadCipher.instanceForTesting = previousCipher;
      await database.close();
      await directory.delete(recursive: true);
    }
  });
}
