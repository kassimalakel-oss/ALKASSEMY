import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:alqasemysoft/data/offline/offline_cache_repository.dart';
import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
import 'package:alqasemysoft/services/barcode_service.dart';
import 'package:alqasemysoft/services/stock_movement_service.dart';

class _SalesReferenceMemoryKeyStore implements OfflineKeyStore {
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

  test('sales barcode and warehouse balance resolve from company-scoped cache when API is unavailable', () async {
    final directory =
        await Directory.systemTemp.createTemp('sales-product-reference-');
    final connection =
        await databaseFactoryFfi.openDatabase('${directory.path}/offline.db');
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(
      keyStore: _SalesReferenceMemoryKeyStore(),
    );
    OfflinePayloadCipher.instanceForTesting = cipher;

    HttpServer? server;
    http.Client? transport;
    SupabaseClient? supabase;

    try {
      final cache = OfflineCacheRepository(
        database: database,
        userIdResolver: () async => 'user-1',
        cipher: cipher,
      );
      await cache.put(OfflineCacheRecord(
        companyId: 'company-1',
        entityType: 'products',
        entityId: 'product-1',
        payload: {
          'id': 'product-1',
          'company_id': 'company-1',
          'code': 'PRD-001',
          'name': 'Offline product',
          'name_ar': 'صنف محلي',
          'barcode': '6291234567890',
          'selling_price': 25,
          'purchase_price': 18,
          'purchase_price_currency_code': 'YER',
          'is_active': true,
        },
        fetchedAt: DateTime.now().toUtc(),
      ));
      await cache.put(OfflineCacheRecord(
        companyId: 'company-1',
        entityType: 'product_stock',
        entityId: 'product-1::warehouse-1',
        payload: {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'warehouse_id': 'warehouse-1',
          'quantity': 7.5,
        },
        fetchedAt: DateTime.now().toUtc(),
      ));

      final localServer =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server = localServer;
      localServer.listen((request) async {
        await utf8.decoder.bind(request).join();
        request.response
          ..headers.contentType = ContentType.json
          ..statusCode = HttpStatus.serviceUnavailable
          ..write(jsonEncode({
            'code': 'PGRST000',
            'message': 'simulated network outage',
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

      final barcodeService = BarcodeService(
        client: localSupabase,
        cache: cache,
      );
      final barcodeProduct = await barcodeService.findByBarcode(
        companyId: 'company-1',
        barcode: '629 123 456 7890',
      );

      expect(barcodeProduct, isNotNull);
      expect(barcodeProduct!.productId, 'product-1');
      expect(barcodeProduct.productName, 'صنف محلي');
      expect(barcodeProduct.sellingPrice, 25);

      final stockService = StockMovementService(
        client: localSupabase,
        cache: cache,
      );
      final balance = await stockService.getWarehouseBalance(
        productId: 'product-1',
        warehouseId: 'warehouse-1',
        companyId: 'company-1',
      );
      expect(balance, 7.5);

      // A different company must never inherit this company's cached stock.
      await expectLater(
        stockService.getWarehouseBalance(
          productId: 'product-1',
          warehouseId: 'warehouse-1',
          companyId: 'company-2',
        ),
        throwsA(anything),
      );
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
