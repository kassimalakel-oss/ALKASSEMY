// lib/services/reports_service.dart
// ============================================================
// 📊 خدمة التقارير المحاسبية (ERP Edition)
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/ledger_entry.dart';
import '../models/trial_balance_model.dart';

class ReportsService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String? msg) {
    _error = msg;
    if (msg != null) debugPrint('❌ ReportsService: $msg');
    notifyListeners();
  }

  void _clearError() => _setError(null);

  String _dateToString(DateTime date) {
    return date.toIso8601String().split('T').first;
  }

  double _round2(double v) => double.parse(v.toStringAsFixed(2));

  // ============================================================
  // 📖 تقرير دفتر الأستاذ العام (General Ledger)
  // ============================================================

  /// جلب دفتر الأستاذ لحساب معين
  Future<List<LedgerEntry>> getAccountLedger({
    required String accountId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? branchId,
    String? costCenterId,
    String? partyId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{
        'p_account_id': accountId,
      };

      if (startDate != null) params['p_start_date'] = _dateToString(startDate);
      if (endDate != null) params['p_end_date'] = _dateToString(endDate);
      if (periodId != null && periodId.isNotEmpty) {
        params['p_period_id'] = periodId;
      }

      if (branchId != null && branchId.isNotEmpty) {
        params['p_branch_id'] = branchId;
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        params['p_cost_center_id'] = costCenterId;
      }
      if (partyId != null && partyId.isNotEmpty) {
        params['p_party_id'] = partyId;
      }

      final List<dynamic> response = await _supabase.rpc(
        'get_account_ledger_report_v1',
        params: params,
      );

      _setLoading(false);
      return response.map((json) {
        final entry = LedgerEntry.fromJson(json);
        return partyId == null ? entry : entry.copyWith(partyId: partyId);
      }).toList();
    } catch (e) {
      _setLoading(false);
      _setError('فشل جلب دفتر الأستاذ: $e');
      return [];
    }
  }

  /// جلب دفتر الأستاذ التحليلي مع المجاميع
  Future<Map<String, dynamic>> getAccountLedgerWithDetails({
    required String accountId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? branchId,
    String? costCenterId,
    String? partyId,
  }) async {
    try {
      final entries = await getAccountLedger(
        accountId: accountId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        branchId: branchId,
        costCenterId: costCenterId,
        partyId: partyId,
      );

      double totalDebit = 0.0;
      double totalCredit = 0.0;

      for (final entry in entries.where((entry) => !entry.isOpening)) {
        totalDebit += entry.debit;
        totalCredit += entry.credit;
      }

      final netMovement = totalDebit - totalCredit;
      final openingRows = entries.where((entry) => entry.isOpening);
      final openingBalance = openingRows.isNotEmpty ? openingRows.first.balance : 0.0;
      final closingBalance = entries.isNotEmpty ? entries.last.balance : openingBalance;

      final Map<String, double> debitByCurrency = {};
      final Map<String, double> creditByCurrency = {};

      for (final entry in entries.where((entry) => !entry.isOpening)) {
        final currency = entry.currencyCode ?? 'YER';
        debitByCurrency[currency] =
            (debitByCurrency[currency] ?? 0.0) + entry.debit;
        creditByCurrency[currency] =
            (creditByCurrency[currency] ?? 0.0) + entry.credit;
      }

      return {
        'entries': entries,
        'totalEntries': entries.length,
        'totalDebit': _round2(totalDebit),
        'totalCredit': _round2(totalCredit),
        'netMovement': _round2(netMovement),
        'openingBalance': _round2(openingBalance),
        'closingBalance': _round2(closingBalance),
        'debitByCurrency': debitByCurrency,
        'creditByCurrency': creditByCurrency,
        'hasOpeningEntry': entries.any((e) => e.isOpening),
      };
    } catch (e) {
      _setError('فشل جلب تفاصيل دفتر الأستاذ: $e');
      return {
        'entries': [],
        'totalEntries': 0,
        'totalDebit': 0.0,
        'totalCredit': 0.0,
        'netMovement': 0.0,
        'openingBalance': 0.0,
        'closingBalance': 0.0,
        'debitByCurrency': {},
        'creditByCurrency': {},
        'hasOpeningEntry': false,
      };
    }
  }

  // ============================================================
  // 👥 دفتر الأستاذ المساعد للجهات (Subledger / Statement of Account)
  // ============================================================

  /// جلب حركات جهة معينة (عميل أو مورد) من دفتر الأستاذ المساعد
  Future<List<LedgerEntry>> getPartyLedger({
    required String partyId,
    required String partyType, // 'customer', 'supplier', 'employee'
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{
        'p_party_id': partyId,
        'p_party_type': partyType,
      };

      if (startDate != null) params['p_start_date'] = _dateToString(startDate);
      if (endDate != null) params['p_end_date'] = _dateToString(endDate);
      if (periodId != null && periodId.isNotEmpty) {
        params['p_period_id'] = periodId;
      }

      if (branchId != null && branchId.isNotEmpty) {
        params['p_branch_id'] = branchId;
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        params['p_cost_center_id'] = costCenterId;
      }

      final List<dynamic> response = await _supabase.rpc(
        'get_party_ledger',
        params: params,
      );

      _setLoading(false);
      return response.map((json) => LedgerEntry.fromJson(json).copyWith(
        partyId: partyId,
        partyType: partyType,
      )).toList();
    } catch (e) {
      _setLoading(false);
      _setError('فشل جلب حركات الجهة: $e');
      return [];
    }
  }

  /// ✅ (جديد) كشف حساب تحليلي للجهة (Statement of Account)
  Future<Map<String, dynamic>> getPartyStatement({
    required String partyId,
    required String partyType,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final entries = await getPartyLedger(
        partyId: partyId,
        partyType: partyType,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      double totalDebit = 0.0;
      double totalCredit = 0.0;

      // الأرصدة التراكمية الديناميكية في حالة عدم معالجتها في الـ RPC
      double runningBalance = 0.0;
      final enrichedEntries = <LedgerEntry>[];

      for (final entry in entries) {
        // Opening rows seed the balance and are excluded from period turnover.
        if (!entry.isOpening) {
          totalDebit += entry.debit;
          totalCredit += entry.credit;
        }
        if (partyType == 'customer') {
          runningBalance += (entry.debit - entry.credit);
        } else {
          runningBalance += (entry.credit - entry.debit);
        }
        enrichedEntries.add(entry.copyWith(balance: runningBalance));
      }

      final openingRows = enrichedEntries.where((entry) => entry.isOpening);
      final openingBalance =
          openingRows.isNotEmpty ? openingRows.first.balance : 0.0;
      final closingBalance = runningBalance;

      return {
        'entries': enrichedEntries,
        'totalEntries': enrichedEntries.length,
        'totalDebit': _round2(totalDebit),
        'totalCredit': _round2(totalCredit),
        'openingBalance': _round2(openingBalance),
        'closingBalance': _round2(closingBalance),
        'hasOpeningEntry': enrichedEntries.any((e) => e.isOpening),
      };
    } catch (e) {
      _setError('فشل جلب كشف حساب الجهة: $e');
      return {
        'entries': [],
        'totalEntries': 0,
        'totalDebit': 0.0,
        'totalCredit': 0.0,
        'openingBalance': 0.0,
        'closingBalance': 0.0,
        'hasOpeningEntry': false,
      };
    }
  }

  // ============================================================
  // 📊 ميزان المراجعة (Trial Balance)
  // ============================================================

  Future<Map<String, dynamic>> getTrialBalance({
    required String companyId,
    DateTime? startDate,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{
        'p_company_id': companyId,
        'p_start_date': startDate != null ? _dateToString(startDate) : null,
        'p_end_date': asOfDate != null ? _dateToString(asOfDate) : null,
      };
      if (periodId != null && periodId.isNotEmpty) {
        params['p_period_id'] = periodId;
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        params['p_cash_box_id'] = cashBoxId;
      }
      if (branchId != null && branchId.isNotEmpty) {
        params['p_branch_id'] = branchId;
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        params['p_cost_center_id'] = costCenterId;
      }
      if (excludedEntryTypes != null && excludedEntryTypes.isNotEmpty) {
        params['p_excluded_entry_types'] = excludedEntryTypes;
      }

      final List<dynamic> response =
          await _supabase.rpc('get_trial_balance_report_v1', params: params);
      _setLoading(false);

      if (response.isEmpty) {
        return {
          'success': true,
          'accounts': <Map<String, dynamic>>[],
          'totalDebit': 0.0,
          'totalCredit': 0.0,
          'isBalanced': true,
          'totalAccounts': 0,
        };
      }

      final accounts = response
          .map((json) =>
              TrialBalanceModel.fromRpcResult(json as Map<String, dynamic>))
          .toList();
      final totalDebit =
          accounts.fold(0.0, (sum, acc) => sum + acc.closingBalanceDebit);
      final totalCredit =
          accounts.fold(0.0, (sum, acc) => sum + acc.closingBalanceCredit);

      return {
        'success': true,
        'accounts': accounts.map((acc) => acc.toJson()).toList(),
        'totalDebit': _round2(totalDebit),
        'totalCredit': _round2(totalCredit),
        'isBalanced': (totalDebit - totalCredit).abs() < 0.01,
        'totalAccounts': accounts.length,
        'periodId': periodId,
        'asOfDate': asOfDate != null ? _dateToString(asOfDate) : null,
      };
    } catch (e) {
      _setLoading(false);
      _setError('فشل جلب ميزان المراجعة: $e');
      return {
        'success': false,
        'accounts': <Map<String, dynamic>>[],
        'totalDebit': 0.0,
        'totalCredit': 0.0,
        'isBalanced': false,
        'totalAccounts': 0,
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 📊 قائمة الدخل (Income Statement)
  // ============================================================

  Future<Map<String, dynamic>> getIncomeStatement({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{
        'p_company_id': companyId,
        'p_start_date': _dateToString(startDate),
        'p_end_date': _dateToString(endDate),
      };

      if (periodId != null && periodId.isNotEmpty) {
        params['p_period_id'] = periodId;
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        params['p_cash_box_id'] = cashBoxId;
      }
      if (branchId != null && branchId.isNotEmpty) {
        params['p_branch_id'] = branchId;
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        params['p_cost_center_id'] = costCenterId;
      }
      if (excludedEntryTypes != null && excludedEntryTypes.isNotEmpty) {
        params['p_excluded_entry_types'] = excludedEntryTypes;
      }

      final response =
          await _supabase.rpc('get_income_statement', params: params);
      _setLoading(false);

      if (response == null) {
        return {
          'success': true,
          'revenue': [],
          'expenses': [],
          'totalRevenue': 0.0,
          'totalExpenses': 0.0,
          'netIncome': 0.0,
          'isProfit': false,
          'isLoss': false,
        };
      }

      final revenue = response['revenue'] as List? ?? [];
      final expenses = response['expenses'] as List? ?? [];
      final taxes = response['taxes'] as List? ?? [];
      final totalRevenue = (response['total_revenue'] ?? 0).toDouble();
      final totalExpenses = (response['total_expenses'] ?? 0).toDouble();
      final netIncome = (response['net_income'] ?? 0).toDouble();
      final totalTaxes = (response['total_taxes'] ?? 0).toDouble();

      return {
        'success': true,
        'revenue': revenue,
        'expenses': expenses,
        'taxes': taxes,
        'totalRevenue': _round2(totalRevenue),
        'totalExpenses': _round2(totalExpenses),
        'netIncome': _round2(netIncome),
        'totalTaxes': _round2(totalTaxes),
        'netIncomeBeforeTax':
            _round2((response['net_income_before_tax'] ?? netIncome).toDouble()),
        'netIncomeAfterTax':
            _round2((response['net_income_after_tax'] ?? netIncome).toDouble()),
        'baseCurrencyCode': response['base_currency_code']?.toString(),
        'isProfit': netIncome > 0,
        'isLoss': netIncome < 0,
        'startDate': _dateToString(startDate),
        'endDate': _dateToString(endDate),
      };
    } catch (e) {
      _setLoading(false);
      _setError('فشل جلب قائمة الدخل: $e');
      return {
        'success': false,
        'revenue': [],
        'expenses': [],
        'totalRevenue': 0.0,
        'totalExpenses': 0.0,
        'netIncome': 0.0,
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 📊 الميزانية العمومية (Balance Sheet)
  // ============================================================

  Future<Map<String, dynamic>> getBalanceSheet({
    required String companyId,
    required DateTime asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{
        'p_company_id': companyId,
        'p_as_of_date': _dateToString(asOfDate),
      };

      if (periodId != null && periodId.isNotEmpty) {
        params['p_period_id'] = periodId;
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        params['p_cash_box_id'] = cashBoxId;
      }
      if (branchId != null && branchId.isNotEmpty) {
        params['p_branch_id'] = branchId;
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        params['p_cost_center_id'] = costCenterId;
      }
      if (excludedEntryTypes != null && excludedEntryTypes.isNotEmpty) {
        params['p_excluded_entry_types'] = excludedEntryTypes;
      }

      final response = await _supabase.rpc('get_balance_sheet', params: params);
      _setLoading(false);

      if (response == null) {
        return {
          'success': true,
          'assets': [],
          'liabilities': [],
          'equity': [],
          'totalAssets': 0.0,
          'totalLiabilities': 0.0,
          'totalEquity': 0.0,
          'isBalanced': true,
        };
      }

      final assets = response['assets'] as List? ?? [];
      final liabilities = response['liabilities'] as List? ?? [];
      final equity = response['equity'] as List? ?? [];
      final totalAssets = (response['total_assets'] ?? 0).toDouble();
      final totalLiabilities = (response['total_liabilities'] ?? 0).toDouble();
      final totalEquity = (response['total_equity'] ?? 0).toDouble();

      final liabilitiesAndEquity = totalLiabilities + totalEquity;
      final difference = totalAssets - liabilitiesAndEquity;

      return {
        'success': true,
        'assets': assets,
        'liabilities': liabilities,
        'equity': equity,
        'totalAssets': _round2(totalAssets),
        'totalLiabilities': _round2(totalLiabilities),
        'totalEquity': _round2(totalEquity),
        'totalLiabilitiesAndEquity': _round2(liabilitiesAndEquity),
        'difference': _round2(difference),
        'isBalanced': difference.abs() < 0.01,
        'asOfDate': _dateToString(asOfDate),
      };
    } catch (e) {
      _setLoading(false);
      _setError('فشل جلب الميزانية العمومية: $e');
      return {
        'success': false,
        'assets': [],
        'liabilities': [],
        'equity': [],
        'totalAssets': 0.0,
        'totalLiabilities': 0.0,
        'totalEquity': 0.0,
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 📊 التدفقات النقدية (Cash Flow Statement)
  // ============================================================

  Future<Map<String, dynamic>> getCashFlow({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final params = <String, dynamic>{
        'p_company_id': companyId,
        'p_start_date': _dateToString(startDate),
        'p_end_date': _dateToString(endDate),
      };

      if (periodId != null && periodId.isNotEmpty) {
        params['p_period_id'] = periodId;
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        params['p_cash_box_id'] = cashBoxId;
      }
      if (branchId != null && branchId.isNotEmpty) {
        params['p_branch_id'] = branchId;
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        params['p_cost_center_id'] = costCenterId;
      }
      if (excludedEntryTypes != null && excludedEntryTypes.isNotEmpty) {
        params['p_excluded_entry_types'] = excludedEntryTypes;
      }

      final response = await _supabase.rpc('get_cash_flow', params: params);
      _setLoading(false);

      if (response == null) {
        return {
          'success': true,
          'operatingCashFlow': 0.0,
          'investingCashFlow': 0.0,
          'financingCashFlow': 0.0,
          'netCashFlow': 0.0,
          'openingCashBalance': 0.0,
          'closingCashBalance': 0.0,
          'details': [],
        };
      }

      final details = response['details'] as List? ?? [];
      final operatingCashFlow =
          (response['operating_cash_flow'] ?? 0).toDouble();
      final investingCashFlow =
          (response['investing_cash_flow'] ?? 0).toDouble();
      final financingCashFlow =
          (response['financing_cash_flow'] ?? 0).toDouble();
      final netCashFlow = (response['net_cash_flow'] ?? 0).toDouble();
      final openingBalance = (response['opening_cash_balance'] ?? 0).toDouble();
      final closingBalance = (response['closing_cash_balance'] ?? 0).toDouble();

      return {
        'success': true,
        'operatingCashFlow': _round2(operatingCashFlow),
        'investingCashFlow': _round2(investingCashFlow),
        'financingCashFlow': _round2(financingCashFlow),
        'netCashFlow': _round2(netCashFlow),
        'openingCashBalance': _round2(openingBalance),
        'closingCashBalance': _round2(closingBalance),
        'isPositive': netCashFlow > 0,
        'details': details,
        'startDate': _dateToString(startDate),
        'endDate': _dateToString(endDate),
      };
    } catch (e) {
      _setLoading(false);
      _setError('فشل جلب التدفقات النقدية: $e');
      return {
        'success': false,
        'operatingCashFlow': 0.0,
        'investingCashFlow': 0.0,
        'financingCashFlow': 0.0,
        'netCashFlow': 0.0,
        'openingCashBalance': 0.0,
        'closingCashBalance': 0.0,
        'isPositive': false,
        'details': [],
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 📊 ملخص الميزانيات (جميع التقارير دفعة واحدة)
  // ============================================================

  Future<Map<String, dynamic>> getFullFinancialReports({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final results = await Future.wait([
        getTrialBalance(
          companyId: companyId,
          startDate: startDate,
          asOfDate: endDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        ),
        getIncomeStatement(
          companyId: companyId,
          startDate: startDate,
          endDate: endDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        ),
        getBalanceSheet(
          companyId: companyId,
          asOfDate: endDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        ),
        getCashFlow(
          companyId: companyId,
          startDate: startDate,
          endDate: endDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        ),
      ]);

      _setLoading(false);

      return {
        'success': true,
        'trialBalance': results[0],
        'incomeStatement': results[1],
        'balanceSheet': results[2],
        'cashFlow': results[3],
        'periodId': periodId,
        'startDate': _dateToString(startDate),
        'endDate': _dateToString(endDate),
      };
    } catch (e) {
      _setLoading(false);
      _setError('فشل جلب التقارير المالية الكاملة: $e');
      return {
        'success': false,
        'trialBalance': {},
        'incomeStatement': {},
        'balanceSheet': {},
        'cashFlow': {},
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 📊 تقرير الحسابات حسب النوع (مساعد)
  // ============================================================

  Future<Map<String, List<Map<String, dynamic>>>> getAccountBalancesByType({
    required String companyId,
    DateTime? startDate,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final trialBalance = await getTrialBalance(
        companyId: companyId,
        startDate: startDate,
        asOfDate: asOfDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      final result = <String, List<Map<String, dynamic>>>{
        'asset': [],
        'liability': [],
        'equity': [],
        'revenue': [],
        'expense': [],
      };

      if (!trialBalance['success']) return result;

      final accounts = trialBalance['accounts'] as List? ?? [];
      for (final account in accounts) {
        if (account is Map<String, dynamic>) {
          final type = account['account_type'] ?? account['type'] ?? 'asset';
          if (result.containsKey(type)) {
            result[type]!.add(account);
          }
        }
      }

      return result;
    } catch (e) {
      _setError('فشل جلب أرصدة الحسابات: $e');
      return {};
    }
  }
}
