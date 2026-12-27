import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/utils/exchange_rate_math.dart';
import 'package:alqasemysoft/models/currency_model.dart';

void main() {
  group('professional exchange-rate contract', () {
    test('rate convention is transaction units per one base unit', () {
      expect(ExchangeRateMath.toTransaction(100, 530), 53000);
      expect(ExchangeRateMath.toBase(53000, 530), 100);
      expect(
        ExchangeRateMath.toBase(
          ExchangeRateMath.toTransaction(123.45, 17.25),
          17.25,
        ),
        closeTo(123.45, 0.0000001),
      );
    });

    test('invalid rates and non-finite amounts are rejected', () {
      expect(() => ExchangeRateMath.toBase(10, 0), throwsArgumentError);
      expect(() => ExchangeRateMath.toBase(10, -1), throwsArgumentError);
      expect(() => ExchangeRateMath.toTransaction(double.infinity, 2), throwsArgumentError);
    });

    test('historical lookup is interval-based and never substitutes current rate', () {
      final currencyService = File('lib/services/currency_service.dart').readAsStringSync();
      final exchangeService = File('lib/services/exchange_rate_service.dart').readAsStringSync();
      expect(currencyService, contains('_exchangeRateService.getExchangeRateValue('));
      expect(exchangeService, contains("'get_company_exchange_rate'"));
      expect(exchangeService, contains("'p_effective_at'"));
      expect(exchangeService, contains("'p_rate_type'"));
      expect(exchangeService, contains('Historical transactions must never use a current/offline cache entry'));
      expect(exchangeService, contains('if (error is PostgrestException) return null'));
    });

    test('rate update is atomic and history uses the actual schema timestamp', () {
      final service = File('lib/services/exchange_rate_service.dart').readAsStringSync();
      final migration = File(
        'supabase/migrations/20261226161025_company_exchange_rate_atomic_history_and_scope.sql',
      ).readAsStringSync();

      expect(service, contains("rpc('upsert_company_exchange_rate'"));
      expect(service, contains(".order('recorded_at', ascending: false)"));
      expect(service, isNot(contains(".order('changed_at'")));
      expect(migration, contains('SECURITY INVOKER'));
      expect(migration, contains('pg_advisory_xact_lock'));
      expect(migration, contains('INSERT INTO public.exchange_rate_history'));
      expect(migration, contains('REVOKE ALL ON FUNCTION'));
    });

    test('rate types are normalized for filtered reads and atomic writes', () {
      final service = File('lib/services/exchange_rate_service.dart').readAsStringSync();
      expect(service, contains("query.eq('rate_type', rateType.trim().toUpperCase())"));
      expect(service, contains('final normalizedRateType = rateType.trim().toUpperCase();'));
      expect(service, contains("'p_rate_type': normalizedRateType"));
      expect(service, contains("'type': normalizedRateType"));
    });

    test('offline exchange-rate fallback has a strict freshness window', () {
      final service = File('lib/services/exchange_rate_service.dart').readAsStringSync();
      expect(service, contains('Duration(minutes: 15)'));
      expect(service, contains('if (effectiveDate != null) return null'));
    });

    test('purchase records retain their own company base-currency snapshot', () {
      final model = File('lib/models/purchase_model.dart').readAsStringSync();
      final migration = File(
        'supabase/migrations/20261226161357_purchase_base_currency_snapshot.sql',
      ).readAsStringSync();

      expect(model, contains('baseCurrencyCode'));
      expect(model, contains('bool get isBaseCurrency => baseCurrencyCode != null && currency.trim().toUpperCase() == baseCurrencyCode!.trim().toUpperCase();'));
      expect(model, contains("baseCurrencyCode == null ? 'BASE' : getCurrencySymbol(baseCurrencyCode!)"));
      expect(migration, contains('base_currency_code'));
      expect(migration, contains('NEW.base_currency_total_amount := NEW.original_total_amount / NEW.exchange_rate'));
      expect(migration, contains('CREATE TRIGGER trg_purchase_base_currency_snapshot'));
    });

    test('live updater is tenant-authenticated and refuses to fabricate Yemen market rates', () {
      final edge = File('supabase/functions/fetch-exchange-rates/index.ts').readAsStringSync();
      expect(edge, contains('authClient.auth.getUser(token)'));
      expect(edge, contains('user_profiles'));
      expect(edge, contains('company_id is required; cross-tenant defaults are forbidden'));
      expect(edge, contains('LOCAL_YER_MARKET_REQUIRED'));
      expect(edge, contains('usdPerTarget / usdPerBase'));
      expect(edge, contains('upsert_company_exchange_rates_batch'));
      expect(edge, contains('48 * 60 * 60'));
      expect(edge, isNot(contains('.limit(1)')));
    });

    test('company identity is never guessed from the first company row', () {
      final currency = File('lib/services/currency_service.dart').readAsStringSync();
      final exchange = File('lib/services/exchange_rate_service.dart').readAsStringSync();

      expect(currency, isNot(contains(".from('companies').select('id').limit(1)")));
      expect(exchange, isNot(contains(".from('companies').select('id').limit(1)")));
    });
    test('multi-rate updates use one atomic database transaction', () {
      final migration = File(
        'supabase/migrations/20261226171505_professional_exchange_rate_batch_and_interval_guard.sql',
      ).readAsStringSync();
      final edge = File('supabase/functions/fetch-exchange-rates/index.ts').readAsStringSync();
      final service = File('lib/services/exchange_rate_service.dart').readAsStringSync();

      expect(migration, contains('SECURITY INVOKER'));
      expect(migration, contains('public.upsert_company_exchange_rate('));
      expect(migration, contains('jsonb_array_length(p_rates) > 100'));
      expect(migration, contains('NOT VALID'));
      expect(edge, contains('upsert_company_exchange_rates_batch'));
      expect(service, contains('upsert_company_exchange_rates_batch'));
      expect(service, contains('invalidateCompanyRateCache(companyId)'));
    });

    test('database FX resolver handles direct, inverse and base cross rates', () {
      final migration = File(
        'supabase/migrations/20261226172103_company_fx_resolver_and_conversion_rounding.sql',
      ).readAsStringSync();
      expect(migration, contains('public.get_company_exchange_rate'));
      expect(migration, contains('effective_from <= v_at'));
      expect(migration, contains('effective_to > v_at'));
      expect(migration, contains('RETURN 1 / v_rate'));
      expect(migration, contains('private.resolve_company_exchange_rate'));
      expect(migration, contains('p_rate_type'));
      expect(migration, contains('round(p_amount * v_rate, COALESCE(v_decimal_places, 2))'));
      expect(migration, contains('SECURITY INVOKER'));
      expect(migration, contains('REVOKE ALL ON FUNCTION'));
    });

    test('currency rounding implements half-up, half-down and half-even correctly', () {
      final now = DateTime(2026, 1, 1);
      CurrencyModel makeCurrency(String method) => CurrencyModel(
        code: 'TST',
        isoNumeric: 999,
        name: 'Test Currency',
        nameAr: 'عملة اختبار',
        decimalPlaces: 2,
        roundingMethod: method,
        createdAt: now,
        updatedAt: now,
      );

      expect(makeCurrency('HALF_UP').round(1.235), 1.24);
      expect(makeCurrency('HALF_UP').round(-1.235), -1.24);
      expect(makeCurrency('HALF_DOWN').round(1.235), 1.23);
      expect(makeCurrency('HALF_DOWN').round(-1.235), -1.23);
      expect(makeCurrency('HALF_EVEN').round(1.245), 1.24);
      expect(makeCurrency('HALF_EVEN').round(1.255), 1.26);
      final noFraction = CurrencyModel(
        code: 'JPY',
        isoNumeric: 392,
        name: 'Japanese Yen',
        nameAr: 'ين ياباني',
        decimalPlaces: 2,
        allowFraction: false,
        createdAt: now,
        updatedAt: now,
      );
      expect(noFraction.round(123.6), 124);
      expect(noFraction.formatAmount(123.6), '124');
    });

    test('database rounding obeys each currency rounding method', () {
      final migration = File(
        'supabase/migrations/20261226172549_currency_rounding_policy.sql',
      ).readAsStringSync();
      expect(migration, contains('public.round_currency_amount'));
      expect(migration, contains('HALF_UP'));
      expect(migration, contains('HALF_DOWN'));
      expect(migration, contains('HALF_EVEN'));
      expect(migration, contains('RETURN public.round_currency_amount(p_amount * v_rate, p_to_currency_code);'));
    });

    test('posting RPCs require the company base currency and do not default to YER', () {
      final migration = File(
        'supabase/migrations/20261226173110_company_base_precision_in_posting_rpcs.sql',
      ).readAsStringSync();
      expect(migration, contains('Company base currency is not configured'));
      expect(migration, contains('public.round_currency_amount'));
      expect(migration, contains('guard_sales_return_source_line'));
    });

  });
}
