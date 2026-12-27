import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('currency settings resolves quotes through the shared FX engine', () {
    final source = File(
      'lib/screens/settings/currency_settings_screen.dart',
    ).readAsStringSync();

    expect(source, contains('_exchangeRateService.getExchangeRateValue('));
    expect(source, contains('fromCurrencyCode: baseCode'));
    expect(source, contains('toCurrencyCode: code'));
    expect(source, contains("rateType: 'SPOT'"));
    expect(source, contains('_resolvedRates[code]'));
    expect(source, isNot(contains('_exchangeRates.where(')));
    expect(source, isNot(contains('1 / reverse.first.rate')));
  });

  test('currency settings labels the quote using the configured base currency', () {
    final source = File(
      'lib/screens/settings/currency_settings_screen.dart',
    ).readAsStringSync();

    expect(source, contains(r"(${_settingsProvider.currencyCode} → ${currency.code})"));
    expect(source, isNot(contains(r'(USD → ${currency.code})')));
  });
}
