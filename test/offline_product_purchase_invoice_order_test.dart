import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_document_repository.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
import 'package:alqasemysoft/data/offline/sync_outbox_repository.dart';
import 'package:alqasemysoft/services/offline_sync_service.dart';

class _PurchaseOrderMemoryKeyStore implements OfflineKeyStore {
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

  Future<({
    Directory directory,
    OfflineDatabase database,
    OfflineDocumentRepository documents,
    OfflinePayloadCipher cipher,
    OfflinePayloadCipher previousCipher,
  })> createFixture() async {
    final directory =
        await Directory.systemTemp.createTemp('product-purchase-order-');
    final connection =
        await databaseFactoryFfi.openDatabase('${directory.path}/offline.db');
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final previousCipher = OfflinePayloadCipher.instance;
    final cipher = OfflinePayloadCipher.testing(
      keyStore: _PurchaseOrderMemoryKeyStore(),
    );
    OfflinePayloadCipher.instanceForTesting = cipher;
    final documents = OfflineDocumentRepository(
      database: database,
      userIdResolver: () async => 'user-1',
    );
    return (
      directory: directory,
      database: database,
      documents: documents,
      cipher: cipher,
      previousCipher: previousCipher,
    );
  }

  Future<({OfflineDocumentRecord product, OfflineDocumentRecord unit, OfflineDocumentRecord purchase})>
      queueProductAndPurchase(OfflineDocumentRepository documents) async {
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
          'name': 'Offline purchase item',
          'purchase_price': 18,
          'purchase_price_currency_code': 'YER',
        },
        'openings': <Map<String, dynamic>>[],
        'batch': null,
      },
    );

    await Future<void>.delayed(const Duration(milliseconds: 5));

    final unit = await documents.saveQueuedDocument(
      documentType: 'product_uom',
      operationType: 'product_uom.upsert',
      companyId: 'company-1',
      branchId: 'branch-1',
      userId: 'user-1',
      deviceId: 'device-1',
      documentId: 'unit-operation-document-1',
      localNumber: 'CASE',
      payload: {
        'id': 'unit-local-1',
        'company_id': 'company-1',
        'product_id': 'product-local-1',
        'name': 'Case',
        'kind': 'packaging',
        'factor_to_base': 12,
        'is_base': false,
        'is_active': true,
      },
    );

    await Future<void>.delayed(const Duration(milliseconds: 5));

    final purchase = await documents.saveQueuedDocument(
      documentType: 'purchase_invoice',
      operationType: 'purchase_invoice.create',
      companyId: 'company-1',
      branchId: 'branch-1',
      userId: 'user-1',
      deviceId: 'device-1',
      documentId: 'purchase-local-1',
      localNumber: 'LOCAL-PURCHASE-1',
      payload: {
        'header': {
          'id': 'purchase-local-1',
          'company_id': 'company-1',
          'branch_id': 'branch-1',
          'warehouse_id': 'warehouse-1',
          'requested_status': 'confirmed',
        },
        'items': [
          {
            'product_id': 'product-local-1',
            'product_name': 'Offline purchase item',
            'selected_unit_id': 'unit-local-1',
            'selected_unit_name': 'Case',
            'selected_quantity': 3,
            'unit_factor_to_base': 12,
            'quantity': 3,
            'unit_price': 18,
            'expiry_date': '2028-01-01',
          },
        ],
      },
    );
    return (product: product, unit: unit, purchase: purchase);
  }

  test('purchase invoice waits for and follows its local product create', () async {
    final fixture = await createFixture();
    try {
      final queued =
          await queueProductAndPurchase(fixture.documents);
      final calls = <String>[];
      final outbox = SyncOutboxRepository(
        database: fixture.database,
        userIdResolver: () async => 'user-1',
        cipher: fixture.cipher,
      );
      final service = OfflineSyncService.testing(
        outbox: outbox,
        documents: fixture.documents,
        currentUserId: () => 'user-1',
        companyIdResolver: (userId) async => 'company-1',
        rpc: (functionName, params) async {
          calls.add(functionName);
          final payload =
              Map<String, dynamic>.from(params['p_payload'] as Map);
          if (functionName == 'sync_product_create_v1') {
            expect(payload['product']['id'], 'product-local-1');
            return {
              'success': true,
              'duplicate': false,
              'product_id': 'product-local-1',
              'product_code': 'PRD-LOCAL-1',
              'product': {'id': 'product-local-1'},
            };
          }
          if (functionName == 'sync_product_uom_upsert_v1') {
            expect(payload['id'], 'unit-local-1');
            return {
              'success': true,
              'duplicate': false,
              'product_uom_id': 'unit-local-1',
              'name': 'Case',
            };
          }
          expect(functionName, 'sync_purchase_invoice_create_v1');
          final items = List<Map<String, dynamic>>.from(payload['items'] as List);
          expect(items.single['product_id'], 'product-local-1');
          return {
            'success': true,
            'duplicate': false,
            'purchase_id': 'purchase-server-1',
            'purchase_number': 'PI-0001',
          };
        },
      );

      await service.syncPendingNow();

      expect(calls, [
        'sync_product_create_v1',
        'sync_product_uom_upsert_v1',
        'sync_purchase_invoice_create_v1',
      ]);
      expect(
        (await fixture.documents.getById(
          companyId: 'company-1',
          documentId: queued.product.documentId,
        ))?.status,
        OfflineDocumentStatus.synced,
      );
      expect(
        (await fixture.documents.getById(
          companyId: 'company-1',
          documentId: queued.unit.documentId,
        ))?.status,
        OfflineDocumentStatus.synced,
      );
      final syncedPurchase = await fixture.documents.getById(
        companyId: 'company-1',
        documentId: queued.purchase.documentId,
      );
      expect(syncedPurchase?.status, OfflineDocumentStatus.synced);
      expect(syncedPurchase?.serverId, 'purchase-server-1');
      expect(syncedPurchase?.serverNumber, 'PI-0001');
    } finally {
      OfflinePayloadCipher.instanceForTesting = fixture.previousCipher;
      await fixture.database.close();
      await fixture.directory.delete(recursive: true);
    }
  });

  test('purchase invoice is held when its selected local unit is not synced', () async {
    final fixture = await createFixture();
    try {
      final queued = await queueProductAndPurchase(fixture.documents);
      final calls = <String>[];
      final outbox = SyncOutboxRepository(
        database: fixture.database,
        userIdResolver: () async => 'user-1',
        cipher: fixture.cipher,
      );
      final service = OfflineSyncService.testing(
        outbox: outbox,
        documents: fixture.documents,
        currentUserId: () => 'user-1',
        companyIdResolver: (userId) async => 'company-1',
        rpc: (functionName, params) async {
          calls.add(functionName);
          if (functionName == 'sync_product_create_v1') {
            return {
              'success': true,
              'duplicate': false,
              'product_id': 'product-local-1',
              'product_code': 'PRD-LOCAL-1',
              'product': {'id': 'product-local-1'},
            };
          }
          throw const PostgrestException(
            message: 'Product unit rejected by server',
            code: '23503',
          );
        },
      );

      await service.syncPendingNow();

      expect(calls, [
        'sync_product_create_v1',
        'sync_product_uom_upsert_v1',
      ]);
      final syncedProduct = await fixture.documents.getById(
        companyId: 'company-1',
        documentId: queued.product.documentId,
      );
      final conflictedUnit = await fixture.documents.getById(
        companyId: 'company-1',
        documentId: queued.unit.documentId,
      );
      final heldPurchase = await fixture.documents.getById(
        companyId: 'company-1',
        documentId: queued.purchase.documentId,
      );
      expect(syncedProduct?.status, OfflineDocumentStatus.synced);
      expect(conflictedUnit?.status, OfflineDocumentStatus.conflict);
      expect(heldPurchase?.status, OfflineDocumentStatus.failed);
      expect(heldPurchase?.lastError, contains('مزامنة وحدة الصنف'));
    } finally {
      OfflinePayloadCipher.instanceForTesting = fixture.previousCipher;
      await fixture.database.close();
      await fixture.directory.delete(recursive: true);
    }
  });

  test('purchase invoice is held when its local product create conflicts', () async {
    final fixture = await createFixture();
    try {
      final queued =
          await queueProductAndPurchase(fixture.documents);
      final calls = <String>[];
      final outbox = SyncOutboxRepository(
        database: fixture.database,
        userIdResolver: () async => 'user-1',
        cipher: fixture.cipher,
      );
      final service = OfflineSyncService.testing(
        outbox: outbox,
        documents: fixture.documents,
        currentUserId: () => 'user-1',
        companyIdResolver: (userId) async => 'company-1',
        rpc: (functionName, params) async {
          calls.add(functionName);
          if (functionName == 'sync_product_create_v1') {
            throw const PostgrestException(
              message: 'Product create rejected by server',
              code: '23503',
            );
          }
          return {
            'success': true,
            'duplicate': false,
            'product_uom_id': 'unit-local-1',
            'name': 'Case',
          };
        },
      );

      await service.syncPendingNow();

      expect(calls, ['sync_product_create_v1', 'sync_product_uom_upsert_v1']);
      final conflictedProduct = await fixture.documents.getById(
        companyId: 'company-1',
        documentId: queued.product.documentId,
      );
      final heldPurchase = await fixture.documents.getById(
        companyId: 'company-1',
        documentId: queued.purchase.documentId,
      );
      expect(conflictedProduct?.status, OfflineDocumentStatus.conflict);
      expect(heldPurchase?.status, OfflineDocumentStatus.failed);
      expect(heldPurchase?.lastError, contains('تتم مزامنة الصنف المحلي'));
    } finally {
      OfflinePayloadCipher.instanceForTesting = fixture.previousCipher;
      await fixture.database.close();
      await fixture.directory.delete(recursive: true);
    }
  });
}
