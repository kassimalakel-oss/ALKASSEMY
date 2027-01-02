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

class _PurchaseDependencyKeyStore implements OfflineKeyStore {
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

  test('purchase waits for offline product and unit, then syncs exactly once', () async {
    final directory = await Directory.systemTemp.createTemp('purchase-product-dependency-');
    final connection = await databaseFactoryFfi.openDatabase(directory.path + '/offline.db');
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(keyStore: _PurchaseDependencyKeyStore());
    OfflinePayloadCipher.instanceForTesting = cipher;

    HttpServer? server;
    http.Client? transport;
    SupabaseClient? supabase;
    try {
      final documents = OfflineDocumentRepository(
        database: database,
        userIdResolver: () async => 'user-1',
      );
      final outbox = SyncOutboxRepository(
        database: database,
        userIdResolver: () async => 'user-1',
        cipher: cipher,
      );

      // Deliberately queue the dependent purchase before its local master data.
      final purchase = await documents.saveQueuedDocument(
        documentType: 'purchase_invoice',
        operationType: 'purchase_invoice.create',
        companyId: 'company-1',
        branchId: 'branch-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'purchase-local-1',
        localNumber: 'PUR-LOCAL-1',
        payload: {
          'header': {'id': 'purchase-local-1', 'company_id': 'company-1'},
          'items': [
            {
              'product_id': 'product-local-1',
              'selected_unit_id': 'unit-local-1',
              'quantity': 2,
              'unit_price': 10,
            },
          ],
        },
      );
      await Future<void>.delayed(const Duration(milliseconds: 3));
      final product = await documents.saveQueuedDocument(
        documentType: 'product',
        operationType: 'product.create',
        companyId: 'company-1',
        branchId: 'branch-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'product-local-1',
        localNumber: 'PRD-LOCAL-1',
        payload: {
          'product': {
            'id': 'product-local-1',
            'company_id': 'company-1',
            'code': 'PRD-LOCAL-1',
            'name': 'Offline purchase product',
            'unit': 'piece',
          },
          'openings': <Map<String, dynamic>>[],
          'batch': null,
        },
      );
      await Future<void>.delayed(const Duration(milliseconds: 3));
      final unit = await documents.saveQueuedDocument(
        documentType: 'product_uom',
        operationType: 'product_uom.upsert',
        companyId: 'company-1',
        branchId: 'branch-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'unit-local-1',
        localNumber: 'UNIT-LOCAL-1',
        payload: {
          'id': 'unit-local-1',
          'product_id': 'product-local-1',
          'company_id': 'company-1',
          'name': 'Carton',
          'conversion_factor': 12,
        },
      );

      final requests = <Map<String, dynamic>>[];
      final localServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server = localServer;
      localServer.listen((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>;
        final functionName = request.uri.pathSegments.last;
        requests.add({
          'function': functionName,
          'operation_id': body['p_operation_id'],
          'payload': body['p_payload'],
        });
        final response = switch (functionName) {
          'sync_product_create_v1' => {
              'success': true,
              'product_id': 'product-local-1',
              'product_code': 'PRD-LOCAL-1',
            },
          'sync_product_uom_upsert_v1' => {
              'success': true,
              'product_uom_id': 'unit-local-1',
              'name': 'Carton',
            },
          'sync_purchase_invoice_create_v1' => {
              'success': true,
              'purchase_id': 'purchase-local-1',
              'purchase_number': 'PUR-LOCAL-1',
            },
          _ => {'success': false, 'message': 'Unexpected RPC: ' + functionName},
        };
        request.response
          ..headers.contentType = ContentType.json
          ..statusCode = HttpStatus.ok
          ..write(jsonEncode(response));
        await request.response.close();
      });

      final localTransport = http.Client();
      transport = localTransport;
      final localSupabase = SupabaseClient(
        'http://127.0.0.1:' + localServer.port.toString(),
        'test-anon-key',
        headers: const {'Authorization': 'Bearer test-user-token'},
        httpClient: localTransport,
      );
      supabase = localSupabase;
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

      expect((await connection.query('sync_outbox')).map((row) => row['status']), everyElement('pending'));
      expect(requests, isEmpty);

      // First reconnect pass: purchase is blocked; product and unit sync.
      await service.syncPendingNow();
      expect(
        requests.map((row) => row['function']).toList(),
        ['sync_product_create_v1', 'sync_product_uom_upsert_v1'],
      );
      expect(
        (await connection.query('sync_outbox', where: 'operation_id = ?', whereArgs: [purchase.operationId])).single['status'],
        'failed',
      );

      // Retry the blocked invoice immediately after its dependencies confirm.
      await connection.update(
        'sync_outbox',
        {'next_attempt_at': DateTime.now().toUtc().subtract(const Duration(minutes: 1)).toIso8601String()},
        where: 'operation_id = ?',
        whereArgs: [purchase.operationId],
      );
      await service.syncPendingNow();

      expect(
        requests.map((row) => row['function']).toList(),
        ['sync_product_create_v1', 'sync_product_uom_upsert_v1', 'sync_purchase_invoice_create_v1'],
      );
      expect(requests.where((row) => row['function'] == 'sync_purchase_invoice_create_v1'), hasLength(1));

      for (final document in [product, unit, purchase]) {
        final row = (await connection.query(
          'offline_documents',
          where: 'document_id = ?',
          whereArgs: [document.documentId],
        )).single;
        expect(row['status'], 'synced');
      }
      expect((await connection.query('sync_outbox')), everyElement(containsPair('status', 'synced')));

      // A further pass must not replay any confirmed server operation.
      await service.syncPendingNow();
      expect(requests, hasLength(3));
    } finally {
      if (supabase != null) await supabase.dispose();
      transport?.close();
      if (server != null) await server.close(force: true);
      OfflinePayloadCipher.instanceForTesting = previousCipher;
      await connection.close();
      await directory.delete(recursive: true);
    }
  });
}
