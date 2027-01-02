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

class _ProductSalesOrderMemoryKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  SharedPreferences.setMockInitialValues({});

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('a queued product is synchronized before a sales invoice that references it', () async {
    final directory =
        await Directory.systemTemp.createTemp('product-sales-order-');
    final connection =
        await databaseFactoryFfi.openDatabase('${directory.path}/offline.db');
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(
      keyStore: _ProductSalesOrderMemoryKeyStore(),
    );
    OfflinePayloadCipher.instanceForTesting = cipher;

    HttpServer? server;
    http.Client? transport;
    SupabaseClient? supabase;

    try {
      final documents = OfflineDocumentRepository(
        database: database,
        userIdResolver: () async => 'user-1',
      );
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
            'name': 'Offline product',
            'purchase_price': 18,
            'purchase_price_currency_code': 'YER',
            'selling_price': 25,
          },
          'openings': <Map<String, dynamic>>[],
          'batch': null,
        },
      );

      await Future<void>.delayed(const Duration(milliseconds: 5));

      final invoice = await documents.saveQueuedDocument(
        documentType: 'sales_invoice',
        operationType: 'sales_invoice.create',
        companyId: 'company-1',
        branchId: 'branch-1',
        userId: 'user-1',
        deviceId: 'device-1',
        documentId: 'invoice-local-1',
        localNumber: 'LOCAL-INVOICE-1',
        payload: {
          'header': {
            'id': 'invoice-local-1',
            'company_id': 'company-1',
            'branch_id': 'branch-1',
            'warehouse_id': 'warehouse-1',
          },
          'items': [
            {
              'product_id': 'product-local-1',
              'product_name': 'Offline product',
              'quantity': 1,
              'unit_price': 25,
              'cost_per_unit_base': 18,
              'cost_currency_code': 'YER',
            },
          ],
        },
      );

      final requests = <Map<String, dynamic>>[];
      final paths = <String>[];
      final localServer =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server = localServer;
      localServer.listen((request) async {
        paths.add(request.uri.path);
        final body =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        requests.add(body);
        final isProduct = request.uri.path.endsWith('sync_product_create_v1');
        request.response
          ..headers.contentType = ContentType.json
          ..statusCode = HttpStatus.ok
          ..write(jsonEncode(isProduct
              ? {
                  'success': true,
                  'duplicate': false,
                  'product_id': 'product-local-1',
                  'product_code': 'PRD-LOCAL-1',
                  'product': {'id': 'product-local-1'},
                }
              : {
                  'success': true,
                  'duplicate': false,
                  'invoice_id': 'invoice-server-1',
                  'invoice_number': 'SI-0001',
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

      expect(paths, [
        '/rest/v1/rpc/sync_product_create_v1',
        '/rest/v1/rpc/sync_sales_invoice_create_v1',
      ]);
      expect(requests[0]['p_operation_id'], product.operationId);
      expect(requests[1]['p_operation_id'], invoice.operationId);
      final invoicePayload =
          Map<String, dynamic>.from(requests[1]['p_payload'] as Map);
      final invoiceItems =
          List<Map<String, dynamic>>.from(invoicePayload['items'] as List);
      expect(invoiceItems.single['product_id'], 'product-local-1');
      expect(invoiceItems.single['cost_per_unit_base'], 18);

      final productRecord = await documents.getById(
        companyId: 'company-1',
        documentId: 'product-local-1',
      );
      final invoiceRecord = await documents.getById(
        companyId: 'company-1',
        documentId: 'invoice-local-1',
      );
      expect(productRecord?.status.name, 'synced');
      expect(invoiceRecord?.status.name, 'synced');
      expect(invoiceRecord?.serverId, 'invoice-server-1');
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
