import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/sales_invoice_item_model.dart';
import 'package:alqasemysoft/models/purchase_item_model.dart';
import 'package:alqasemysoft/models/pos_transaction_item_model.dart';
import 'package:alqasemysoft/models/sales_return_item_model.dart';
import 'package:alqasemysoft/models/purchase_return_item_model.dart';

void main() {
  group('transaction unit snapshots', () {
    const unitId = 'uom-carton-24';
    const unitName = 'Carton';
    const selectedQuantity = 2.5;
    const factorToBase = 24.0;

    test('sales invoice line retains selected unit in JSON', () {
      final line = SalesInvoiceItemModel(
        invoiceId: 'invoice-1',
        productId: 'product-1',
        productName: 'Item',
        quantity: selectedQuantity * factorToBase,
        unitPrice: 5,
        selectedUnitId: unitId,
        selectedUnitName: unitName,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factorToBase,
        createdAt: DateTime.utc(2026, 12, 30),
      );

      final json = line.toJson();
      final restored = SalesInvoiceItemModel.fromJson(json);

      expect(json['quantity'], 60);
      expect(restored.selectedUnitId, unitId);
      expect(restored.selectedUnitName, unitName);
      expect(restored.selectedQuantity, selectedQuantity);
      expect(restored.unitFactorToBase, factorToBase);
      expect(restored.displayQuantityLabel, '2.5 Carton');
      expect(restored.displayUnitPrice, 120);
    });

    test('purchase line retains selected unit in JSON', () {
      final line = PurchaseItemModel(
        purchaseId: 'purchase-1',
        productId: 'product-1',
        productName: 'Item',
        quantity: selectedQuantity * factorToBase,
        unitPrice: 5,
        selectedUnitId: unitId,
        selectedUnitName: unitName,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factorToBase,
        createdAt: DateTime.utc(2026, 12, 30),
      );

      final restored = PurchaseItemModel.fromJson(line.toJson());

      expect(restored.quantity, 60);
      expect(restored.selectedUnitId, unitId);
      expect(restored.selectedUnitName, unitName);
      expect(restored.selectedQuantity, selectedQuantity);
      expect(restored.unitFactorToBase, factorToBase);
      expect(restored.displayQuantityLabel, '2.5 Carton');
      expect(restored.displayUnitPrice, 120);
    });

    test('sales return line retains its source unit snapshot', () {
      final line = SalesReturnItemModel(
        returnId: 'return-1',
        productId: 'product-1',
        sourceItemId: 'source-sales-line-1',
        productName: 'Item',
        quantity: selectedQuantity * factorToBase,
        unitPrice: 5,
        selectedUnitId: unitId,
        selectedUnitName: unitName,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factorToBase,
        createdAt: DateTime.utc(2026, 12, 30),
      );

      final restored = SalesReturnItemModel.fromJson(line.toJson());

      expect(restored.quantity, 60);
      expect(restored.selectedUnitId, unitId);
      expect(restored.selectedQuantity, selectedQuantity);
      expect(restored.unitFactorToBase, factorToBase);
      expect(restored.displayQuantityLabel, '2.5 Carton');
      expect(restored.displayUnitPrice, 120);
    });

    test('purchase return line retains its source unit snapshot', () {
      final line = PurchaseReturnItemModel(
        returnId: 'return-2',
        productId: 'product-1',
        sourceItemId: 'source-purchase-line-1',
        productName: 'Item',
        quantity: selectedQuantity * factorToBase,
        unitPrice: 5,
        selectedUnitId: unitId,
        selectedUnitName: unitName,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factorToBase,
        createdAt: DateTime.utc(2026, 12, 30),
      );

      final restored = PurchaseReturnItemModel.fromJson(line.toJson());

      expect(restored.quantity, 60);
      expect(restored.selectedUnitId, unitId);
      expect(restored.selectedQuantity, selectedQuantity);
      expect(restored.unitFactorToBase, factorToBase);
      expect(restored.displayQuantityLabel, '2.5 Carton');
      expect(restored.displayUnitPrice, 120);
    });

    test('POS line retains selected unit in JSON', () {
      final line = PosTransactionItemModel(
        productId: 'product-1',
        productName: 'Item',
        quantity: selectedQuantity * factorToBase,
        unitPrice: 5,
        total: selectedQuantity * factorToBase * 5,
        selectedUnitId: unitId,
        selectedUnitName: unitName,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factorToBase,
      );

      final restored = PosTransactionItemModel.fromJson(line.toJson());

      expect(restored.quantity, 60);
      expect(restored.selectedUnitId, unitId);
      expect(restored.selectedUnitName, unitName);
      expect(restored.selectedQuantity, selectedQuantity);
      expect(restored.unitFactorToBase, factorToBase);
      expect(restored.displayQuantityLabel, '2.5 Carton');
      expect(restored.displayUnitPrice, 120);
    });
  });
}
