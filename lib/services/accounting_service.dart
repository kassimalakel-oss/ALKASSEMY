// lib/services/accounting_service.dart

import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/default_entity_codes.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../data/offline/offline_document_repository.dart';
import '../data/offline/offline_database.dart';
import '../data/offline/offline_operation_id.dart';
import '../models/account_model.dart';
import '../models/journal_entry_model.dart';
import '../models/journal_detail_model.dart';
import '../models/ledger_entry.dart';
import '../models/purchase_model.dart';
import '../models/sales_invoice_model.dart';
import '../models/fiscal_period_model.dart';
import '../utils/exchange_rate_math.dart';
import 'period_service.dart';
import 'exchange_rate_service.dart';
import 'package:flutter/foundation.dart';
import 'package:easy_localization/easy_localization.dart';
// ============================================================
// 📦 نموذج تفاصيل الموظف للرواتب
// ============================================================

class PayrollEmployeeDetail {
  final String employeeName;
  final String employeeId;
  final double basicSalary;
  final double allowances;
  final double bonus;
  final double companySocialInsurance;
  final double socialInsuranceDeduction;
  final double advanceDeduction;
  final double netSalary;
  final String? salaryAccountId;
  final String? payableAccountId;
  final String? advanceAccountId;

  PayrollEmployeeDetail({
    required this.employeeName,
    required this.employeeId,
    required this.basicSalary,
    this.allowances = 0,
    this.bonus = 0,
    this.companySocialInsurance = 0,
    this.socialInsuranceDeduction = 0,
    this.advanceDeduction = 0,
    required this.netSalary,
    this.salaryAccountId,
    this.payableAccountId,
    this.advanceAccountId,
  });

  Map<String, dynamic> toJson() => {
        'employee_name': employeeName,
        'employee_id': employeeId,
        'basic_salary': basicSalary,
        'allowances': allowances,
        'bonus': bonus,
        'company_social_insurance': companySocialInsurance,
        'social_insurance_deduction': socialInsuranceDeduction,
        'advance_deduction': advanceDeduction,
        'net_salary': netSalary,
        'salary_account_id': salaryAccountId,
        'payable_account_id': payableAccountId,
        'advance_account_id': advanceAccountId,
      };
}

// ============================================================
// 🎯 الخدمة الرئيسية
// ============================================================

class AccountingService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final PeriodService _periodService = PeriodService();
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();

  bool _isLoading = false;
  String? _error;
  final Map<String, String> _codeCache = {};

  final Map<String, String> _baseCurrencyCache = {};
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  bool get isLoading => _isLoading;
  String? get error => _error;

  // ============================================================
  // 🔧 الدوال الأساسية
  // ============================================================

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String? error) {
    _error = error;
    if (error != null) debugPrint('❌ AccountingService: $error');
    notifyListeners();
  }

  void _clearError() => _setError(null);

  double _round2(double v) => double.parse(v.toStringAsFixed(2));

  String _dateToString(DateTime date) {
    return date.toIso8601String().split('T').first;
  }

  bool _isValidFilter(dynamic value) {
    return value != null && value.toString().isNotEmpty;
  }

  // ============================================================
  // 💰 دوال العملات والتحويلات
  // ============================================================

  Future<String> getCompanyBaseCurrency(String companyId) async {
    if (companyId.isEmpty) throw StateError('Company context is required');
    if (_baseCurrencyCache.containsKey(companyId)) {
      return _baseCurrencyCache[companyId]!;
    }

    final settings = await _supabase
        .from('company_settings')
        .select('base_currency_id, base_currency_code')
        .eq('company_id', companyId)
        .maybeSingle();

    String? code = settings?['base_currency_code']?.toString().trim();
    if ((code == null || code.isEmpty) && settings?['base_currency_id'] != null) {
      final currency = await _supabase
          .from('currencies')
          .select('code')
          .eq('id', settings!['base_currency_id'])
          .maybeSingle();
      code = currency?['code']?.toString();
    }

    if (code == null || code.isEmpty) {
      final company = await _supabase
          .from('companies')
          .select('currency_code')
          .eq('id', companyId)
          .maybeSingle();
      code = company?['currency_code']?.toString();
    }

    if (code == null || code.trim().isEmpty) {
      throw StateError('Company base currency is not configured');
    }

    final normalized = code.trim().toUpperCase();
    _baseCurrencyCache[companyId] = normalized;
    return normalized;
  }

  /// Returns transaction-currency units per one company-base-currency unit.
  Future<double> getExchangeRate(
    String companyId,
    String currencyCode, {
    DateTime? effectiveDate,
  }) async {
    final baseCurrencyCode = await getCompanyBaseCurrency(companyId);
    final transactionCode = currencyCode.trim().toUpperCase();
    if (transactionCode == baseCurrencyCode) return 1.0;

    final rate = await _exchangeRateService.getExchangeRateValue(
      fromCurrencyCode: baseCurrencyCode,
      toCurrencyCode: transactionCode,
      companyId: companyId,
      effectiveDate: effectiveDate,
      rateType: 'SPOT',
    );
    if (rate == null || !rate.isFinite || rate <= 0) {
      throw StateError('No valid rate from $baseCurrencyCode to $transactionCode for company $companyId');
    }
    return rate;
  }

  Future<double> getBaseAmount(
    String companyId,
    double amount,
    String currencyCode, {
    DateTime? effectiveDate,
    double? exchangeRate,
  }) async {
    final baseCode = await getCompanyBaseCurrency(companyId);
    final normalizedCurrency = currencyCode.trim().toUpperCase();
    final rate = normalizedCurrency == baseCode
        ? 1.0
        : exchangeRate != null &&
                exchangeRate.isFinite &&
                exchangeRate > 0 &&
                exchangeRate != 1
            ? exchangeRate
            : await getExchangeRate(
                companyId,
                normalizedCurrency,
                effectiveDate: effectiveDate,
              );
    return ExchangeRateMath.toBase(amount, rate);
  }

  Future<Map<String, AccountModel>> _getExchangeDifferenceAccounts(String companyId) async {
    final revenueParent = await getAccountByCode(companyId, '4');
    final expenseParent = await getAccountByCode(companyId, '5');
    if (revenueParent?.id == null || expenseParent?.id == null) {
      throw StateError('Revenue/expense parent accounts are required for FX differences');
    }

    final gain = await getAccountByCode(companyId, '4300') ??
        await _createAccount(
          code: '4300',
          name: 'Foreign Exchange Gain',
          nameAr: 'أرباح فروق العملة',
          type: 'revenue',
          companyId: companyId,
          parentId: revenueParent!.id,
        );
    final loss = await getAccountByCode(companyId, '5600') ??
        await _createAccount(
          code: '5600',
          name: 'Foreign Exchange Loss',
          nameAr: 'خسائر فروق العملة',
          type: 'expense',
          companyId: companyId,
          parentId: expenseParent!.id,
        );
    if (gain?.id == null || loss?.id == null) {
      throw StateError('Could not provision exchange-difference accounts');
    }
    return {'gain': gain!, 'loss': loss!};
  }

  /// Converts a company-base-currency amount to the selected transaction currency.
  double convertBaseToTransaction(double amount, double exchangeRate) =>
      ExchangeRateMath.toTransaction(amount, exchangeRate);

  /// Converts a transaction-currency amount to the company base currency.
  double convertTransactionToBase(double amount, double exchangeRate) =>
      ExchangeRateMath.toBase(amount, exchangeRate);

  /// Legacy direction: base currency -> transaction currency.
  /// Use the explicitly named methods above for new code.
  @Deprecated('Use convertBaseToTransaction or convertTransactionToBase.')
  double convertAmount(double amount, double exchangeRate, String fromCurrency,
      String toCurrency) {
    if (fromCurrency == toCurrency) return amount;
    return convertBaseToTransaction(amount, exchangeRate);
  }

  // ============================================================
  // 📊 شجرة الحسابات (إنشاء واستعلام)
  // ============================================================

  Future<AccountModel?> _createAccount({
    required String code,
    required String name,
    required String nameAr,
    required String type,
    required String companyId,
    String? parentId,
    bool isParent = false,
    bool isContra = false,
  }) async {
    try {
      final existing = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .select()
          .eq('company_id', companyId)
          .eq('code', code)
          .maybeSingle();
      if (existing != null) return AccountModel.fromJson(existing);

      final account = AccountModel(
        code: code,
        name: name,
        nameAr: nameAr,
        type: type,
        companyId: companyId,
        parentId: parentId,
        isParent: isParent,
        isContra: isContra,
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final response = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .insert(account.toJson())
          .select()
          .single();
      return AccountModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ _createAccount($code): $e');
      return null;
    }
  }

  Future<bool> createDefaultChartOfAccounts(String companyId) async {
    try {
      _clearError();

      final salesExists = await getAccountByCode(companyId, '4000');
      if (salesExists != null) {
        debugPrint('✅ شجرة الحسابات موجودة مسبقاً');
        return true;
      }

      debugPrint('🆕 إنشاء شجرة الحسابات الافتراضية...');

      final assets = await _createAccount(
          code: '1',
          name: 'Assets',
          nameAr: '_pdf_dynamic_label_0044'.tr(),
          type: 'asset',
          companyId: companyId,
          isParent: true);
      final currentAssets = await _createAccount(
          code: '11',
          name: 'Current Assets',
          nameAr: '_pdf_dynamic_label_0046'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: assets?.id,
          isParent: true);

      await _createAccount(
          code: '1100',
          name: 'Cash',
          nameAr: 'filter_cash_box'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: currentAssets?.id);
      await _createAccount(
          code: '1110',
          name: 'Bank',
          nameAr: '_pdf_dynamic_label_0058'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: currentAssets?.id);
      await _createAccount(
          code: '1120',
          name: 'Petty Cash',
          nameAr: 'tr_local_525b0f'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: currentAssets?.id);
      await _createAccount(
          code: '1200',
          name: 'Inventory',
          nameAr: 'stockNotifications'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: currentAssets?.id);
      await _createAccount(
          code: '1300',
          name: 'Accounts Receivable',
          nameAr: 'customers'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: currentAssets?.id);
      await _createAccount(
          code: '1400',
          name: 'Prepaid Expenses',
          nameAr: 'tr_local_604dd4'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: currentAssets?.id);

      final fixedAssets = await _createAccount(
          code: '15',
          name: 'Fixed Assets',
          nameAr: '_pdf_dynamic_label_0045'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: assets?.id,
          isParent: true);
      await _createAccount(
          code: '1510',
          name: 'Land',
          nameAr: 'tr_local_28cbe3'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: fixedAssets?.id);
      await _createAccount(
          code: '1520',
          name: 'Buildings',
          nameAr: 'tr_local_f15f46'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: fixedAssets?.id);
      await _createAccount(
          code: '1530',
          name: 'Equipment',
          nameAr: 'tr_local_e4fe6c'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: fixedAssets?.id);
      await _createAccount(
          code: '1540',
          name: 'Vehicles',
          nameAr: 'tr_local_449200'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: fixedAssets?.id);
      await _createAccount(
          code: '1590',
          name: 'Accumulated Depreciation',
          nameAr: 'tr_local_d432ab'.tr(),
          type: 'asset',
          companyId: companyId,
          parentId: fixedAssets?.id,
          isContra: true);

      final liabilities = await _createAccount(
          code: '2',
          name: 'Liabilities',
          nameAr: 'totalLiabilities'.tr(),
          type: 'liability',
          companyId: companyId,
          isParent: true);
      final currentLiabilities = await _createAccount(
          code: '21',
          name: 'Current Liabilities',
          nameAr: '_pdf_dynamic_label_0070'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: liabilities?.id,
          isParent: true);

      await _createAccount(
          code: '2100',
          name: 'Accounts Payable',
          nameAr: 'suppliers'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: currentLiabilities?.id);
      await _createAccount(
          code: '2110',
          name: 'Notes Payable',
          nameAr: 'tr_local_10bc67'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: currentLiabilities?.id);
      await _createAccount(
          code: '2120',
          name: 'Accrued Expenses',
          nameAr: 'tr_local_cde6ca'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: currentLiabilities?.id);
      await _createAccount(
          code: '2130',
          name: 'Salaries Payable',
          nameAr: 'tr_local_72fe1f'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: currentLiabilities?.id);
      await _createAccount(
          code: '2140',
          name: 'Tax Payable',
          nameAr: 'tr_local_4ac394'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: currentLiabilities?.id);
      await _createAccount(
          code: '2145',
          name: 'Input VAT',
          nameAr: 'tr_local_191be3'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: currentLiabilities?.id,
          isContra: true);

      final longTermLiabilities = await _createAccount(
          code: '25',
          name: 'Long-term Liabilities',
          nameAr: '_pdf_dynamic_label_0071'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: liabilities?.id,
          isParent: true);
      await _createAccount(
          code: '2510',
          name: 'Long-term Loans',
          nameAr: 'tr_local_fd5dfe'.tr(),
          type: 'liability',
          companyId: companyId,
          parentId: longTermLiabilities?.id);

      final equity = await _createAccount(
          code: '3',
          name: 'Equity',
          nameAr: '_pdf_dynamic_label_0217'.tr(),
          type: 'equity',
          companyId: companyId,
          isParent: true);
      await _createAccount(
          code: '3100',
          name: 'Capital',
          nameAr: 'tr_local_1cda2c'.tr(),
          type: 'equity',
          companyId: companyId,
          parentId: equity?.id);
      await _createAccount(
          code: '3199',
          name: 'Opening Balance Equity',
          nameAr: 'tr_local_201ce7'.tr(),
          type: 'equity',
          companyId: companyId,
          parentId: equity?.id);
      await _createAccount(
          code: '3200',
          name: 'Retained Earnings',
          nameAr: 'tr_local_9c17b0'.tr(),
          type: 'equity',
          companyId: companyId,
          parentId: equity?.id);
      await _createAccount(
          code: '3300',
          name: 'Drawings',
          nameAr: 'tr_local_bdbcb8'.tr(),
          type: 'equity',
          companyId: companyId,
          parentId: equity?.id,
          isContra: true);
      await _createAccount(
          code: '3400',
          name: 'Current Year Profit/Loss',
          nameAr: 'tr_local_926c18'.tr(),
          type: 'equity',
          companyId: companyId,
          parentId: equity?.id);

      final revenues = await _createAccount(
          code: '4',
          name: 'Revenues',
          nameAr: '_pdf_dynamic_label_0053'.tr(),
          type: 'revenue',
          companyId: companyId,
          isParent: true);
      await _createAccount(
          code: '4000',
          name: 'Sales Revenue',
          nameAr: 'tr_local_7ce176'.tr(),
          type: 'revenue',
          companyId: companyId,
          parentId: revenues?.id);
      await _createAccount(
          code: '4010',
          name: 'Sales Returns',
          nameAr: 'sales_returns'.tr(),
          type: 'revenue',
          companyId: companyId,
          parentId: revenues?.id,
          isContra: true);
      await _createAccount(
          code: '4020',
          name: 'Sales Discounts',
          nameAr: 'tr_local_a3c629'.tr(),
          type: 'revenue',
          companyId: companyId,
          parentId: revenues?.id,
          isContra: true);
      await _createAccount(
          code: '4030',
          name: 'Sales Bonus',
          nameAr: 'tr_local_50b6af'.tr(),
          type: 'revenue',
          companyId: companyId,
          parentId: revenues?.id,
          isContra: true);
      await _createAccount(
          code: '4100',
          name: 'Service Revenue',
          nameAr: 'tr_local_5672e3'.tr(),
          type: 'revenue',
          companyId: companyId,
          parentId: revenues?.id);
      await _createAccount(
          code: '4200',
          name: 'Other Revenue',
          nameAr: 'tr_local_44bc48'.tr(),
          type: 'revenue',
          companyId: companyId,
          parentId: revenues?.id);

      final expenses = await _createAccount(
          code: '5',
          name: 'Expenses',
          nameAr: '_pdf_dynamic_label_0146'.tr(),
          type: 'expense',
          companyId: companyId,
          isParent: true);
      await _createAccount(
          code: '5000',
          name: 'Cost of Goods Sold',
          nameAr: 'tr_local_119188'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5010',
          name: 'Purchase Returns',
          nameAr: 'purchase_returns'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id,
          isContra: true);
      await _createAccount(
          code: '5020',
          name: 'Purchase Bonus',
          nameAr: 'tr_local_f95c69'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id,
          isContra: true);
      await _createAccount(
          code: '5100',
          name: 'Salaries and Wages',
          nameAr: 'tr_local_9c5786'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5200',
          name: 'Rent Expense',
          nameAr: 'tr_local_efa071'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5300',
          name: 'Utilities',
          nameAr: 'tr_local_b1e413'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5400',
          name: 'Office Supplies',
          nameAr: 'tr_local_48deb2'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5500',
          name: 'Maintenance',
          nameAr: 'tr_local_d3ce8e'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5600',
          name: 'Insurance',
          nameAr: 'tr_local_77166a'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5700',
          name: 'Depreciation Expense',
          nameAr: 'tr_local_79ee4f'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5800',
          name: 'Marketing',
          nameAr: 'tr_local_25a6a7'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5900',
          name: 'Other Expenses',
          nameAr: 'tr_local_7a6d57'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '5990',
          name: 'Cash Differences',
          nameAr: 'tr_local_b677da'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '6000',
          name: 'Bonus & Incentives',
          nameAr: 'tr_local_5fe2ab'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '6100',
          name: 'Additional Returns',
          nameAr: 'tr_local_63d632'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '7000',
          name: 'Payroll',
          nameAr: 'tr_local_86cf92'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '7010',
          name: 'Allowances',
          nameAr: 'tr_local_0845fd'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '7020',
          name: 'Employee Deductions',
          nameAr: 'tr_local_53092c'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id,
          isContra: true);
      await _createAccount(
          code: '7030',
          name: 'Social Insurance',
          nameAr: 'social_insurance'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);
      await _createAccount(
          code: '7040',
          name: 'Payroll Expenses',
          nameAr: 'tr_local_b0f505'.tr(),
          type: 'expense',
          companyId: companyId,
          parentId: expenses?.id);

      debugPrint('✅ تم إنشاء شجرة الحسابات بنجاح');
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  static const String _accountsCacheType = 'active_chart_of_accounts';

  Future<List<AccountModel>> _getCachedAccounts(String companyId) async {
    final cached = await _offlineCache.getAll(
      companyId: companyId,
      entityType: _accountsCacheType,
    );
    return cached
        .map((record) => AccountModel.fromJson(record.payload))
        .where((account) => account.isActive)
        .toList()
      ..sort((a, b) => a.code.compareTo(b.code));
  }

  Future<void> _storeAccountsCache(
    String companyId,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    await _offlineCache.replaceScope(
      companyId: companyId,
      entityType: _accountsCacheType,
      records: rows
          .where((row) => row['id'] != null)
          .map((row) => OfflineCacheRecord(
                companyId: companyId,
                entityType: _accountsCacheType,
                entityId: row['id'].toString(),
                payload: row,
                fetchedAt: DateTime.now().toUtc(),
              )),
    );
  }

  Future<List<AccountModel>> getAccounts(String companyId) async {
    final cached = await _getCachedAccounts(companyId);
    if (cached.isNotEmpty) {
      unawaited(_refreshAccountsCache(companyId));
      return cached;
    }
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('code')
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      await _storeAccountsCache(companyId, rows);
      return rows.map(AccountModel.fromJson).toList();
    } catch (error) {
      _setError(error.toString());
      // A timeout or transport error must never erase a previously valid
      // chart. Re-read SQLite in case it was populated during the request.
      return _getCachedAccounts(companyId);
    }
  }

  Future<void> _refreshAccountsCache(String companyId) async {
    const cacheType = 'active_chart_of_accounts';
    try {
      final response = await _supabase.from(SupabaseConfig.tableChartOfAccounts)
          .select().eq('company_id', companyId).eq('is_active', true)
          .order('code').timeout(const Duration(seconds: 5));
      final rows = List<Map<String, dynamic>>.from(response);
      // Never replace a valid offline chart with an empty/partial response.
      if (rows.isEmpty) return;
      await _storeAccountsCache(companyId, rows);
    } catch (error) {
      debugPrint('Offline chart refresh deferred: $error');
    }
  }

  Future<List<AccountModel>> getAccountTree(String companyId) async {
    try {
      final accounts = await getAccounts(companyId);
      final List<AccountModel> tree = [];
      final Map<String, List<AccountModel>> childrenMap = {};
      for (var a in accounts) {
        if (a.parentId != null) {
          childrenMap.putIfAbsent(a.parentId!, () => []).add(a);
        }
      }
      for (var key in childrenMap.keys) {
        childrenMap[key]!.sort((a, b) => a.code.compareTo(b.code));
      }
      for (var a in accounts) {
        if (a.parentId == null) {
          tree.add(a);
          _addChildren(a, childrenMap, tree);
        }
      }
      return tree;
    } catch (e) {
      _setError(e.toString());
      return [];
    }
  }

  void _addChildren(AccountModel parent, Map<String, List<AccountModel>> map,
      List<AccountModel> tree) {
    final children = map[parent.id];
    if (children != null) {
      for (var c in children) {
        tree.add(c);
        _addChildren(c, map, tree);
      }
    }
  }

  Future<AccountModel?> getAccountByCode(String companyId, String code) async {
    final cached = await _getCachedAccounts(companyId);
    for (final account in cached) {
      if (account.code == code) return account;
    }
    try {
      final r = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .select()
          .eq('company_id', companyId)
          .eq('code', code)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      return r == null ? null : AccountModel.fromJson(r);
    } catch (e) {
      _setError(e.toString());
      return null;
    }
  }

  Future<AccountModel?> getAccountById(String id) async {
    try {
      final cached = await _offlineCache.getByEntityId(
        entityType: _accountsCacheType,
        entityId: id,
      );
      if (cached != null) return AccountModel.fromJson(cached.payload);
    } catch (error) {
      debugPrint('Offline account-id lookup deferred: $error');
    }
    try {
      final r = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .select()
          .eq('id', id)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      return r == null ? null : AccountModel.fromJson(r);
    } catch (e) {
      _setError(e.toString());
      return null;
    }
  }

  Future<List<AccountModel>> getParentAccounts(String companyId) async {
    final accounts = await getAccounts(companyId);
    return accounts.where((account) => account.parentId == null).toList()
      ..sort((a, b) => a.code.compareTo(b.code));
  }

  Future<List<AccountModel>> getSubAccounts(
      String companyId, String parentId) async {
    final accounts = await getAccounts(companyId);
    return accounts.where((account) => account.parentId == parentId).toList()
      ..sort((a, b) => a.code.compareTo(b.code));
  }

  Future<AccountModel?> createAccount(AccountModel account) async {
    try {
      final existing = await getAccountByCode(account.companyId, account.code);
      if (existing != null) {
        throw Exception('حساب ${account.code} موجود مسبقاً');
      }

      final response = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .insert(account.toJson())
          .select()
          .single();
      return AccountModel.fromJson(response);
    } catch (e) {
      _setError(e.toString());
      return null;
    }
  }

  Future<AccountModel?> ensureAccountExists({
    required String code,
    required String name,
    required String nameAr,
    required String type,
    required String companyId,
    String? parentId,
    bool isContra = false,
  }) async {
    var acc = await getAccountByCode(companyId, code);
    if (acc != null) return acc;

    return await _createAccount(
      code: code,
      name: name,
      nameAr: nameAr,
      type: type,
      companyId: companyId,
      parentId: parentId,
      isContra: isContra,
    );
  }

  // ============================================================
// 🔗 إنشاء حساب فرعي تلقائي تحت حساب رئيسي
// مثال: parent='1100' → 1101, 1102, 1103...
// ============================================================
  Future<AccountModel?> createNextSubAccount({
    required String companyId,
    required String parentCode,
    required String name,
    required String nameAr,
    required String type,
  }) async {
    try {
      // 1) احصل على الحساب الرئيسي
      final parent = await getAccountByCode(companyId, parentCode);
      if (parent == null) {
        debugPrint('❌ Parent account $parentCode not found');
        return null;
      }

      // 2) تأكد أنه is_parent = true
      if (parent.isParent != true) {
        await _supabase.from('chart_of_accounts').update({
          'is_parent': true,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', parent.id!);
      }

      // 3) احصل على الأشقاء (الموجودين تحت نفس parent)
      final siblings = await _supabase
          .from('chart_of_accounts')
          .select('code')
          .eq('company_id', companyId)
          .eq('parent_id', parent.id!);

      final existingCodes = <int>{};
      for (final row in siblings) {
        final n = int.tryParse(row['code']?.toString() ?? '');
        if (n != null) existingCodes.add(n);
      }

      // 4) ابحث عن أول كود متاح
      final parentNum = int.tryParse(parentCode) ?? 0;
      int next = parentNum + 1;
      while (existingCodes.contains(next)) {
        next++;
      }
      final nextCode = next.toString();

      // 5) أنشئ الحساب
      final newAccount = await _createAccount(
        code: nextCode,
        name: name,
        nameAr: nameAr,
        type: type,
        companyId: companyId,
        parentId: parent.id,
        isParent: false,
        isContra: false,
      );

      if (newAccount != null) {
        debugPrint('✅ Sub-account created: $nextCode - $nameAr');
      }
      return newAccount;
    } catch (e) {
      debugPrint('❌ createNextSubAccount: $e');
      return null;
    }
  }
  // ============================================================
  // 🎯 دوال مساعدة لجلب حسابات محددة وصناديق
  // ============================================================

  Future<AccountModel?> getCashAccount(String cId) async =>
      await getAccountByCode(cId, '1100');
  Future<AccountModel?> getBankAccount(String cId) async =>
      await getAccountByCode(cId, '1110');
  Future<AccountModel?> getInventoryAccount(String cId) async =>
      await getAccountByCode(cId, '1200');
  Future<AccountModel?> getCustomersAccount(String cId) async =>
      await getAccountByCode(cId, '1300');
  Future<AccountModel?> getSuppliersAccount(String cId) async =>
      await getAccountByCode(cId, '2100');
  Future<AccountModel?> getSalesAccount(String cId) async =>
      await getAccountByCode(cId, '4000');
  Future<AccountModel?> getSalesReturnsAccount(String cId) async =>
      await getAccountByCode(cId, '4010');
  Future<AccountModel?> getSalesDiscountsAccount(String cId) async =>
      await getAccountByCode(cId, '4020');
  Future<AccountModel?> getSalesBonusAccount(String cId) async =>
      await getAccountByCode(cId, '4030');
  Future<AccountModel?> getPurchaseBonusAccount(String cId) async =>
      await getAccountByCode(cId, '5020');
  Future<AccountModel?> getCOGSAccount(String cId) async =>
      await getAccountByCode(cId, '5000');
  Future<AccountModel?> getPurchaseReturnsAccount(String cId) async =>
      await getAccountByCode(cId, '5010');
  Future<AccountModel?> getCapitalAccount(String cId) async =>
      await getAccountByCode(cId, '3100');
  Future<AccountModel?> getOpeningBalanceAccount(String cId) async =>
      await getAccountByCode(cId, '3199');
  Future<AccountModel?> getTaxPayableAccount(String cId) async =>
      await getAccountByCode(cId, '2140');
  Future<AccountModel?> getInputVATAccount(String cId) async =>
      await getAccountByCode(cId, '2145');
  Future<AccountModel?> getCashDiffAccount(String cId) async =>
      await getAccountByCode(cId, '5990');
  Future<AccountModel?> getBonusAccount(String cId) async =>
      await getAccountByCode(cId, '6000');
  Future<AccountModel?> getPayrollAccount(String cId) async =>
      await getAccountByCode(cId, '7000');
  Future<AccountModel?> getAllowancesAccount(String cId) async =>
      await getAccountByCode(cId, '7010');
  Future<AccountModel?> getDeductionsAccount(String cId) async =>
      await getAccountByCode(cId, '7020');
  Future<AccountModel?> getSocialInsuranceAccount(String cId) async =>
      await getAccountByCode(cId, '7030');
  Future<AccountModel?> getSalariesPayableAccount(String cId) async =>
      await getAccountByCode(cId, '2130');

  // ✅ دالة جلب الحساب المحاسبي الخاص بصندوق محدد
  Future<AccountModel?> getAccountForCashBox(
      String cashBoxId, String companyId) async {
    try {
      final box = await _supabase
          .from('cash_boxes')
          .select('account_id')
          .eq('id', cashBoxId)
          .maybeSingle();

      if (box != null && box['account_id'] != null) {
        return await getAccountById(box['account_id']);
      }
      return await getCashAccount(companyId);
    } catch (e) {
      debugPrint('❌ Error getting account for cash box: $e');
      return await getCashAccount(companyId);
    }
  }

  Future<String?> getCodeByAccountId(String accountId) async {
    if (_codeCache.containsKey(accountId)) return _codeCache[accountId];
    final account = await getAccountById(accountId);
    if (account != null) {
      _codeCache[accountId] = account.code;
      return account.code;
    }
    return null;
  }

  Future<bool> deleteAccount(String id, {String? deletedBy}) async {
    try {
      final d = await _supabase
          .from(SupabaseConfig.tableJournalDetails)
          .select()
          .eq('account_id', id)
          .limit(1);
      if (d.isNotEmpty) throw Exception('tr_local_10ee0a'.tr());
      final s = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .select()
          .eq('parent_id', id)
          .eq('is_active', true)
          .limit(1);
      if (s.isNotEmpty) throw Exception('tr_local_3e6419'.tr());
      await _supabase.from(SupabaseConfig.tableChartOfAccounts).update({
        'is_active': false,
        'updated_at': DateTime.now().toIso8601String(),
        'deleted_by': deletedBy,
        'deleted_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  // ============================================================
  // 💰 تسجيل القيود المحاسبية - التعديل الجوهري
  // ============================================================

  Future<Map<String, dynamic>> queueJournalEntry({
    required String companyId, required String userId, required DateTime date,
    required String description, String? reference,
    required List<JournalDetailModel> details, required String periodId,
    required String idempotencyKey, String? entryType, String? currency,
    double exchangeRate = 1, String? cashBoxId, String? costCenterId, String? branchId,
  }) async {
    if (periodId.trim().isEmpty) return {'success': false, 'error': 'لا يمكن حفظ القيد دون فترة مالية محفوظة محلياً.'};
    if (userId.trim().isEmpty) return {'success': false, 'error': 'تعذر التحقق من هوية المستخدم لحفظ القيد محلياً.'};
    final deviceId = await OfflineDatabase.instance.getOrCreateDeviceId();
    final documentId = newOfflineOperationId();
    final payload = <String, dynamic>{
      'company_id': companyId, 'period_id': periodId, 'date': _dateToString(date),
      'description': description, 'reference': reference, 'created_by': userId,
      'entry_type': entryType ?? 'MANUAL',
      'details': details.map((detail) => <String, dynamic>{
        ...detail.toJsonForRPC(),
        if (detail.account != null) 'account': detail.account!.toJson(),
      }).toList(),
      'currency_code': (currency ?? 'YER').trim().toUpperCase(),
      'exchange_rate': exchangeRate, 'cash_box_id': cashBoxId,
      'cost_center_id': costCenterId, 'branch_id': branchId,
      'idempotency_key': idempotencyKey,
    };
    final saved = await OfflineDocumentRepository().saveQueuedDocument(
      documentType: 'journal_entry', operationType: 'journal_entry.create',
      companyId: companyId, userId: userId, deviceId: deviceId,
      branchId: branchId, documentId: documentId,
      localNumber: 'LOCAL-${DateTime.now().microsecondsSinceEpoch}',
      payload: payload);
    return {'success': true, 'queued': true, 'entry_id': saved.documentId,
      'entry_number': saved.localNumber, 'operation_id': saved.operationId};
  }

  Future<Map<String, dynamic>> postJournalEntry({
    required String companyId,
    required DateTime date,
    required String description,
    String? reference,
    String? createdBy,
    required List<JournalDetailModel> details,
    String? entryType,
    String? periodId,
    String? currency,
    double exchangeRate = 1.0,
    String? cashBoxId,
    String? costCenterId,
    String? branchId,
    String? partyId,
    String? idempotencyKey, // ✅ String? بدل String
  }) async {
    try {
      _setLoading(true);
      _clearError();

      // 1) فترة مالية
      String? finalPeriodId = periodId;
      if (finalPeriodId == null) {
        final period = await _periodService.getOrCreatePeriod(
          companyId: companyId,
          date: date,
          autoCreate: true,
          autoOpenClosed: entryType == 'CLOSING',
        );
        if (period == null) {
          _setLoading(false);
          return {
            'success': false,
            'error': 'tr_local_ce3b2e'.tr()
          };
        }
        finalPeriodId = period.id;
      }

      // 2) توليد idempotencyKey افتراضي
      final finalIdempotencyKey = idempotencyKey ??
          'entry:$companyId:${DateTime.now().microsecondsSinceEpoch}';

      // 3) Route journal writes through the existing atomic, idempotent RPC.
      // The database validates tenant/actor/branch access and commits the
      // journal header and detail lines in one transaction.
      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        _setLoading(false);
        return {'success': false, 'error': 'tr_local_ce3b2e'.tr()};
      }

      final journalCurrency =
          (currency ?? await getCompanyBaseCurrency(companyId)).trim().toUpperCase();
      // Bound the online attempt so a disconnected or captive network
      // transitions promptly to the caller's durable SQLite outbox path.
      final rawResult = await _supabase.rpc(
        'post_journal_entry_v3',
        params: {
          'p_company_id': companyId,
          'p_period_id': finalPeriodId,
          'p_date': date.toIso8601String().split('T').first,
          'p_description': description,
          'p_reference': reference,
          'p_created_by': (createdBy == null || createdBy.trim().isEmpty)
              ? null
              : createdBy,
          'p_entry_type': entryType ?? 'MANUAL',
          'p_details': details.map((detail) => detail.toJsonForRPC()).toList(),
          'p_currency_code': journalCurrency,
          'p_exchange_rate': exchangeRate,
          'p_cash_box_id': cashBoxId,
          'p_cost_center_id': costCenterId,
          'p_branch_id': branchId,
          'p_party_id': partyId,
          'p_idempotency_key': finalIdempotencyKey,
        },
      ).timeout(const Duration(seconds: 4));

      final result = Map<String, dynamic>.from(rawResult as Map);
      _setLoading(false);
      if (result['success'] == true) {
        return {
          'success': true,
          'entry_id': result['entry_id'],
          'entry_number': result['entry_number'],
          'duplicate': result['duplicate'] == true,
        };
      }
      return {
        'success': false,
        'error': result['error'] ?? 'tr_local_ce3b2e'.tr(),
      };
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return {'success': false, 'error': e.toString()};
    }
  }
// ============================================================
// 💰 دوال الصناديق (تم حذف updateCashBoxBalance و recordCashBoxTransaction)
// ============================================================

  String _getSourceTypeLabel(String sourceType) {
    switch (sourceType) {
      case 'pos':
        return '_pdf_fragment_0199'.tr();
      case 'sales':
        return 'tr_local_97ee58'.tr();
      case 'online':
        return 'tr_local_45bfe6'.tr();
      case 'mobile':
        return 'tr_local_41a69c'.tr();
      case 'wholesale':
        return 'tr_local_d431f1'.tr();
      default:
        return '_pdf_dynamic_label_0158'.tr();
    }
  }

  Future<String?> getDefaultCashBoxId(String companyId,
      {String? branchId}) async {
    try {
      var query = _supabase
          .from('cash_boxes')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_default', true)
          .eq('is_active', true)
          .eq('is_closed', false)
          .eq('is_deleted', false);

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }

      final response = await query.maybeSingle();
      return response?['id'] as String?;
    } catch (e) {
      debugPrint('❌ Error getting default cash box: $e');
      return null;
    }
  }

  Future<bool> validateCashBox(String cashBoxId, String companyId) async {
    try {
      final response = await _supabase
          .from('cash_boxes')
          .select('id, is_active, is_closed')
          .eq('id', cashBoxId)
          .eq('company_id', companyId)
          .eq('is_deleted', false)
          .maybeSingle();

      if (response == null) return false;
      if (response['is_active'] != true) return false;
      if (response['is_closed'] == true) return false;

      return true;
    } catch (e) {
      debugPrint('❌ Error validating cash box: $e');
      return false;
    }
  }

// ============================================================
// 🏭 سندات القبض والصرف - مع التوجيه الصحيح للصندوق (محدثة ومصلحة)
// ============================================================

  Future<Map<String, dynamic>> postReceiptVoucher({
    required String companyId,
    required String voucherNumber,
    required DateTime date,
    required double amount,
    required String createdBy,
    String? accountId,
    String? partyId,
    String? partyType,
    String? invoiceNumber,
    String? description,
    String? paymentMethod,
    String? currency,
    double exchangeRate = 1.0,
    String? cashBoxId,
    String? periodId, // ✅ تم إضافة فترة الترحيل
    String? idempotencyKey,
    double? cashBaseAmount,
  }) async {
    final baseCurrencyCode = await getCompanyBaseCurrency(companyId);
    final resolvedCurrency = (currency ?? baseCurrencyCode).trim().toUpperCase();
    String? finalCashBoxId = cashBoxId;
    finalCashBoxId ??= await getDefaultCashBoxId(companyId);
    if (finalCashBoxId != null) {
      final isValid = await validateCashBox(finalCashBoxId, companyId);
      if (!isValid) {
        return {'success': false, 'error': 'tr_local_826757'.tr()};
      }
    }

    // ✅ جلب الحساب المخصص للصندوق
    AccountModel? cash;
    if (finalCashBoxId != null) {
      cash = await getAccountForCashBox(finalCashBoxId, companyId);
    } else {
      cash = await getCashAccount(companyId);
    }

    final bank = await getBankAccount(companyId);
    final customersAcc = await getCustomersAccount(companyId);
    final suppliersAcc = await getSuppliersAccount(companyId);
    final details = <JournalDetailModel>[];

    final baseAmount = await getBaseAmount(companyId, amount, resolvedCurrency, effectiveDate: date, exchangeRate: exchangeRate);
    final cashAmountBase = cashBaseAmount ?? baseAmount;

    // ✅ سطر الصندوق النقدي (المدين) - cashBoxId فقط هنا
    if (paymentMethod == 'bank' && bank != null) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: bank.id!,
        debit: cashAmountBase,
        credit: 0,
        description: 'إيداع بنكي - $voucherNumber',
        cashBoxId: null, // ✅ البنك لا يخص الصندوق
      ));
    } else if (cash != null) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: cash.id!,
        debit: cashAmountBase,
        credit: 0,
        description: 'قبض نقدي - $voucherNumber',
        cashBoxId: finalCashBoxId, // ✅ فقط هنا
      ));
    } else {
      return {'success': false, 'error': 'tr_local_e96efb'.tr()};
    }

    // ✅ سطر العميل/المورد/الحساب (الدائن) - cashBoxId = null
    // 🛠️ تم إصلاح الشرط: يكفي وجود partyId للترحيل كدفعة مقدمة أو مرتبطة بفاتورة
    if (partyId != null) {
      String invoiceText = invoiceNumber != null
          ? ' - فاتورة $invoiceNumber'
          : 'tr_local_6d19ac'.tr();

      if (partyType == 'supplier' && suppliersAcc != null) {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: suppliersAcc.id!,
          partyId: partyId,
          partyType: 'supplier',
          debit: 0,
          credit: baseAmount,
          description: description ?? 'دفعة مستردة من مورد$invoiceText',
          cashBoxId: null, // ✅
        ));
      } else if (customersAcc != null) {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: customersAcc.id!,
          partyId: partyId,
          partyType: 'customer',
          debit: 0,
          credit: baseAmount,
          description: description ?? 'دفعة من عميل$invoiceText',
          cashBoxId: null, // ✅
        ));
      } else {
        return {'success': false, 'error': 'tr_local_da3b6c'.tr()};
      }
    } else if (accountId != null) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: accountId,
        debit: 0,
        credit: baseAmount,
        description: description ?? 'سند قبض $voucherNumber',
        cashBoxId: null, // ✅
      ));
    } else {
      return {
        'success': false,
        'error': 'tr_local_7212e7'.tr()
      };
    }

    final receiptDifference = cashAmountBase - baseAmount;
    if (receiptDifference.abs() >= 0.005) {
      final fxAccounts = await _getExchangeDifferenceAccounts(companyId);
      if (receiptDifference > 0) {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: fxAccounts['gain']!.id!,
          debit: 0,
          credit: receiptDifference,
          description: 'ربح فروق عملة - $voucherNumber',
        ));
      } else {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: fxAccounts['loss']!.id!,
          debit: receiptDifference.abs(),
          credit: 0,
          description: 'خسارة فروق عملة - $voucherNumber',
        ));
      }
    }

    return await postJournalEntry(
      companyId: companyId,
      date: date,
      description: description ??
          'سند قبض $voucherNumber${resolvedCurrency != baseCurrencyCode ? ' ($resolvedCurrency)' : ''}',
      reference: voucherNumber,
      createdBy: createdBy,
      details: details,
      entryType: 'MANUAL',
      currency: await getCompanyBaseCurrency(companyId),
      exchangeRate: 1.0,
      cashBoxId: finalCashBoxId,
      periodId: periodId, // ✅ إرسال فترة الترحيل
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Map<String, dynamic>> postPaymentVoucher({
    required String companyId,
    required String voucherNumber,
    required DateTime date,
    required double amount,
    required String createdBy,
    String? accountId,
    String? partyId,
    String? partyType,
    String? purchaseNumber,
    String? description,
    String? paymentMethod,
    String? currency,
    double exchangeRate = 1.0,
    String? cashBoxId,
    String? periodId, // ✅ تم إضافة فترة الترحيل
    String? idempotencyKey,
    double? cashBaseAmount,
  }) async {
    final baseCurrencyCode = await getCompanyBaseCurrency(companyId);
    final resolvedCurrency = (currency ?? baseCurrencyCode).trim().toUpperCase();
    String? finalCashBoxId = cashBoxId;
    finalCashBoxId ??= await getDefaultCashBoxId(companyId);
    if (finalCashBoxId != null) {
      final isValid = await validateCashBox(finalCashBoxId, companyId);
      if (!isValid) {
        return {'success': false, 'error': 'tr_local_826757'.tr()};
      }
    }

    // ✅ جلب الحساب المخصص للصندوق
    AccountModel? cash;
    if (finalCashBoxId != null) {
      cash = await getAccountForCashBox(finalCashBoxId, companyId);
    } else {
      cash = await getCashAccount(companyId);
    }

    final bank = await getBankAccount(companyId);
    final suppliersAcc = await getSuppliersAccount(companyId);
    final customersAcc = await getCustomersAccount(companyId);
    final details = <JournalDetailModel>[];

    final baseAmount = await getBaseAmount(companyId, amount, resolvedCurrency, effectiveDate: date);
    final cashAmountBase = cashBaseAmount ?? baseAmount;

    // ✅ سطر العميل/المورد/الحساب (المدين) - cashBoxId = null
    // 🛠️ تم إصلاح الشرط: السماح بالدفعات المقدمة للموردين بدون رقم فاتورة شراء
    if (partyId != null) {
      String purchaseText = purchaseNumber != null
          ? ' - فاتورة $purchaseNumber'
          : 'tr_local_6d19ac'.tr();

      if (partyType == 'customer' && customersAcc != null) {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: customersAcc.id!,
          partyId: partyId,
          partyType: 'customer',
          debit: baseAmount,
          credit: 0,
          description: description ?? 'دفعة مستردة لعميل$purchaseText',
          cashBoxId: null, // ✅
        ));
      } else if (suppliersAcc != null) {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: suppliersAcc.id!,
          partyId: partyId,
          partyType: 'supplier',
          debit: baseAmount,
          credit: 0,
          description: description ?? 'دفعة لمورد$purchaseText',
          cashBoxId: null, // ✅
        ));
      } else {
        return {'success': false, 'error': 'tr_local_2f0400'.tr()};
      }
    } else if (accountId != null) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: accountId,
        debit: baseAmount,
        credit: 0,
        description: description ?? 'سند صرف $voucherNumber',
        cashBoxId: null, // ✅
      ));
    } else {
      return {
        'success': false,
        'error': 'tr_local_2dab5e'.tr()
      };
    }

    // The settlement liability/receivable is in the document currency;
    // the cash line is in the actual tender currency.
    // Post the realized FX difference to dedicated gain/loss accounts.
    final paymentDifference = baseAmount - cashAmountBase;
    if (paymentDifference.abs() >= 0.005) {
      final fxAccounts = await _getExchangeDifferenceAccounts(companyId);
      if (paymentDifference > 0) {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: fxAccounts['gain']!.id!,
          debit: 0,
          credit: paymentDifference,
          description: 'ربح فروق عملة - $voucherNumber',
        ));
      } else {
        details.add(JournalDetailModel(
          entryId: '',
          accountId: fxAccounts['loss']!.id!,
          debit: paymentDifference.abs(),
          credit: 0,
          description: 'خسارة فروق عملة - $voucherNumber',
        ));
      }
    }

    // ✅ سطر الصندوق النقدي (الدائن) - cashBoxId فقط هنا
    if (paymentMethod == 'bank' && bank != null) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: bank.id!,
        debit: 0,
        credit: cashAmountBase,
        description: 'صرف بنكي - $voucherNumber',
        cashBoxId: null, // ✅ البنك لا يخص الصندوق
      ));
    } else if (cash != null) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: cash.id!,
        debit: 0,
        credit: cashAmountBase,
        description: 'صرف نقدي - $voucherNumber',
        cashBoxId: finalCashBoxId, // ✅ فقط هنا
      ));
    } else {
      return {'success': false, 'error': 'tr_local_e96efb'.tr()};
    }

    return await postJournalEntry(
      companyId: companyId,
      date: date,
      description: description ??
          'سند صرف $voucherNumber${resolvedCurrency != baseCurrencyCode ? ' ($resolvedCurrency)' : ''}',
      reference: voucherNumber,
      createdBy: createdBy,
      details: details,
      entryType: 'MANUAL',
      currency: await getCompanyBaseCurrency(companyId),
      exchangeRate: 1.0,
      cashBoxId: finalCashBoxId,
      periodId: periodId, // ✅ إرسال فترة الترحيل
      idempotencyKey: idempotencyKey,
    );
  }
// ============================================================
// 🏭 فواتير الشراء - الاستحقاق الشامل والصناديق
// ============================================================

  Future<Map<String, dynamic>> postPurchaseInvoice({
    required String companyId,
    required String invoiceNumber,
    required DateTime date,
    required double amount,
    required String createdBy,
    String? supplierName,
    String? partyId,
    String? paymentMethod,
    String? currency,
    double exchangeRate = 1.0,
    String? cashBoxId,
    String? idempotencyKey,
  }) async {
    final baseCurrencyCode = await getCompanyBaseCurrency(companyId);
    final resolvedCurrency = (currency ?? baseCurrencyCode).trim().toUpperCase();
    String? finalCashBoxId = cashBoxId;
    finalCashBoxId ??= await getDefaultCashBoxId(companyId);
    if (finalCashBoxId != null) {
      final isValid = await validateCashBox(finalCashBoxId, companyId);
      if (!isValid) {
        return {'success': false, 'error': 'tr_local_826757'.tr()};
      }
    }

    // ✅ جلب الحساب المخصص للصندوق
    AccountModel? cash;
    if (finalCashBoxId != null) {
      cash = await getAccountForCashBox(finalCashBoxId, companyId);
    } else {
      cash = await getCashAccount(companyId);
    }
    final bank = await getBankAccount(companyId);
    final supp = await getSuppliersAccount(companyId);
    final inv = await getInventoryAccount(companyId);
    if (inv == null) {
      return {'success': false, 'error': 'tr_local_034d83'.tr()};
    }
    if (supp == null) {
      return {'success': false, 'error': 'tr_local_b85964'.tr()};
    }

    final baseAmount = await getBaseAmount(companyId, amount, resolvedCurrency, effectiveDate: date, exchangeRate: exchangeRate);
    final details = <JournalDetailModel>[];

    // ✅ إثبات الذمة دائماً - cashBoxId = null
    details.add(JournalDetailModel(
        entryId: '',
        accountId: supp.id!,
        partyId: partyId,
        partyType: partyId != null ? 'supplier' : null,
        cashBoxId: null, // ✅
        debit: 0,
        credit: baseAmount,
        description: supplierName ?? 'مورد - $invoiceNumber'));

    // ✅ إثبات المخزون - cashBoxId = null
    details.add(JournalDetailModel(
        entryId: '',
        accountId: inv.id!,
        debit: baseAmount,
        credit: 0,
        cashBoxId: null, // ✅
        description: 'شراء - $invoiceNumber'));

    // ✅ السداد اللحظي - التوجيه الصحيح للصندوق
    if (paymentMethod == 'cash' || paymentMethod == 'bank') {
      final paymentAcc = paymentMethod == 'cash' ? cash : bank;
      if (paymentAcc == null) {
        return {'success': false, 'error': 'tr_local_e96efb'.tr()};
      }

      // ✅ سداد المورد - cashBoxId = null
      details.add(JournalDetailModel(
        entryId: '',
        accountId: supp.id!,
        partyId: partyId,
        partyType: partyId != null ? 'supplier' : null,
        debit: baseAmount,
        credit: 0,
        cashBoxId: null, // ✅
        description: 'سداد لحظي - $invoiceNumber',
      ));

      // ✅ سطر الدفع النقدي - cashBoxId فقط هنا
      details.add(JournalDetailModel(
        entryId: '',
        accountId: paymentAcc.id!,
        partyId: partyId,
        partyType: partyId != null ? 'supplier' : null,
        cashBoxId:
            paymentMethod == 'cash' ? finalCashBoxId : null, // ✅ فقط للنقد
        debit: 0,
        credit: baseAmount,
        description: 'صرف سداد - $invoiceNumber',
      ));
    }

    return await postJournalEntry(
      companyId: companyId,
      date: date,
      description:
          'فاتورة شراء $invoiceNumber${resolvedCurrency != baseCurrencyCode ? ' ($resolvedCurrency)' : ''}',
      reference: invoiceNumber,
      createdBy: createdBy,
      details: details,
      entryType: 'MANUAL',
      currency: await getCompanyBaseCurrency(companyId),
      exchangeRate: 1.0,
      cashBoxId: finalCashBoxId,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Map<String, dynamic>> postPurchaseInvoiceAdvanced({
    required PurchaseModel purchase,
    required String userId,
    String? supplierName,
    String? periodId,
    String? cashBoxId,
    String? idempotencyKey,
  }) async {
    final cId = purchase.companyId!;
    final details = <JournalDetailModel>[];

    String? finalCashBoxId = cashBoxId;
    finalCashBoxId ??= await getDefaultCashBoxId(cId);
    if (finalCashBoxId != null) {
      final isValid = await validateCashBox(finalCashBoxId, cId);
      if (!isValid) {
        return {'success': false, 'error': 'tr_local_826757'.tr()};
      }
    }

    final netAmount = purchase.totalAmount -
        purchase.taxAmount +
        purchase.discountAmount +
        purchase.bonusAmount;

    final purchaseRate = purchase.exchangeRate;
    if (!purchaseRate.isFinite || purchaseRate <= 0) {
      return {'success': false, 'error': 'سعر الصرف المحفوظ في فاتورة الشراء غير صالح'};
    }
    final baseNetAmount = netAmount / purchaseRate;
    final baseTaxAmount = purchase.taxAmount / purchaseRate;
    final baseDiscountAmount = purchase.discountAmount / purchaseRate;
    final baseBonusAmount = purchase.bonusAmount / purchaseRate;
    final baseTotalAmount = purchase.totalAmount / purchaseRate;

    final invAcc = await getInventoryAccount(cId);
    final suppAcc = await getSuppliersAccount(cId);

    if (invAcc == null) {
      return {'success': false, 'error': 'tr_local_034d83'.tr()};
    }
    if (suppAcc == null) {
      return {'success': false, 'error': 'tr_local_14fcba'.tr()};
    }

    // 1️⃣ إثبات الذمة دائماً على المورد - cashBoxId = null
    details.add(JournalDetailModel(
      entryId: '',
      accountId: suppAcc.id!,
      partyId: purchase.partyId,
      partyType: purchase.partyId != null ? 'supplier' : null,
      cashBoxId: null, // ✅
      debit: 0,
      credit: baseTotalAmount,
      description: supplierName ?? 'فاتورة شراء ${purchase.purchaseNumber}',
    ));

    // 2️⃣ إثبات الأصول والمصروفات - cashBoxId = null
    details.add(JournalDetailModel(
      entryId: '',
      accountId: invAcc.id!,
      debit: baseNetAmount,
      credit: 0,
      cashBoxId: null, // ✅
      description:
          'مشتريات ${purchase.purchaseNumber}${!purchase.isBaseCurrency ? ' (${purchase.formattedBaseAmount})' : ''}',
    ));

    if (purchase.taxAmount > 0) {
      final v = await getInputVATAccount(cId);
      if (v != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: v.id!,
            debit: baseTaxAmount,
            credit: 0,
            cashBoxId: null, // ✅
            description: 'tr_local_191be3'.tr()));
      }
    }

    // 3️⃣ إثبات الإيرادات العكسية - cashBoxId = null
    if (purchase.bonusAmount > 0) {
      final bonusAcc = await getPurchaseBonusAccount(cId);
      if (bonusAcc != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: bonusAcc.id!,
            debit: 0,
            credit: baseBonusAmount,
            cashBoxId: null, // ✅
            description: 'tr_local_069ce9'.tr()));
      }
    }

    if (purchase.discountAmount > 0) {
      final r = await getPurchaseReturnsAccount(cId);
      if (r != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: r.id!,
            debit: 0,
            credit: baseDiscountAmount,
            cashBoxId: null, // ✅
            description: 'tr_local_03989d'.tr()));
      }
    }

    // 4️⃣ السداد اللحظي - التوجيه الصحيح للصندوق
    if (purchase.paymentMethod == 'cash' || purchase.paymentMethod == 'bank') {
      AccountModel? paymentAcc;
      if (purchase.paymentMethod == 'cash') {
        paymentAcc = finalCashBoxId != null
            ? await getAccountForCashBox(finalCashBoxId, cId)
            : await getCashAccount(cId);
      } else {
        paymentAcc = await getBankAccount(cId);
      }

      if (paymentAcc == null) {
        return {'success': false, 'error': 'tr_local_e96efb'.tr()};
      }

      // ✅ سداد المورد - cashBoxId = null
      details.add(JournalDetailModel(
        entryId: '',
        accountId: suppAcc.id!,
        partyId: purchase.partyId,
        partyType: purchase.partyId != null ? 'supplier' : null,
        debit: baseTotalAmount,
        credit: 0,
        cashBoxId: null, // ✅
        description: 'سداد لحظي - فاتورة شراء ${purchase.purchaseNumber}',
      ));

      // ✅ سطر الدفع النقدي - cashBoxId فقط هنا
      details.add(JournalDetailModel(
        entryId: '',
        accountId: paymentAcc.id!,
        partyId: purchase.partyId,
        partyType: purchase.partyId != null ? 'supplier' : null,
        cashBoxId:
            purchase.paymentMethod == 'cash' ? finalCashBoxId : null, // ✅
        debit: 0,
        credit: baseTotalAmount,
        description: 'صرف سداد - فاتورة شراء ${purchase.purchaseNumber}',
      ));
    }

    return await postJournalEntry(
      companyId: cId,
      date: purchase.date,
      description:
          'ترحيل فاتورة شراء ${purchase.purchaseNumber}${!purchase.isBaseCurrency ? ' (${purchase.currency})' : ''}',
      reference: purchase.purchaseNumber,
      createdBy: userId,
      details: details,
      entryType: 'MANUAL',
      periodId: periodId,
      currency: await getCompanyBaseCurrency(cId),
      exchangeRate: 1.0,
      cashBoxId: finalCashBoxId,
      idempotencyKey: idempotencyKey,
    );
  }
// ============================================================
// 🏭 فواتير البيع - الاستحقاق الشامل والصناديق
// ============================================================

  Future<Map<String, dynamic>> postSalesInvoiceAdvanced({
    required SalesInvoiceModel invoice,
    required String userId,
    String? customerName,
    String? periodId,
    String? cashBoxId,
    String? idempotencyKey,
  }) async {
    return postSalesEntry(
      companyId: invoice.companyId!,
      documentNumber: invoice.invoiceNumber,
      date: invoice.date,
      totalAmount: invoice.totalAmount,
      taxAmount: invoice.taxAmount,
      discountAmount: invoice.discountAmount,
      bonusAmount: 0,
      paymentMethod: invoice.paymentMethod,
      sourceType: 'sales',
      createdBy: userId,
      customerName: customerName,
      customerId: invoice.partyId,
      currency: invoice.currency,
      exchangeRate: invoice.exchangeRate,
      cashBoxId: cashBoxId,
      periodId: periodId,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Map<String, dynamic>> postSalesEntry({
    required String companyId,
    required String documentNumber,
    required DateTime date,
    required double totalAmount,
    required double taxAmount,
    required double discountAmount,
    required double bonusAmount,
    required String paymentMethod,
    required String sourceType,
    required String createdBy,
    String? customerName,
    String? customerId,
    List<Map<String, dynamic>>? items,
    Map<String, dynamic>? additionalData,
    String? currency,
    double? exchangeRate,
    String? cashBoxId,
    String? costCenterId,
    String? periodId,
    String? idempotencyKey,
  }) async {
    if (sourceType.toLowerCase() == 'pos') {
      return {
        'success': false,
        'error': 'ترحيل POS المنفصل معطّل؛ استخدم create_pos_transaction_full_v2 الذري.',
      };
    }
    try {
      String? finalCashBoxId = cashBoxId;
      finalCashBoxId ??= await getDefaultCashBoxId(companyId);
      if (finalCashBoxId != null) {
        final isValid = await validateCashBox(finalCashBoxId, companyId);
        if (!isValid) {
          return {'success': false, 'error': 'tr_local_826757'.tr()};
        }
      }

      final bank = await getBankAccount(companyId);
      final customers = await getCustomersAccount(companyId);
      final sales = await getSalesAccount(companyId);
      final discount = await getSalesDiscountsAccount(companyId);
      final bonus = await getSalesBonusAccount(companyId);
      final tax = await getTaxPayableAccount(companyId);
      final inventory = await getInventoryAccount(companyId);
      final cogs = await getCOGSAccount(companyId);

      if (sales == null) {
        return {'success': false, 'error': 'tr_local_63ab2c'.tr()};
      }
      if (customers == null) {
        return {'success': false, 'error': 'tr_local_15e265'.tr()};
      }

      // Resolve the invoice's transaction-currency quote against this tenant's base.
      final baseCurrencyCode = await getCompanyBaseCurrency(companyId);
      final resolvedCurrency = (currency ?? baseCurrencyCode).trim().toUpperCase();
      final suppliedRate =
          (additionalData?['exchangeRate'] as num?)?.toDouble() ?? exchangeRate;
      final invoiceRate = resolvedCurrency == baseCurrencyCode
          ? 1.0
          : suppliedRate != null && suppliedRate.isFinite && suppliedRate > 0 && suppliedRate != 1
              ? suppliedRate
              : await getExchangeRate(companyId, resolvedCurrency, effectiveDate: date);
      if (!invoiceRate.isFinite || invoiceRate <= 0) {
        throw StateError('سعر الصرف المحفوظ في الفاتورة غير صالح');
      }
      final baseTotal = _round2(totalAmount / invoiceRate);
      final baseTax = _round2(taxAmount / invoiceRate);
      final baseDiscount = _round2(discountAmount / invoiceRate);
      final baseBonus = _round2(bonusAmount / invoiceRate);
      final baseNetSales = baseTotal - baseTax + baseDiscount + baseBonus;
      final details = <JournalDetailModel>[];

      final label = _getSourceTypeLabel(sourceType);

      // 1️⃣ إثبات الذمة دائماً على العميل - cashBoxId = null
      details.add(JournalDetailModel(
        entryId: '',
        accountId: customers.id!,
        partyId: customerId,
        partyType: customerId != null ? 'customer' : null,
        cashBoxId: null, // ✅
        debit: baseTotal,
        credit: 0,
        description:
            '$label $documentNumber${customerName != null ? ' - $customerName' : ''}',
      ));

      // 2️⃣ إثبات الإيرادات - cashBoxId = null
      details.add(JournalDetailModel(
        entryId: '',
        accountId: sales.id!,
        debit: 0,
        credit: baseNetSales,
        cashBoxId: null, // ✅
        description: 'tr_local_b23f8b'.tr(),
      ));

      // 3️⃣ إثبات الخصومات والضرائب - cashBoxId = null
      if (baseBonus > 0 && bonus != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: bonus.id!,
            debit: baseBonus,
            credit: 0,
            cashBoxId: null, // ✅
            description: 'tr_local_2c33f6'.tr()));
      }
      if (baseDiscount > 0 && discount != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: discount.id!,
            debit: baseDiscount,
            credit: 0,
            cashBoxId: null, // ✅
            description: 'tr_local_657fbb'.tr()));
      }
      if (baseTax > 0 && tax != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: tax.id!,
            debit: 0,
            credit: baseTax,
            cashBoxId: null, // ✅
            description: 'tr_local_c00585'.tr()));
      }

      // 4️⃣ قيد التكلفة والمخزون - cashBoxId = null
      if (items != null && items.isNotEmpty) {
        double totalCost = 0;
        for (var item in items) {
          final rawCost = item['costPerUnitBase'];
          if (item['productId'] != null && rawCost == null) {
            throw StateError('تكلفة الصنف التاريخية غير محفوظة؛ أوقف الترحيل لمنع قيد تكلفة غير صحيح');
          }
          totalCost += ((rawCost as num?)?.toDouble() ?? 0) *
              ((item['quantity'] as num?)?.toDouble() ?? 0);
        }
        if (totalCost > 0) {
          if (inventory == null || cogs == null) {
            throw StateError('حساب المخزون أو تكلفة المبيعات غير مهيأ؛ لا يمكن ترحيل الفاتورة');
          }
          details.add(JournalDetailModel(
              entryId: '',
              accountId: cogs.id!,
              debit: totalCost,
              credit: 0,
              cashBoxId: null,
              description: 'tr_local_119188'.tr()));
          details.add(JournalDetailModel(
              entryId: '',
              accountId: inventory.id!,
              debit: 0,
              credit: totalCost,
              cashBoxId: null,
              description: 'tr_local_f5b671'.tr()));
        }
      }

      // 5️⃣ السداد اللحظي - التوجيه للصندوق الصحيح ✅
      double paidAmount = 0;
      if (additionalData != null && additionalData.containsKey('paidAmount')) {
        paidAmount = (additionalData['paidAmount'] as num).toDouble();
      } else if (paymentMethod == 'cash' || paymentMethod == 'bank') {
        paidAmount = totalAmount;
      }

      if (paidAmount > 0) {
        final basePaid = _round2(paidAmount / invoiceRate);
        AccountModel? paymentAcc;
        if (paymentMethod == 'cash') {
          paymentAcc = finalCashBoxId != null
              ? await getAccountForCashBox(finalCashBoxId, companyId)
              : await getCashAccount(companyId);
        } else {
          paymentAcc = bank;
        }

        if (paymentAcc != null) {
          // ✅ تسوية العميل - cashBoxId = null
          details.add(JournalDetailModel(
            entryId: '',
            accountId: customers.id!,
            partyId: customerId,
            partyType: customerId != null ? 'customer' : null,
            debit: 0,
            credit: basePaid,
            cashBoxId: null, // ✅
            description: 'سداد $documentNumber',
          ));
          // ✅ سطر الاستلام النقدي - cashBoxId فقط هنا
          details.add(JournalDetailModel(
            entryId: '',
            accountId: paymentAcc.id!,
            cashBoxId: paymentMethod == 'cash' ? finalCashBoxId : null, // ✅
            debit: basePaid,
            credit: 0,
            description: 'استلام $documentNumber',
          ));
        }
      }

      final currencyLabel = currency != baseCurrencyCode ? ' ($currency)' : '';

      return await postJournalEntry(
        companyId: companyId,
        date: date,
        description: 'ترحيل $label $documentNumber$currencyLabel',
        reference: documentNumber,
        createdBy: createdBy,
        details: details,
        entryType: 'MANUAL',
        // Details above are already in company base currency; rate 1 prevents
        // post_journal_entry_v2 from converting them a second time.
        currency: baseCurrencyCode,
        exchangeRate: 1.0,
        cashBoxId: finalCashBoxId,
        costCenterId: costCenterId,
        periodId: periodId,
        idempotencyKey: idempotencyKey,
      );
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 📝 مرتجعات المبيعات - مع التوجيه الصحيح للصندوق
  // ============================================================

  @Deprecated('Sales returns must be posted through the atomic return RPC')
  Future<Map<String, dynamic>> postSalesReturn({
    required String companyId,
    required String returnId,
    required String returnNumber,
    required DateTime date,
    required double totalAmount,
    required double taxAmount,
    required double discountAmount,
    required String createdBy,
    String? customerId,
    String? customerName,
    String? paymentMethod,
    String? periodId,
    String? cashBoxId,
    String? currencyCode,
    double? exchangeRate,
    String? branchId,
    List<Map<String, dynamic>>? items,
  }) async {
    return {
      'success': false,
      'error': 'ترحيل المرتجعات المنفصل معطّل؛ استخدم مسار المرتجع الذري المعتمد في قاعدة البيانات.',
    };
  }

  // ============================================================
  // 📝 أرصدة افتتاحية - الأرصدة تأتي فقط من cash_boxes.opening_balance
  // ============================================================

  Future<Map<String, dynamic>> postOpeningBalanceJournalEntry({
    required String companyId,
    required String userId,
    required DateTime date,
    required List<Map<String, dynamic>> balances,
    String? description,
    String? periodId,
    String? currency,
    double exchangeRate = 1.0,
    String? cashBoxId,
    String? idempotencyKey,
  }) async {
    try {
      final resolvedCurrency = currency ?? await getCompanyBaseCurrency(companyId);
      String? finalCashBoxId = cashBoxId;
      finalCashBoxId ??= await getDefaultCashBoxId(companyId);
      if (finalCashBoxId != null) {
        final isValid = await validateCashBox(finalCashBoxId, companyId);
        if (!isValid) {
          return {'success': false, 'error': 'tr_local_826757'.tr()};
        }
      }

      String? finalPeriodId = periodId;
      if (finalPeriodId == null) {
        final period = await _periodService.getOrCreatePeriod(
            companyId: companyId,
            date: date,
            autoCreate: true,
            autoOpenClosed: false);
        if (period == null) {
          return {'success': false, 'error': 'tr_local_62a1f2'.tr()};
        }
        if (period.isClosed) {
          return {'success': false, 'error': 'tr_local_2e0080'.tr()};
        }
        finalPeriodId = period.id;
      } else {
        final period = await _periodService.getPeriodById(finalPeriodId);
        if (period == null) {
          return {'success': false, 'error': 'tr_local_ad632b'.tr()};
        }
        if (period.isClosed) {
          return {'success': false, 'error': 'tr_local_2e0080'.tr()};
        }
      }

      final suspenseAccount = await getOpeningBalanceAccount(companyId) ??
          await getCapitalAccount(companyId);


      if (suspenseAccount == null) {
        return {'success': false, 'error': 'tr_local_fdf5f2'.tr()};
      }

      final details = <JournalDetailModel>[];
      double totalD = 0, totalC = 0;

      for (var b in balances) {
        final aId = b['account_id'] as String;
        final amt = (b['amount'] ?? 0).toDouble();
        final isD = b['is_debit'] == true;

        if (amt > 0) {
          // ⚠️ لا نربط الصندوق بالقيد الافتتاحي لأن الرصيد الافتتاحي
          // مخزن في cash_boxes.opening_balance
          // وإلا سيُحسب الرصيد مرتين

          // ❌ تم إزالة المنطق الذي كان يربط حسابات الصندوق بـ cashBoxId
          // لأن هذا سيؤدي إلى مضاعفة الرصيد الافتتاحي

          details.add(JournalDetailModel(
              entryId: '',
              accountId: aId,
              cashBoxId: null, // ✅ دائماً null
              debit: isD ? amt : 0,
              credit: isD ? 0 : amt,
              description: b['description'] ?? 'رصيد افتتاحي'));

          if (isD) {
            totalD += amt;
          } else {
            totalC += amt;
          }
        }
      }

      final diff = totalD - totalC;
      if (diff > 0) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: suspenseAccount.id!,
            debit: 0,
            credit: diff,
            cashBoxId: null, // ✅
            description: 'tr_local_8bda5e'.tr()));
      } else if (diff < 0) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: suspenseAccount.id!,
            debit: diff.abs(),
            credit: 0,
            cashBoxId: null, // ✅
            description: 'tr_local_8bda5e'.tr()));
      }

      if (details.isEmpty) {
        return {
          'success': false,
          'error': 'tr_local_34dcb8'.tr()
        };
      }

      return await postJournalEntry(
        companyId: companyId,
        date: date,
        description: description ?? 'tr_local_fa8072'.tr(),
        reference: 'OPENING-${DateTime.now().millisecondsSinceEpoch}',
        createdBy: userId,
        details: details,
        entryType: 'OPENING',
        periodId: finalPeriodId,
        currency: resolvedCurrency,
        exchangeRate: exchangeRate,
        cashBoxId: finalCashBoxId,
        idempotencyKey: idempotencyKey,
      );
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 📄 التقارير - تم تعديل getAccountBalance و getAccountBalanceDirect
  // ============================================================

  Future<List<Map<String, dynamic>>> getTrialBalance({
    required String companyId,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{'p_company_id': companyId};
      if (asOfDate != null) params['p_as_of_date'] = _dateToString(asOfDate);
      if (_isValidFilter(periodId)) params['p_period_id'] = periodId;
      if (_isValidFilter(cashBoxId)) params['p_cash_box_id'] = cashBoxId;
      if (_isValidFilter(branchId)) params['p_branch_id'] = branchId;
      if (_isValidFilter(costCenterId)) {
        params['p_cost_center_id'] = costCenterId;
      }

      final r = await _supabase.rpc('get_trial_balance', params: params);
      _setLoading(false);
      return List<Map<String, dynamic>>.from(r ?? []);
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getTrialBalanceByPeriod({
    required String companyId,
    required String periodId,
  }) async {
    try {
      _setLoading(true);
      _clearError();
      final r = await _supabase.rpc('get_trial_balance_by_period', params: {
        'p_company_id': companyId,
        'p_period_id': periodId,
      });
      _setLoading(false);
      return List<Map<String, dynamic>>.from(r ?? []);
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return [];
    }
  }

  Future<List<LedgerEntry>> getAccountLedger({
    required String accountId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{'p_account_id': accountId};
      if (_isValidFilter(branchId)) {
        params['p_branch_id'] = branchId;
      }
      if (_isValidFilter(costCenterId)) {
        params['p_cost_center_id'] = costCenterId;
      }

      if (_isValidFilter(periodId)) {
        params['p_period_id'] = periodId;
      } else {
        if (startDate != null) {
          params['p_start_date'] = _dateToString(startDate);
        }
        if (endDate != null) params['p_end_date'] = _dateToString(endDate);
      }

      final r = await _supabase.rpc('get_account_ledger', params: params);
      _setLoading(false);
      return (r as List)
          .map((i) => LedgerEntry(
                isOpening: i['is_opening'] == true,
                entryId: i['entry_id']?.toString(),
                entryType: i['entry_type']?.toString(),
                date: DateTime.parse(i['date']),
                description: i['description'] ?? '',
                reference: i['reference'],
                debit: (i['debit'] ?? 0).toDouble(),
                credit: (i['credit'] ?? 0).toDouble(),
                balance: (i['running_balance'] ?? 0).toDouble(),
              ))
          .toList();
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return [];
    }
  }

  // ✅ تم تعديل getAccountBalance للفلترة على journal_details.cash_box_id
  Future<double> getAccountBalance({
    required String accountId,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool throwOnError = false,
  }) async {
    try {
      final acc = await getAccountById(accountId);
      if (throwOnError && acc == null) {
        throw StateError('Unable to resolve account $accountId for balance read.');
      }
      final bool isDebitNature = acc?.type == 'asset' || acc?.type == 'expense';

      dynamic query =
          _supabase.from(SupabaseConfig.tableJournalDetails).select('''
          debit, credit, cash_box_id, journal_entries!inner(date, period_id, branch_id, cost_center_id, is_posted)
        ''').eq('account_id', accountId).eq('journal_entries.is_posted', true);

      if (_isValidFilter(periodId)) {
        query = query.eq('journal_entries.period_id', periodId!);
      }
      // ✅ التعديل الجوهري: الفلترة على journal_details.cash_box_id
      if (_isValidFilter(cashBoxId)) {
        query = query.eq(
            'cash_box_id', cashBoxId!); // ✅ وليس journal_entries.cash_box_id
      }
      if (_isValidFilter(branchId)) {
        query = query.eq('journal_entries.branch_id', branchId!);
      }
      if (_isValidFilter(costCenterId)) {
        query = query.eq('journal_entries.cost_center_id', costCenterId!);
      }

      final List<dynamic> details = await query;
      double balance = 0;

      for (final d in details) {
        final entry = d['journal_entries'] as Map<String, dynamic>?;
        if (entry == null) continue;

        if (asOfDate != null) {
          final entryDate = DateTime.tryParse(entry['date']?.toString() ?? '');
          if (entryDate != null) {
            final dateOnly =
                DateTime(entryDate.year, entryDate.month, entryDate.day);
            final asOf = DateTime(asOfDate.year, asOfDate.month, asOfDate.day);
            if (dateOnly.isAfter(asOf)) continue;
          }
        }
        final debit = (d['debit'] as num?)?.toDouble() ?? 0.0;
        final credit = (d['credit'] as num?)?.toDouble() ?? 0.0;
        balance += isDebitNature ? (debit - credit) : (credit - debit);
      }
      return balance;
    } catch (e) {
      _setError(e.toString());
      if (throwOnError) rethrow;
      return 0;
    }
  }

  Future<List<JournalEntryModel>> getJournalEntries(
    String companyId, {
    String? periodId, String? cashBoxId, String? branchId,
    String? costCenterId, int? limit,
  }) async {
    const cacheType = 'journal_entries';
    final cached = await _offlineCache.getAll(companyId: companyId, entityType: cacheType);
    List<Map<String, dynamic>> rows;
    if (cached.isNotEmpty) {
      rows = cached.map((record) => record.payload).toList();
      unawaited(_refreshJournalEntriesCache(companyId));
    } else {
      try {
        final response = await _supabase.from(SupabaseConfig.tableJournalEntries)
            .select('*, period:fiscal_periods!journal_entries_period_id_fkey(*), cash_box:cash_boxes!journal_entries_cash_box_id_fkey(*)')
            .eq('company_id', companyId).order('date', ascending: false)
            .limit(500).timeout(const Duration(seconds: 5));
        rows = List<Map<String, dynamic>>.from(response);
        if (rows.isNotEmpty) {
          await _offlineCache.replaceScope(companyId: companyId, entityType: cacheType,
            records: rows.map((row) => OfflineCacheRecord(companyId: companyId,
              entityType: cacheType, entityId: row['id'].toString(), payload: row,
              fetchedAt: DateTime.now().toUtc())));
        }
      } catch (error) {
        _setError(error.toString());
        rows = [];
      }
    }
    bool matches(Map<String, dynamic> row) =>
      (!_isValidFilter(periodId) || row['period_id']?.toString() == periodId) &&
      (!_isValidFilter(cashBoxId) || row['cash_box_id']?.toString() == cashBoxId) &&
      (!_isValidFilter(branchId) || row['branch_id']?.toString() == branchId) &&
      (!_isValidFilter(costCenterId) || row['cost_center_id']?.toString() == costCenterId);
    final byId = <String, JournalEntryModel>{};
    for (final row in rows.where(matches)) {
      final entry = JournalEntryModel.fromJson(row);
      if (entry.id != null) byId[entry.id!] = entry;
    }
    try {
      final local = await OfflineDocumentRepository().getByDocumentType(
        companyId: companyId, documentType: 'journal_entry', branchId: branchId);
      final serverIds = byId.keys.toSet();
      for (final document in local) {
        if (document.serverId != null && serverIds.contains(document.serverId)) continue;
        final payload = document.payload;
        if (_isValidFilter(periodId) && payload['period_id']?.toString() != periodId) continue;
        if (_isValidFilter(cashBoxId) && payload['cash_box_id']?.toString() != cashBoxId) continue;
        if (_isValidFilter(branchId) && payload['branch_id']?.toString() != branchId) continue;
        if (_isValidFilter(costCenterId) && payload['cost_center_id']?.toString() != costCenterId) continue;
        final entry = JournalEntryModel(
          id: document.documentId,
          entryNumber: int.tryParse(document.serverNumber ?? ''),
          date: DateTime.tryParse(payload['date']?.toString() ?? '') ?? document.createdAt,
          description: payload['description']?.toString() ?? '',
          reference: payload['reference']?.toString(), companyId: companyId,
          createdBy: payload['created_by']?.toString(), createdAt: document.createdAt,
          isPosted: document.status == OfflineDocumentStatus.synced, periodId: payload['period_id']?.toString(),
          entryType: payload['entry_type']?.toString(),
          currency: payload['currency_code']?.toString() ?? 'YER',
          exchangeRate: (payload['exchange_rate'] as num?)?.toDouble() ?? 1,
          cashBoxId: payload['cash_box_id']?.toString(),
          branchId: payload['branch_id']?.toString(),
          costCenterId: payload['cost_center_id']?.toString(),
          idempotencyKey: payload['idempotency_key']?.toString());
        byId[entry.id!] = entry;
      }
    } catch (error) {
      debugPrint('Could not merge local journal queue: $error');
    }
    final result = byId.values.toList()..sort((a,b) => b.date.compareTo(a.date));
    return limit != null && limit > 0 ? result.take(limit).toList() : result;
  }

  Future<void> _refreshJournalEntriesCache(String companyId) async {
    const cacheType = 'journal_entries';
    try {
      final response = await _supabase.from(SupabaseConfig.tableJournalEntries)
        .select('*, period:fiscal_periods!journal_entries_period_id_fkey(*), cash_box:cash_boxes!journal_entries_cash_box_id_fkey(*)')
        .eq('company_id', companyId).order('date', ascending: false)
        .limit(500).timeout(const Duration(seconds: 5));
      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isEmpty) return;
      await _offlineCache.replaceScope(companyId: companyId, entityType: cacheType,
        records: rows.map((row) => OfflineCacheRecord(companyId: companyId,
          entityType: cacheType, entityId: row['id'].toString(), payload: row,
          fetchedAt: DateTime.now().toUtc())));
    } catch (error) {
      debugPrint('Offline journal refresh deferred: $error');
    }
  }

  Future<List<JournalDetailModel>> getJournalDetails(String entryId, {String? companyId}) async {
    try {
      if (companyId != null) {
        final local = await OfflineDocumentRepository().getById(companyId: companyId, documentId: entryId);
        if (local != null && local.documentType == 'journal_entry') {
          final raw = local.payload['details'] as List? ?? const [];
          return raw.whereType<Map>().map((row) =>
            JournalDetailModel.fromJson(Map<String, dynamic>.from(row))).toList();
        }
        final cacheType = 'journal_details_$entryId';
        final cached = await _offlineCache.getAll(companyId: companyId, entityType: cacheType);
        if (cached.isNotEmpty) {
          unawaited(_refreshJournalDetailsCache(entryId, companyId));
          return cached.map((record) => JournalDetailModel.fromJson(record.payload)).toList();
        }
      }
      final response = await _supabase.from(SupabaseConfig.tableJournalDetails)
        .select('*, account:chart_of_accounts(*)').eq('entry_id', entryId)
        .order('debit', ascending: false).timeout(const Duration(seconds: 5));
      final rows = List<Map<String, dynamic>>.from(response);
      if (companyId != null && rows.isNotEmpty) {
        final cacheType = 'journal_details_$entryId';
        await _offlineCache.replaceScope(companyId: companyId, entityType: cacheType,
          records: rows.asMap().entries.map((item) => OfflineCacheRecord(
            companyId: companyId, entityType: cacheType,
            entityId: item.value['id']?.toString() ?? item.key.toString(),
            payload: item.value, fetchedAt: DateTime.now().toUtc())));
      }
      return rows.map((row) => JournalDetailModel.fromJson(row)).toList();
    } catch (error) {
      _setError(error.toString());
      if (companyId != null) {
        final cached = await _offlineCache.getAll(companyId: companyId,
          entityType: 'journal_details_$entryId');
        return cached.map((record) => JournalDetailModel.fromJson(record.payload)).toList();
      }
      return [];
    }
  }

  Future<void> _refreshJournalDetailsCache(String entryId, String companyId) async {
    try {
      final response = await _supabase.from(SupabaseConfig.tableJournalDetails)
        .select('*, account:chart_of_accounts(*)').eq('entry_id', entryId)
        .order('debit', ascending: false).timeout(const Duration(seconds: 5));
      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isEmpty) return;
      final cacheType = 'journal_details_$entryId';
      await _offlineCache.replaceScope(companyId: companyId, entityType: cacheType,
        records: rows.asMap().entries.map((item) => OfflineCacheRecord(
          companyId: companyId, entityType: cacheType,
          entityId: item.value['id']?.toString() ?? item.key.toString(),
          payload: item.value, fetchedAt: DateTime.now().toUtc())));
    } catch (error) {
      debugPrint('Offline journal detail refresh deferred: $error');
    }
  }

  // ✅ تم تعديل getAccountBalanceDirect للفلترة على journal_details.cash_box_id
  Future<double> getAccountBalanceDirect({
    required String accountId,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final acc = await getAccountById(accountId);
      final bool isDebitNature =
          (acc?.type == 'asset' || acc?.type == 'expense');

      var query = _supabase.from(SupabaseConfig.tableJournalDetails).select('''
          debit, credit, cash_box_id, journal_entries:entry_id(date, period_id, branch_id, cost_center_id, is_posted)
        ''').eq('account_id', accountId).eq('journal_entries.is_posted', true);

      if (_isValidFilter(periodId)) {
        query = query.eq('journal_entries.period_id', periodId!);
      }
      // ✅ التعديل الجوهري: الفلترة على journal_details.cash_box_id
      if (_isValidFilter(cashBoxId)) {
        query = query.eq(
            'cash_box_id', cashBoxId!); // ✅ وليس journal_entries.cash_box_id
      }
      if (_isValidFilter(branchId)) {
        query = query.eq('journal_entries.branch_id', branchId!);
      }
      if (_isValidFilter(costCenterId)) {
        query = query.eq('journal_entries.cost_center_id', costCenterId!);
      }

      final details = await query;
      double balance = 0;
      for (var d in details) {
        final entry = d['journal_entries'] as Map<String, dynamic>?;
        if (entry != null) {
          bool includeEntry = true;
          if (asOfDate != null) {
            final ed = DateTime.tryParse(entry['date'] ?? '');
            if (ed != null) {
              final dateOnly = DateTime(ed.year, ed.month, ed.day);
              final asOf =
                  DateTime(asOfDate.year, asOfDate.month, asOfDate.day);
              includeEntry = dateOnly.isBefore(asOf) || dateOnly == asOf;
            }
          }

          if (includeEntry) {
            final debit = (d['debit'] ?? 0).toDouble();
            final credit = (d['credit'] ?? 0).toDouble();
            if (isDebitNature) {
              balance += debit - credit;
            } else {
              balance += credit - debit;
            }
          }
        }
      }
      return balance;
    } catch (e) {
      _setError(e.toString());
      return 0;
    }
  }

  Future<List<Map<String, dynamic>>> getPartyTransactions({
    required String partyId,
    required String partyType,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      dynamic query = _supabase
          .from(SupabaseConfig.tableJournalDetails)
          .select('''
          *, journal_entries!inner(id, date, description, reference, entry_type, created_at)
        ''')
          .eq('party_id', partyId)
          .eq('party_type', partyType)
          .eq('journal_entries.is_posted', true)
          .eq('journal_entries.is_deleted', false);

      if (startDate != null) {
        query = query.filter(
            'journal_entries.date', 'gte', _dateToString(startDate));
      }
      if (endDate != null) {
        query =
            query.filter('journal_entries.date', 'lte', _dateToString(endDate));
      }
      query = query.order('journal_entries.date', ascending: false);

      final details = await query;
      return details.map((d) {
        final entry = d['journal_entries'] as Map<String, dynamic>;
        return {
          'date': entry['date'],
          'description': entry['description'] ?? d['description'],
          'reference': entry['reference'],
          'entryType': entry['entry_type'],
          'debit': d['debit'],
          'credit': d['credit'],
          'amount': (d['debit'] ?? 0) - (d['credit'] ?? 0),
          'isDebit': (d['debit'] ?? 0) > 0,
        };
      }).toList();
    } catch (e) {
      debugPrint('❌ خطأ في getPartyTransactions: $e');
      return [];
    }
  }

  Future<double> getPartyBalance({
    required String partyId,
    required String partyType,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      if (partyType != 'customer' && partyType != 'supplier') {
        throw ArgumentError.value(partyType, 'partyType');
      }

      final party = await _supabase
          .from('parties')
          .select('company_id, roles')
          .eq('id', partyId)
          .maybeSingle();
      if (party == null) {
        throw StateError('Party was not found.');
      }

      final roles = (party['roles'] as List? ?? const [])
          .map((value) => value.toString().trim().toLowerCase())
          .toSet();
      if (!roles.contains(partyType)) {
        throw StateError('Party does not have the $partyType role.');
      }

      final result = await _supabase.rpc('rpc_get_party_balance', params: {
        'p_company_id': party['company_id'],
        'p_party_id': partyId,
        'p_party_type': partyType,
        'p_as_of_date': (asOfDate ?? DateTime.now()).toIso8601String().split('T').first,
        'p_period_id': _isValidFilter(periodId) ? periodId : null,
        'p_cash_box_id': _isValidFilter(cashBoxId) ? cashBoxId : null,
        'p_branch_id': _isValidFilter(branchId) ? branchId : null,
        'p_cost_center_id': _isValidFilter(costCenterId) ? costCenterId : null,
      });

      final balance = result is num
          ? result.toDouble()
          : double.tryParse(result?.toString() ?? '') ?? 0;
      return _round2(balance);
    } catch (e) {
      debugPrint('❌ خطأ في getPartyBalance: $e');
      rethrow;
    }
  }

  Future<CompleteJournalEntry?> getCompleteJournalEntry(
    String entryId, {String? companyId}
  ) async {
    try {
      if (companyId != null && companyId.isNotEmpty) {
        final local = await OfflineDocumentRepository().getById(
          companyId: companyId, documentId: entryId);
        if (local != null && local.documentType == 'journal_entry') {
          final entries = await getJournalEntries(companyId);
          final matches = entries.where((item) => item.id == entryId).toList();
          if (matches.isEmpty) return null;
          final entry = matches.first;
          final details = await getJournalDetails(entryId, companyId: companyId);
          return CompleteJournalEntry(entry: entry, details: details);
        }
        // This path hydrates previously fetched journal headers from SQLite
        // before attempting a new server request.
        final cachedEntries = await getJournalEntries(companyId);
        for (final entry in cachedEntries) {
          if (entry.id == entryId) {
            final details = await getJournalDetails(entryId, companyId: companyId);
            return CompleteJournalEntry(entry: entry, details: details);
          }
        }
      }

      final e = await _supabase.from(SupabaseConfig.tableJournalEntries).select('''
        *, period:fiscal_periods!journal_entries_period_id_fkey(*),
        cash_box:cash_boxes!journal_entries_cash_box_id_fkey(*)
      ''').eq('id', entryId).maybeSingle().timeout(const Duration(seconds: 5));
      if (e == null) return null;
      final d = await getJournalDetails(entryId, companyId: companyId);
      return CompleteJournalEntry(entry: JournalEntryModel.fromJson(e), details: d);
    } catch (error) {
      _setError(error.toString());
      return null;
    }
  }

  Future<List<JournalEntryModel>> getJournalEntriesByPeriod({
    required String companyId,
    required String periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    return await getJournalEntries(companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId);
  }

  Future<List<JournalEntryModel>> getJournalEntriesByDateRange({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableJournalEntries)
          .select('''
          *, period:fiscal_periods!journal_entries_period_id_fkey(*), cash_box:cash_boxes!journal_entries_cash_box_id_fkey(*)
        ''')
          .eq('company_id', companyId)
          .filter('date', 'gte', _dateToString(startDate))
          .filter('date', 'lte', _dateToString(endDate));

      if (_isValidFilter(cashBoxId)) {
        query = query.eq('cash_box_id', cashBoxId!);
      }
      if (_isValidFilter(branchId)) query = query.eq('branch_id', branchId!);
      if (_isValidFilter(costCenterId)) {
        query = query.eq('cost_center_id', costCenterId!);
      }

      final result = await query
          .order('date', ascending: false)
          .order('entry_number', ascending: false);
      return result.map((j) => JournalEntryModel.fromJson(j)).toList();
    } catch (e) {
      _setError(e.toString());
      return [];
    }
  }

  Future<Map<String, dynamic>> getJournalEntriesStats({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableJournalEntries)
          .select('id, total_debit, total_credit, is_posted')
          .eq('company_id', companyId);

      if (_isValidFilter(periodId)) query = query.eq('period_id', periodId!);
      if (_isValidFilter(cashBoxId)) {
        query = query.eq('cash_box_id', cashBoxId!);
      }
      if (_isValidFilter(branchId)) query = query.eq('branch_id', branchId!);
      if (_isValidFilter(costCenterId)) {
        query = query.eq('cost_center_id', costCenterId!);
      }

      final r = await query;
      int totalEntries = r.length;
      int postedEntries = r.where((e) => e['is_posted'] == true).length;
      double totalDebit =
          r.fold(0.0, (sum, e) => sum + (e['total_debit'] ?? 0).toDouble());
      double totalCredit =
          r.fold(0.0, (sum, e) => sum + (e['total_credit'] ?? 0).toDouble());

      return {
        'totalEntries': totalEntries,
        'postedEntries': postedEntries,
        'draftEntries': totalEntries - postedEntries,
        'totalDebit': totalDebit,
        'totalCredit': totalCredit,
        'difference': (totalDebit - totalCredit).abs(),
        'isBalanced': (totalDebit - totalCredit).abs() < 0.01,
      };
    } catch (e) {
      _setError(e.toString());
      return {
        'totalEntries': 0,
        'postedEntries': 0,
        'draftEntries': 0,
        'totalDebit': 0.0,
        'totalCredit': 0.0,
        'difference': 0.0,
        'isBalanced': true
      };
    }
  }

  Future<Map<String, dynamic>> getDashboardSummary(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool throwOnError = false,
  }) async {
    try {
      final cash = await getCashAccount(companyId);
      if (throwOnError && cash?.id == null) {
        throw StateError('Cash account 1100 is unavailable for dashboard summary.');
      }
      final bank = await getBankAccount(companyId);
      final cust = await getCustomersAccount(companyId);
      final supp = await getSuppliersAccount(companyId);
      final sales = await getSalesAccount(companyId);
      final cogs = await getCOGSAccount(companyId);

      double cashBal = 0,
          bankBal = 0,
          custBal = 0,
          suppBal = 0,
          salesTot = 0,
          cogsTot = 0;

      if (cash?.id != null) {
        cashBal = await getAccountBalance(
            accountId: cash!.id!,
            periodId: periodId,
            cashBoxId: cashBoxId,
            branchId: branchId,
            costCenterId: costCenterId,
            throwOnError: throwOnError);
      }
      if (bank?.id != null) {
        bankBal = await getAccountBalance(
            accountId: bank!.id!,
            periodId: periodId,
            cashBoxId: cashBoxId,
            branchId: branchId,
            costCenterId: costCenterId,
            throwOnError: throwOnError);
      }
      if (cust?.id != null) {
        custBal = await getAccountBalance(
            accountId: cust!.id!,
            periodId: periodId,
            cashBoxId: cashBoxId,
            branchId: branchId,
            costCenterId: costCenterId,
            throwOnError: throwOnError);
      }
      if (supp?.id != null) {
        suppBal = await getAccountBalance(
            accountId: supp!.id!,
            periodId: periodId,
            cashBoxId: cashBoxId,
            branchId: branchId,
            costCenterId: costCenterId,
            throwOnError: throwOnError);
      }
      if (sales?.id != null) {
        salesTot = await getAccountBalance(
            accountId: sales!.id!,
            periodId: periodId,
            cashBoxId: cashBoxId,
            branchId: branchId,
            costCenterId: costCenterId,
            throwOnError: throwOnError);
      }
      if (cogs?.id != null) {
        cogsTot = await getAccountBalance(
            accountId: cogs!.id!,
            periodId: periodId,
            cashBoxId: cashBoxId,
            branchId: branchId,
            costCenterId: costCenterId,
            throwOnError: throwOnError);
      }

      final entries = await getJournalEntries(companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId);
      final today = DateTime.now();
      final todayE = entries
          .where((e) =>
              e.date.year == today.year &&
              e.date.month == today.month &&
              e.date.day == today.day)
          .length;
      final currentPeriod = await _periodService.getCurrentPeriod(companyId);
      final periodName = currentPeriod?.periodName ?? 'lbl_بدون_فترة'.tr();

      return {
        'cashBalance': cashBal,
        'bankBalance': bankBal,
        'customersBalance': custBal,
        'suppliersBalance': suppBal,
        'salesTotal': salesTot,
        'purchasesTotal': cogsTot,
        'totalEntries': entries.length,
        'todayEntries': todayE,
        'netProfit': salesTot - cogsTot,
        'accountsReceivable': custBal,
        'accountsPayable': suppBal,
        'periodName': periodName,
        'periodId': currentPeriod?.id,
      };
    } catch (e) {
      _setError(e.toString());
      if (throwOnError) rethrow;
      return {
        'cashBalance': 0,
        'bankBalance': 0,
        'customersBalance': 0,
        'suppliersBalance': 0,
        'salesTotal': 0,
        'purchasesTotal': 0,
        'totalEntries': 0,
        'todayEntries': 0,
        'netProfit': 0,
        'accountsReceivable': 0,
        'accountsPayable': 0,
        'periodName': 'lbl_بدون_فترة'.tr(),
        'periodId': null
      };
    }
  }

  Future<List<JournalDetailModel>> getJournalDetailsByAccount({
    required String accountId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase.from(SupabaseConfig.tableJournalDetails).select('''
          *, journal_entries:entry_id(date, entry_number, description, is_posted, reference, period_id, cash_box_id, branch_id, cost_center_id)
        ''').eq('account_id', accountId).eq('journal_entries.is_posted', true);

      if (_isValidFilter(periodId)) {
        query = query.eq('journal_entries.period_id', periodId!);
      }
      if (_isValidFilter(cashBoxId)) {
        query = query.eq('cash_box_id', cashBoxId!); // ✅
      }
      if (_isValidFilter(branchId)) {
        query = query.eq('journal_entries.branch_id', branchId!);
      }
      if (_isValidFilter(costCenterId)) {
        query = query.eq('journal_entries.cost_center_id', costCenterId!);
      }

      final r = await query.order('created_at', ascending: true);
      if (r.isEmpty) return [];

      List<JournalDetailModel> entries = [];
      for (var j in r) {
        final entry = j['journal_entries'] as Map<String, dynamic>?;
        if (entry != null) {
          bool includeEntry = true;
          if (startDate != null || endDate != null) {
            final ed = DateTime.tryParse(entry['date'] ?? '');
            if (ed != null) {
              final dateOnly = DateTime(ed.year, ed.month, ed.day);
              if (startDate != null) {
                final start =
                    DateTime(startDate.year, startDate.month, startDate.day);
                if (dateOnly.isBefore(start)) includeEntry = false;
              }
              if (endDate != null && includeEntry) {
                final end = DateTime(endDate.year, endDate.month, endDate.day);
                if (dateOnly.isAfter(end)) includeEntry = false;
              }
            }
          }
          if (includeEntry) {
            entries.add(JournalDetailModel(
              id: j['id'],
              entryId: j['entry_id'],
              accountId: j['account_id'],
              debit: (j['debit'] ?? 0).toDouble(),
              credit: (j['credit'] ?? 0).toDouble(),
              cashBoxId: j['cash_box_id'],
              description: j['description'] ?? entry['description'],
              createdAt: j['created_at'] != null
                  ? DateTime.tryParse(j['created_at'])
                  : null,
            ));
          }
        }
      }
      return entries;
    } catch (e) {
      _setError(e.toString());
      return [];
    }
  }

  // ============================================================
  // 💰 الرواتب - مع دعم cashBoxId للدفع النقدي
  // ============================================================

  Future<Map<String, dynamic>> accrueSalariesWithDetails({
    required String companyId,
    required DateTime date,
    required String userId,
    required List<Map<String, dynamic>> employeeDetails,
  }) async {
    try {
      if (employeeDetails.isEmpty) {
        return {'success': false, 'error': 'tr_local_7b912b'.tr()};
      }
      final employees = employeeDetails.map((emp) {
        return PayrollEmployeeDetail(
          employeeName: emp['employee_name'] ?? 'tr_local_841e1a'.tr(),
          employeeId: emp['employee_id'] ?? 'unknown',
          basicSalary: (emp['basic_salary'] ?? 0).toDouble(),
          allowances: (emp['allowances'] ?? 0).toDouble(),
          bonus: (emp['bonus'] ?? 0).toDouble(),
          companySocialInsurance:
              (emp['company_social_insurance'] ?? 0).toDouble(),
          socialInsuranceDeduction:
              (emp['social_insurance_deduction'] ?? 0).toDouble(),
          advanceDeduction: (emp['advance_deduction'] ?? 0).toDouble(),
          netSalary: (emp['net_salary'] ?? 0).toDouble(),
          salaryAccountId: emp['salary_account_id'],
          payableAccountId: emp['payable_account_id'],
          advanceAccountId: emp['advance_account_id'],
        );
      }).toList();
      return await postPayrollEntry(
          companyId: companyId,
          date: date,
          userId: userId,
          employees: employees);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ✅ تم تعديل paySalaries لدعم cashBoxId
  Future<Map<String, dynamic>> paySalaries({
    required String companyId,
    required DateTime date,
    required double amount,
    required String paymentMethod,
    required String userId,
    String? cashBoxId, // ✅ إضافة هذا المعامل
  }) async {
    try {
      final salariesPayableAcc = await getSalariesPayableAccount(companyId);
      final cash = await getCashAccount(companyId);
      final bank = await getBankAccount(companyId);

      if (salariesPayableAcc == null) {
        return {'success': false, 'error': 'tr_local_32267e'.tr()};
      }

      String? finalCashBoxId = cashBoxId;
      if (finalCashBoxId == null && paymentMethod == 'cash') {
        finalCashBoxId = await getDefaultCashBoxId(companyId);
      }
      if (finalCashBoxId != null && paymentMethod == 'cash') {
        final isValid = await validateCashBox(finalCashBoxId, companyId);
        if (!isValid) {
          return {'success': false, 'error': 'tr_local_826757'.tr()};
        }
      }

      final details = <JournalDetailModel>[];

      // ✅ سداد الرواتب المستحقة - cashBoxId = null
      details.add(JournalDetailModel(
          entryId: '',
          accountId: salariesPayableAcc.id!,
          debit: amount,
          credit: 0,
          cashBoxId: null, // ✅
          description: 'tr_local_4cfd91'.tr()));

      // ✅ سطر الدفع - cashBoxId فقط للنقد
      if (paymentMethod == 'bank' && bank != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: bank.id!,
            debit: 0,
            credit: amount,
            cashBoxId: null, // ✅ البنك لا يخص الصندوق
            description: 'tr_local_6d19a6'.tr()));
      } else if (cash != null) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: cash.id!,
            debit: 0,
            credit: amount,
            cashBoxId: finalCashBoxId, // ✅ فقط هنا
            description: 'tr_local_c3364a'.tr()));
      } else {
        return {'success': false, 'error': 'tr_local_3a7975'.tr()};
      }

      return await postJournalEntry(
          companyId: companyId,
          date: date,
          description: 'tr_local_526233'.tr(),
          reference:
              'SALARY-PAYMENT-${date.year}-${date.month.toString().padLeft(2, '0')}',
          createdBy: userId,
          details: details,
          entryType: 'MANUAL',
          cashBoxId: finalCashBoxId);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> accrueSalaries({
    required String companyId,
    required DateTime date,
    required double totalSalaries,
    required double allowances,
    required double deductions,
    required double socialInsurance,
    required String userId,
  }) async {
    final employees = [
      PayrollEmployeeDetail(
        employeeName: '_pdf_fragment_0012'.tr(),
        employeeId: 'all',
        basicSalary: totalSalaries,
        allowances: allowances,
        bonus: 0,
        companySocialInsurance: socialInsurance,
        socialInsuranceDeduction: deductions,
        advanceDeduction: 0,
        netSalary: totalSalaries + allowances - deductions,
        salaryAccountId: null,
        payableAccountId: null,
        advanceAccountId: null,
      )
    ];
    return await postPayrollEntry(
        companyId: companyId, date: date, userId: userId, employees: employees);
  }

  Future<Map<String, dynamic>> postPayrollEntry({
    required String companyId,
    required DateTime date,
    required String userId,
    required List<PayrollEmployeeDetail> employees,
  }) async {
    try {
      if (employees.isEmpty) {
        return {'success': false, 'error': 'tr_local_88a8e1'.tr()};
      }
      final details = <JournalDetailModel>[];
      final payrollAcc = await getPayrollAccount(companyId);
      final salariesPayableAcc = await getSalariesPayableAccount(companyId);
      final socialInsAcc = await getSocialInsuranceAccount(companyId);
      final deductionsAcc = await getDeductionsAccount(companyId);
      final allowancesAcc = await getAllowancesAccount(companyId);

      if (payrollAcc == null || salariesPayableAcc == null) {
        return {'success': false, 'error': 'tr_local_7edbc4'.tr()};
      }

      double totalDebit = 0;
      for (var emp in employees) {
        final basicSalary = emp.basicSalary;
        if (basicSalary > 0) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: emp.salaryAccountId ?? payrollAcc.id!,
              debit: basicSalary,
              credit: 0,
              cashBoxId: null, // ✅
              description: 'راتب ${emp.employeeName}'));
          totalDebit += basicSalary;
        }
        if (emp.allowances > 0 && allowancesAcc != null) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: allowancesAcc.id!,
              debit: emp.allowances,
              credit: 0,
              cashBoxId: null, // ✅
              description: 'بدلات ${emp.employeeName}'));
          totalDebit += emp.allowances;
        }
        if (emp.bonus > 0) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: payrollAcc.id!,
              debit: emp.bonus,
              credit: 0,
              cashBoxId: null, // ✅
              description: 'مكافأة ${emp.employeeName}'));
          totalDebit += emp.bonus;
        }
        if (emp.companySocialInsurance > 0 && socialInsAcc != null) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: socialInsAcc.id!,
              debit: emp.companySocialInsurance,
              credit: 0,
              cashBoxId: null, // ✅
              description: 'تأمينات ${emp.employeeName}'));
          totalDebit += emp.companySocialInsurance;
        }

        final netSalary = emp.netSalary;
        if (netSalary > 0) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: emp.payableAccountId ?? salariesPayableAcc.id!,
              debit: 0,
              credit: netSalary,
              cashBoxId: null, // ✅
              description: 'صافي مستحقات ${emp.employeeName}'));
        }
        if (emp.socialInsuranceDeduction > 0 && deductionsAcc != null) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: deductionsAcc.id!,
              debit: 0,
              credit: emp.socialInsuranceDeduction,
              cashBoxId: null, // ✅
              description: 'تأمينات محجوزة ${emp.employeeName}'));
        }
        if (emp.advanceDeduction > 0 && emp.advanceAccountId != null) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: emp.advanceAccountId!,
              debit: 0,
              credit: emp.advanceDeduction,
              cashBoxId: null, // ✅
              description: 'خصم سلف ${emp.employeeName}'));
        }
      }

      if (details.isEmpty) {
        return {'success': false, 'error': 'tr_local_88a8e1'.tr()};
      }

      double totalCredit = details.fold(0, (sum, d) => sum + d.credit);
      if ((totalDebit - totalCredit).abs() > 0.01) {
        final equityAcc = await getCapitalAccount(companyId);
        if (equityAcc != null) {
          final diff = totalDebit - totalCredit;
          if (diff > 0) {
            details.add(JournalDetailModel(
                entryId: '',
                accountId: equityAcc.id!,
                debit: 0,
                credit: diff,
                cashBoxId: null, // ✅
                description: 'tr_local_51f7f6'.tr()));
          } else {
            details.add(JournalDetailModel(
                entryId: '',
                accountId: equityAcc.id!,
                debit: diff.abs(),
                credit: 0,
                cashBoxId: null, // ✅
                description: 'tr_local_51f7f6'.tr()));
          }
        }
      }

      return await postJournalEntry(
          companyId: companyId,
          date: date,
          description: 'كشف رواتب شهر ${date.month}/${date.year}',
          reference:
              'PAYROLL-${date.year}-${date.month.toString().padLeft(2, '0')}',
          createdBy: userId,
          details: details,
          entryType: 'MANUAL');
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 💰 دوال POS وغيرها
  // ============================================================

  @Deprecated('POS sessions must be closed through close_pos_session_v1')
  Future<Map<String, dynamic>> createPosClosingEntry({
    required String companyId,
    required String userId,
    required String sessionNumber,
    required double totalSales,
    required double totalCash,
    required double totalCard,
    required double totalTransfer,
    required double totalWallet,
    required double openingBalance,
    required double actualCash,
    required double cashDifference,
    String? cashBoxId,
  }) async {
    return {
      'success': false,
      'error': 'تسوية جلسة POS المنفصلة معطّلة؛ استخدم close_pos_session_v1 الذري.',
    };
  }

  Future<Map<String, dynamic>> postSalesInvoiceLegacy({
    required String companyId,
    required String invoiceNumber,
    required DateTime date,
    required double amount,
    required String createdBy,
    String? customerName,
    String? paymentMethod,
    String? currency,
    double? exchangeRate,
  }) {
    return postSalesEntry(
        companyId: companyId,
        documentNumber: invoiceNumber,
        date: date,
        totalAmount: amount,
        taxAmount: 0,
        discountAmount: 0,
        bonusAmount: 0,
        paymentMethod: paymentMethod ?? 'cash',
        sourceType: 'sales',
        createdBy: createdBy,
        customerName: customerName,
        currency: currency,
        exchangeRate: exchangeRate);
  }

  Future<Map<String, dynamic>> postPOSEntryLegacy({
    required String companyId,
    required String userId,
    required String transactionNumber,
    required double totalAmount,
    required double taxAmount,
    required double discountAmount,
    required String paymentMethod,
    List<Map<String, dynamic>>? items,
    String? currency,
    double? exchangeRate,
  }) {
    return postSalesEntry(
        companyId: companyId,
        documentNumber: transactionNumber,
        date: DateTime.now(),
        totalAmount: totalAmount,
        taxAmount: taxAmount,
        discountAmount: discountAmount,
        bonusAmount: 0,
        paymentMethod: paymentMethod,
        sourceType: 'pos',
        createdBy: userId,
        items: items,
        currency: currency,
        exchangeRate: exchangeRate);
  }

  Future<Map<String, dynamic>> accrueSalariesLegacy({
    required String companyId,
    required DateTime date,
    required double totalSalaries,
    required double allowances,
    required double deductions,
    required double socialInsurance,
    required String userId,
  }) {
    final employees = [
      PayrollEmployeeDetail(
          employeeName: '_pdf_fragment_0012'.tr(),
          employeeId: 'all',
          basicSalary: totalSalaries,
          allowances: allowances,
          bonus: 0,
          companySocialInsurance: socialInsurance,
          socialInsuranceDeduction: deductions,
          advanceDeduction: 0,
          netSalary: totalSalaries + allowances - deductions,
          salaryAccountId: null,
          payableAccountId: null,
          advanceAccountId: null)
    ];
    return postPayrollEntry(
        companyId: companyId, date: date, userId: userId, employees: employees);
  }

  // ============================================================
  // 📦 دوال الصناديق الافتراضية وإنشاء حسابات الصناديق
  // ============================================================

  // ✅ تم حذف updateCashBoxBalance() و recordCashBoxTransaction()

  // ✅ تم تعديل ensureDefaultCashBox - إزالة current_balance
  Future<void> ensureDefaultCashBox(String companyId) async {
    try {
      final cashAccount = await getCashAccount(companyId);
      if (cashAccount == null) {
        debugPrint('❌ حساب 1100 غير موجود في شجرة الحسابات');
        return;
      }

      final existingDefault = await _supabase
          .from('cash_boxes')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_default', true)
          .eq('is_deleted', false)
          .maybeSingle();

      if (existingDefault != null) {
        await _supabase.from('cash_boxes').update(
            {'account_id': cashAccount.id}).eq('id', existingDefault['id']);
        debugPrint('✅ الصندوق الافتراضي موجود ومرتبط بحساب 1100');
        return;
      }

      // ✅ تم حذف 'current_balance': 0
      await _supabase.from('cash_boxes').insert({
        'name': 'tr_local_cc80f9'.tr(),
        'name_ar': 'tr_local_cc80f9'.tr(),
        'code': DefaultEntityCodes.cashBox,
        'company_id': companyId,
        'account_id': cashAccount.id,
        'box_type': 'cash',
        'currency_code': await getCompanyBaseCurrency(companyId),
        'is_default': true,
        'is_active': true,
        'is_closed': false,
        'is_deleted': false,
        // 'current_balance': 0, // ❌ تم الحذف لأن العمود غير موجود
        'opening_balance': 0,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
      debugPrint('✅ تم إنشاء الصندوق الافتراضي وربطه بحساب 1100');
    } catch (e) {
      debugPrint('❌ خطأ في ensureDefaultCashBox: $e');
    }
  }

  // ✅ تم تعديل createCashBoxAccount لاستخدام boxCode بدلاً من الثابت
  Future<AccountModel?> createCashBoxAccount({
    required String companyId,
    required String boxCode,
    required String boxName,
  }) async {
    try {
      final parentAccount = await getCashAccount(companyId);
      if (parentAccount == null) return null;

      // ✅ التعديل: استخدام boxCode بدلاً من DefaultEntityCodes.cashBox
      final accountCode = '${parentAccount.code}-$boxCode'; // ✅

      final newAccount = AccountModel(
        code: accountCode,
        name: boxName,
        nameAr: boxName,
        type: 'asset',
        companyId: companyId,
        parentId: parentAccount.id,
        isParent: false,
        isContra: false,
        isActive: true,
        balance: 0,
        normalBalance: 'debit',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      return await createAccount(newAccount);
    } catch (e) {
      debugPrint('❌ خطأ في createCashBoxAccount: $e');
      return null;
    }
  }

  // ============================================================
  // 🧹 دوال التنظيف
  // ============================================================
  // في AccountingService، أضف هذه الدوال بعد دوال الفترات المالية
  // ============================================================
  // 📅 دوال إقفال الفترات المالية
  // ============================================================

  Future<Map<String, dynamic>> _createClosingEntry({
    required String companyId,
    required String periodId,
    required String periodName,
    required String closedBy,
  }) async {
    try {
      final revenueAccounts = await _supabase
          .from('chart_of_accounts')
          .select('id, code, name_ar')
          .eq('company_id', companyId)
          .eq('type', 'revenue')
          .eq('is_active', true);
      final expenseAccounts = await _supabase
          .from('chart_of_accounts')
          .select('id, code, name_ar')
          .eq('company_id', companyId)
          .eq('type', 'expense')
          .eq('is_active', true);
      final systemAccounts = await _supabase
          .from('system_accounts')
          .select('account_type, account_id')
          .eq('company_id', companyId)
          .inFilter('account_type', ['INCOME_SUMMARY', 'RETAINED_EARNINGS']);

      String? incomeSummaryId, retainedEarningsId;
      for (var sa in systemAccounts) {
        if (sa['account_type'] == 'INCOME_SUMMARY') {
          incomeSummaryId = sa['account_id'];
        } else if (sa['account_type'] == 'RETAINED_EARNINGS') {
          retainedEarningsId = sa['account_id'];
        }
      }

      if (incomeSummaryId == null || retainedEarningsId == null) {
        final incomeSummary = await ensureAccountExists(
            code: '3500',
            name: 'Income Summary',
            nameAr: 'tr_local_cfe604'.tr(),
            type: 'equity',
            companyId: companyId);
        final retainedEarnings = await getCapitalAccount(companyId);
        if (incomeSummary == null || retainedEarnings == null) {
          return {
            'success': false,
            'error': 'tr_local_e964ac'.tr()
          };
        }
        incomeSummaryId = incomeSummary.id!;
        retainedEarningsId = retainedEarnings.id!;
      }

      double totalRevenue = 0, totalExpenses = 0;
      final details = <JournalDetailModel>[];

      for (var acc in revenueAccounts) {
        final balance =
            await getAccountBalance(accountId: acc['id'], periodId: periodId);
        if (balance > 0) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: acc['id'],
              debit: balance,
              credit: 0,
              cashBoxId: null,
              description: 'إقفال حساب ${acc['name_ar']}'));
          totalRevenue += balance;
        }
      }
      if (totalRevenue > 0) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: incomeSummaryId,
            debit: 0,
            credit: totalRevenue,
            cashBoxId: null,
            description: 'tr_local_ef1287'.tr()));
      }

      for (var acc in expenseAccounts) {
        final balance =
            await getAccountBalance(accountId: acc['id'], periodId: periodId);
        if (balance > 0) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: acc['id'],
              debit: 0,
              credit: balance,
              cashBoxId: null,
              description: 'إقفال حساب ${acc['name_ar']}'));
          totalExpenses += balance;
        }
      }
      if (totalExpenses > 0) {
        details.add(JournalDetailModel(
            entryId: '',
            accountId: incomeSummaryId,
            debit: totalExpenses,
            credit: 0,
            cashBoxId: null,
            description: 'tr_local_47eeb8'.tr()));
      }

      final netIncome = totalRevenue - totalExpenses;
      if (netIncome.abs() > 0.01) {
        if (netIncome > 0) {
          details.add(JournalDetailModel(
              entryId: '',
              accountId: incomeSummaryId,
              debit: netIncome,
              credit: 0,
              cashBoxId: null,
              description: 'tr_local_eaef28'.tr()));
          details.add(JournalDetailModel(
              entryId: '',
              accountId: retainedEarningsId,
              debit: 0,
              credit: netIncome,
              cashBoxId: null,
              description: 'tr_local_bc41c7'.tr()));
        } else {
          final loss = netIncome.abs();
          details.add(JournalDetailModel(
              entryId: '',
              accountId: retainedEarningsId,
              debit: loss,
              credit: 0,
              cashBoxId: null,
              description: 'tr_local_20e871'.tr()));
          details.add(JournalDetailModel(
              entryId: '',
              accountId: incomeSummaryId,
              debit: 0,
              credit: loss,
              cashBoxId: null,
              description: 'tr_local_650064'.tr()));
        }
      }

      if (details.isEmpty) {
        return {'success': false, 'error': 'tr_local_e57923'.tr()};
      }

      final result = await postJournalEntry(
        companyId: companyId,
        date: DateTime.now(),
        description: 'قيد إقفال الفترة $periodName',
        reference: 'CLOSING-${DateTime.now().millisecondsSinceEpoch}',
        createdBy: closedBy,
        details: details,
        entryType: 'CLOSING',
        periodId: periodId,
      );

      return {
        'success': true,
        'entry_id': result['entry_id'],
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<void> _createOpeningBalancesForPeriod({
    required String companyId,
    required String periodId,
    required String fromPeriodId,
  }) async {
    try {
      final balanceSheetAccounts = await _supabase
          .from('chart_of_accounts')
          .select('id, code, name_ar, type, normal_balance, is_contra')
          .eq('company_id', companyId)
          .filter('type', 'in', '("asset","liability","equity")')
          .eq('is_active', true);

      final openingBalances = <Map<String, dynamic>>[];

      for (var acc in balanceSheetAccounts) {
        final balance = await getAccountBalance(
            accountId: acc['id'], periodId: fromPeriodId);
        if (balance.abs() > 0.01) {
          bool isDebit;
          final normalBalance = acc['normal_balance'] as String?;
          final isContra = acc['is_contra'] ?? false;
          final type = acc['type'] as String;

          if (normalBalance != null) {
            isDebit = normalBalance == 'debit';
          } else if (isContra) {
            isDebit =
                type == 'liability' || type == 'equity' || type == 'revenue';
          } else {
            isDebit = type == 'asset' || type == 'expense';
          }

          openingBalances.add({
            'account_id': acc['id'],
            'amount': balance.abs(),
            'is_debit': isDebit,
            'description': 'tr_local_1de865'.tr()
          });
        }
      }

      if (openingBalances.isNotEmpty) {
        await postOpeningBalanceJournalEntry(
            companyId: companyId,
            userId: 'system',
            date: DateTime.now(),
            balances: openingBalances,
            description: 'tr_local_9a65a1'.tr(),
            periodId: periodId);
      }
    } catch (e) {
      debugPrint('❌ _createOpeningBalancesForPeriod: $e');
    }
  }
  // ============================================================
  // 📅 دوال الفترات المالية - واجهة PeriodService
  // ============================================================

  Future<FiscalPeriodModel?> getCurrentPeriod(String companyId) async {
    return await _periodService.getCurrentPeriod(companyId);
  }

  Future<FiscalPeriodModel?> getPeriodByDate(
      String companyId, DateTime date) async {
    return await _periodService.getPeriodByDate(companyId, date);
  }

  Future<Map<String, dynamic>> validatePeriodForTransaction({
    required String companyId,
    required DateTime transactionDate,
    bool allowClosed = false,
  }) async {
    return await _periodService.validatePeriod(
        companyId: companyId, date: transactionDate, allowClosed: allowClosed);
  }

  Future<List<FiscalPeriodModel>> getFiscalPeriods(String companyId) async {
    return await _periodService.getPeriods(companyId);
  }

  Future<List<FiscalPeriodModel>> getOpenPeriods(String companyId) async {
    return await _periodService.getOpenPeriods(companyId);
  }

  Future<FiscalPeriodModel?> getPeriodById(String periodId) async {
    return await _periodService.getPeriodById(periodId);
  }

  Future<Map<String, dynamic>> closeFiscalPeriod({
    required String periodId,
    required String companyId,
    required String closedBy,
    bool autoCreateNext = true,
  }) async {
    return await _closeFiscalPeriodInternal(
      periodId: periodId,
      companyId: companyId,
      closedBy: closedBy,
      autoCreateNext: autoCreateNext,
    );
  }

  // نسخة داخلية من closeFiscalPeriod موجودة بالفعل في الملف
  // ولكن سنعيد تعريفها هنا للتأكد
  Future<Map<String, dynamic>> _closeFiscalPeriodInternal({
    required String periodId,
    required String companyId,
    required String closedBy,
    bool autoCreateNext = true,
  }) async {
    try {
      // إغلاق الفترة عبر PeriodService
      final closed = await _periodService.closePeriod(periodId, closedBy);
      if (!closed) return {'success': false, 'error': 'tr_local_9ae422'.tr()};

      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        return {'success': false, 'error': 'tr_local_ad632b'.tr()};
      }

      // إنشاء قيد الإقفال
      final closingResult = await _createClosingEntry(
          companyId: companyId,
          periodId: periodId,
          periodName: period.periodName,
          closedBy: closedBy);

      if (!closingResult['success']) return closingResult;

      // تحديث الفترة بسند الإقفال
      await _supabase.from('fiscal_periods').update({
        'closing_entry_id': closingResult['entry_id'],
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', periodId);

      String? nextPeriodId;
      if (autoCreateNext) {
        final nextPeriod = await _periodService.getNextPeriod(
            companyId: companyId,
            periodNumber: period.periodNumber,
            year: period.year);
        if (nextPeriod != null) {
          nextPeriodId = nextPeriod.id;
          await _createOpeningBalancesForPeriod(
              companyId: companyId,
              periodId: nextPeriod.id!,
              fromPeriodId: periodId);
        }
      }

      return {
        'success': true,
        'message': 'tr_local_f41e04'.tr(),
        'period_id': periodId,
        'closing_entry_id': closingResult['entry_id'],
        'next_period_id': nextPeriodId
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  @override
  void dispose() {
    _codeCache.clear();
    _baseCurrencyCache.clear();
    super.dispose();
  }
}
