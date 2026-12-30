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
  // These are pure IO/repository tests. Do not initialize TestWidgetsFlutterBinding:
  // its test HttpOverrides replaces real loopback HTTP with synthetic 400 responses.
  SharedPreferences.setMockInitialValues({});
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
    HttpServer? server;
    http.Client? transport;
    SupabaseClient? supabase;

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

      final requests = <Map<String, dynamic>>[];
      final requestPaths = <String>[];
      final requestHeaders = <Map<String, String?>>[];
      var attempts = 0;
      final localServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server = localServer;
      localServer.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        requests.add(jsonDecode(body) as Map<String, dynamic>);
        requestPaths.add(request.uri.path);
        requestHeaders.add({
          'apikey': request.headers.value('apikey'),
          'authorization': request.headers.value(HttpHeaders.authorizationHeader),
        });
        attempts++;
        request.response
          ..headers.contentType = ContentType.json
          ..statusCode = attempts == 1
              ? HttpStatus.serviceUnavailable
              : attempts == 2
                  ? HttpStatus.badRequest
                  : HttpStatus.ok
          ..write(jsonEncode(attempts == 1
              ? {
                  'code': 'PGRST000',
                  'message': 'temporary transport failure',
                }
              : attempts == 2
                  ? {
                      'code': 'P0001',
                      'message': 'INSUFFICIENT_STOCK: source warehouse balance is insufficient',
                    }
                  : {
                  'success': true,
                  'transfer_id': 'transfer-1',
                  'from_movement_id': 'movement-out-1',
                  'to_movement_id': 'movement-in-1',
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
      final service = OfflineSyncService.testingWithSupabase(
        supabase: localSupabase,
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
      );

      await service.syncPendingNow();

      expect(requests, hasLength(1));
      expect(requestPaths.single, '/rest/v1/rpc/sync_stock_transfer_v1');
      expect(requestHeaders.single['apikey'], 'test-anon-key');
      expect(requestHeaders.single['authorization'], isNotNull);
      expect(requests.single['p_operation_id'], intent.operationId);
      final sentPayload =
          requests.single['p_payload'] as Map<String, dynamic>;
      final auditContext =
          sentPayload['_audit_context'] as Map<String, dynamic>;
      expect(sentPayload, {
        'company_id': 'company-1',
        'product_id': 'product-1',
        'from_warehouse_id': 'warehouse-a',
        'to_warehouse_id': 'warehouse-b',
        'quantity': 2.5,
        'period_id': 'period-2026',
        'notes': 'memo',
        '_audit_context': auditContext,
        'device_id': sentPayload['device_id'],
        'operation_id': intent.operationId,
        'created_by': 'user-1',
        'updated_by': 'user-1',
        'changed_by': 'user-1',
      });
      expect(auditContext['actor_id'], 'user-1');
      expect(auditContext['device_id'], sentPayload['device_id']);
      expect(auditContext['operation_id'], intent.operationId);
      expect(sentPayload['device_id'], isNotEmpty);

      var outboxRows = await connection.query('sync_outbox');
      var documentRows = await connection.query('offline_documents');
      expect(outboxRows.single['status'], 'failed');
      expect(documentRows.single['status'], 'failed');
      expect(await connection.query('stock_transfer_intents'), hasLength(1));

      // Make the transport retry due. The same request then receives a
      // definitive insufficient-stock rejection and becomes a conflict.
      await connection.update(
        'sync_outbox',
        {'next_attempt_at': DateTime.now().toUtc().subtract(const Duration(minutes: 1)).toIso8601String()},
        where: 'operation_id = ?',
        whereArgs: [intent.operationId],
      );
      await service.syncPendingNow();

      expect(requests, hasLength(2));
      expect(requests[1]['p_operation_id'], intent.operationId);
      expect(requests[1]['p_payload'], requests[0]['p_payload']);
      outboxRows = await connection.query('sync_outbox');
      documentRows = await connection.query('offline_documents');
      expect(outboxRows.single['status'], 'conflict');
      expect(documentRows.single['status'], 'conflict');
      expect(await connection.query('stock_transfer_intents'), hasLength(1));

      // After the source stock is replenished, only this definitive business
      // rejection may be explicitly requeued; the operation ID never changes.
      expect(
        await repository.retryInsufficientStockConflict(
          operationId: intent.operationId,
          companyId: 'company-1',
          userId: 'user-1',
        ),
        isTrue,
      );
      await service.syncPendingNow();

      expect(requests, hasLength(3));
      expect(requests[2]['p_operation_id'], intent.operationId);
      expect(requests[2]['p_payload'], requests[0]['p_payload']);
      outboxRows = await connection.query('sync_outbox');
      documentRows = await connection.query('offline_documents');
      expect(outboxRows.single['status'], 'synced');
      expect(documentRows.single['status'], 'synced');
      expect(await connection.query('stock_transfer_intents'), hasLength(1));

      await repository.clearCompletedForScope(
        companyId: 'company-1',
        userId: 'user-1',
      );
      expect(await connection.query('stock_transfer_intents'), isEmpty);

      await service.syncPendingNow();
      expect(requests, hasLength(3));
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
