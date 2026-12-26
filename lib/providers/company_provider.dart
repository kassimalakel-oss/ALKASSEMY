// lib/providers/company_provider.dart
import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../models/company_settings_model.dart';
import '../utils/number_formatter.dart';
// ✅ أضف هذا
// ✅ أضف هذا

class CompanyProvider extends ChangeNotifier {
  String? _currentCompanyId;
  String? _currentCompanyName;
  bool _isLoading = false;

  CompanySettingsModel? _companySettings;

  String? get currentCompanyId => _currentCompanyId;
  String? get currentCompanyName => _currentCompanyName;
  bool get isLoading => _isLoading;

  CompanySettingsModel? get companySettings => _companySettings;

  // ✅ حذفنا _currencySymbol و _currencyCode - هناخدهم من SettingsProvider

  // ✅ معلومات الشركة
  String get companyName =>
      _companySettings?.companyName ?? _currentCompanyName ?? '';
  String get taxNumber => _companySettings?.taxNumber ?? '';
  String get vatNumber => _companySettings?.vatNumber ?? '';
  String get address => _companySettings?.address ?? '';
  String get phone => _companySettings?.phone ?? '';
  String get email => _companySettings?.email ?? '';
  String get website => _companySettings?.website ?? '';
  String get language => _companySettings?.language ?? 'ar';
  String get country => _companySettings?.country ?? 'YE';
  double get vatRate => _companySettings?.vatRate ?? 5.0;

  final SettingsService _settingsService = SettingsService();

  CompanyProvider() {
    _loadCurrentCompany();
  }

  Future<void> _loadCurrentCompany() async {
    _isLoading = true;
    notifyListeners();

    try {
      final authService = AuthService();
      _currentCompanyId = await authService.getCurrentCompanyId();

      if (_currentCompanyId != null && _currentCompanyId!.isNotEmpty) {
        final companyId = _currentCompanyId!;

        final response = await SupabaseConfig.client
            .from('companies')
            .select('name')
            .eq('id', companyId)
            .maybeSingle();

        if (response != null) {
          _currentCompanyName = response['name'] as String?;
        }

        await _loadCompanySettings(companyId);
      }
    } catch (e) {
      debugPrint('Error loading company: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadCompanySettings(String companyId) async {
    try {
      _companySettings = await _settingsService.getCompanySettings(companyId);
    } catch (e) {
      debugPrint('Error loading company settings: $e');
    }
  }

  Future<void> refreshCompanySettings() async {
    if (_currentCompanyId != null) {
      await _loadCompanySettings(_currentCompanyId!);
      notifyListeners();
    }
  }

  // ✅ تنسيق المبلغ - استخدم NumberFormatter مباشرة
  String formatBalance(double balance) {
    return NumberFormatter.format(balance);
  }

  String formatBalanceWithoutCurrency(double balance) {
    return NumberFormatter.format(balance);
  }

  Future<bool> switchCompany(String companyId, String companyName) async {
    try {
      final authService = AuthService();
      final userId = authService.currentUser?.id;
      if (userId == null) return false;

      await SupabaseConfig.client
          .from('user_profiles')
          .update({'company_id': companyId}).eq('id', userId);

      _currentCompanyId = companyId;
      _currentCompanyName = companyName;
      await _loadCompanySettings(companyId);
      notifyListeners();
      return true;
    } catch (e) {
      return false;
    }
  }

  bool isRecordBelongsToCurrentCompany(String? recordCompanyId) {
    if (_currentCompanyId == null || recordCompanyId == null) return false;
    return _currentCompanyId == recordCompanyId;
  }

  bool get hasSettings => _companySettings != null;
  bool get hasCompany =>
      _currentCompanyId != null && _currentCompanyId!.isNotEmpty;
}
