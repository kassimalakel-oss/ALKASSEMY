// lib/services/local_storage_service.dart
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

import 'package:easy_localization/easy_localization.dart';
class LocalStorageService {
  static const String _languageKey = 'selected_language';
  static const String _currencyKey = 'selected_currency';
  static const String _currencySymbolKey = 'selected_currency_symbol';
  static const String _exchangeRateKey = 'exchange_rate';
  static const String _themeModeKey = 'theme_mode';
  static const String _companyIdKey = 'last_company_id';

  // 🆕 مفاتيح العملة الأساسية (للتخزين المنفصل)
  static const String _baseCurrencyCodeKey = 'base_currency_code';
  static const String _baseCurrencySymbolKey = 'base_currency_symbol';
  static const String _baseCurrencyRateKey = 'base_currency_rate';

  // 🆕 مفاتيح الكاش
  static const String _cachePrefix = 'cache_';
  static const String _cacheTimestampPrefix = 'cache_ts_';

  // 🆕 مدة صلاحية الكاش (بالدقائق)
  static const Map<String, int> _cacheDuration = {
    'suppliers': 30,
    'customers': 30,
    'products': 15,
    'warehouses': 60,
    'branches': 60,
    'accounts': 30,
    'employees': 60,
    'invoices': 5,
    'purchases': 5,
    'payments': 5,
    'vouchers': 5,
    'tax_settings': 120,
    'currencies': 120,
  };

  // ============================================================
  // 🌐 اللغة
  // ============================================================
  static Future<void> saveLanguage(String languageCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, languageCode);
  }

  static Future<String> getLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_languageKey) ?? 'ar';
  }

  // ============================================================
  // 💱 العملة (الحالية)
  // ============================================================
  static Future<void> saveCurrency({
    required String code,
    required String symbol,
    required double exchangeRate,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currencyKey, code);
    await prefs.setString(_currencySymbolKey, symbol);
    await prefs.setDouble(_exchangeRateKey, exchangeRate);
  }

  static Future<Map<String, dynamic>> getCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'code': prefs.getString(_currencyKey) ?? 'YER',
      'symbol': prefs.getString(_currencySymbolKey) ?? '_pdf_fragment_0130'.tr(),
      'exchangeRate': prefs.getDouble(_exchangeRateKey) ?? 530.0,
    };
  }

  // ============================================================
  // 💱 العملة الأساسية (للتخزين المنفصل)
  // ============================================================

  /// ✅ حفظ العملة الأساسية بشكل منفصل
  static Future<void> saveBaseCurrency({
    required String code,
    required String symbol,
    required double exchangeRate,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseCurrencyCodeKey, code);
    await prefs.setString(_baseCurrencySymbolKey, symbol);
    await prefs.setDouble(_baseCurrencyRateKey, exchangeRate);
    if (kDebugMode) {
      debugPrint(
          '💾 Base currency saved: $code ($symbol) - Rate: $exchangeRate');
    }
  }

  /// ✅ جلب العملة الأساسية المحفوظة
  static Future<Map<String, dynamic>> getBaseCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'code': prefs.getString(_baseCurrencyCodeKey) ?? 'YER',
      'symbol': prefs.getString(_baseCurrencySymbolKey) ?? '﷼',
      'exchangeRate': prefs.getDouble(_baseCurrencyRateKey) ?? 1.0,
    };
  }

  /// ✅ حفظ كود العملة الأساسية فقط
  static Future<void> saveBaseCurrencyCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseCurrencyCodeKey, code);
    if (kDebugMode) {
      debugPrint('💾 Base currency code saved: $code');
    }
  }

  /// ✅ جلب كود العملة الأساسية
  static Future<String?> getBaseCurrencyCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_baseCurrencyCodeKey);
  }

  /// Company-scoped base currency snapshot used when the device is offline.
  static String _companyBaseCurrencyKey(String companyId) =>
      'company_base_currency_$companyId';

  /// Display currency is a per-company viewing preference, never a ledger setting.
  static String _displayCurrencyCodeKey(String? companyId) =>
      companyId == null ? 'display_currency_code' : 'display_currency_code_$companyId';

  static String _displayCurrencyRateKey(String? companyId) =>
      companyId == null ? 'display_currency_exchange_rate' : 'display_currency_exchange_rate_$companyId';

  static Future<void> saveCompanyBaseCurrency({
    required String companyId,
    required String code,
    String? symbol,
    String? name,
    String? nameAr,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _companyBaseCurrencyKey(companyId),
      jsonEncode({
        'code': code,
        'symbol': symbol,
        'name': name,
        'name_ar': nameAr,
        'saved_at': DateTime.now().toUtc().toIso8601String(),
      }),
    );
  }

  static Future<Map<String, dynamic>?> getCompanyBaseCurrency(
    String companyId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_companyBaseCurrencyKey(companyId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final result = Map<String, dynamic>.from(decoded);
      final code = result['code']?.toString().trim();
      if (code == null || code.isEmpty) return null;
      return result;
    } catch (_) {
      return null;
    }
  }

  /// ✅ حفظ رمز العملة الأساسية فقط
  static Future<void> saveBaseCurrencySymbol(String symbol) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseCurrencySymbolKey, symbol);
  }

  /// ✅ جلب رمز العملة الأساسية
  static Future<String?> getBaseCurrencySymbol() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_baseCurrencySymbolKey);
  }

  /// ✅ التحقق من وجود عملة أساسية محفوظة
  static Future<bool> hasBaseCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_baseCurrencyCodeKey);
  }

  // ============================================================
  // 🎨 الثيم (داكن/فاتح)
  // ============================================================
  static Future<void> saveThemeMode(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, isDark ? 'dark' : 'light');
  }

  static Future<String> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_themeModeKey) ?? 'light';
  }

  static Future<bool> isDarkMode() async {
    final mode = await getThemeMode();
    return mode == 'dark';
  }

  // ============================================================
  // 🏢 الشركة
  // ============================================================
  static Future<void> saveLastCompanyId(String companyId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_companyIdKey, companyId);
  }

  static Future<String?> getLastCompanyId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_companyIdKey);
  }

  static Future<void> clearLastCompanyId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_companyIdKey);
  }

  // ============================================================
  // 🆕 نظام الكاش العام - حفظ البيانات محلياً
  // ============================================================

  /// حفظ بيانات في الكاش مع طابع زمني
  static Future<void> cacheData(String key, dynamic data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = '$_cachePrefix$key';
      final timestampKey = '$_cacheTimestampPrefix$key';

      await prefs.setString(cacheKey, jsonEncode(data));
      await prefs.setInt(timestampKey, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('❌ Error caching data: $e');
    }
  }

  /// جلب بيانات من الكاش - ترجع null إذا انتهت الصلاحية أو غير موجودة
  static Future<dynamic> getCachedData(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = '$_cachePrefix$key';
      final timestampKey = '$_cacheTimestampPrefix$key';

      final data = prefs.getString(cacheKey);
      final timestamp = prefs.getInt(timestampKey);

      if (data == null || timestamp == null) return null;

      // التحقق من صلاحية الكاش
      final now = DateTime.now().millisecondsSinceEpoch;
      final durationMinutes = _cacheDuration[key] ?? 10; // افتراضي 10 دقائق
      final expiryTime = timestamp + (durationMinutes * 60 * 1000);

      if (now > expiryTime) {
        // الكاش منتهي الصلاحية - تنظيف
        await prefs.remove(cacheKey);
        await prefs.remove(timestampKey);
        return null;
      }

      return jsonDecode(data);
    } catch (e) {
      debugPrint('❌ Error reading cache: $e');
      return null;
    }
  }

  /// التحقق من وجود كاش صالح لمفتاح معين
  static Future<bool> hasValidCache(String key) async {
    final data = await getCachedData(key);
    return data != null;
  }

  /// تجديد صلاحية الكاش بدون تغيير البيانات (تحديث الطابع الزمني فقط)
  static Future<void> refreshCacheTimestamp(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
        '$_cacheTimestampPrefix$key', DateTime.now().millisecondsSinceEpoch);
  }

  /// مسح كاش محدد
  static Future<void> clearCache(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_cachePrefix$key');
    await prefs.remove('$_cacheTimestampPrefix$key');
  }

  /// مسح كل الكاش (يستدعى بعد تسجيل الخروج أو عند الحاجة للتحديث الكامل)
  static Future<void> clearAllCache() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    for (final key in keys) {
      if (key.startsWith(_cachePrefix) ||
          key.startsWith(_cacheTimestampPrefix)) {
        await prefs.remove(key);
      }
    }
  }

  /// مسح كاش صفحة معينة بعد إضافة/تعديل/حذف
  static Future<void> invalidateCache(String key) async {
    await clearCache(key);
  }

  /// مسح مجموعة من الكاش معاً (للاستخدام بعد العمليات الكبيرة)
  static Future<void> invalidateMultipleCache(List<String> keys) async {
    for (final key in keys) {
      await clearCache(key);
    }
  }
  // lib/services/local_storage_service.dart
// أضف هذه الدوال داخل الكلاس

  // ============================================================
  // 💱 العملة المعروضة (Display Currency)
  // ============================================================

  /// ✅ حفظ العملة المعروضة
  static Future<void> saveDisplayCurrency({
    required String code,
    required double exchangeRate,
    String? companyId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_displayCurrencyCodeKey(companyId), code);
    await prefs.setDouble(_displayCurrencyRateKey(companyId), exchangeRate);
    if (kDebugMode) {
      debugPrint('💾 Display currency saved for company $companyId: $code (Rate: $exchangeRate)');
    }
  }

  /// Read the display preference scoped to the active company.
  static Future<Map<String, dynamic>> getDisplayCurrency({
    String? companyId,
    String? fallbackCode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'code': prefs.getString(_displayCurrencyCodeKey(companyId)) ??
          fallbackCode ??
          'YER',
      'exchangeRate': prefs.getDouble(_displayCurrencyRateKey(companyId)) ?? 1.0,
    };
  }

  /// ✅ حفظ كود العملة المعروضة فقط
  static Future<void> saveDisplayCurrencyCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('display_currency_code', code);
  }

  /// ✅ جلب كود العملة المعروضة
  static Future<String?> getDisplayCurrencyCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('display_currency_code');
  }

  /// ✅ حفظ سعر صرف العملة المعروضة
  static Future<void> saveDisplayExchangeRate(double rate) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('display_currency_exchange_rate', rate);
  }

  /// ✅ جلب سعر صرف العملة المعروضة
  static Future<double?> getDisplayExchangeRate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble('display_currency_exchange_rate');
  }

  // ============================================================
  // 🧹 مسح الكل
  // ============================================================
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }
}
