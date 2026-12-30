import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/product_uom_model.dart';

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

    test('pharmacy box, strip and tablet quantities convert to stock units', () {
      final box = unit(name: 'box', factor: 300);
      final strip = unit(name: 'strip', factor: 10);
      final tablet = unit(name: 'tablet', factor: 1, isBase: true);

      final soldBaseUnits = box.toBaseQuantity(1) +
          strip.toBaseQuantity(1) +
          tablet.toBaseQuantity(5);

      expect(soldBaseUnits, 315);
      expect(300 - soldBaseUnits, -15);
    });

    test('multipack quantity converts to individual pieces', () {
      final pack = unit(name: 'pack', factor: 12, sellingPrice: 24);
      expect(pack.toBaseQuantity(5) + 7, 67);
      expect(pack.toBaseUnitPrice(24), 2);
      expect(pack.toSelectedUnitPrice(2), 24);
    });

    test('selected price and base price preserve line extension', () {
      final carton = unit(name: 'carton', factor: 24, sellingPrice: 120);
      final selectedQuantity = 3.0;
      final selectedPrice = 120.0;

      final baseQuantity = carton.toBaseQuantity(selectedQuantity);
      final baseUnitPrice = carton.toBaseUnitPrice(selectedPrice);

      expect(baseQuantity * baseUnitPrice,
          closeTo(selectedQuantity * selectedPrice, 0.000001));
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
