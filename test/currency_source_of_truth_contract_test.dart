import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('company currency source-of-truth contract', () {
    test('YER remains only the fallback for company creation calls without a currency choice', () {
      final migration = File(
        'supabase/migrations/20261226152534_currency_source_of_truth_and_company_defaults.sql',
      ).readAsStringSync();

      expect(migration, contains("ALTER COLUMN currency_code SET DEFAULT 'YER'"));
      expect(migration, contains('trg_initialize_company_currency_settings'));
      expect(migration, contains('base_currency_id'));
      expect(migration, contains("'Asia/Aden'"));
      expect(migration, contains("'YE'"));
    });

    test('existing company base currency is reconciled from the currency FK', () {
      final migration = File(
        'supabase/migrations/20261226152534_currency_source_of_truth_and_company_defaults.sql',
      ).readAsStringSync();

      expect(migration, contains('UPDATE public.companies c'));
      expect(migration, contains('JOIN public.currencies cur ON cur.id = cs.base_currency_id'));
      expect(migration, contains('c.currency_code IS DISTINCT FROM cur.code'));
    });

    test('base currency cannot be changed by metadata update after financial activity', () {
      final migration = File(
        'supabase/migrations/20261226152544_currency_settings_company_currency_fallback.sql',
      ).readAsStringSync();

      expect(migration, contains('controlled currency-conversion workflow'));
      expect(migration, contains('public.journal_entries'));
      expect(migration, contains('public.ledger_entries'));
      expect(migration, contains('public.cash_box_transactions'));
      expect(migration, contains('public.opening_stock'));
    });

    test('legacy companies receive a settings row without changing valid currency codes', () {
      final migration = File(
        'supabase/migrations/20261226153520_currency_backfill_missing_company_settings.sql',
      ).readAsStringSync();

      expect(migration, contains('UPDATE public.companies c'));
      expect(migration, contains('INSERT INTO public.company_settings'));
      expect(migration, contains('WHERE NOT EXISTS'));
      expect(migration, contains('Their own companies.currency_code is preserved'));
      expect(migration, contains('company_currency_code'));
    });

    test('default company entities follow the base currency before financial activity', () {
      final migration = File(
        'supabase/migrations/20261226153323_currency_base_update_sync_default_entities.sql',
      ).readAsStringSync();

      expect(migration, contains("ALTER COLUMN salary_currency SET DEFAULT 'YER'"));
      expect(migration, contains("ALTER COLUMN currency_code SET DEFAULT 'YER'"));
      expect(migration, contains('company_currency_code = v_currency_code'));
      expect(migration, contains('is_headquarters = true'));
      expect(migration, contains('public.account_balances'));
      expect(migration, contains('public.products'));
      expect(migration, contains('controlled currency-conversion workflow'));
    });

    test('omitted transaction currency inherits company or parent currency', () {
      final migration = File(
        'supabase/migrations/20261226154026_company_scoped_currency_defaults_for_transaction_records.sql',
      ).readAsStringSync();

      expect(migration, contains('ALTER COLUMN currency_code DROP DEFAULT'));
      expect(migration, contains('private.apply_company_currency_defaults'));
      expect(migration, contains('TG_TABLE_NAME = \'journal_details\''));
      expect(migration, contains('TG_TABLE_NAME = \'pos_transaction_items\''));
      expect(migration, contains('TG_TABLE_NAME = \'cash_box_transactions\''));
      expect(migration, contains('company_settings cs'));
      expect(migration, contains('REVOKE ALL ON FUNCTION'));
      expect(migration, contains('CREATE TRIGGER a_company_currency_defaults'));
    });

    test('registration requires an explicit manager-selected base currency', () {
      final registration = File('lib/screens/auth/register_screen.dart').readAsStringSync();
      final provider = File('lib/providers/auth_provider.dart').readAsStringSync();
      final authSource = File('lib/services/auth_service.dart').readAsStringSync();
      final authStart = authSource.indexOf('Future<Map<String, dynamic>> signUpOwner');
      final authEnd = authSource.indexOf('// ============================================================', authStart + 100);
      final auth = authSource.substring(authStart, authEnd);

      expect(registration, contains('_selectedCurrencyId = null'));
      expect(registration, contains('currencyCode: _currencies'));
      expect(registration, contains("'company_base_currency'.tr()"));
      expect(registration, contains("'company_base_currency_help'.tr()"));
      expect(provider, contains('required String currencyCode'));
      expect(auth, contains("'p_base_currency_code': selectedCurrencyCode"));
      expect(auth, contains("eq('code', currencyCode.trim().toUpperCase())"));
      expect(auth, contains("eq('is_active', true)"));
      expect(auth, contains("result['base_currency_code'] != selectedCurrencyCode"));
      expect(auth, isNot(contains("'base_currency_id': currencyData['id']")));
      expect(auth, isNot(contains("upsert({")));
    });

    test('company registration RPC creates all default records in the selected base currency', () {
      final migration = File(
        'supabase/migrations/20261226155056_registration_selected_base_currency_atomic.sql',
      ).readAsStringSync();

      expect(migration, contains('p_base_currency_code text DEFAULT'));
      expect(migration, contains('v_base_currency_code'));
      expect(migration, contains('currency_code'));
      expect(migration, contains('public.company_settings cs'));
      expect(migration, contains('cb.currency_code = v_base_currency_code'));
      expect(migration, contains('cb.company_currency_code = v_base_currency_code'));
      expect(migration, contains('b.currency_code = v_base_currency_code'));
      expect(migration, contains('REVOKE ALL ON FUNCTION'));
      expect(migration, contains('GRANT EXECUTE ON FUNCTION'));
    });

    test('owner employee provisioning supplies all required employee fields', () {
      final migration = File(
        'supabase/migrations/20261226155658_registration_employee_profile_required_fields.sql',
      ).readAsStringSync();

      expect(migration, contains('hire_date'));
      expect(migration, contains('CURRENT_DATE'));
      expect(migration, contains("COALESCE(NULLIF(regexp_replace"));
    });

    test('legacy companies resolve base currency from their own company row', () {
      final service = File('lib/services/currency_service.dart').readAsStringSync();

      expect(service, contains(".from('companies')"));
      expect(service, contains(".select('currency_code')"));
      expect(service, contains("saveCompanyBaseCurrency"));
    });

    test('display currency preference is company-scoped and fails closed without a rate', () {
      final provider = File('lib/providers/settings_provider.dart').readAsStringSync();
      final storage = File('lib/services/local_storage_service.dart').readAsStringSync();

      expect(provider, contains('companyId: _companyId'));
      expect(provider, contains('if (rate == null || rate <= 0) return false'));
      expect(provider, contains('await _restoreDisplayCurrency(companyId)'));
      expect(storage, contains(r'display_currency_code_$companyId'));
    });

    test('exchange rate maintenance is relative to the company base currency', () {
      final settingsService = File('lib/services/settings_service.dart').readAsStringSync();
      final currencyScreen = File('lib/screens/settings/currency_settings_screen.dart').readAsStringSync();

      expect(settingsService, contains('fromCurrencyCode: baseCurrencyCode'));
      expect(settingsService, contains("'exchange_rate': rate"));
      expect(currencyScreen, contains('fromCurrencyCode: baseCode'));
      expect(currencyScreen, contains('toCurrencyCode: code'));
      expect(currencyScreen, contains('_exchangeRateService.getExchangeRateValue('));
      expect(currencyScreen, contains('fromCurrencyCode: _settingsProvider.currencyCode'));
      expect(currencyScreen, isNot(contains("fromCurrencyCode: 'USD'")));
    });

    test('currency management screen cannot mutate accounting base currency', () {
      final screen = File('lib/screens/settings/currency_settings_screen.dart').readAsStringSync();

      expect(screen, isNot(contains("value: 'set_base'")));
      expect(screen, isNot(contains('_switchBaseCurrency')));
      expect(screen, contains('_editExchangeRate'));
    });

    test('dashboard exposes the display selector and converts dashboard summaries only', () {
      final dashboard = File('lib/screens/dashboard/dashboard_screen.dart').readAsStringSync();
      final stats = File('lib/screens/dashboard/widgets/stats_summary_card.dart').readAsStringSync();

      expect(dashboard, contains('_buildDisplayCurrencySwitcher'));
      expect(dashboard, contains('loadSettings(companyId)'));
      expect(stats, contains('formatMoneyWithDisplayCurrency'));
    });

    test('display currency label exists in all supported locales', () {
      for (final locale in ['ar', 'en', 'fr', 'es']) {
        final translations = jsonDecode(
          File('assets/translations/$locale.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        expect(translations['display_currency'], isA<String>());
        expect((translations['display_currency'] as String).trim(), isNotEmpty);
        expect(translations['company_base_currency'], isA<String>());
        expect((translations['company_base_currency'] as String).trim(), isNotEmpty);
        expect(translations['company_base_currency_help'], isA<String>());
        expect((translations['company_base_currency_help'] as String).trim(), isNotEmpty);
        expect(translations['base_currency_locked_after_activity'], isA<String>());
        expect(
          (translations['base_currency_locked_after_activity'] as String).trim(),
          isNotEmpty,
        );
      }
    });
  });
}
