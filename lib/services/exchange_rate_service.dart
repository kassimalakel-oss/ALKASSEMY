// lib/services/exchange_rate_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/exchange_rate_model.dart';
import '../models/currency_model.dart';
import '../utils/exchange_rate_math.dart';
import '../models/currency_conversion_result.dart';
import 'notification_service.dart';

import 'package:easy_localization/easy_localization.dart';
class ExchangeRateService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final NotificationService _notificationService = NotificationService();

  /// Clear the tenant's cached quotes after any committed rate change.
  Future<void> invalidateCompanyRateCache(String companyId) async {
    try {
      await OfflineCacheRepository().clearScope(
        companyId: companyId,
        entityType: 'exchange_rates',
      );
    } catch (error) {
      if (kDebugMode) print('Could not invalidate local FX cache: $error');
    }
  }

  Future<CurrencyModel?> _getCurrencyByCode(String code) async {
    try {
      final row = await _supabase
          .from('currencies')
          .select()
          .eq('code', code.trim().toUpperCase())
          .maybeSingle();
      return row == null ? null : CurrencyModel.fromJson(row);
    } catch (error) {
      if (kDebugMode) print('Currency lookup failed for $code: $error');
      return null;
    }
  }


  // ============================================================
  // 📋 جلب أسعار الصرف
  // ============================================================

  /// جلب جميع أسعار الصرف لشركة
  Future<List<ExchangeRateModel>> getCompanyExchangeRates(
    String companyId, {
    bool onlyCurrent = true,
    String? rateType,
    String? fromCurrencyCode,
    String? toCurrencyCode,
  }) async {
    try {
      var query = _supabase.from('company_exchange_rates').select('''
            *,
            from_currency:from_currency_id(
              id, code, name, name_ar, symbol, decimal_places
            ),
            to_currency:to_currency_id(
              id, code, name, name_ar, symbol, decimal_places
            )
          ''');

      // ✅ إضافة الـ eq بشكل صحيح على query
      query = query.eq('company_id', companyId);

      if (onlyCurrent) {
        final now = DateTime.now().toUtc().toIso8601String();
        query = query
            .lte('effective_from', now)
            .or('effective_to.is.null,effective_to.gt.$now');
      }

      if (rateType != null) {
        query = query.eq('rate_type', rateType.trim().toUpperCase());
      }

      if (fromCurrencyCode != null) {
        final fromCurrency =
            await _getCurrencyByCode(fromCurrencyCode);
        if (fromCurrency != null && fromCurrency.id != null) {
          query = query.eq('from_currency_id', fromCurrency.id!);
        }
      }

      if (toCurrencyCode != null) {
        final toCurrency =
            await _getCurrencyByCode(toCurrencyCode);
        if (toCurrency != null && toCurrency.id != null) {
          query = query.eq('to_currency_id', toCurrency.id!);
        }
      }

      final response = await query.order('created_at', ascending: false);

      final models = response.map((json) {
        // إضافة بيانات العملات إلى النموذج
        json['from_currency_code'] = json['from_currency']?['code'];
        json['to_currency_code'] = json['to_currency']?['code'];
        json['from_currency_name'] =
            json['from_currency']?['name_ar'] ?? json['from_currency']?['name'];
        json['to_currency_name'] =
            json['to_currency']?['name_ar'] ?? json['to_currency']?['name'];
        return ExchangeRateModel.fromJson(json);
      }).toList();

      // Keep current SPOT quotes in the same bounded offline cache consumed by
      // getExchangeRateValue; also cache the mathematically exact inverse.
      final cache = OfflineCacheRepository();
      final fetchedAt = DateTime.now().toUtc();
      final explicitPairs = models
          .where((model) => model.isCurrent &&
              model.rateType.trim().toUpperCase() == 'SPOT')
          .map((model) =>
              '${model.fromCurrencyCode?.trim().toUpperCase()}_${model.toCurrencyCode?.trim().toUpperCase()}')
          .toSet();
      final cachedPairs = <String>{};
      for (final model in models) {
        final from = model.fromCurrencyCode?.trim().toUpperCase();
        final to = model.toCurrencyCode?.trim().toUpperCase();
        if (!onlyCurrent || !model.isCurrent ||
            model.rateType.trim().toUpperCase() != 'SPOT' ||
            from == null || from.isEmpty || to == null || to.isEmpty ||
            !model.rate.isFinite || model.rate <= 0) {
          continue;
        }
        final pair = '${from}_${to}';
        // The query is newest-first. Keep the newest quote for each pair.
        if (!cachedPairs.add(pair)) continue;
        await cache.put(OfflineCacheRecord(
          companyId: companyId,
          entityType: 'exchange_rates',
          entityId: '${pair}_SPOT',
          payload: {
            'from_currency_code': from,
            'to_currency_code': to,
            'rate_type': 'SPOT',
            'rate': model.rate,
          },
          fetchedAt: fetchedAt,
        ));
        final inversePair = '${to}_${from}';
        if (!explicitPairs.contains(inversePair) &&
            cachedPairs.add(inversePair)) {
          await cache.put(OfflineCacheRecord(
            companyId: companyId,
            entityType: 'exchange_rates',
            entityId: '${inversePair}_SPOT',
            payload: {
              'from_currency_code': to,
              'to_currency_code': from,
              'rate_type': 'SPOT',
              'rate': 1 / model.rate,
            },
            fetchedAt: fetchedAt,
          ));
        }
      }
      return models;
    } catch (e) {
      if (kDebugMode) print('Error fetching company exchange rates: $e');
      return [];
    }
  }

  /// جلب سعر صرف محدد
  Future<ExchangeRateModel?> getExchangeRate({
    required String companyId,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String rateType = 'SPOT',
    DateTime? effectiveDate,
    bool allowStaleCache = false,
  }) async {
    final fromCode = fromCurrencyCode.trim().toUpperCase();
    final toCode = toCurrencyCode.trim().toUpperCase();
    if (companyId.trim().isEmpty || fromCode.isEmpty || toCode.isEmpty) {
      return null;
    }

    try {
      final rate = await getExchangeRateValue(
        fromCurrencyCode: fromCode,
        toCurrencyCode: toCode,
        companyId: companyId,
        rateType: rateType,
        effectiveDate: effectiveDate,
        allowStaleCache: allowStaleCache,
      );
      if (rate == null || !rate.isFinite || rate <= 0) return null;

      final fromCurrency = await _getCurrencyByCode(fromCode);
      final toCurrency = await _getCurrencyByCode(toCode);
      if (fromCurrency == null || toCurrency == null) return null;

      // Keep the object API consistent with the canonical database resolver:
      // direct, inverse and base-currency cross rates all use the same path.
      final resolvedAt = effectiveDate?.toUtc() ?? DateTime.now().toUtc();
      return ExchangeRateModel(
        companyId: companyId,
        fromCurrencyId: fromCurrency.id ?? '',
        toCurrencyId: toCurrency.id ?? '',
        rate: rate,
        rateType: rateType.trim().toUpperCase(),
        source: 'SYSTEM_RESOLVED',
        effectiveFrom: resolvedAt,
        isCurrent: effectiveDate == null,
        createdAt: resolvedAt,
        updatedAt: resolvedAt,
        fromCurrencyCode: fromCode,
        toCurrencyCode: toCode,
        fromCurrencyName: fromCurrency.nameAr.isNotEmpty ? fromCurrency.nameAr : fromCurrency.name,
        toCurrencyName: toCurrency.nameAr.isNotEmpty ? toCurrency.nameAr : toCurrency.name,
      );
    } catch (error) {
      if (kDebugMode) print('Error resolving exchange-rate model: $error');
      return null;
    }
  }

  /// جلب سعر الصرف كقيمة رقمية
  Future<double?> getExchangeRateValue({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String rateType = 'SPOT',
    DateTime? effectiveDate,
    bool allowStaleCache = false,
  }) async {
    final fromCode = fromCurrencyCode.trim().toUpperCase();
    final toCode = toCurrencyCode.trim().toUpperCase();
    final normalizedRateType = rateType.trim().toUpperCase();
    if (fromCode.isEmpty || toCode.isEmpty) return null;
    if (fromCode == toCode) return 1.0;
    final tenantId = companyId;
    if (tenantId == null || tenantId.isEmpty) return null;

    final cache = OfflineCacheRepository();
    final cacheId = '${fromCode}_${toCode}_$normalizedRateType';

    Future<double?> readCachedRate() async {
      // Historical transactions must never use a current/offline cache entry.
      if (effectiveDate != null) return null;
      try {
        final rows = await cache.getAll(
          companyId: tenantId,
          entityType: 'exchange_rates',
        );
        for (final row in rows) {
          if (row.entityId != cacheId) continue;
          final value = row.payload['rate'];
          final parsed = value is num ? value.toDouble() : double.tryParse('$value');
          final age = DateTime.now().toUtc().difference(row.fetchedAt.toUtc());
          if (parsed != null && parsed.isFinite && parsed > 0 &&
              !age.isNegative &&
              age <= (allowStaleCache ? const Duration(days: 30) : const Duration(minutes: 15))) {
            return parsed;
          }
        }
      } catch (cacheError) {
        if (kDebugMode) print('Unable to read offline FX cache: $cacheError');
      }
      return null;
    }

    Future<void> cacheRate(double value) async {
      if (effectiveDate != null) return;
      try {
        await cache.put(OfflineCacheRecord(
          companyId: tenantId,
          entityType: 'exchange_rates',
          entityId: cacheId,
          payload: {
            'from_currency_code': fromCode,
            'to_currency_code': toCode,
            'rate_type': normalizedRateType,
            'rate': value,
          },
          fetchedAt: DateTime.now().toUtc(),
        ));
      } catch (cacheError) {
        if (kDebugMode) print('Unable to update offline FX cache: $cacheError');
      }
    }

    try {
      // The database is the single source of truth for direct, inverse and
      // cross-currency quotes, including the effective-date interval.
      final raw = await _supabase.rpc(
        'get_company_exchange_rate',
        params: {
          'p_company_id': tenantId,
          'p_from_currency_code': fromCode,
          'p_to_currency_code': toCode,
          'p_effective_at': (effectiveDate ?? DateTime.now()).toUtc().toIso8601String(),
          'p_rate_type': normalizedRateType,
        },
      );
      if (raw == null) return null;
      final rate = raw is num ? raw.toDouble() : double.tryParse('$raw');
      if (rate == null || !rate.isFinite || rate <= 0) return null;
      await cacheRate(rate);
      return rate;
    } catch (error) {
      if (kDebugMode) print('Error resolving company exchange rate: $error');
      // SQL/RLS/validation errors are authoritative and must not be masked by
      // an offline quote. Cache fallback is only for transport/runtime failure.
      if (error is PostgrestException) return null;
      return await readCachedRate();
    }
  }

  // ============================================================
  // 💱 إنشاء وتحديث أسعار الصرف
  // ============================================================

  /// إنشاء سعر صرف جديد (يدخل في التاريخ تلقائياً)
  Future<ExchangeRateModel?> createExchangeRate({
    required String companyId,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required double rate,
    String rateType = 'SPOT',
    String source = 'MANUAL',
    DateTime? effectiveFrom,
    DateTime? effectiveTo,
    String? notes,
    String? userId,
  }) async {
    try {
      // إذا كانت العملة نفسها
      if (fromCurrencyCode == toCurrencyCode) {
        throw Exception('tr_local_bba001'.tr());
      }

      // Normalize the quote category at the application boundary so
      // reads, direct writes and atomic batch writes share one contract.
      final normalizedRateType = rateType.trim().toUpperCase();
      const supportedRateTypes = {
        'SPOT', 'BUY', 'SELL', 'AVERAGE', 'MANUAL', 'CLOSING',
      };
      if (!supportedRateTypes.contains(normalizedRateType)) {
        throw ArgumentError.value(rateType, 'rateType', 'Unsupported exchange-rate type');
      }

      // التحقق من أن السعر موجب
      if (!rate.isFinite || rate <= 0) {
        throw Exception('tr_local_f1d6d7'.tr());
      }

      final fromCurrency =
          await _getCurrencyByCode(fromCurrencyCode);
      final toCurrency =
          await _getCurrencyByCode(toCurrencyCode);
      if (fromCurrency == null || toCurrency == null) {
        throw Exception('tr_local_208ed9'.tr());
      }

      // Price row and immutable audit history are written in one database transaction.
      final raw = await _supabase.rpc('upsert_company_exchange_rate', params: {
        'p_company_id': companyId,
        'p_from_currency_id': fromCurrency.id,
        'p_to_currency_id': toCurrency.id,
        'p_exchange_rate': rate,
        'p_rate_type': normalizedRateType,
        'p_source': source,
        'p_effective_from': (effectiveFrom ?? DateTime.now()).toUtc().toIso8601String(),
        'p_notes': notes,
        'p_changed_by': userId,
      });
      final response = Map<String, dynamic>.from(raw as Map);
      await invalidateCompanyRateCache(companyId);

      // Notification is best-effort; a notification failure must not report
      // a successfully committed rate transaction as failed.
      try {
        await _notificationService.notifyAllCompanyUsers(
        companyId: companyId,
        type: 'exchange_rate_updated',
        title: 'lbl_تحديث_سعر_الصرف'.tr(),
        message: 'تم تحديث سعر $fromCurrencyCode → $toCurrencyCode: $rate',
        data: {
          'from': fromCurrencyCode,
          'to': toCurrencyCode,
          'rate': rate,
          'type': normalizedRateType,
        },
        );
      } catch (notificationError) {
        if (kDebugMode) print('Exchange rate saved; notification failed: $notificationError');
      }

      response['from_currency_code'] ??= fromCurrencyCode;
      response['to_currency_code'] ??= toCurrencyCode;

      return ExchangeRateModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error creating exchange rate: $e');
      return null;
    }
  }

  /// تحديث سعر صرف (إضافة سعر جديد وتاريخ)
  Future<ExchangeRateModel?> updateExchangeRate({
    required String companyId,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required double newRate,
    String rateType = 'SPOT',
    String source = 'MANUAL',
    String? notes,
    String? userId,
  }) async {
    try {
      return await createExchangeRate(
        companyId: companyId,
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: toCurrencyCode,
        rate: newRate,
        rateType: rateType,
        source: source,
        notes: notes ?? 'tr_local_317342'.tr(),
        userId: userId,
      );
    } catch (e) {
      if (kDebugMode) print('Error updating exchange rate: $e');
      return null;
    }
  }

  /// تحديث أسعار متعددة دفعة واحدة
  /// Apply a set of rates in one database transaction. If any quote is invalid,
  /// the entire batch is rejected and no pair is advanced.
  Future<Map<String, dynamic>> updateMultipleExchangeRates({
    required String companyId,
    required List<Map<String, dynamic>> rates,
    String source = 'EXCHANGE_RATE_API',
    String? userId,
  }) async {
    if (companyId.isEmpty || rates.isEmpty) {
      return {
        'success': false,
        'updated': 0,
        'failed': rates.length,
        'errors': ['Company and at least one exchange rate are required'],
      };
    }

    try {
      final effectiveFrom = DateTime.now().toUtc().toIso8601String();
      final payload = <Map<String, dynamic>>[];
      final seenPairs = <String>{};

      for (final item in rates) {
        final fromCode = item['from']?.toString().trim().toUpperCase() ?? '';
        final toCode = item['to']?.toString().trim().toUpperCase() ?? '';
        final rawRate = item['rate'];
        final rate = rawRate is num ? rawRate.toDouble() : double.tryParse('$rawRate');
        final rateType = (item['rate_type']?.toString() ?? 'SPOT').trim().toUpperCase();
        if (fromCode.isEmpty || toCode.isEmpty || fromCode == toCode ||
            rate == null || !rate.isFinite || rate <= 0) {
          throw ArgumentError('Invalid exchange-rate quote: $fromCode/$toCode');
        }
        final fromCurrency = await _getCurrencyByCode(fromCode);
        final toCurrency = await _getCurrencyByCode(toCode);
        if (fromCurrency?.id == null || toCurrency?.id == null) {
          throw StateError('Unknown or inactive currency pair: $fromCode/$toCode');
        }
        final pairKey = '${fromCurrency!.id}:${toCurrency!.id}:$rateType';
        if (!seenPairs.add(pairKey)) {
          throw ArgumentError('Duplicate exchange-rate pair in batch: $fromCode/$toCode');
        }
        payload.add({
          'from_currency_id': fromCurrency.id,
          'to_currency_id': toCurrency.id,
          'exchange_rate': rate,
          'rate_type': rateType,
          'source': item['source']?.toString() ?? source,
          'effective_from': effectiveFrom,
          'notes': item['notes']?.toString(),
        });
      }

      final raw = await _supabase.rpc(
        'upsert_company_exchange_rates_batch',
        params: {
          'p_company_id': companyId,
          'p_rates': payload,
          'p_changed_by': userId,
        },
      );
      final response = Map<String, dynamic>.from(raw as Map);
      final updated = (response['updated'] as num?)?.toInt() ?? 0;
      await invalidateCompanyRateCache(companyId);
      if (response['success'] != true || updated != payload.length) {
        throw StateError('Database did not confirm the complete exchange-rate batch');
      }

      try {
        await _notificationService.notifyAllCompanyUsers(
          companyId: companyId,
          type: 'exchange_rates_updated',
          title: 'lbl_تحديث_أسعار_الصرف'.tr(),
          message: 'تم تحديث $updated سعر صرف ضمن عملية ذرية واحدة',
          data: {'updated': updated, 'source': source},
        );
      } catch (notificationError) {
        if (kDebugMode) print('FX batch committed; notification failed: $notificationError');
      }

      return {
        'success': true,
        'updated': updated,
        'failed': 0,
        'errors': <String>[],
        'message': 'تم تحديث $updated سعر صرف بنجاح',
      };
    } catch (e) {
      if (kDebugMode) print('Atomic exchange-rate batch failed: $e');
      return {
        'success': false,
        'updated': 0,
        'failed': rates.length,
        'errors': [e.toString()],
        'message': 'لم يتم تطبيق دفعة أسعار الصرف؛ تم التراجع عن العملية كاملة',
      };
    }
  }

  // ============================================================
  // 🔄 التحويل بين العملات
  // ============================================================

  /// تحويل مبلغ بين عملتين
  Future<CurrencyConversionResult> convertAmount({
    required double amount,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String rateType = 'SPOT',
    DateTime? effectiveDate,
  }) async {
    try {
      if (!amount.isFinite) throw ArgumentError.value(amount, 'amount');
      final fromCode = fromCurrencyCode.trim().toUpperCase();
      final toCode = toCurrencyCode.trim().toUpperCase();
      if (fromCode == toCode) {
        final sameCurrency = await _getCurrencyByCode(toCode);
        return CurrencyConversionResult.success(
          amount: sameCurrency?.round(amount) ?? amount,
          fromCurrency: fromCode,
          toCurrency: toCode,
          rate: 1.0,
          originalAmount: amount,
          rateDate: effectiveDate ?? DateTime.now(),
          rateType: rateType,
        );
      }
      if (companyId == null || companyId.isEmpty) {
        return CurrencyConversionResult.failure(
          error: 'Company context is required for currency conversion',
          fromCurrency: fromCode,
          toCurrency: toCode,
          originalAmount: amount,
        );
      }

      final rate = await getExchangeRateValue(
        fromCurrencyCode: fromCode,
        toCurrencyCode: toCode,
        companyId: companyId,
        rateType: rateType,
        effectiveDate: effectiveDate,
      );
      if (rate == null || !rate.isFinite || rate <= 0) {
        return CurrencyConversionResult.failure(
          error: 'لا يوجد سعر صرف صالح للعملة $fromCode → $toCode',
          fromCurrency: fromCode,
          toCurrency: toCode,
          originalAmount: amount,
        );
      }

      final targetCurrency = await _getCurrencyByCode(toCode);
      final converted = ExchangeRateMath.toTransaction(amount, rate);
      return CurrencyConversionResult.success(
        amount: targetCurrency?.round(converted) ?? converted,
        fromCurrency: fromCode,
        toCurrency: toCode,
        rate: rate,
        originalAmount: amount,
        rateDate: effectiveDate ?? DateTime.now(),
        rateType: rateType,
      );
    } catch (e) {
      return CurrencyConversionResult.failure(
        error: 'خطأ في التحويل: ${e.toString()}',
        fromCurrency: fromCurrencyCode,
        toCurrency: toCurrencyCode,
        originalAmount: amount,
      );
    }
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

    final toCurrency = await _getCurrencyByCode(toCurrencyCode);
    return toCurrency?.format(result.amount, showSymbol: showSymbol) ??
        result.amount.toStringAsFixed(2);
  }

  /// تحويل مبلغ في نفس العملة (إرجاع المبلغ نفسه)
  /// Rate = target-currency units per one source-currency unit.
  double convertAmountSync({
    required double amount,
    required double rate,
  }) {
    return ExchangeRateMath.toTransaction(amount, rate);
  }

  // ============================================================
  // 📊 التاريخ والإحصائيات
  // ============================================================

  /// جلب تاريخ أسعار الصرف
  Future<List<Map<String, dynamic>>> getExchangeRateHistory({
    String? companyId,
    String? fromCurrencyCode,
    String? toCurrencyCode,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      // ✅ إعادة ترتيب الكود: select() ثم eq() ثم order()
      var query = _supabase.from('exchange_rate_history').select('''
            *,
            from_currency:from_currency_id(
              id, code, name, name_ar
            ),
            to_currency:to_currency_id(
              id, code, name, name_ar
            )
          ''');

      if (companyId != null) {
        query = query.eq('company_id', companyId);
      }

      if (fromCurrencyCode != null) {
        final fromCurrency =
            await _getCurrencyByCode(fromCurrencyCode);
        if (fromCurrency != null && fromCurrency.id != null) {
          query = query.eq('from_currency_id', fromCurrency.id!);
        }
      }

      if (toCurrencyCode != null) {
        final toCurrency =
            await _getCurrencyByCode(toCurrencyCode);
        if (toCurrency != null && toCurrency.id != null) {
          query = query.eq('to_currency_id', toCurrency.id!);
        }
      }

      final response = await query
          .order('recorded_at', ascending: false)
          .range(offset, offset + limit - 1);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching rate history: $e');
      return [];
    }
  }

  /// جلب آخر تحديث لسعر الصرف
  Future<Map<String, dynamic>?> getLastRateUpdate({
    required String companyId,
    String? fromCurrencyCode,
    String? toCurrencyCode,
  }) async {
    try {
      var query = _supabase
          .from('exchange_rate_history')
          .select('*')
          .eq('company_id', companyId);

      if (fromCurrencyCode != null) {
        final fromCurrency =
            await _getCurrencyByCode(fromCurrencyCode);
        if (fromCurrency != null && fromCurrency.id != null) {
          query = query.eq('from_currency_id', fromCurrency.id!);
        }
      }

      if (toCurrencyCode != null) {
        final toCurrency =
            await _getCurrencyByCode(toCurrencyCode);
        if (toCurrency != null && toCurrency.id != null) {
          query = query.eq('to_currency_id', toCurrency.id!);
        }
      }

      final response = await query
          .order('recorded_at', ascending: false)
          .limit(1)
          .maybeSingle();

      return response;
    } catch (e) {
      if (kDebugMode) print('Error getting last rate update: $e');
      return null;
    }
  }

  /// جلب إحصائيات أسعار الصرف
  Future<Map<String, dynamic>> getStats(String companyId) async {
    try {
      final rates = await getCompanyExchangeRates(companyId);
      final currentRates = rates.where((r) => r.isCurrent).toList();

      // حساب متوسط الأسعار
      double avgRate = 0;
      if (currentRates.isNotEmpty) {
        avgRate = currentRates.fold(0.0, (sum, r) => sum + r.rate) /
            currentRates.length;
      }

      return {
        'total_rates': rates.length,
        'current_rates': currentRates.length,
        'active_rates': rates.where((r) => r.isActive).length,
        'avg_rate': avgRate,
        'min_rate': currentRates.isEmpty
            ? 0
            : currentRates.map((r) => r.rate).reduce((a, b) => a < b ? a : b),
        'max_rate': currentRates.isEmpty
            ? 0
            : currentRates.map((r) => r.rate).reduce((a, b) => a > b ? a : b),
        'currency_pairs': rates
            .map((r) => '${r.fromCurrencyCode}→${r.toCurrencyCode}')
            .toSet()
            .length,
        'sources': rates.map((r) => r.source).toSet().toList(),
        'rate_types': rates.map((r) => r.rateType).toSet().toList(),
        'last_update': rates.isEmpty
            ? null
            : rates
                .map((r) => r.updatedAt)
                .reduce((a, b) => a.isAfter(b) ? a : b),
      };
    } catch (e) {
      if (kDebugMode) print('Error getting stats: $e');
      return {
        'total_rates': 0,
        'current_rates': 0,
        'active_rates': 0,
        'avg_rate': 0,
        'min_rate': 0,
        'max_rate': 0,
        'currency_pairs': 0,
        'sources': [],
        'rate_types': [],
        'last_update': null,
      };
    }
  }

  // ============================================================
  // 📊 تقارير
  // ============================================================

  /// تقرير تغيرات الأسعار
  Future<List<Map<String, dynamic>>> getRateChangeReport({
    required String companyId,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      final fromCurrency =
          await _getCurrencyByCode(fromCurrencyCode);
      final toCurrency =
          await _getCurrencyByCode(toCurrencyCode);
      if (fromCurrency == null || toCurrency == null) return [];

      // ✅ إعادة ترتيب الكود
      var query = _supabase.from('exchange_rate_history').select('''
            id,
            rate,
            old_rate,
            change_type,
            change_reason,
            recorded_at,
            changed_by,
            source,
            effective_from
          ''');

      query = query
          .eq('company_id', companyId)
          .eq('from_currency_id', fromCurrency.id!)
          .eq('to_currency_id', toCurrency.id!);

      if (fromDate != null) {
        query = query.gte('recorded_at', fromDate.toIso8601String());
      }

      if (toDate != null) {
        query = query.lte('recorded_at', toDate.toIso8601String());
      }

      final response = await query.order('recorded_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) print('Error getting rate change report: $e');
      return [];
    }
  }

  /// تقرير ملخص الأسعار
  Future<Map<String, dynamic>> getRateSummary({
    required String companyId,
    String? rateType,
  }) async {
    try {
      var query = _supabase.from('company_exchange_rates').select('''
            from_currency:from_currency_id(code, name, name_ar),
            to_currency:to_currency_id(code, name, name_ar),
            exchange_rate,
            rate_type,
            is_current,
            effective_from
          ''');

      query = query.eq('company_id', companyId);

      if (rateType != null) {
        query = query.eq('rate_type', rateType);
      }

      final response = await query;
      return {
        'total': response.length,
        'current': response.where((r) {
          final start = DateTime.tryParse(r['effective_from']?.toString() ?? '');
          final end = r['effective_to'] == null
              ? null
              : DateTime.tryParse(r['effective_to'].toString());
          final now = DateTime.now().toUtc();
          return start != null && !start.toUtc().isAfter(now) &&
              (end == null || end.toUtc().isAfter(now));
        }).length,
        'rates': response,
      };
    } catch (e) {
      if (kDebugMode) print('Error getting rate summary: $e');
      return {'total': 0, 'current': 0, 'rates': []};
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
    final rate = await getExchangeRateValue(
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      companyId: companyId,
    );
    return rate != null && rate > 0;
  }

  /// جلب جميع أزواج العملات المتاحة
  Future<List<Map<String, String>>> getAvailablePairs({
    required String companyId,
  }) async {
    try {
      final rates = await getCompanyExchangeRates(companyId);
      final pairs = <Map<String, String>>[];

      for (var rate in rates) {
        if (rate.fromCurrencyCode != null && rate.toCurrencyCode != null) {
          pairs.add({
            'from': rate.fromCurrencyCode!,
            'to': rate.toCurrencyCode!,
          });
        }
      }

      return pairs;
    } catch (e) {
      if (kDebugMode) print('Error getting available pairs: $e');
      return [];
    }
  }

  /// حذف جميع الأسعار غير الحالية (التنظيف)
  Future<int> cleanOldRates(String companyId) async {
    try {
      final response = await _supabase
          .from('company_exchange_rates')
          .delete()
          .eq('company_id', companyId)
          .eq('is_current', false)
          .lt(
              'effective_to',
              DateTime.now()
                  .subtract(const Duration(days: 30))
                  .toIso8601String());

      return response.length;
    } catch (e) {
      if (kDebugMode) print('Error cleaning old rates: $e');
      return 0;
    }
  }
}
