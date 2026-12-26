import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/purchase_return_item_model.dart';
import 'package:alqasemysoft/models/sales_return_item_model.dart';

void main() {
  group('return source document line identity', () {
    test('purchase return line preserves its original purchase item id', () {
      final now = DateTime.utc(2026, 12, 24);
      final item = PurchaseReturnItemModel(
        returnId: 'return-id',
        sourceItemId: 'purchase-item-id',
        productId: 'product-id',
        quantity: 2,
        unitPrice: 15,
        createdAt: now,
      );

      final restored = PurchaseReturnItemModel.fromJson({
        ...item.toJson(),
        'created_at': now.toIso8601String(),
      });

      expect(restored.sourceItemId, 'purchase-item-id');
    });

    test('sales return line preserves its original invoice item id', () {
      final now = DateTime.utc(2026, 12, 24);
      final item = SalesReturnItemModel(
        returnId: 'return-id',
        sourceItemId: 'sales-item-id',
        productId: 'product-id',
        quantity: 1,
        unitPrice: 20,
        createdAt: now,
      );

      final restored = SalesReturnItemModel.fromJson({
        ...item.toJson(),
        'created_at': now.toIso8601String(),
      });

      expect(restored.sourceItemId, 'sales-item-id');
    });
  });
}
