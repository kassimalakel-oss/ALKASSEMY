import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/purchase_model.dart';
import 'package:alqasemysoft/services/purchase_report_service.dart';

PurchaseModel purchase({
  required String number,
  required String currency,
  required double total,
  required double paid,
  required double remaining,
  required String paymentStatus,
  String? baseCurrency,
  double exchangeRate = 1,
}) {
  final now = DateTime(2027, 1, 1);
  return PurchaseModel(
    purchaseNumber: number,
    date: now,
    createdAt: now,
    updatedAt: now,
    currency: currency,
    totalAmount: total,
    paidAmount: paid,
    remainingAmount: remaining,
    paymentStatus: paymentStatus,
    baseCurrencyCode: baseCurrency,
    exchangeRate: exchangeRate,
  );
}

void main() {
  group('PurchaseReportService.buildCurrencySummary', () {
    test('keeps native currency totals separate and counts payment states', () {
      final summary = PurchaseReportService.buildCurrencySummary([
        purchase(
          number: 'P-1',
          currency: 'YER',
          total: 1000,
          paid: 400,
          remaining: 600,
          paymentStatus: PurchaseModel.paymentPartial,
          baseCurrency: 'YER',
        ),
        purchase(
          number: 'P-2',
          currency: 'USD',
          total: 20,
          paid: 20,
          remaining: 0,
          paymentStatus: PurchaseModel.paymentPaid,
          baseCurrency: 'YER',
        ),
        purchase(
          number: 'P-3',
          currency: 'USD',
          total: 10,
          paid: 0,
          remaining: 10,
          paymentStatus: PurchaseModel.paymentUnpaid,
          baseCurrency: 'YER',
        ),
      ]);

      expect(summary['total_count'], 3);
      expect(summary['paid_count'], 1);
      expect(summary['partial_count'], 1);
      expect(summary['unpaid_count'], 1);
      expect(summary['amounts_by_currency'], {'YER': 1000.0, 'USD': 30.0});
      expect(summary['paid_by_currency'], {'YER': 400.0, 'USD': 20.0});
      expect(summary['remaining_by_currency'], {'YER': 600.0, 'USD': 10.0});
      expect(summary['total_amount'], isNull);
    });

    test('groups base-currency snapshots separately if the base changed', () {
      final summary = PurchaseReportService.buildCurrencySummary([
        purchase(
          number: 'P-1',
          currency: 'SAR',
          total: 40,
          paid: 10,
          remaining: 30,
          paymentStatus: PurchaseModel.paymentPartial,
          baseCurrency: 'YER',
          exchangeRate: 2,
        ),
        purchase(
          number: 'P-2',
          currency: 'USD',
          total: 10,
          paid: 5,
          remaining: 5,
          paymentStatus: PurchaseModel.paymentPartial,
          baseCurrency: 'USD',
          exchangeRate: 1,
        ),
      ]);

      expect(summary['base_amounts_by_currency'], {'YER': 20.0, 'USD': 10.0});
      expect(summary['base_paid_by_currency'], {'YER': 5.0, 'USD': 5.0});
      expect(
        summary['base_remaining_by_currency'],
        {'YER': 15.0, 'USD': 5.0},
      );
    });

    test('returns zero-safe summaries for an empty period', () {
      final summary = PurchaseReportService.buildCurrencySummary([]);

      expect(summary['total_count'], 0);
      expect(summary['amounts_by_currency'], isEmpty);
      expect(summary['paid_by_currency'], isEmpty);
      expect(summary['remaining_by_currency'], isEmpty);
      expect(summary['total_amount'], isNull);
    });
  });
}
