// lib/providers/settings_provider.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/settings_service.dart';
import '../services/currency_service.dart';
import '../services/auth_service.dart';
import '../services/exchange_rate_service.dart';
import '../services/company_service.dart';
import '../services/local_storage_service.dart';
import '../models/company_settings_model.dart';
import '../models/currency_model.dart';
import '../models/exchange_rate_model.dart';
import '../utils/number_formatter.dart';

import 'package:easy_localization/easy_localization.dart';
class SettingsProvider extends ChangeNotifier {
  // ============================================================
  // 📦 المتغيرات
  // ============================================================
  CompanySettingsModel? _settings;
  bool _isLoading = false;
  String _currencySymbol = '_pdf_fragment_0130'.tr();
  String _currencyCode = 'YER';
  double _exchangeRate = 1.0;
  String _companyId = '';
  String? _error;

  List<CurrencyModel> _currencies = [];
  CurrencyModel? _baseCurrency;
  List<ExchangeRateModel> _exchangeRates = [];

  // ============================================================
  // 💱 دعم العملات المعروضة (Display Currency)
  // ============================================================
  String _displayCurrencyCode = 'YER';
  double _displayExchangeRate = 1.0;

  // ============================================================
  // 🔓 Getters
  // ============================================================
  CompanySettingsModel? get settings => _settings;
  bool get isLoading => _isLoading;
  String get currencySymbol => _currencySymbol;
  String get currencyCode => _currencyCode;
  double get exchangeRate => _exchangeRate;
  List<CurrencyModel> get currencies => _currencies;
  CurrencyModel? get baseCurrency => _baseCurrency;
  String get companyId => _companyId;
  List<ExchangeRateModel> get exchangeRates => _exchangeRates;
  String? get error => _error;

  String get displayCurrencyCode => _displayCurrencyCode;
  double get displayExchangeRate => _displayExchangeRate;
  bool get isDisplayCurrencyDifferent => _displayCurrencyCode != _currencyCode;

  // ============================================================
  // 🏢 معلومات الشركة (مدمجة مع CompanyService)
  // ============================================================
  String get companyName => _settings?.companyName ?? '';
  String get language => _settings?.language ?? 'ar';
  String get country => _settings?.country ?? 'YE';
  double get vatRate => _settings?.vatRate ?? 5.0;
  String get taxNumber => _settings?.taxNumber ?? '';
  String get vatNumber => _settings?.vatNumber ?? '';
  String get address => _settings?.address ?? '';
  String get phone => _settings?.phone ?? '';
  String get email => _settings?.email ?? '';
  String get website => _settings?.website ?? '';
  bool get hasSettings => _settings != null;

  // ============================================================
  // 🛠️ Services
  // ============================================================
  final SettingsService _settingsService = SettingsService();
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();
  final CompanyService _companyService = CompanyService();

  // ============================================================
  // 🔧 دالة مساعدة لاستعادة companyId
  // ============================================================
  Future<bool> _ensureCompanyId() async {
    if (_companyId.isNotEmpty) {
      return true;
    }

    final savedId = await LocalStorageService.getLastCompanyId();
    if (savedId != null && savedId.isNotEmpty) {
      _companyId = savedId;
      debugPrint('✅ CompanyId restored from local storage: $_companyId');
      return true;
    }

    try {
      final authService = AuthService();
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null && companyId.isNotEmpty) {
        _companyId = companyId;
        await LocalStorageService.saveLastCompanyId(companyId);
        debugPrint('✅ CompanyId fetched from AuthService: $_companyId');
        return true;
      }
    } catch (e) {
      debugPrint('⚠️ Could not get companyId from AuthService: $e');
    }

    debugPrint('❌ No companyId available');
    return false;
  }

  // ============================================================
  // 📥 تحميل الإعدادات والعملات
  // ============================================================
  Future<void> loadSettings(String companyId) async {
    _isLoading = true;
    _companyId = companyId;
    _error = null;
    notifyListeners();

    try {
      _currencies = await _currencyService.getActiveCurrencies();
      _exchangeRates = await _exchangeRateService.getCompanyExchangeRates(
        companyId,
        onlyCurrent: true,
      );

      _baseCurrency = await _currencyService.getCompanyBaseCurrency(companyId);

      _settings = await _settingsService.getCompanySettings(companyId);

      final company = await _companyService.getCompanyById(companyId);
      if (company != null && _settings != null) {
        if (_settings!.companyName != company.name) {
          _settings = CompanySettingsModel(
            id: _settings!.id,
            companyId: _settings!.companyId,
            companyName: company.name,
            taxNumber: _settings!.taxNumber,
            vatNumber: _settings!.vatNumber,
            address: _settings!.address,
            phone: _settings!.phone,
            email: _settings!.email,
            website: _settings!.website,
            baseCurrencyCode: _settings!.baseCurrencyCode,
            language: _settings!.language,
            country: _settings!.country,
            vatRate: _settings!.vatRate,
            createdAt: _settings!.createdAt,
            updatedAt: DateTime.now(),
          );
        }
      }

      if (_baseCurrency != null) {
        _currencyCode = _baseCurrency!.code;
        _currencySymbol = _baseCurrency!.fullSymbol;
        _exchangeRate =
            await _getExchangeRateForBaseCurrency(_currencyCode, companyId);
        await _restoreDisplayCurrency(companyId);
        await _saveLocalSettings();
      } else {
        // Do not inherit a currency cached for another company/device session.
        _currencyCode = 'YER';
        _currencySymbol = '﷼';
        _displayCurrencyCode = _currencyCode;
        _displayExchangeRate = 1.0;
        debugPrint('Company base currency is unavailable; using safe Yemen default.');
      }

      await LocalStorageService.saveLastCompanyId(companyId);

      debugPrint(
          '💱 Settings loaded: $_currencyCode ($_currencySymbol) - Rate: $_exchangeRate');
      debugPrint('📊 Exchange rates loaded: ${_exchangeRates.length} rates');
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error loading settings: $e');
      debugPrint('⚠️ استخدام الإعدادات المحلية بسبب فشل التحميل');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔄 تحديث الإعدادات من أي مكان في التطبيق
  // ============================================================
  Future<bool> updateSettings({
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
      _isLoading = true;
      _error = null;
      notifyListeners();

      final success = await _settingsService.updateCompanySettings(
        companyName: companyName,
        taxNumber: taxNumber,
        vatNumber: vatNumber,
        address: address,
        phone: phone,
        email: email,
        website: website,
        baseCurrencyCode: baseCurrencyCode,
        language: language,
        country: country,
        vatRate: vatRate,
      );

      if (success) {
        if (_settings != null) {
          _settings = CompanySettingsModel(
            id: _settings!.id,
            companyId: _settings!.companyId,
            companyName: companyName,
            taxNumber: taxNumber ?? _settings!.taxNumber,
            vatNumber: vatNumber ?? _settings!.vatNumber,
            address: address ?? _settings!.address,
            phone: phone ?? _settings!.phone,
            email: email ?? _settings!.email,
            website: website ?? _settings!.website,
            baseCurrencyCode: baseCurrencyCode,
            language: language,
            country: country,
            vatRate: vatRate,
            createdAt: _settings!.createdAt,
            updatedAt: DateTime.now(),
          );
        }

        if (baseCurrencyCode != _currencyCode) {
          await updateCurrency(baseCurrencyCode);
        }

        // ✅ تحديث CompanyService - استخدام setCurrentCompany بدلاً من updateCurrentCompany
        if (_companyId.isNotEmpty) {
          final updatedCompany =
              await _companyService.getCompanyById(_companyId);
          if (updatedCompany != null) {
            // ✅ استخدام setCurrentCompany بدلاً من updateCurrentCompany
            _companyService.setCurrentCompany(updatedCompany);
          }
        }

        notifyListeners();
        debugPrint('✅ Settings updated successfully');
        return true;
      }

      return false;
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error updating settings: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 💱 تحديث العملة (بعد تبديل العملة الأساسية)
  // ============================================================
  Future<void> updateCurrency(String currencyCode) async {
    try {
      final hasCompany = await _ensureCompanyId();
      if (!hasCompany) {
        _error = 'company_logo_no_company'.tr();
        debugPrint('❌ Cannot update currency: No companyId');
        notifyListeners();
        return;
      }

      final currency = await _currencyService.getCurrencyByCode(currencyCode);
      if (currency != null) {
        _currencyCode = currency.code;
        _currencySymbol = currency.fullSymbol;
        _baseCurrency = currency;
        _displayCurrencyCode = currency.code;
        _displayExchangeRate = 1.0;

        if (_companyId.isNotEmpty) {
          _exchangeRate =
              await _getExchangeRateForBaseCurrency(currencyCode, _companyId);
        }

        if (_settings != null) {
          _settings = CompanySettingsModel(
            id: _settings!.id,
            companyId: _settings!.companyId,
            companyName: _settings!.companyName,
            taxNumber: _settings!.taxNumber,
            vatNumber: _settings!.vatNumber,
            address: _settings!.address,
            phone: _settings!.phone,
            email: _settings!.email,
            website: _settings!.website,
            baseCurrencyCode: currencyCode,
            language: _settings!.language,
            country: _settings!.country,
            vatRate: _settings!.vatRate,
            createdAt: _settings!.createdAt,
            updatedAt: DateTime.now(),
          );
        }

        await _saveLocalSettings();

        if (_companyId.isNotEmpty) {
          _exchangeRates = await _exchangeRateService.getCompanyExchangeRates(
            _companyId,
            onlyCurrent: true,
          );
        }

        _error = null;
        notifyListeners();
        debugPrint(
            '💱 Currency updated: $_currencyCode ($_currencySymbol) - Rate: $_exchangeRate');
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error updating currency: $e');
      notifyListeners();
    }
  }

  // ============================================================
  // 🔄 تحديث العملات من قاعدة البيانات
  // ============================================================
  Future<void> refreshCurrencies() async {
    final hasCompany = await _ensureCompanyId();
    if (!hasCompany) {
      _error = 'company_logo_no_company'.tr();
      debugPrint('❌ refreshCurrencies: No companyId');
      notifyListeners();
      return;
    }

    try {
      _currencies = await _currencyService.getActiveCurrencies();
      _exchangeRates = await _exchangeRateService.getCompanyExchangeRates(
        _companyId,
        onlyCurrent: true,
      );
      _baseCurrency = await _currencyService.getCompanyBaseCurrency(_companyId);

      if (_baseCurrency != null) {
        _currencyCode = _baseCurrency!.code;
        _currencySymbol = _baseCurrency!.fullSymbol;
        _exchangeRate =
            await _getExchangeRateForBaseCurrency(_currencyCode, _companyId);
        await _restoreDisplayCurrency(_companyId);
        await _saveLocalSettings();
      }

      _error = null;
      debugPrint(
          '💱 refreshCurrencies: $_currencyCode ($_currencySymbol) - Rate: $_exchangeRate');
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ refreshCurrencies error: $e');
      notifyListeners();
    }
  }

  // ============================================================
  // 💱 دالة لتبديل العملة المعروضة
  // ============================================================
  Future<bool> changeDisplayCurrency(String currencyCode) async {
    if (_companyId.isEmpty || _currencyCode.isEmpty) return false;
    if (_displayCurrencyCode == currencyCode) return true;

    final selected = _currencies.where(
      (currency) => currency.code == currencyCode && currency.isActive,
    );
    if (selected.isEmpty) return false;

    try {
      final rate = currencyCode == _currencyCode
          ? 1.0
          : await _exchangeRateService.getExchangeRateValue(
              fromCurrencyCode: _currencyCode,
              toCurrencyCode: currencyCode,
              companyId: _companyId,
            );

      // Never silently treat a missing rate as 1:1.
      if (rate == null || rate <= 0) return false;

      _displayCurrencyCode = currencyCode;
      _displayExchangeRate = rate;
      await LocalStorageService.saveDisplayCurrency(
        companyId: _companyId,
        code: _displayCurrencyCode,
        exchangeRate: _displayExchangeRate,
      );
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('❌ Error changing display currency: $e');
      return false;
    }
  }

  Future<void> _restoreDisplayCurrency(String companyId) async {
    final saved = await LocalStorageService.getDisplayCurrency(
      companyId: companyId,
      fallbackCode: _currencyCode,
    );
    final requestedCode = saved['code']?.toString() ?? _currencyCode;

    if (requestedCode == _currencyCode) {
      _displayCurrencyCode = _currencyCode;
      _displayExchangeRate = 1.0;
      return;
    }

    final isActive = _currencies.any(
      (currency) => currency.code == requestedCode && currency.isActive,
    );
    if (!isActive) {
      _displayCurrencyCode = _currencyCode;
      _displayExchangeRate = 1.0;
      return;
    }

    final rate = await _exchangeRateService.getExchangeRateValue(
      fromCurrencyCode: _currencyCode,
      toCurrencyCode: requestedCode,
      companyId: companyId,
    );
    if (rate == null || rate <= 0) {
      _displayCurrencyCode = _currencyCode;
      _displayExchangeRate = 1.0;
      return;
    }

    _displayCurrencyCode = requestedCode;
    _displayExchangeRate = rate;
  }

  // ============================================================
  // 💱 دوال تحويل العملات
  // ============================================================
  double convertToDisplayCurrency(double amount) {
    if (_displayCurrencyCode == _currencyCode) return amount;
    if (!amount.isFinite || !_displayExchangeRate.isFinite || _displayExchangeRate <= 0) {
      throw StateError('A valid display-currency rate is required');
    }
    return amount * _displayExchangeRate;
  }

  double convertFromDisplayCurrency(double amount) {
    if (_displayCurrencyCode == _currencyCode) return amount;
    if (!amount.isFinite || !_displayExchangeRate.isFinite || _displayExchangeRate <= 0) {
      throw StateError('A valid display-currency rate is required');
    }
    return amount / _displayExchangeRate;
  }

  String formatMoneyWithDisplayCurrency(double amount) {
    final converted = convertToDisplayCurrency(amount);
    return '${NumberFormatter.format(converted)} $_displayCurrencyCode';
  }

  List<CurrencyModel> getAvailableDisplayCurrencies() {
    return _currencies.where((currency) {
      if (!currency.isActive) return false;
      if (currency.code == _currencyCode) return true;
      return _exchangeRates.any((rate) =>
          rate.rate > 0 &&
          ((rate.fromCurrencyCode == _currencyCode &&
                  rate.toCurrencyCode == currency.code) ||
              (rate.fromCurrencyCode == currency.code &&
                  rate.toCurrencyCode == _currencyCode)));
    }).toList();
  }

  // ============================================================
  // 💾 حفظ واستعادة الإعدادات المحلية
  // ============================================================
  Future<void> _saveLocalSettings() async {
    if (_companyId.isEmpty) return;
    await LocalStorageService.saveCompanyBaseCurrency(
      companyId: _companyId,
      code: _currencyCode,
      symbol: _currencySymbol,
      name: _baseCurrency?.name,
      nameAr: _baseCurrency?.nameAr,
    );
    await LocalStorageService.saveDisplayCurrency(
      companyId: _companyId,
      code: _displayCurrencyCode,
      exchangeRate: _displayExchangeRate,
    );
    debugPrint('💾 Company currency settings saved: $_currencyCode ($_currencySymbol)');
  }

  // ============================================================
  // 💰 تحويل مبلغ للعملة الحالية (باستخدام النظام الجديد)
  // ============================================================
  Future<double> convertToCurrentCurrency(
      double amount, String fromCurrencyCode) async {
    try {
      if (fromCurrencyCode == _currencyCode || amount == 0) return amount;

      final hasCompany = await _ensureCompanyId();
      if (!hasCompany) {
        throw StateError('Company context is required for currency conversion');
      }

      final result = await _exchangeRateService.convertAmount(
        amount: amount,
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: _currencyCode,
        companyId: _companyId,
      );

      if (!result.success) {
        throw StateError(result.error ?? 'Exchange rate unavailable');
      }
      return result.amount;
    } catch (e) {
      debugPrint('❌ Error converting currency: $e');
      rethrow;
    }
  }

  // ============================================================
  // 🔣 دوال التنسيق
  // ============================================================
  String formatMoney(double amount) {
    return '${NumberFormatter.format(amount)} $_currencySymbol';
  }

  String formatAmount(double amount) {
    return NumberFormatter.format(amount);
  }

  String formatNumber(double number) {
    return NumberFormatter.format(number);
  }

  String formatBalance(double balance, String accountType) {
    return '${NumberFormatter.format(balance)} $_currencySymbol';
  }

  // ============================================================
  // 📡 تحديث الأسعار من Edge Function
  // ============================================================
  Future<Map<String, dynamic>> fetchLiveExchangeRates() async {
    final hasCompany = await _ensureCompanyId();
    if (!hasCompany) {
      _error = 'company_logo_no_company'.tr();
      debugPrint('❌ fetchLiveExchangeRates: No companyId');
      notifyListeners();
      return {'success': false, 'message': 'company_logo_no_company'.tr()};
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _currencyService.fetchLiveExchangeRates(
        companyId: _companyId,
      );

      if (result['success'] == true) {
        _exchangeRates = await _exchangeRateService.getCompanyExchangeRates(
          _companyId,
          onlyCurrent: true,
        );

        if (_baseCurrency != null) {
          _exchangeRate = await _getExchangeRateForBaseCurrency(
            _baseCurrency!.code,
            _companyId,
          );
          await _saveLocalSettings();
        }

        debugPrint('✅ Exchange rates updated: ${result['updated']} rates');
      } else {
        _error = result['message'];
      }

      return result;
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error fetching exchange rates: $e');
      return {'success': false, 'message': e.toString()};
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔄 تحديث الإعدادات بالكامل من قاعدة البيانات
  // ============================================================
  Future<void> refreshSettings() async {
    final hasCompany = await _ensureCompanyId();
    if (!hasCompany) {
      _error = 'company_logo_no_company'.tr();
      debugPrint('❌ refreshSettings: No companyId');
      notifyListeners();
      return;
    }

    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      _settings = await _settingsService.getCompanySettings(_companyId);

      final company = await _companyService.getCompanyById(_companyId);
      if (company != null && _settings != null) {
        _settings = CompanySettingsModel(
          id: _settings!.id,
          companyId: _settings!.companyId,
          companyName: company.name,
          taxNumber: _settings!.taxNumber,
          vatNumber: _settings!.vatNumber,
          address: _settings!.address,
          phone: _settings!.phone,
          email: _settings!.email,
          website: _settings!.website,
          baseCurrencyCode: _settings!.baseCurrencyCode,
          language: _settings!.language,
          country: _settings!.country,
          vatRate: _settings!.vatRate,
          createdAt: _settings!.createdAt,
          updatedAt: DateTime.now(),
        );
      }

      await refreshCurrencies();

      debugPrint('🔄 Settings refreshed successfully');
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error refreshing settings: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔄 الحصول على سعر الصرف للعملة الأساسية
  // ============================================================
  Future<double> _getExchangeRateForBaseCurrency(
      String currencyCode, String companyId) async {
    try {
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: 'USD',
        toCurrencyCode: currencyCode,
        companyId: companyId,
      );

      if (currencyCode.toUpperCase() == 'USD') return 1.0;
      if (rate == null || !rate.isFinite || rate <= 0) return 0.0;
      return rate;
    } catch (e) {
      debugPrint('❌ Error getting exchange rate for base currency: $e');
      return 0.0;
    }
  }

  // ============================================================
  // 🔄 تحديث اسم الشركة فقط
  // ============================================================
  Future<void> refreshCompanyName() async {
    if (_companyId.isEmpty) return;

    try {
      final company = await _companyService.getCompanyById(_companyId);
      if (company != null && _settings != null) {
        if (_settings!.companyName != company.name) {
          _settings = CompanySettingsModel(
            id: _settings!.id,
            companyId: _settings!.companyId,
            companyName: company.name,
            taxNumber: _settings!.taxNumber,
            vatNumber: _settings!.vatNumber,
            address: _settings!.address,
            phone: _settings!.phone,
            email: _settings!.email,
            website: _settings!.website,
            baseCurrencyCode: _settings!.baseCurrencyCode,
            language: _settings!.language,
            country: _settings!.country,
            vatRate: _settings!.vatRate,
            createdAt: _settings!.createdAt,
            updatedAt: DateTime.now(),
          );
          notifyListeners();
          debugPrint('🏢 Company name refreshed: ${company.name}');
        }
      }
    } catch (e) {
      debugPrint('❌ Error refreshing company name: $e');
    }
  }

  // ============================================================
  // 🧹 تنظيف
  // ============================================================
  void clear() {
    _settings = null;
    _currencies.clear();
    _exchangeRates.clear();
    _baseCurrency = null;
    _currencySymbol = '_pdf_fragment_0130'.tr();
    _currencyCode = 'YER';
    _exchangeRate = 1.0;
    _companyId = '';
    _error = null;
    notifyListeners();
  }

  // ============================================================
  // 📝 الحصول على الإعدادات كخريطة
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      'companyName': companyName,
      'currencyCode': _currencyCode,
      'currencySymbol': _currencySymbol,
      'exchangeRate': _exchangeRate,
      'language': language,
      'country': country,
      'vatRate': vatRate,
      'taxNumber': taxNumber,
      'vatNumber': vatNumber,
      'address': address,
      'phone': phone,
      'email': email,
      'website': website,
    };
  }

  // ============================================================
  // 📊 جلب إحصائيات العملات
  // ============================================================
  Future<Map<String, dynamic>> getCurrencyStats() async {
    return await _currencyService.getCurrencyStats();
  }

  // ============================================================
  // 📊 جلب إحصائيات أسعار الصرف
  // ============================================================
  Future<Map<String, dynamic>> getExchangeRateStats() async {
    if (_companyId.isEmpty) {
      return {};
    }
    return await _exchangeRateService.getStats(_companyId);
  }

  // ============================================================
  // 🔄 تحديث سعر صرف واحد (يدوياً)
  // ============================================================
  Future<bool> updateSingleExchangeRate({
    required String fromCurrencyCode,
    required String toCurrencyCode,
    required double rate,
    String rateType = 'SPOT',
    String source = 'MANUAL',
    String? notes,
  }) async {
    try {
      final hasCompany = await _ensureCompanyId();
      if (!hasCompany) {
        _error = 'company_logo_no_company'.tr();
        debugPrint('❌ updateSingleExchangeRate: No companyId');
        notifyListeners();
        return false;
      }

      _isLoading = true;
      _error = null;
      notifyListeners();

      final result = await _exchangeRateService.updateExchangeRate(
        companyId: _companyId,
        fromCurrencyCode: fromCurrencyCode,
        toCurrencyCode: toCurrencyCode,
        newRate: rate,
        rateType: rateType,
        source: source,
        notes: notes,
      );

      if (result != null) {
        _exchangeRates = await _exchangeRateService.getCompanyExchangeRates(
          _companyId,
          onlyCurrent: true,
        );

        if (_baseCurrency != null) {
          _exchangeRate = await _getExchangeRateForBaseCurrency(
            _baseCurrency!.code,
            _companyId,
          );
          await _saveLocalSettings();
        }

        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error updating exchange rate: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📈 جلب تاريخ أسعار الصرف
  // ============================================================
  Future<List<Map<String, dynamic>>> getExchangeRateHistory({
    String? fromCurrencyCode,
    String? toCurrencyCode,
    int limit = 30,
  }) async {
    if (_companyId.isEmpty) {
      return [];
    }
    return await _exchangeRateService.getExchangeRateHistory(
      companyId: _companyId,
      fromCurrencyCode: fromCurrencyCode,
      toCurrencyCode: toCurrencyCode,
      limit: limit,
    );
  }
}

// ============================================================
// ✅ Extension لتسهيل استخدام الـ Provider في الشاشات
// ============================================================
extension SettingsProviderExtension on BuildContext {
  SettingsProvider get settingsProvider {
    return Provider.of<SettingsProvider>(this, listen: true);
  }

  SettingsProvider get settingsProviderRead {
    return Provider.of<SettingsProvider>(this, listen: false);
  }

  // ✅ دوال مساعدة للعملات
  String get baseCurrencyCode => settingsProvider.currencyCode;
  String get baseCurrencySymbol => settingsProvider.currencySymbol;

  // ✅ تنسيق المبالغ بسهولة
  String formatMoney(double amount) {
    return settingsProvider.formatMoney(amount);
  }

  // ✅ تحويل مبلغ بسهولة
  Future<double> convertCurrency(double amount, String fromCode) async {
    return await settingsProvider.convertToCurrentCurrency(amount, fromCode);
  }
}
