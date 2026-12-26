// lib/services/settings_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/company_settings_model.dart';
import '../models/currency_model.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class SettingsService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // جلب إعدادات الشركة الحالية
  Future<CompanySettingsModel?> getCurrentCompanySettings() async {
    try {
      final response = await _supabase.rpc('get_current_company_settings');

      if (response == null) return null;

      final Map<String, dynamic> data =
          Map<String, dynamic>.from(response as Map);

      return CompanySettingsModel.fromJson(data);
    } catch (e) {
      debugPrint('Error fetching company settings: $e');
      return null;
    }
  }

  // جلب إعدادات الشركة (طريقة بديلة باستخدام select)
  Future<CompanySettingsModel?> getCompanySettings(String companyId) async {
    try {
      final response = await _supabase.from('company_settings').select('''
            *,
            currencies:base_currency_id (
              id,
              code,
              name,
              name_ar,
              symbol,
              decimal_places,
              symbol_position
            )
          ''').eq('company_id', companyId).maybeSingle();

      if (response == null) return null;

      // إضافة بيانات العملة
      final Map<String, dynamic> enrichedData =
          Map<String, dynamic>.from(response);
      if (response['currencies'] != null) {
        final currencyData = response['currencies'] as Map<String, dynamic>;
        enrichedData['base_currency_code'] = currencyData['code'];
        enrichedData['base_currency_name'] =
            currencyData['name_ar'] ?? currencyData['name'];
        enrichedData['base_currency_symbol'] = currencyData['symbol'];
        enrichedData['base_currency_id'] = currencyData['id'];
        enrichedData['decimal_places'] = currencyData['decimal_places'] ?? 2;
        enrichedData['symbol_position'] =
            currencyData['symbol_position'] ?? 'before';
      }

      // ✅ إضافة معلومات العملة كـ CurrencyModel
      if (enrichedData['base_currency_code'] != null) {
        final currency = await _currencyService.getCurrencyByCode(
          enrichedData['base_currency_code'] as String,
        );
        enrichedData['base_currency'] = currency?.toJson();
      }

      return CompanySettingsModel.fromJson(enrichedData);
    } catch (e) {
      debugPrint('❌ Error fetching company settings: $e');
      return null;
    }
  }

  // ✅ جلب إعدادات الشركة مع العملات المدعومة
  Future<Map<String, dynamic>> getCompanySettingsWithCurrencies(
    String companyId,
  ) async {
    try {
      final settings = await getCompanySettings(companyId);
      final currencies = await _currencyService.getActiveCurrencies();
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);

      return {
        'settings': settings,
        'currencies': currencies,
        'base_currency': baseCurrency,
        'supported_currencies': CurrencyModel.supportedCurrencies,
      };
    } catch (e) {
      debugPrint('❌ Error getting company settings with currencies: $e');
      return {
        'settings': null,
        'currencies': [],
        'base_currency': null,
        'supported_currencies': [],
      };
    }
  }

  // ✅ جلب العملة الأساسية للشركة مع سعر الصرف
  Future<Map<String, dynamic>> getCompanyBaseCurrencyWithRate(
    String companyId,
  ) async {
    try {
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      if (baseCurrency == null) {
        return {
          'currency': null,
          'exchange_rate': 1.0,
          'error': 'tr_local_2e7c70'.tr(),
        };
      }

      // جلب سعر الصرف مقابل USD
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: 'USD',
        toCurrencyCode: baseCurrency.code,
        companyId: companyId,
      );

      return {
        'currency': baseCurrency,
        'exchange_rate': rate ?? 1.0,
        'code': baseCurrency.code,
        'symbol': baseCurrency.symbol,
        'name': baseCurrency.nameAr,
        'decimal_places': baseCurrency.decimalPlaces,
      };
    } catch (e) {
      debugPrint('❌ Error getting base currency with rate: $e');
      return {
        'currency': null,
        'exchange_rate': 1.0,
        'error': e.toString(),
      };
    }
  }

  // حفظ إعدادات الشركة
  Future<bool> saveCompanySettings(CompanySettingsModel settings) async {
    try {
      // البحث عن العملة الأساسية
      CurrencyModel? baseCurrency;
      if (settings.baseCurrencyCode != null &&
          settings.baseCurrencyCode!.isNotEmpty) {
        baseCurrency = await _currencyService
            .getCurrencyByCode(settings.baseCurrencyCode!);
      }

      final data = settings.toJson();
      if (baseCurrency != null) {
        data['base_currency_id'] = baseCurrency.id;
      }

      // إزالة الحقول التي لا توجد في الجدول
      data.remove('base_currency_code');
      data.remove('base_currency_name');
      data.remove('base_currency_symbol');
      data.remove('base_currency');
      data.remove('decimal_places');
      data.remove('symbol_position');

      final existing = await _supabase
          .from('company_settings')
          .select()
          .eq('company_id', settings.companyId)
          .maybeSingle();

      if (existing == null) {
        // إنشاء جديد
        await _supabase.from('company_settings').insert(data);
      } else {
        // تحديث
        await _supabase
            .from('company_settings')
            .update(data)
            .eq('company_id', settings.companyId);
      }

      return true;
    } catch (e) {
      debugPrint('❌ Error saving company settings: $e');
      return false;
    }
  }

  // تحديث إعدادات الشركة باستخدام الدالة المخزنة
  Future<bool> updateCompanySettings({
    required String companyName,
    String? taxNumber,
    String? vatNumber,
    String? address,
    String? phone,
    String? email,
    String? website,
    required String baseCurrencyCode,
    required String language,
    required String country,
    required double vatRate,
  }) async {
    try {
      // ✅ التحقق من صحة العملة
      final currency =
          await _currencyService.getCurrencyByCode(baseCurrencyCode);
      if (currency == null) {
        debugPrint('⚠️ العملة غير موجودة: $baseCurrencyCode');
        return false;
      }

      await _supabase.rpc(
        'update_company_settings',
        params: {
          'p_company_name': companyName,
          'p_tax_number': taxNumber ?? '',
          'p_vat_number': vatNumber ?? '',
          'p_address': address ?? '',
          'p_phone': phone ?? '',
          'p_email': email ?? '',
          'p_website': website ?? '',
          'p_base_currency_code': baseCurrencyCode,
          'p_language': language,
          'p_country': country,
          'p_vat_rate': vatRate,
        },
      );
      return true;
    } catch (e) {
      debugPrint('❌ Error updating company settings: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ دوال إضافية لدعم العملات
  // ============================================================

  /// جلب جميع العملات المدعومة مع إعدادات الشركة
  Future<List<Map<String, dynamic>>> getCurrenciesWithSettings(
    String companyId,
  ) async {
    try {
      final currencies = await _currencyService.getActiveCurrencies();
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'YER';

      final result = <Map<String, dynamic>>[];
      for (var currency in currencies) {
        final rate = currency.code == baseCurrencyCode
            ? 1.0
            : await _exchangeRateService.getExchangeRateValue(
                fromCurrencyCode: baseCurrencyCode,
                toCurrencyCode: currency.code,
                companyId: companyId,
              );

        result.add({
          'currency': currency,
          'is_base': currency.code == baseCurrencyCode,
          'exchange_rate': rate,
          'formatted_rate': rate != null ? rate.toStringAsFixed(4) : '—',
        });
      }

      return result;
    } catch (e) {
      debugPrint('❌ Error getting currencies with settings: $e');
      return [];
    }
  }

  /// جلب سعر صرف العملة مقابل العملة الأساسية
  Future<double?> getCurrencyExchangeRate(
    String companyId,
    String currencyCode,
  ) async {
    try {
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      if (baseCurrency == null) return 1.0;

      if (currencyCode == baseCurrency.code) return 1.0;

      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: currencyCode,
        toCurrencyCode: baseCurrency.code,
        companyId: companyId,
      );

      return rate ?? 1.0;
    } catch (e) {
      debugPrint('❌ Error getting currency exchange rate: $e');
      return 1.0;
    }
  }

  /// ✅ تحديث سعر صرف العملة (تم الإصلاح)
  Future<bool> updateCurrencyExchangeRate({
    required String companyId,
    required String currencyCode,
    required double newRate, // ✅ تغيير من rate إلى newRate
    String? userId,
  }) async {
    try {
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      if (baseCurrency == null) {
        debugPrint('⚠️ لا توجد عملة أساسية للشركة');
        return false;
      }

      if (currencyCode == baseCurrency.code) {
        debugPrint('⚠️ لا يمكن تحديث سعر صرف العملة الأساسية');
        return false;
      }

      // ✅ إصلاح: استخدام newRate بدلاً من rate
      final result = await _exchangeRateService.updateExchangeRate(
        companyId: companyId,
        fromCurrencyCode: currencyCode,
        toCurrencyCode: baseCurrency.code,
        newRate: newRate, // ✅ تم التصحيح
        source: 'MANUAL',
        userId: userId,
      );

      // ✅ إصلاح: التحقق من النتيجة بشكل صحيح
      return result != null;
    } catch (e) {
      debugPrint('❌ Error updating currency exchange rate: $e');
      return false;
    }
  }

  /// تحديث أسعار صرف متعددة
  Future<Map<String, dynamic>> updateMultipleExchangeRates({
    required String companyId,
    required List<Map<String, dynamic>> rates,
    String? userId,
  }) async {
    try {
      final result = await _exchangeRateService.updateMultipleExchangeRates(
        companyId: companyId,
        rates: rates,
        source: 'EXCHANGE_RATE_API',
        userId: userId,
      );

      return result;
    } catch (e) {
      debugPrint('❌ Error updating multiple exchange rates: $e');
      return {
        'success': false,
        'message': e.toString(),
        'updated': 0,
        'failed': rates.length,
      };
    }
  }

  /// جلب إحصائيات العملات
  Future<Map<String, dynamic>> getCurrencyStats(String companyId) async {
    try {
      final currencies = await _currencyService.getActiveCurrencies();
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);

      final stats = <String, dynamic>{
        'total_currencies': currencies.length,
        'base_currency': baseCurrency?.code ?? 'YER',
        'currencies': [],
      };

      for (var currency in currencies) {
        final rate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: 'USD',
          toCurrencyCode: currency.code,
          companyId: companyId,
        );

        stats['currencies'].add({
          'code': currency.code,
          'name': currency.nameAr,
          'symbol': currency.symbol,
          'is_base': currency.code == baseCurrency?.code,
          'exchange_rate': rate ?? 1.0,
          'is_active': currency.isActive,
          'auto_update': currency.autoUpdate,
        });
      }

      return stats;
    } catch (e) {
      debugPrint('❌ Error getting currency stats: $e');
      return {
        'total_currencies': 0,
        'base_currency': 'YER',
        'currencies': [],
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 🧹 التنظيف - تم الإصلاح
  // ============================================================

  // ✅ إزالة dispose() لأن CurrencyService و ExchangeRateService لا يحتويان على dispose()
  // void dispose() {
  //   _currencyService.dispose(); // ❌ هذه الدالة غير موجودة
  //   _exchangeRateService.dispose(); // ❌ هذه الدالة غير موجودة
  // }
}
