import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/sales_detail_report_service.dart';

void main() {
  group('SalesDetailReportService.aggregateItemRows', () {
    test('combines invoice and POS lines for the same item, unit and currency', () {
      final result = SalesDetailReportService.aggregateItemRows(
        currencyByDocument: {
          'invoice:inv-1': 'YER',
          'pos:pos-1': 'YER',
        },
        rows: [
          {
            '_document_id': 'inv-1',
            '_document_type': 'invoice',
            'product_id': 'p-1',
            'product_name': 'Coffee',
            'selected_unit_name': 'Box',
            'selected_quantity': 2,
            'quantity': 24,
            'discount_amount': 1,
            'total': 19,
          },
          {
            '_document_id': 'pos-1',
            '_document_type': 'pos',
            'product_id': 'p-1',
            'product_name': 'Coffee',
            'selected_unit_name': 'Box',
            'selected_quantity': 1,
            'quantity': 12,
            'discount_amount': 0,
            'total': 9,
          },
        ],
      );

      expect(result, hasLength(1));
      expect(result.single['quantity'], 3);
      expect(result.single['sales_total'], 28);
      expect(result.single['discount_total'], 1);
      expect(result.single['document_count'], 2);
      expect(result.single['invoice_count'], 1);
      expect(result.single['pos_count'], 1);
    });

    test('keeps currencies and selected units in separate groups', () {
      final result = SalesDetailReportService.aggregateItemRows(
        currencyByDocument: {
          'invoice:inv-1': 'YER',
          'pos:pos-1': 'USD',
          'pos:pos-2': 'YER',
        },
        rows: [
          {
            '_document_id': 'inv-1',
            '_document_type': 'invoice',
            'product_id': 'p-1',
            'product_name': 'Coffee',
            'selected_unit_name': 'Box',
            'selected_quantity': 2,
            'total': 20,
          },
          {
            '_document_id': 'pos-1',
            '_document_type': 'pos',
            'product_id': 'p-1',
            'product_name': 'Coffee',
            'selected_unit_name': 'Box',
            'selected_quantity': 1,
            'total': 5,
          },
          {
            '_document_id': 'pos-2',
            '_document_type': 'pos',
            'product_id': 'p-1',
            'product_name': 'Coffee',
            'selected_unit_name': 'Piece',
            'selected_quantity': 3,
            'total': 3,
          },
        ],
      );

      expect(result, hasLength(3));
      expect(result.map((row) => row['currency']).toSet(), {'YER', 'USD'});
      expect(result.map((row) => row['unit_name']).toSet(), {'Box', 'Piece'});
    });
  });
}
