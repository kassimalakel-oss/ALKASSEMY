import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'currency_service.dart';

/// One company-scoped FX resolver for the application.
/// Returned rates are target-currency units per one source-currency unit.
class CompanyExchangeRateService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final CurrencyService _currencyService = CurrencyService();

  Future<double> getRate(
    String currencyCode, {
    String? companyId,
    DateTime? effectiveDate,
    String rateType = 'SPOT',
  }) async {
    final code = currencyCode.trim().toUpperCase();
    if (code.isEmpty) throw ArgumentError.value(currencyCode, 'currencyCode');

    final user = _supabase.auth.currentUser;
    if (user == null) throw StateError('لا توجد جلسة مستخدم نشطة.');

    var tenantId = companyId;
    if (tenantId == null || tenantId.isEmpty) {
      final profile = await _supabase.from('user_profiles')
          .select('company_id').eq('id', user.id).maybeSingle();
      tenantId = profile?['company_id']?.toString();
    }
    if (tenantId == null || tenantId.isEmpty) {
      throw StateError('تعذر تحديد الشركة الحالية لحساب سعر الصرف.');
    }

    final baseCurrency = await _currencyService.getCompanyBaseCurrency(tenantId);
    final baseCode = baseCurrency?.code.trim().toUpperCase();
    if (baseCode == null || baseCode.isEmpty) {
      throw StateError('لم يتم إعداد العملة الأساسية للشركة.');
    }
    if (code == baseCode) return 1.0;

    final rate = await _currencyService.getExchangeRateValue(
      fromCurrencyCode: code,
      toCurrencyCode: baseCode,
      companyId: tenantId,
      date: effectiveDate,
      rateType: rateType,
    );
    if (rate == null || !rate.isFinite || rate <= 0) {
      final when = effectiveDate == null ? 'التاريخ الحالي' : effectiveDate.toIso8601String();
      throw StateError('لا يوجد سعر صرف صالح للشركة للعملة $code مقابل $baseCode في $when.');
    }
    return rate;
  }
}
