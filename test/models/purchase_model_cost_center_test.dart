import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/purchase_model.dart';

void main() {
  test('purchase model preserves cost center through local snapshots and edits', () {
    final purchase = PurchaseModel.fromJson({
      'id': 'purchase-1',
      'purchase_number': 'PUR-1',
      'date': '2026-12-27',
      'company_id': 'company-1',
      'cost_center_id': 'cost-center-1',
    });

    expect(purchase.costCenterId, 'cost-center-1');
    expect(purchase.toJson()['cost_center_id'], 'cost-center-1');
    expect(purchase.toUpdateJson()['cost_center_id'], 'cost-center-1');
    expect(
      purchase.copyWith(costCenterId: 'cost-center-2').costCenterId,
      'cost-center-2',
    );
  });
}
