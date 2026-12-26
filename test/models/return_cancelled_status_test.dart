import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alqasemysoft/models/purchase_return_model.dart';
import 'package:alqasemysoft/models/sales_return_model.dart';

void main() {
  final now = DateTime(2026, 12, 24);

  group('cancelled return status', () {
    test('sales return exposes cancelled status and neutral status color', () {
      final model = SalesReturnModel(
        returnNumber: 'SR-CANCELLED-1',
        returnDate: now,
        createdAt: now,
        updatedAt: now,
        status: SalesReturnModel.statusCancelled,
      );

      expect(model.status, 'cancelled');
      expect(model.statusColor, Colors.grey);
    });

    test('purchase return exposes cancelled status and neutral status color', () {
      final model = PurchaseReturnModel(
        returnNumber: 'PR-CANCELLED-1',
        returnDate: now,
        createdAt: now,
        updatedAt: now,
        status: PurchaseReturnModel.statusCancelled,
      );

      expect(model.status, 'cancelled');
      expect(model.statusColor, Colors.grey);
    });
  });
}
