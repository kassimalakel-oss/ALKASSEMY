import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sales and purchase invoice unit changes share stock-base conversion', () {
    final screens = {
      'sales': File('lib/screens/sales/add_sales_invoice_screen.dart')
          .readAsStringSync(),
      'purchase': File('lib/screens/purchases/add_purchase_screen.dart')
          .readAsStringSync(),
    };

    for (final entry in screens.entries) {
      expect(
        entry.value,
        contains('ProductUomLineConversion.selectedQuantity'),
        reason: '${entry.key} must derive the quantity shown in the selected unit.',
      );
      expect(
        entry.value,
        contains('ProductUomLineConversion.baseQuantity'),
        reason: '${entry.key} must convert the selected quantity to stock units.',
      );
      expect(
        entry.value,
        contains('quantity: baseQuantity'),
        reason: '${entry.key} must persist stock/base quantity on the invoice line.',
      );
      expect(
        entry.value,
        contains('ProductUomLineConversion.baseUnitPrice'),
        reason: '${entry.key} must store the price per stock/base unit.',
      );
    }
  });
}
