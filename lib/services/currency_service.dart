// lib/services/currency_service.dart
// ============================================================
// 💱 خدمة إدارة العملات وأسعار الصرف - النسخة المحسّنة
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/currency_model.dart';
import 'local_storage_service.dart';
import '../models/exchange_rate_model.dart';
import '../models/currency_conversion_result.dart';
import '../utils/exchange_rate_math.dart';
import 'notification_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CurrencyService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final NotificationService _notificationService = NotificationService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // ============================================================
  // 📋 العملات - CRUD
  // ============================================================

  /// جلب جميع العملات
  Future<List<CurrencyModel>> getAllCurrencies() async {
    try {
      final response = await _supabase
          .from('currencies')
          .select()
          .order('display_order')
          .order('code');

      return response.map((json) => CurrencyModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching currencies: $e');
      return [];
    }
  }

  /// جلب العملات النشطة فقط
  Future<List<CurrencyModel>> getActiveCurrencies() async {
    try {
      final response = await _supabase
          .from('currencies')
          .select()
          .eq('is_active', true)
          .order('display_order')
          .order('code');

      return response.map((json) => CurrencyModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching active currencies: $e');
      return [];
    }
  }

  /// جلب العملة الأساسية للشركة مع نسخة محلية مستقلة لكل شركة.
  /// لا نختار أول عملة نشطة عند غياب الإعداد؛ فهذا قد يغيّر عملة الشركة خطأً.
  Future<CurrencyModel?> getCompanyBaseCurrency(String companyId) async {
    try {
      final settings = await _supabase
          .from('company_settings')
          .select('base_currency_id, base_currency_code')
          .eq('company_id', companyId)
          .maybeSingle();

      CurrencyModel? baseCurrency;
      final currencyId = settings?['base_currency_id']?.toString();
      if (currencyId != null && currencyId.isNotEmpty) {
        baseCurrency = await getCurrencyById(currencyId);
      }

      final configuredCode =
          settings?['base_currency_code']?.toString().trim();
      if (baseCurrency == null &&
          configuredCode != null &&
          configuredCode.isNotEmpty) {
        baseCurrency = await getCurrencyByCode(configuredCode);
      }

      // Legacy companies may predate company_settings. In that case the
      // company row is the fallback; never borrow another company's cache.
      if (baseCurrency == null) {
        final company = await _supabase
            .from('companies')
            .select('currency_code')
            .eq('id', companyId)
            .maybeSingle();
        final companyCode = company?['currency_code']?.toString().trim();
        if (companyCode != null && companyCode.isNotEmpty) {
          baseCurrency = await getCurrencyByCode(companyCode);
        }
      }

      if (baseCurrency != null && baseCurrency.code.isNotEmpty) {
        await LocalStorageService.saveCompanyBaseCurrency(
          companyId: companyId,
          code: baseCurrency.code,
          symbol: baseCurrency.symbol,
          name: baseCurrency.name,
          nameAr: baseCurrency.nameAr,
        );
        return baseCurrency;
      }
    } catch (e) {
      if (kDebugMode) print('Network lookup for company base currency failed: $e');
    }

    final cached = await LocalStorageService.getCompanyBaseCurrency(companyId);
    if (cached == null) return null;
    final now = DateTime.now();
    return CurrencyModel(
      code: cached['code'].toString(),
      isoNumeric: 0,
      name: cached['name']?.toString() ?? cached['code'].toString(),
      nameAr: cached['name_ar']?.toString() ?? cached['code'].toString(),
      symbol: cached['symbol']?.toString(),
      createdAt: now,
      updatedAt: now,
    );
  }

  /// جلب عملة بالـ ID
  Future<CurrencyModel?> getCurrencyById(String id) async {
    try {
      final response = await _supabase
          .from('currencies')
          .select()
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return CurrencyModel.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  /// جلب عملة بالـ Code
  Future<CurrencyModel?> getCurrencyByCode(String code) async {
    try {
      final response = await _supabase
          .from('currencies')
          .select()
          .eq('code', code)
          .maybeSingle();

      if (response == null) return null;
      return CurrencyModel.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  /// إنشاء عملة جديدة
  Future<CurrencyModel?> createCurrency(CurrencyModel currency) async {
    try {
      final existing = await getCurrencyByCode(currency.code);
      if (existing != null) {
        throw Exception('عملة بنفس الكود ${currency.code} موجودة مسبقاً');
      }

      final response = await _supabase
          .from('currencies')
          .insert(currency.toJson())
          .select()
          .single();

      return CurrencyModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error creating currency: $e');
      return null;
    }
  }

  /// تحديث عملة
  Future<CurrencyModel?> updateCurrency(
      String id, Map<String, dynamic> data) async {
    try {
      final response = await _supabase
          .from('currencies')
          .update(data)
          .eq('id', id)
          .select()
          .single();

      return CurrencyModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error updating currency: $e');
      return null;
    }
  }

  /// حذف عملة (تعطيلها)
  Future<bool> deleteCurrency(String id) async {
    try {
      await _supabase
          .from('currencies')
          .update({'is_active': false}).eq('id', id);
      return true;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // 💱 أسعار الصرف - الدوال الأساسية
  // ============================================================

  /// ✅ جلب سعر الصرف مع دعم التاريخ (الدالة المطلوبة)
  Future<double?> getExchangeRateValue({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required String companyId,
    DateTime? date,
    String rateType = 'SPOT',
  }) {
    return _exchangeRateService.getExchangeRateValue(
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      companyId: companyId,
      rateType: rateType,
      effectiveDate: date,
    );
  }

  /// ✅ جلب أسعار الصرف لعدة عملات دفعة واحدة (لتحسين الأداء)
  Future<Map<String, double>> getBulkExchangeRates({
    required List<String> currencyCodes,
    required String toCurrencyCode,
    required String companyId,
    DateTime? date,
  }) async {
    final Map<String, double> rates = {};

    try {
      for (var code in currencyCodes) {
        if (code.trim().toUpperCase() == toCurrencyCode.trim().toUpperCase()) {
          rates[code] = 1.0;
          continue;
        }

        final rate = await getExchangeRateValue(
          fromCurrencyCode: code,
          toCurrencyCode: toCurrencyCode,
          companyId: companyId,
          date: date,
        );

        if (rate != null && rate > 0) {
          rates[code] = rate;
        }
      }
    } catch (e) {
      if (kDebugMode) print('❌ Error getting bulk exchange rates: $e');
    }

    return rates;
  }

  /// ✅ جلب متوسط سعر الصرف لفترة
  Future<double?> getAverageExchangeRate({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String rateType = 'SPOT',
  }) async {
    try {
      final fromCode = fromCurrencyCode.trim().toUpperCase();
      final toCode = toCurrencyCode.trim().toUpperCase();
      if (fromCode == toCode) return 1.0;
      if (companyId.isEmpty || !startDate.isBefore(endDate)) return null;

      final start = startDate.toUtc();
      final end = endDate.toUtc();
      final startStr = start.toIso8601String();
      final endStr = end.toIso8601String();

      // Collect every quote boundary for this tenant and rate type. This also
      // covers inverse and cross-rate paths through the configured base currency.
      final rows = await _supabase
          .from('company_exchange_rates')
          .select('effective_from,effective_to')
          .eq('company_id', companyId)
          .eq('rate_type', rateType.trim().toUpperCase())
          .lte('effective_from', endStr)
          .or('effective_to.is.null,effective_to.gt.$startStr');

      final boundaries = <int>{
        start.microsecondsSinceEpoch,
        end.microsecondsSinceEpoch,
      };
      for (final row in rows) {
        final rowStart = DateTime.tryParse(row['effective_from']?.toString() ?? '')?.toUtc();
        final rowEnd = row['effective_to'] == null
            ? null
            : DateTime.tryParse(row['effective_to'].toString())?.toUtc();
        if (rowStart != null &&
            rowStart.isAfter(start) &&
            rowStart.isBefore(end)) {
          boundaries.add(rowStart.microsecondsSinceEpoch);
        }
        if (rowEnd != null && rowEnd.isAfter(start) && rowEnd.isBefore(end)) {
          boundaries.add(rowEnd.microsecondsSinceEpoch);
        }
      }

      final ordered = boundaries.toList()..sort();
      double weightedRate = 0;
      var coveredMicros = 0;

      for (var index = 0; index < ordered.length - 1; index++) {
        final segmentStart = DateTime.fromMicrosecondsSinceEpoch(
          ordered[index],
          isUtc: true,
        );
        final segmentEnd = DateTime.fromMicrosecondsSinceEpoch(
          ordered[index + 1],
          isUtc: true,
        );
        final duration = segmentEnd.difference(segmentStart).inMicroseconds;
        if (duration <= 0) continue;

        final midpoint = DateTime.fromMicrosecondsSinceEpoch(
          ordered[index] + duration ~/ 2,
          isUtc: true,
        );
        final rate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: fromCode,
          toCurrencyCode: toCode,
          companyId: companyId,
          rateType: rateType,
          effectiveDate: midpoint,
        );
        if (rate == null || !rate.isFinite || rate <= 0) {
          // A partial-period average is not a valid accounting average.
          return null;
        }
        weightedRate += rate * duration;
        coveredMicros += duration;
      }

      final requestedMicros = end.difference(start).inMicroseconds;
      if (coveredMicros == 0 || coveredMicros != requestedMicros) return null;
      return weightedRate / coveredMicros;
    } catch (e) {
      if (kDebugMode) print('Error getting weighted average exchange rate: $e');
      return null;
    }
  }

  // ============================================================
  // 💱 أسعار الصرف - الدوال الموجودة سابقاً
  // ============================================================

  /// جلب سعر الصرف الحالي
  Future<double?> getCurrentExchangeRate({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String rateType = 'SPOT',
  }) async {
    if (companyId == null || companyId.isEmpty) return null;
    return getExchangeRateValue(
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      companyId: companyId,
      rateType: rateType,
    );
  }

  /// جلب سعر الصرف الحالي مع مراعاة عملة الصندوق ونطاق الشركة.
  Future<double?> getCurrentExchangeRateWithCashBox({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String? cashBoxId,
    String rateType = 'SPOT',
  }) async {
    if (companyId == null || companyId.isEmpty) return null;

    var effectiveFromCurrency = fromCurrencyCode;
    if (cashBoxId != null) {
      final cashBox = await _supabase
          .from('cash_boxes')
          .select('currency_code')
          .eq('id', cashBoxId)
          .eq('company_id', companyId)
          .eq('is_deleted', false)
          .maybeSingle();
      if (cashBox == null || cashBox['currency_code'] == null) return null;
      effectiveFromCurrency = cashBox['currency_code'].toString();
    }

    return getExchangeRateValue(
      fromCurrencyCode: effectiveFromCurrency,
      toCurrencyCode: toCurrencyCode,
      companyId: companyId,
      rateType: rateType,
    );
  }

  /// جلب عملة الصندوق
  Future<CurrencyModel?> getCashBoxCurrency(String cashBoxId) async {
    try {
      final cashBox = await _supabase
          .from('cash_boxes')
          .select('currency_code')
          .eq('id', cashBoxId)
          .eq('is_deleted', false)
          .maybeSingle();

      if (cashBox == null || cashBox['currency_code'] == null) return null;

      return await getCurrencyByCode(cashBox['currency_code'] as String);
    } catch (e) {
      if (kDebugMode) print('Error getting cash box currency: $e');
      return null;
    }
  }

  // ============================================================
  // 📊 العملات مع أسعار الصرف
  // ============================================================

  /// جلب جميع العملات مع أسعار الصرف للصندوق المحدد
  Future<List<Map<String, dynamic>>> getCurrenciesWithRatesForCashBox({
    required String companyId,
    required String cashBoxId,
  }) async {
    try {
      final cashBoxCurrency = await getCashBoxCurrency(cashBoxId);
      if (cashBoxCurrency == null) return [];

      final currencies = await getActiveCurrencies();
      final results = <Map<String, dynamic>>[];

      for (var currency in currencies) {
        double? rate;
        if (currency.code != cashBoxCurrency.code) {
          rate = await getCurrentExchangeRate(
            fromCurrencyCode: currency.code,
            toCurrencyCode: cashBoxCurrency.code,
            companyId: companyId,
          );
        } else {
          rate = 1.0;
        }

        results.add({
          'currency': currency,
          'exchange_rate': rate,
          'is_base': currency.code == cashBoxCurrency.code,
          'formatted_rate': rate != null ? rate.toStringAsFixed(4) : 'N/A',
        });
      }

      return results;
    } catch (e) {
      if (kDebugMode) print('Error getting currencies with rates for cash box: $e');
      return [];
    }
  }

  // ============================================================
  // 🔄 تحويل المبالغ
  // ============================================================

  /// تحويل مبلغ عبر عملة الصندوق مع الحفاظ على تاريخ ونوع سعر الصرف.
  Future<CurrencyConversionResult> convertAmountWithCashBox({
    required double amount,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required String cashBoxId,
    String? companyId,
    String rateType = 'SPOT',
    DateTime? effectiveDate,
  }) async {
    try {
      if (!amount.isFinite) {
        throw ArgumentError.value(amount, 'amount', 'Amount must be finite');
      }
      final cashBoxCurrency = await getCashBoxCurrency(cashBoxId);
      if (cashBoxCurrency == null) {
        return CurrencyConversionResult.failure(
          error: 'tr_local_0d3187'.tr(),
          fromCurrency: fromCurrencyCode,
          toCurrency: toCurrencyCode,
          originalAmount: amount,
        );
      }

      final cashCode = cashBoxCurrency.code.toUpperCase();
      final fromCode = fromCurrencyCode.trim().toUpperCase();
      final toCode = toCurrencyCode.trim().toUpperCase();
      if (fromCode == toCode) {
        return CurrencyConversionResult.success(
          amount: amount,
          fromCurrency: fromCode,
          toCurrency: toCode,
          rate: 1.0,
          originalAmount: amount,
          rateDate: effectiveDate ?? DateTime.now(),
          rateType: rateType,
        );
      }
      var effectiveAmount = amount;

      if (fromCode != cashCode) {
        final intoCash = await convertAmount(
          amount: amount,
          fromCurrencyCode: fromCode,
          toCurrencyCode: cashCode,
          companyId: companyId,
          rateType: rateType,
          effectiveDate: effectiveDate,
        );
        if (!intoCash.success) return intoCash;
        effectiveAmount = intoCash.amount;
      }

      if (toCode != cashCode) {
        return convertAmount(
          amount: effectiveAmount,
          fromCurrencyCode: cashCode,
          toCurrencyCode: toCode,
          companyId: companyId,
          rateType: rateType,
          effectiveDate: effectiveDate,
        );
      }

      return CurrencyConversionResult.success(
        amount: effectiveAmount,
        fromCurrency: cashCode,
        toCurrency: toCode,
        rate: 1.0,
        originalAmount: amount,
        rateDate: effectiveDate ?? DateTime.now(),
        rateType: rateType,
      );
    } catch (e) {
      return CurrencyConversionResult.failure(
        error: 'خطأ في التحويل مع الصندوق: ${e.toString()}',
        fromCurrency: fromCurrencyCode,
        toCurrency: toCurrencyCode,
        originalAmount: amount,
      );
    }
  }

  /// تحويل مبلغ بين عملتين
  Future<CurrencyConversionResult> convertAmount({
    required double amount,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String rateType = 'SPOT',
    DateTime? effectiveDate,
  }) {
    return _exchangeRateService.convertAmount(
      amount: amount,
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      companyId: companyId,
      rateType: rateType,
      effectiveDate: effectiveDate,
    );
  }

  /// تحويل مبلغ مع تنسيق النتيجة
  Future<String> convertAmountFormatted({
    required double amount,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String rateType = 'SPOT',
    bool showSymbol = true,
  }) async {
    final result = await convertAmount(
      amount: amount,
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      companyId: companyId,
      rateType: rateType,
    );

    if (!result.success) {
      return result.error ?? 'tr_local_6957e8'.tr();
    }

    final toCurrency = await getCurrencyByCode(toCurrencyCode);
    return toCurrency?.format(result.amount, showSymbol: showSymbol) ??
        result.amount.toStringAsFixed(2);
  }

  // ============================================================
  // 📊 التاريخ والإحصائيات
  // ============================================================

  /// جلب تاريخ أسعار الصرف
  Future<List<Map<String, dynamic>>> getExchangeRateHistory({
    String? companyId,
    String? fromCurrencyCode,
    String? toCurrencyCode,
    int limit = 30,
  }) async {
    try {
      var query = _supabase.from('exchange_rate_history').select('''
            *,
            from_currency:from_currency_id(code, name),
            to_currency:to_currency_id(code, name)
          ''');

      if (companyId != null) {
        query = query.eq('company_id', companyId);
      }

      if (fromCurrencyCode != null) {
        final fromCurrency = await getCurrencyByCode(fromCurrencyCode);
        if (fromCurrency != null && fromCurrency.id != null) {
          query = query.eq('from_currency_id', fromCurrency.id!);
        }
      }

      if (toCurrencyCode != null) {
        final toCurrency = await getCurrencyByCode(toCurrencyCode);
        if (toCurrency != null && toCurrency.id != null) {
          query = query.eq('to_currency_id', toCurrency.id!);
        }
      }

      final response =
          await query.order('recorded_at', ascending: false).limit(limit);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching rate history: $e');
      return [];
    }
  }

  /// جلب إحصائيات العملات
  Future<Map<String, dynamic>> getCurrencyStats() async {
    try {
      final currencies = await getAllCurrencies();
      return {
        'total': currencies.length,
        'active': currencies.where((c) => c.isActive).length,
        'auto_update': currencies.where((c) => c.autoUpdate).length,
      };
    } catch (e) {
      return {'total': 0, 'active': 0, 'auto_update': 0};
    }
  }

  /// جلب إحصائيات أسعار الصرف
  Future<Map<String, dynamic>> getExchangeRateStats(String companyId) async {
    try {
      final rates = await getCompanyExchangeRates(companyId);

      return {
        'total_rates': rates.length,
        'current_rates': rates.where((r) => r.isCurrent).length,
        'active_rates': rates.where((r) => r.isActive).length,
        'currency_pairs': rates
            .map((r) => '${r.fromCurrencyCode}→${r.toCurrencyCode}')
            .toSet()
            .length,
        'sources': rates.map((r) => r.source).toSet().toList(),
      };
    } catch (e) {
      return {
        'total_rates': 0,
        'current_rates': 0,
        'active_rates': 0,
        'currency_pairs': 0,
        'sources': [],
      };
    }
  }

  // ============================================================
  // 📊 جلب أسعار الصرف الحالية لشركة
  // ============================================================

  /// جلب أسعار الصرف الحالية لشركة
  Future<List<ExchangeRateModel>> getCompanyExchangeRates(
    String companyId, {
    bool onlyCurrent = true,
  }) async {
    try {
      var query = _supabase.from('company_exchange_rates').select('''
            *,
            from_currency:from_currency_id(code, name, name_ar),
            to_currency:to_currency_id(code, name, name_ar)
          ''').eq('company_id', companyId);

      if (onlyCurrent) {
        final now = DateTime.now().toUtc().toIso8601String();
        query = query
            .lte('effective_from', now)
            .or('effective_to.is.null,effective_to.gt.$now');
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((json) {
        json['from_currency_code'] = json['from_currency']?['code'];
        json['to_currency_code'] = json['to_currency']?['code'];
        json['from_currency_name'] =
            json['from_currency']?['name_ar'] ?? json['from_currency']?['name'];
        json['to_currency_name'] =
            json['to_currency']?['name_ar'] ?? json['to_currency']?['name'];
        return ExchangeRateModel.fromJson(json);
      }).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching company exchange rates: $e');
      return [];
    }
  }

  /// تحديث سعر الصرف
  Future<bool> updateExchangeRate({
    required String companyId,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required double rate,
    String rateType = 'SPOT',
    String source = 'MANUAL',
    String? notes,
    String? userId,
  }) async {
    final result = await _exchangeRateService.createExchangeRate(
      companyId: companyId,
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      rate: rate,
      rateType: rateType,
      source: source,
      notes: notes,
      userId: userId,
    );
    return result != null;
  }

  /// تحديث أسعار متعددة دفعة واحدة
  Future<Map<String, dynamic>> updateMultipleExchangeRates({
    required String companyId,
    required List<Map<String, dynamic>> rates,
    String source = 'EXCHANGE_RATE_API',
    String? userId,
  }) {
    return _exchangeRateService.updateMultipleExchangeRates(
      companyId: companyId,
      rates: rates,
      source: source,
      userId: userId,
    );
  }

  // ============================================================
  // 📡 جلب الأسعار من Edge Function
  // ============================================================

  Future<Map<String, dynamic>> fetchLiveExchangeRates({
    String? companyId,
  }) async {
    if (companyId == null || companyId.isEmpty) {
      return {'success': false, 'message': 'Company context is required'};
    }

    try {
      final base = await getCompanyBaseCurrency(companyId);
      if (base == null || base.code.isEmpty) {
        return {'success': false, 'message': 'Company base currency is not configured'};
      }

      final response = await _supabase.functions.invoke(
        'fetch-exchange-rates',
        body: {
          'company_id': companyId,
          'base_currency': base.code,
        },
      );

      final data = Map<String, dynamic>.from(response.data as Map);
      final success = response.status == 200 && data['success'] == true;

      if (success) {
        await _exchangeRateService.invalidateCompanyRateCache(companyId);
        // Notification is best-effort after the Edge Function has committed rates.
        try {
          await _notificationService.notifyAllCompanyUsers(
            companyId: companyId,
            type: 'exchange_rates_updated',
            title: 'lbl_تحديث_أسعار_الصرف'.tr(),
            message: 'تم تحديث ${data['updated']} عملة بنجاح',
            data: data,
          );
        } catch (notificationError) {
          debugPrint('Rates updated; notification failed: $notificationError');
        }
      }

      return {
        'success': success,
        'updated': data['updated'] ?? 0,
        'source': data['source'] ?? '',
        'currencies': data['currencies'] ?? [],
        'skipped': data['skipped'] ?? [],
        'failed': data['failed'] ?? [],
        'code': data['code'],
        'message': data['error'] ?? data['message'] ??
            (success ? 'تم تحديث الأسعار' : 'فشل تحديث أسعار الصرف'),
      };
    } catch (e) {
      debugPrint('❌ خطأ في استدعاء Edge Function: $e');
      return {
        'success': false,
        'message': 'فشل تحديث أسعار الصرف: ${e.toString()}',
      };
    }
  }

  // ============================================================
  // 📊 التنسيق
  // ============================================================

  /// تنسيق مبلغ حسب العملة
  String formatAmount(
    double amount,
    String currencyCode, {
    bool showSymbol = true,
  }) {
    try {
      final currency = CurrencyModel.supportedCurrencies.firstWhere(
        (c) => c.code == currencyCode,
        orElse: () => CurrencyModel.supportedCurrencies.first,
      );
      return currency.format(amount, showSymbol: showSymbol);
    } catch (e) {
      return amount.toStringAsFixed(2);
    }
  }

  /// الحصول على رمز العملة
  String getCurrencySymbol(String currencyCode) {
    try {
      final currency = CurrencyModel.supportedCurrencies.firstWhere(
        (c) => c.code == currencyCode,
        orElse: () => CurrencyModel.supportedCurrencies.first,
      );
      return currency.symbol ?? currencyCode;
    } catch (e) {
      return currencyCode;
    }
  }

  // ============================================================
  // ✅ مساعدات
  // ============================================================

  /// التحقق من وجود سعر صرف
  Future<bool> hasExchangeRate({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
  }) async {
    final rate = await getCurrentExchangeRate(
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      companyId: companyId,
    );
    return rate != null && rate > 0;
  }

  /// جلب جميع العملات النشطة كخريطة
  Future<Map<String, CurrencyModel>> getActiveCurrenciesMap() async {
    final currencies = await getActiveCurrencies();
    return {for (var c in currencies) c.code: c};
  }
}