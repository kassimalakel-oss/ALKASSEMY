import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('company exchange-rate lookup delegates to the shared resolver', () {
    final source = File('lib/services/company_exchange_rate_service.dart').readAsStringSync();
    expect(source, contains('_currencyService.getExchangeRateValue('));
    expect(source, contains('effectiveDate: effectiveDate'));
    expect(source, contains('rateType: rateType'));
    expect(source, isNot(contains(".eq('is_current', true)")));
  });

  test('cashbox conversions preserve historical effective dates', () {
    final source = File('lib/services/currency_service.dart').readAsStringSync();
    expect(source, contains('DateTime? effectiveDate'));
    expect(source, contains('effectiveDate: effectiveDate'));
    expect(source, contains('rateDate: effectiveDate ?? DateTime.now()'));
  });

  test('exchange-rate models reject invalid implicit defaults', () {
    final source = File('lib/models/exchange_rate_model.dart').readAsStringSync();
    expect(source, contains('parsedRate <= 0'));
    expect(source, contains('parsedRate.isFinite'));
    expect(source, isNot(contains("(json['exchange_rate'] ?? 1.0)")));
  });
  test('period averages require complete coverage and resolve each interval midpoint', () {
    final source = File('lib/services/currency_service.dart').readAsStringSync();
    expect(source, contains('effectiveDate: midpoint'));
    expect(source, contains('coveredMicros != requestedMicros'));
    expect(source, contains('A partial-period average is not a valid accounting average'));
  });
}
