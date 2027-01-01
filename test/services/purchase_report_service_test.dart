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

  group('PurchaseReportService.buildPartyStatementMovements', () {
    final before = DateTime(2026, 12, 31);
    final from = DateTime(2027, 1, 1);
    final through = DateTime(2027, 1, 31);

    test('carries pre-period purchases and payments into opening balance', () {
      final movements = PurchaseReportService.buildPartyStatementMovements(
        purchases: [
          {
            'id': 'old',
            'purchase_number': 'P-OLD',
            'date': before,
            'status': 'confirmed',
            'currency': 'YER',
            'total_amount': 1000,
            'paid_amount': 250,
          },
          {
            'id': 'current',
            'purchase_number': 'P-CURRENT',
            'date': from,
            'status': 'confirmed',
            'currency': 'YER',
            'total_amount': 500,
            'paid_amount': 0,
          },
        ],
        payments: [
          {
            'id': 'pay-old',
            'purchase_id': null,
            'payment_date': before.toIso8601String(),
            'amount': 200,
            'currency_code': 'YER',
            'payment_number': 'PV-OLD',
          },
        ],
        startDate: from,
        endDate: through,
      );

      // The old invoice contributes its debit and legacy paid snapshot;
      // the unlinked supplier payment is a separate advance/credit.
      expect(movements.length, 4);
      expect(movements.where((m) => m['is_opening'] == true).length, 3);
      expect(movements.where((m) => m['is_opening'] == false).length, 1);
      expect(
        movements.where((m) => m['is_opening'] == true).fold<double>(
          0,
          (sum, m) =>
              sum +
              ((m['direction'] == 'debit' ? 1 : -1) *
                  (m['amount'] as num).toDouble()),
        ),
        550,
      );
    });

    test('uses linked payment rows once and never repeats invoice paid snapshot', () {
      final movements = PurchaseReportService.buildPartyStatementMovements(
        purchases: [
          {
            'id': 'p1',
            'purchase_number': 'P-1',
            'date': from,
            'status': 'confirmed',
            'currency': 'USD',
            'total_amount': 100,
            'paid_amount': 60,
          },
        ],
        payments: [
          {
            'id': 'payment-1',
            'purchase_id': 'p1',
            'payment_date': from.toIso8601String(),
            'amount': 60,
            'currency_code': 'USD',
            'payment_number': 'PV-1',
          },
        ],
        startDate: from,
        endDate: through,
      );
      expect(movements.length, 2);
      expect(movements.where((m) => m['type'] == 'payment').length, 1);
      expect(
        movements.where((m) => m['type'] == 'payment').fold<double>(
          0,
          (sum, m) => sum + (m['amount'] as num).toDouble(),
        ),
        60,
      );
    });

    test('keeps supplier balances grouped by native currency', () {
      final movements = PurchaseReportService.buildPartyStatementMovements(
        purchases: [
          {
            'id': 'p-yer',
            'purchase_number': 'P-YER',
            'date': from,
            'status': 'confirmed',
            'currency': 'YER',
            'total_amount': 1000,
            'paid_amount': 0,
          },
          {
            'id': 'p-usd',
            'purchase_number': 'P-USD',
            'date': from,
            'status': 'completed',
            'currency': 'USD',
            'total_amount': 20,
            'paid_amount': 0,
          },
        ],
        payments: [
          {
            'id': 'advance',
            'purchase_id': null,
            'payment_date': from.toIso8601String(),
            'amount': 5,
            'currency_code': 'USD',
            'payment_number': 'ADV-1',
          },
        ],
        startDate: from,
        endDate: through,
      );
      final netByCurrency = <String, double>{};
      for (final movement in movements) {
        final sign = movement['direction'] == 'debit' ? 1.0 : -1.0;
        final currency = movement['currency'] as String;
        netByCurrency.update(
          currency,
          (value) => value + sign * (movement['amount'] as num).toDouble(),
          ifAbsent: () => sign * (movement['amount'] as num).toDouble(),
        );
      }
      expect(netByCurrency, {'YER': 1000, 'USD': 15});
    });

    test('converts native currency with the supplied historical rate', () {
      expect(
        PurchaseReportService.convertPartyStatementAmount(
          amount: 25,
          rate: 4,
        ),
        100,
      );
    });

    test('rejects missing or invalid historical exchange rates', () {
      expect(
        () => PurchaseReportService.convertPartyStatementAmount(
          amount: 25,
          rate: 0,
        ),
        throwsStateError,
      );
      expect(
        () => PurchaseReportService.convertPartyStatementAmount(
          amount: 25,
          rate: double.nan,
        ),
        throwsStateError,
      );
    });

    test('does not use future linked payments or invoice snapshot in earlier periods', () {
      final later = DateTime(2027, 2, 1);
      final movements = PurchaseReportService.buildPartyStatementMovements(
        purchases: [
          {
            'id': 'p1',
            'purchase_number': 'P-1',
            'date': from,
            'status': 'confirmed',
            'currency': 'YER',
            'total_amount': 100,
            'paid_amount': 50,
          },
        ],
        payments: [
          {
            'id': 'future-payment',
            'purchase_id': 'p1',
            'payment_date': later.toIso8601String(),
            'amount': 50,
            'currency_code': 'YER',
            'payment_number': 'PV-FUTURE',
          },
        ],
        startDate: from,
        endDate: through,
      );
      expect(movements.length, 1);
      expect(movements.single['type'], 'purchase');
    });
  });
}
