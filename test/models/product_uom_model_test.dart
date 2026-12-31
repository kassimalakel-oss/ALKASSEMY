import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/product_uom_model.dart';
import 'package:alqasemysoft/models/purchase_item_model.dart';
import 'package:alqasemysoft/models/sales_invoice_item_model.dart';

void main() {
  group('ProductUomModel conversions', () {
    ProductUomModel unit({
      required String name,
      required double factor,
      double? sellingPrice,
      bool isBase = false,
    }) =>
        ProductUomModel(
          companyId: 'company-1',
          productId: 'product-1',
          name: name,
          factorToBase: factor,
          sellingPrice: sellingPrice,
          isBase: isBase,
        );

    test('formats selected-unit quantities without trailing zeroes', () {
      expect(formatProductUomQuantity(3), '3');
      expect(formatProductUomQuantity(3.125), '3.125');
      expect(formatProductUomQuantity(0.0001), '0.0001');
    });

    test('pharmacy box, strip and tablet quantities convert to stock units', () {
      final box = unit(name: 'box', factor: 30);
      final strip = unit(name: 'strip', factor: 10);
      final tablet = unit(name: 'tablet', factor: 1, isBase: true);

      final soldBaseUnits = box.toBaseQuantity(1) +
          strip.toBaseQuantity(1) +
          tablet.toBaseQuantity(5);

      expect(soldBaseUnits, 45);
      expect(300 - soldBaseUnits, 255);
    });

    test('multipack quantity converts to individual pieces', () {
      final pack = unit(name: 'pack', factor: 12, sellingPrice: 24);
      expect(pack.toBaseQuantity(5) + 7, 67);
      expect(pack.toBaseUnitPrice(24), 2);
      expect(pack.toSelectedUnitPrice(2), 24);
    });

    test('selected price and base price preserve line extension', () {
      final carton = unit(name: 'carton', factor: 24, sellingPrice: 120);
      const selectedQuantity = 3.0;
      const selectedPrice = 120.0;

      final baseQuantity = carton.toBaseQuantity(selectedQuantity);
      final baseUnitPrice = carton.toBaseUnitPrice(selectedPrice);

      expect(baseQuantity * baseUnitPrice,
          closeTo(selectedQuantity * selectedPrice, 0.000001));
    });

    test('supports fractional quantities and fractional packaging factors', () {
      final kilogram = unit(name: 'kg', factor: 1000, sellingPrice: 8);
      const selectedKilograms = 0.25;
      final grams = kilogram.toBaseQuantity(selectedKilograms);
      final pricePerGram = kilogram.toBaseUnitPrice(8);

      expect(grams, closeTo(250, 0.000001));
      expect(grams * pricePerGram,
          closeTo(selectedKilograms * 8, 0.000001));

      final halfUnitPack = unit(name: 'half-pack', factor: 0.5);
      expect(halfUnitPack.toBaseQuantity(2.5), closeTo(1.25, 0.000001));
      expect(halfUnitPack.fromBaseQuantity(1.25), closeTo(2.5, 0.000001));
    });

    test('base-unit lines omit partial UoM snapshots from transaction payloads', () {
      final createdAt = DateTime.utc(2026, 12, 31);
      final purchaseBaseLine = PurchaseItemModel(
        purchaseId: 'purchase-1',
        productId: 'product-1',
        quantity: 3,
        unitPrice: 2,
        createdAt: createdAt,
      ).toJson();
      final salesBaseLine = SalesInvoiceItemModel(
        invoiceId: 'invoice-1',
        productId: 'product-1',
        quantity: 3,
        unitPrice: 4,
        createdAt: createdAt,
      ).toJson();

      for (final payload in [purchaseBaseLine, salesBaseLine]) {
        expect(payload.containsKey('selected_unit_id'), isFalse);
        expect(payload.containsKey('selected_unit_name'), isFalse);
        expect(payload.containsKey('selected_quantity'), isFalse);
        expect(payload.containsKey('unit_factor_to_base'), isFalse);
      }
    });

    test('packaging lines serialize a complete transaction-time snapshot', () {
      final line = PurchaseItemModel(
        purchaseId: 'purchase-1',
        productId: 'product-1',
        quantity: 24,
        unitPrice: 5,
        selectedUnitId: 'uom-carton',
        selectedUnitName: 'Carton',
        selectedQuantity: 1,
        unitFactorToBase: 24,
        createdAt: DateTime.utc(2026, 12, 31),
      ).toJson();

      expect(line['selected_unit_id'], 'uom-carton');
      expect(line['selected_unit_name'], 'Carton');
      expect(line['selected_quantity'], 1);
      expect(line['unit_factor_to_base'], 24);
    });

    test('rejects zero, negative and non-finite conversion factors', () {
      expect(
        () => unit(name: 'box', factor: 0),
        throwsArgumentError,
      );
      expect(
        () => unit(name: 'box', factor: -2),
        throwsArgumentError,
      );
      expect(
        () => unit(name: 'box', factor: double.infinity),
        throwsArgumentError,
      );
    });

    test('base unit must have factor one', () {
      expect(
        () => unit(name: 'piece', factor: 2, isBase: true),
        throwsArgumentError,
      );
    });

    test('retains local pending-sync state without sending cache metadata', () {
      final source = ProductUomModel(
        id: 'uom-1',
        companyId: 'company-1',
        productId: 'product-1',
        name: 'Carton',
        factorToBase: 24,
        isPendingSync: true,
      );

      final restored = ProductUomModel.fromJson({
        ...source.toJson(),
        '_offline_pending_sync': true,
      });

      expect(restored.isPendingSync, isTrue);
      expect(source.toJson().containsKey('_offline_pending_sync'), isFalse);
    });

    test('serializes the conversion and barcode snapshots', () {
      final source = ProductUomModel(
        companyId: 'company-1',
        productId: 'product-1',
        name: 'Carton',
        barcode: '1234567890123',
        kind: 'packaging',
        factorToBase: 24,
        sellingPrice: 120,
      );

      final restored = ProductUomModel.fromJson(source.toJson());

      expect(restored.name, 'Carton');
      expect(restored.barcode, '1234567890123');
      expect(restored.kind, 'packaging');
      expect(restored.factorToBase, 24);
      expect(restored.sellingPrice, 120);
    });
  });
}
