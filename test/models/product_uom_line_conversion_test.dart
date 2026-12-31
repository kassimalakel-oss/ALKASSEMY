import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/product_uom_model.dart';
import 'package:alqasemysoft/models/purchase_item_model.dart';
import 'package:alqasemysoft/models/sales_invoice_item_model.dart';

void main() {
  group('ProductUomLineConversion', () {
    test('first selection defaults to one selected package', () {
      final selectedQuantity = ProductUomLineConversion.selectedQuantity(
        currentBaseQuantity: 1,
        currentSelectedQuantity: 1,
        alreadyHasSelectedUnit: false,
        factorToBase: 12,
      );
      final baseQuantity = ProductUomLineConversion.baseQuantity(
        selectedQuantity: selectedQuantity,
        factorToBase: 12,
      );

      expect(selectedQuantity, 1);
      expect(baseQuantity, 12);
    });

    test('changing a selected unit preserves stock quantity', () {
      final selectedQuantity = ProductUomLineConversion.selectedQuantity(
        currentBaseQuantity: 24,
        currentSelectedQuantity: 2,
        alreadyHasSelectedUnit: true,
        factorToBase: 1,
      );
      final baseQuantity = ProductUomLineConversion.baseQuantity(
        selectedQuantity: selectedQuantity,
        factorToBase: 1,
      );

      expect(selectedQuantity, 24);
      expect(baseQuantity, 24);
    });

    test('two packages of twelve persist twenty-four stock units', () {
      const factor = 12.0;
      const selectedQuantity = 2.0;
      const selectedUnitPrice = 18.0;
      final baseQuantity = ProductUomLineConversion.baseQuantity(
        selectedQuantity: selectedQuantity,
        factorToBase: factor,
      );
      final baseUnitPrice = ProductUomLineConversion.baseUnitPrice(
        selectedUnitPrice: selectedUnitPrice,
        factorToBase: factor,
      );

      expect(baseQuantity, 24);
      expect(baseUnitPrice, 1.5);
      expect(baseQuantity * baseUnitPrice, 36);
      expect(selectedQuantity * selectedUnitPrice, 36);
    });

    test('applies identical stock and value semantics to sales and purchases', () {
      const factor = 12.0;
      const selectedQuantity = 2.0;
      const selectedPrice = 18.0;
      final baseQuantity = ProductUomLineConversion.baseQuantity(
        selectedQuantity: selectedQuantity,
        factorToBase: factor,
      );
      final basePrice = ProductUomLineConversion.baseUnitPrice(
        selectedUnitPrice: selectedPrice,
        factorToBase: factor,
      );

      final salesLine = SalesInvoiceItemModel(
        invoiceId: 'sale-1',
        productId: 'product-1',
        quantity: baseQuantity,
        unitPrice: basePrice,
        selectedUnitId: 'pack-12',
        selectedUnitName: 'Pack',
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factor,
        createdAt: DateTime.utc(2026, 12, 31),
      );
      final purchaseLine = PurchaseItemModel(
        purchaseId: 'purchase-1',
        productId: 'product-1',
        quantity: baseQuantity,
        unitPrice: basePrice,
        selectedUnitId: 'pack-12',
        selectedUnitName: 'Pack',
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factor,
        createdAt: DateTime.utc(2026, 12, 31),
      );

      final salesJson = salesLine.toJson();
      expect(salesJson['quantity'], 24);
      expect(salesJson['unit_price'], 1.5);
      expect(salesJson['selected_quantity'], 2);
      expect(salesJson['unit_factor_to_base'], 12);
      expect(salesLine.subtotal, 36);

      final purchaseJson = purchaseLine.toJson();
      expect(purchaseJson['quantity'], 24);
      expect(purchaseJson['unit_price'], 1.5);
      expect(purchaseJson['selected_quantity'], 2);
      expect(purchaseJson['unit_factor_to_base'], 12);
      expect(purchaseLine.subtotal, 36);
    });

    test('rejects invalid conversion factors and negative quantities/prices', () {
      expect(
        () => ProductUomLineConversion.baseQuantity(
          selectedQuantity: 1,
          factorToBase: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => ProductUomLineConversion.baseQuantity(
          selectedQuantity: -1,
          factorToBase: 12,
        ),
        throwsArgumentError,
      );
      expect(
        () => ProductUomLineConversion.baseUnitPrice(
          selectedUnitPrice: -1,
          factorToBase: 12,
        ),
        throwsArgumentError,
      );
    });
  });
}
