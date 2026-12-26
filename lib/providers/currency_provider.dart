// lib/providers/currency_provider.dart
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../models/currency_model.dart';
import 'package:provider/provider.dart';
import '../models/exchange_rate_model.dart';
import '../models/currency_conversion_result.dart';
import '../services/currency_service.dart';
import '../services/exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CurrencyProvider extends ChangeNotifier {
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // ============================================================
  // 📊 الحالة
  // ============================================================

  List<CurrencyModel> _currencies = [];
  List<CurrencyModel> _activeCurrencies = [];
  CurrencyModel? _baseCurrency;
  List<ExchangeRateModel> _exchangeRates = [];
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;
  String? _currentCompanyId;

  // ============================================================
  // 📋 Getters
  // ============================================================

  List<CurrencyModel> get currencies => _currencies;
  List<CurrencyModel> get activeCurrencies => _activeCurrencies;
  CurrencyModel? get baseCurrency => _baseCurrency;
  List<ExchangeRateModel> get exchangeRates => _exchangeRates;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get error => _error;

  /// هل يوجد عملات؟
  bool get hasCurrencies => _currencies.isNotEmpty;

  /// هل يوجد عملات نشطة؟
  bool get hasActiveCurrencies => _activeCurrencies.isNotEmpty;

  /// عدد العملات
  int get currencyCount => _currencies.length;

  /// عدد العملات النشطة
  int get activeCurrencyCount => _activeCurrencies.length;

  /// عدد أسعار الصرف
  int get exchangeRateCount => _exchangeRates.length;

  // ============================================================
  // 🚀 التهيئة
  // ============================================================

  /// تهيئة الـ Provider (جلب جميع البيانات)
  Future<void> initialize({String? companyId}) async {
    if (_isInitialized && _currentCompanyId == companyId) return;

    _currentCompanyId = companyId;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // جلب العملات
      await loadCurrencies();

      // جلب العملة الأساسية
      if (companyId != null) {
        await loadBaseCurrency(companyId);
        await loadExchangeRates(companyId);
      }

      _isInitialized = true;
    } catch (e) {
      _error = e.toString();
      if (kDebugMode) print('❌ Error initializing CurrencyProvider: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📥 تحميل البيانات
  // ============================================================

  /// تحميل جميع العملات
  Future<void> loadCurrencies() async {
    try {
      _currencies = await _currencyService.getAllCurrencies();
      _activeCurrencies = _currencies.where((c) => c.isActive).toList();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      if (kDebugMode) print('❌ Error loading currencies: $e');
      rethrow;
    }
  }

  /// تحميل العملة الأساسية للشركة
  Future<void> loadBaseCurrency(String companyId) async {
    try {
      _baseCurrency = await _currencyService.getCompanyBaseCurrency(companyId);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      if (kDebugMode) print('❌ Error loading base currency: $e');
      rethrow;
    }
  }

  /// تحميل أسعار الصرف للشركة
  Future<void> loadExchangeRates(String companyId) async {
    try {
      _exchangeRates = await _exchangeRateService.getCompanyExchangeRates(
        companyId,
        onlyCurrent: true,
      );
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      if (kDebugMode) print('❌ Error loading exchange rates: $e');
      rethrow;
    }
  }

  /// تحديث جميع البيانات
  Future<void> refresh({String? companyId}) async {
    final id = companyId ?? _currentCompanyId;
    if (id == null) {
      _error = 'company_logo_no_company'.tr();
      return;
    }
    _isLoading = true;
    notifyListeners();

    try {
      await loadCurrencies();
      await loadBaseCurrency(id);
      await loadExchangeRates(id);
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 💱 إدارة العملات
  // ============================================================

  /// إنشاء عملة جديدة
  Future<bool> createCurrency(CurrencyModel currency) async {
    try {
      _isLoading = true;
      notifyListeners();

      final result = await _currencyService.createCurrency(currency);
      if (result != null) {
        await loadCurrencies();
        _error = null;
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// تحديث عملة
  Future<bool> updateCurrency(String id, Map<String, dynamic> data) async {
    try {
      _isLoading = true;
      notifyListeners();

      final result = await _currencyService.updateCurrency(id, data);
      if (result != null) {
        await loadCurrencies();
        _error = null;
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// حذف عملة (تعطيل)
  Future<bool> deleteCurrency(String id) async {
    try {
      _isLoading = true;
      notifyListeners();

      final result = await _currencyService.deleteCurrency(id);
      if (result) {
        await loadCurrencies();
        _error = null;
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 💱 إدارة أسعار الصرف
  // ============================================================

  /// جلب سعر صرف محدد
  Future<double?> getExchangeRate({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String rateType = 'SPOT',
  }) async {
    try {
      final id = companyId ?? _currentCompanyId;
      if (id == null) return null;

      return await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: toCurrencyCode,
        companyId: id,
        rateType: rateType,
      );
    } catch (e) {
      _error = e.toString();
      return null;
    }
  }

  /// إنشاء سعر صرف جديد
  Future<bool> createExchangeRate({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required double rate,
    String rateType = 'SPOT',
    String source = 'MANUAL',
    String? notes,
  }) async {
    try {
      final companyId = _currentCompanyId;
      if (companyId == null) {
        _error = 'company_logo_no_company'.tr();
        return false;
      }

      _isLoading = true;
      notifyListeners();

      final result = await _exchangeRateService.createExchangeRate(
        companyId: companyId,
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: toCurrencyCode,
        rate: rate,
        rateType: rateType,
        source: source,
        notes: notes,
      );

      if (result != null) {
        await loadExchangeRates(companyId);
        _error = null;
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// تحديث سعر صرف
  Future<bool> updateExchangeRate({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required double newRate,
    String rateType = 'SPOT',
    String source = 'MANUAL',
    String? notes,
  }) async {
    try {
      final companyId = _currentCompanyId;
      if (companyId == null) {
        _error = 'company_logo_no_company'.tr();
        return false;
      }

      _isLoading = true;
      notifyListeners();

      final result = await _exchangeRateService.updateExchangeRate(
        companyId: companyId,
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: toCurrencyCode,
        newRate: newRate,
        rateType: rateType,
        source: source,
        notes: notes,
      );

      if (result != null) {
        await loadExchangeRates(companyId);
        _error = null;
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔄 التحويل
  // ============================================================

  /// تحويل مبلغ بين عملتين
  Future<CurrencyConversionResult> convertAmount({
    required double amount,
    required String fromCurrencyCode,
    required String toCurrencyCode,
    String? companyId,
    String rateType = 'SPOT',
  }) async {
    try {
      final id = companyId ?? _currentCompanyId;
      return await _exchangeRateService.convertAmount(
        amount: amount,
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: toCurrencyCode,
        companyId: id,
        rateType: rateType,
      );
    } catch (e) {
      return CurrencyConversionResult.failure(
        error: e.toString(),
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
    try {
      final id = companyId ?? _currentCompanyId;
      return await _exchangeRateService.convertAmountFormatted(
        amount: amount,
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: toCurrencyCode,
        companyId: id,
        rateType: rateType,
        showSymbol: showSymbol,
      );
    } catch (e) {
      return 'خطأ: ${e.toString()}';
    }
  }

  // ============================================================
  // 📥 تحديث الأسعار من API
  // ============================================================

  /// جلب الأسعار من Edge Function
  Future<Map<String, dynamic>> fetchLiveExchangeRates() async {
    try {
      final companyId = _currentCompanyId;
      if (companyId == null) {
        return {'success': false, 'message': 'company_logo_no_company'.tr()};
      }

      _isLoading = true;
      notifyListeners();

      final result = await _currencyService.fetchLiveExchangeRates(
        companyId: companyId,
      );

      if (result['success'] == true) {
        await loadExchangeRates(companyId);
        _error = null;
      } else {
        _error = result['message'];
      }

      return result;
    } catch (e) {
      _error = e.toString();
      return {'success': false, 'message': e.toString()};
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 البحث والتصفية
  // ============================================================

  /// البحث عن عملة بالكود
  CurrencyModel? getCurrencyByCode(String code) {
    try {
      return _currencies.firstWhere(
        (c) => c.code == code,
        orElse: () => throw Exception('tr_local_208ed9'.tr()),
      );
    } catch (e) {
      return null;
    }
  }

  /// البحث عن عملة بالـ ID
  CurrencyModel? getCurrencyById(String id) {
    try {
      return _currencies.firstWhere(
        (c) => c.id == id,
        orElse: () => throw Exception('tr_local_208ed9'.tr()),
      );
    } catch (e) {
      return null;
    }
  }

  /// البحث عن سعر صرف بين عملتين
  ExchangeRateModel? getExchangeRateBetween({
    required String fromCurrencyCode,
    required String toCurrencyCode,
  }) {
    try {
      return _exchangeRates.firstWhere(
        (r) =>
            r.fromCurrencyCode == fromCurrencyCode &&
            r.toCurrencyCode == toCurrencyCode,
        orElse: () => throw Exception('tr_local_3ee474'.tr()),
      );
    } catch (e) {
      return null;
    }
  }

  /// جلب أسعار الصرف لعملة معينة
  List<ExchangeRateModel> getExchangeRatesForCurrency(String currencyCode) {
    return _exchangeRates
        .where(
          (r) =>
              r.fromCurrencyCode == currencyCode ||
              r.toCurrencyCode == currencyCode,
        )
        .toList();
  }

  /// جلب العملات النشطة كخريطة (code → model)
  Map<String, CurrencyModel> get activeCurrenciesMap {
    return {for (var c in _activeCurrencies) c.code: c};
  }

  /// جلب جميع العملات كخريطة (code → model)
  Map<String, CurrencyModel> get currenciesMap {
    return {for (var c in _currencies) c.code: c};
  }

  // ============================================================
  // 📊 التنسيق
  // ============================================================

  /// تنسيق مبلغ حسب العملة
  String formatAmount(double amount, String currencyCode) {
    final currency = getCurrencyByCode(currencyCode);
    if (currency != null) {
      return currency.format(amount);
    }
    return amount.toStringAsFixed(2);
  }

  /// تنسيق مبلغ بالعملة الأساسية
  String formatInBaseCurrency(double amount) {
    if (_baseCurrency == null) {
      return amount.toStringAsFixed(2);
    }
    return _baseCurrency!.format(amount);
  }

  /// الحصول على رمز العملة
  String getCurrencySymbol(String currencyCode) {
    final currency = getCurrencyByCode(currencyCode);
    return currency?.symbol ?? currencyCode;
  }

  // ============================================================
  // ✅ مساعدات
  // ============================================================

  /// التحقق من وجود عملة
  bool hasCurrency(String code) {
    return _currencies.any((c) => c.code == code);
  }

  /// التحقق من وجود عملة نشطة
  bool hasActiveCurrency(String code) {
    return _activeCurrencies.any((c) => c.code == code);
  }

  /// التحقق من وجود سعر صرف
  bool hasExchangeRateBetween(String fromCode, String toCode) {
    return _exchangeRates.any(
      (r) => r.fromCurrencyCode == fromCode && r.toCurrencyCode == toCode,
    );
  }

  /// تغيير الشركة الحالية
  Future<void> setCompany(String companyId) async {
    if (_currentCompanyId == companyId) return;
    _currentCompanyId = companyId;
    _isInitialized = false;
    await initialize(companyId: companyId);
  }

  /// إعادة تعيين الحالة
  void reset() {
    _currencies = [];
    _activeCurrencies = [];
    _baseCurrency = null;
    _exchangeRates = [];
    _isLoading = false;
    _isInitialized = false;
    _error = null;
    _currentCompanyId = null;
    notifyListeners();
  }

  /// مسح الأخطاء
  void clearError() {
    _error = null;
    notifyListeners();
  }
}

// ============================================================
// 📦 Provider Wrapper (للاستخدام في التطبيق)
// ============================================================

/// واجهة سهلة الاستخدام للـ CurrencyProvider
extension CurrencyProviderExtension on BuildContext {
  /// الحصول على الـ CurrencyProvider مع الاستماع للتغييرات
  CurrencyProvider get currencyProvider {
    return Provider.of<CurrencyProvider>(this, listen: true);
  }

  /// الحصول على الـ CurrencyProvider بدون الاستماع للتغييرات
  CurrencyProvider get currencyProviderRead {
    return Provider.of<CurrencyProvider>(this, listen: false);
  }

  /// جلب العملة الأساسية من الـ Provider
  CurrencyModel? get baseCurrency => currencyProvider.baseCurrency;

  /// جلب العملات النشطة
  List<CurrencyModel> get activeCurrencies => currencyProvider.activeCurrencies;

  /// جلب جميع العملات
  List<CurrencyModel> get currencies => currencyProvider.currencies;

  /// جلب أسعار الصرف
  List<ExchangeRateModel> get exchangeRates => currencyProvider.exchangeRates;

  /// تحويل مبلغ
  Future<CurrencyConversionResult> convertCurrency({
    required double amount,
    required String from,
    required String to,
    String? rateType,
  }) {
    return currencyProvider.convertAmount(
      amount: amount,
      fromCurrencyCode: from,
      toCurrencyCode: to,
      rateType: rateType ?? 'SPOT',
    );
  }

  /// تنسيق مبلغ بالعملة الأساسية
  String formatBaseCurrency(double amount) {
    return currencyProvider.formatInBaseCurrency(amount);
  }

  /// تنسيق مبلغ بعملة محددة
  String formatCurrency(double amount, String code) {
    return currencyProvider.formatAmount(amount, code);
  }
}
