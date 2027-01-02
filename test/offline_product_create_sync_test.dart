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

class _ProductMemoryKeyStore implements OfflineKeyStore {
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

  test('offline product creation retries with the same operation and finalizes only after server confirmation', () async {
    final directory = await Directory.systemTemp.createTemp('product-create-sync-');
    final connection = await databaseFactoryFfi.openDatabase('${directory.path}/offline.db');
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(keyStore: _ProductMemoryKeyStore());
    OfflinePayloadCipher.instanceForTesting = cipher;
    HttpServer? server;
    http.Client? transport;
    SupabaseClient? supabase;

    try {
      final documents = OfflineDocumentRepository(
        database: database,
        userIdResolver: () async => 'user-1',
      );
      final document = await documents.saveQueuedDocument(
        documentType: 'product',
        operationType: 'product.create',
        companyId: 'company-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'product-local-1',
        localNumber: 'PRD-LOCAL-1',
        payload: {
          'product': {
            'id': 'product-local-1',
            'company_id': 'company-1',
            'code': 'PRD-LOCAL-1',
            'name': 'Offline product',
            'unit': 'piece',
            'purchase_price': 12,
            'purchase_price_currency_code': 'USD',
            'selling_price': 15,
            'quantity': 4,
            'opening_period_id': 'period-1',
            'opening_date': '2027-01-02',
          },
          'openings': <Map<String, dynamic>>[
            {
              'warehouse_id': 'warehouse-1',
              'quantity': 4,
              'unit_cost': 16.8,
              'source_unit_cost': 12,
              'source_currency_code': 'USD',
              'fx_rate': 1.4,
              'fx_snapshot_at': '2027-01-02T06:00:00Z',
            },
          ],
          'batch': null,
        },
      );

      final requests = <Map<String, dynamic>>[];
      var attempts = 0;
      final localServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server = localServer;
      localServer.listen((request) async {
        requests.add(jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>);
        attempts++;
        request.response
          ..headers.contentType = ContentType.json
          ..statusCode = attempts == 1 ? HttpStatus.serviceUnavailable : HttpStatus.ok
          ..write(jsonEncode(attempts == 1
              ? {'code': 'PGRST000', 'message': 'temporary transport failure'}
              : {
                  'success': true,
                  'duplicate': false,
                  'product_id': 'product-local-1',
                  'product_code': 'PRD-LOCAL-1',
                  'product': {'id': 'product-local-1'},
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

      await service.syncPendingNow();
      expect(requests, hasLength(1));
      expect(requests.single['p_operation_id'], document.operationId);
      expect(requests.single['p_payload'], containsPair('product', isA<Map>()));
      final firstPayload = Map<String, dynamic>.from(requests.single['p_payload'] as Map);
      final firstProduct = Map<String, dynamic>.from(firstPayload['product'] as Map);
      final firstOpening = Map<String, dynamic>.from(
        (firstPayload['openings'] as List).single as Map,
      );
      expect(firstProduct['opening_period_id'], 'period-1');
      expect(firstProduct['opening_date'], '2027-01-02');
      expect(firstOpening['unit_cost'], 16.8);
      expect(firstOpening['source_unit_cost'], 12);
      expect(firstOpening['source_currency_code'], 'USD');
      expect(firstOpening['fx_rate'], 1.4);
      expect(firstOpening['fx_snapshot_at'], '2027-01-02T06:00:00Z');
      var outboxRows = await connection.query('sync_outbox');
      var documentRows = await connection.query('offline_documents');
      expect(outboxRows.single['status'], 'failed');
      expect(documentRows.single['status'], 'failed');

      await connection.update(
        'sync_outbox',
        {'next_attempt_at': DateTime.now().toUtc().subtract(const Duration(minutes: 1)).toIso8601String()},
        where: 'operation_id = ?',
        whereArgs: [document.operationId],
      );
      await service.syncPendingNow();

      expect(requests, hasLength(2));
      expect(requests[1]['p_operation_id'], document.operationId);
      expect(requests[1]['p_payload'], requests[0]['p_payload']);
      outboxRows = await connection.query('sync_outbox');
      documentRows = await connection.query('offline_documents');
      expect(outboxRows.single['status'], 'synced');
      expect(documentRows.single['status'], 'synced');
      expect(documentRows.single['server_id'], 'product-local-1');
      expect(documentRows.single['server_number'], 'PRD-LOCAL-1');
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
