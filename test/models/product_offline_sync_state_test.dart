import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/product_model.dart';

void main() {
  group('ProductModel offline synchronization state', () {
    test('reads pending and conflict markers from the local cache payload', () {
      final product = ProductModel.fromJson({
        'id': 'product-1',
        'code': 'PRD-0001',
        'name': 'Offline product',
        'company_id': 'company-1',
        'is_active': true,
        '_offline_pending_sync': true,
        '_offline_sync_conflict': true,
      });

      expect(product.isOfflinePendingSync, isTrue);
      expect(product.hasOfflineSyncConflict, isTrue);
    });

    test('server payload defaults to synchronized and without conflict', () {
      final product = ProductModel.fromJson({
        'id': 'product-2',
        'code': 'PRD-0002',
        'name': 'Online product',
        'company_id': 'company-1',
        'is_active': true,
      });

      expect(product.isOfflinePendingSync, isFalse);
      expect(product.hasOfflineSyncConflict, isFalse);
    });

    test('copyWith preserves synchronization state unless explicitly changed', () {
      final product = ProductModel.fromJson({
        'id': 'product-3',
        'code': 'PRD-0003',
        'name': 'Pending product',
        'company_id': 'company-1',
        '_offline_pending_sync': true,
      });

      final renamed = product.copyWith(name: 'Renamed locally');
      expect(renamed.isOfflinePendingSync, isTrue);
      expect(renamed.hasOfflineSyncConflict, isFalse);

      final resolved = renamed.copyWith(
        isOfflinePendingSync: false,
        hasOfflineSyncConflict: true,
      );
      expect(resolved.isOfflinePendingSync, isFalse);
      expect(resolved.hasOfflineSyncConflict, isTrue);
    });

    test('sync metadata is not serialized as product database columns', () {
      final product = ProductModel.fromJson({
        'id': 'product-4',
        'code': 'PRD-0004',
        'name': 'Pending product',
        'company_id': 'company-1',
        '_offline_pending_sync': true,
        '_offline_sync_conflict': true,
      });

      final json = product.toJson();
      expect(json.containsKey('_offline_pending_sync'), isFalse);
      expect(json.containsKey('_offline_sync_conflict'), isFalse);
    });
  });
}
