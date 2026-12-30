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
        quantity: 24,
        unitPrice: 0.625,
        selectedUnitId: 'purchase-uom-id',
        selectedUnitName: 'carton',
        selectedQuantity: 2,
        unitFactorToBase: 12,
        createdAt: now,
      );

      final restored = PurchaseReturnItemModel.fromJson({
        ...item.toJson(),
        'created_at': now.toIso8601String(),
      });

      expect(restored.sourceItemId, 'purchase-item-id');
      expect(restored.selectedUnitId, 'purchase-uom-id');
      expect(restored.selectedUnitName, 'carton');
      expect(restored.selectedQuantity, 2);
      expect(restored.unitFactorToBase, 12);
      expect(restored.quantity, 24);
    });

    test('sales return line preserves its original invoice item id', () {
      final now = DateTime.utc(2026, 12, 24);
      final item = SalesReturnItemModel(
        returnId: 'return-id',
        sourceItemId: 'sales-item-id',
        productId: 'product-id',
        quantity: 30,
        unitPrice: 0.8,
        selectedUnitId: 'sales-uom-id',
        selectedUnitName: 'box',
        selectedQuantity: 1,
        unitFactorToBase: 30,
        createdAt: now,
      );

      final restored = SalesReturnItemModel.fromJson({
        ...item.toJson(),
        'created_at': now.toIso8601String(),
      });

      expect(restored.sourceItemId, 'sales-item-id');
      expect(restored.selectedUnitId, 'sales-uom-id');
      expect(restored.selectedUnitName, 'box');
      expect(restored.selectedQuantity, 1);
      expect(restored.unitFactorToBase, 30);
      expect(restored.quantity, 30);
    });
  });
}
