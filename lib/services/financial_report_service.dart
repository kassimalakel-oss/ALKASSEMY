// lib/services/financial_report_service.dart
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/financial_report_model.dart';
import '../models/fiscal_period_model.dart';
import '../models/account_model.dart';
import 'accounting_service.dart';
import 'period_service.dart';
import 'package:easy_localization/easy_localization.dart';
// 🆕 إضافة

class FinancialReportService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();

  String _reportCacheKey(String report, Map<String, dynamic> params) =>
      '$report:${jsonEncode(params)}';

  Future<void> _storeReportSnapshot(String companyId, String key, Map<String, dynamic> payload) async {
    await _offlineCache.put(OfflineCacheRecord(
      companyId: companyId,
      entityType: 'financial_report_snapshots',
      entityId: key,
      payload: payload,
      fetchedAt: DateTime.now().toUtc(),
    ));
  }

  Future<Map<String, dynamic>?> _readReportSnapshot(String companyId, String key) async {
    final rows = await _offlineCache.getAll(
      companyId: companyId,
      entityType: 'financial_report_snapshots',
    );
    for (final row in rows) {
      if (row.entityId == key) return row.payload;
    }
    return null;
  }
  final AccountingService _accountingService = AccountingService();
  final PeriodService _periodService = PeriodService();

  // 🆕 العملة الأساسية للشركة
  String? _baseCurrencyCode;
  String? _baseCurrencySymbol;

  // 🆕 دالة لجلب العملة الأساسية للشركة
  Future<void> _loadCompanyBaseCurrency(String companyId) async {
    try {
      _baseCurrencyCode =
          await _accountingService.getCompanyBaseCurrency(companyId);
      _baseCurrencySymbol = _getCurrencySymbol(_baseCurrencyCode ?? 'YER');
    } catch (e) {
      if (kDebugMode) print('⚠️ Error loading base currency: $e');
      _baseCurrencyCode = 'YER';
      _baseCurrencySymbol = '﷼';
    }
  }

  // 🆕 دالة مساعدة للحصول على رمز العملة
  String _getCurrencySymbol(String code) {
    switch (code) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'KWD':
        return 'tr_local_e560a3'.tr();
      default:
        return code;
    }
  }

  // ============================================================
  // 📋 جلب التقرير المالي المباشر من جدول financial_report
  // ============================================================
  Future<List<FinancialReportRaw>> getFinancialReportRaw({
    required String companyId,
    required String balanceDate,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕

      final response = await _supabase
          .from('financial_report')
          .select()
          .eq('company_id', companyId)
          .eq('balance_date', balanceDate)
          .order('account_code');

      return (response as List)
          .map((item) => FinancialReportRaw.fromJson(item))
          .toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting financial report raw: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب تقرير مالي مجمع مباشرة
  // ============================================================
  Future<AggregatedFinancialReport?> getAggregatedFinancialReport({
    required String companyId,
    required String balanceDate,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕

      final rawData = await getFinancialReportRaw(
        companyId: companyId,
        balanceDate: balanceDate,
      );

      if (rawData.isEmpty) return null;

      return rawData.toAggregatedReport(
        companyName: rawData.first.companyName,
        companyCurrency: rawData.first.companyCurrency,
        balanceDate: balanceDate,
        baseCurrency: _baseCurrencyCode, // 🆕
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error getting aggregated report: $e');
      return null;
    }
  }

  // ============================================================
  // 🧮 دالة مساعدة لجلب الفترة
  // ============================================================
  // ============================================================
  // 📊 ميزان المراجعة (Trial Balance) - مع دعم العملات
  // ============================================================
  Future<List<TrialBalanceItem>> getTrialBalance({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    await _loadCompanyBaseCurrency(companyId);

    FiscalPeriodModel? period;
    if (periodId != null && periodId.isNotEmpty) {
      period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        throw StateError('Fiscal period was not found for this company');
      }
    }

    final now = DateTime.now();
    final effectiveStartDate =
        period?.startDate ?? startDate ?? DateTime(now.year, now.month, now.day);
    final effectiveEndDate = period?.endDate ?? endDate ?? now;
    if (effectiveEndDate.isBefore(effectiveStartDate)) {
      throw ArgumentError('Invalid trial balance date range');
    }

    final params = <String, dynamic>{
      'p_company_id': companyId,
      'p_start_date': effectiveStartDate.toIso8601String().split('T').first,
      'p_end_date': effectiveEndDate.toIso8601String().split('T').first,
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

    final cacheKey = _reportCacheKey('trial_balance', params);
    dynamic raw;
    try {
      raw = await _supabase.rpc('get_trial_balance_report_v1', params: params);
      if (raw is List) {
        await _storeReportSnapshot(companyId, cacheKey, {
          'rows': List<Map<String, dynamic>>.from(raw),
        });
      }
    } catch (error) {
      final cached = await _readReportSnapshot(companyId, cacheKey);
      if (cached == null || cached['rows'] is! List) rethrow;
      raw = cached['rows'];
      if (kDebugMode) debugPrint('Using cached trial balance snapshot: $error');
    }
    if (raw is! List) {
      throw StateError('Trial balance RPC returned an invalid response');
    }

    final currency = _baseCurrencyCode ?? 'YER';
    final symbol = _getCurrencySymbol(currency);
    final items = raw.map((value) {
      final item = Map<String, dynamic>.from(value as Map);
      double number(String key) =>
          (item[key] as num?)?.toDouble() ??
          double.tryParse(item[key]?.toString() ?? '') ??
          0;

      return TrialBalanceItem(
        accountCode: item['account_code']?.toString() ?? '',
        accountName: item['account_name']?.toString() ?? '',
        accountNameAr: item['account_name_ar']?.toString() ?? '',
        accountType: item['account_type']?.toString() ?? '',
        openingBalanceDebit: number('opening_debit'),
        openingBalanceCredit: number('opening_credit'),
        periodDebit: number('period_debit'),
        periodCredit: number('period_credit'),
        closingBalanceDebit: number('closing_debit'),
        closingBalanceCredit: number('closing_credit'),
        currency: currency,
        currencySymbol: symbol,
        exchangeRate: 1.0,
      );
    }).toList()
      ..sort((a, b) => a.accountCode.compareTo(b.accountCode));

    return items;
  }

  Future<TrialBalancePeriodResult> getTrialBalanceByPeriod({
    required String companyId,
    required String periodId,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕

      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        return TrialBalancePeriodResult(
          success: false,
          error: 'tr_local_ad632b'.tr(),
          items: [],
          period: null,
        );
      }

      final items = await getTrialBalance(
        companyId: companyId,
        periodId: periodId,
      );

      return TrialBalancePeriodResult(
        success: true,
        error: null,
        items: items,
        period: period,
      );
    } catch (e) {
      return TrialBalancePeriodResult(
        success: false,
        error: e.toString(),
        items: [],
        period: null,
      );
    }
  }

  // ============================================================
  // 📊 قائمة الدخل (Income Statement) - مع دعم العملات
  // ============================================================
  Future<IncomeStatement> getIncomeStatement({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    await _loadCompanyBaseCurrency(companyId);
    FiscalPeriodModel? period;
    if (periodId != null && periodId.isNotEmpty) {
      period = await _periodService.getPeriodById(periodId);
    }
    final effectiveStartDate = period?.startDate ?? startDate ?? DateTime.now();
    final effectiveEndDate = period?.endDate ?? endDate ?? DateTime.now();
    if (effectiveEndDate.isBefore(effectiveStartDate)) {
      throw ArgumentError('Invalid report date range');
    }

    final params = <String, dynamic>{
      'p_company_id': companyId,
      'p_start_date': effectiveStartDate.toIso8601String().split('T').first,
      'p_end_date': effectiveEndDate.toIso8601String().split('T').first,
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

    final cacheKey = _reportCacheKey('income_statement', params);
    dynamic raw;
    try {
      raw = await _supabase.rpc('get_income_statement', params: params);
      if (raw is Map) {
        await _storeReportSnapshot(companyId, cacheKey, Map<String, dynamic>.from(raw));
      }
    } catch (error) {
      final cached = await _readReportSnapshot(companyId, cacheKey);
      if (cached == null) rethrow;
      raw = cached;
      if (kDebugMode) debugPrint('Using cached income statement snapshot: $error');
    }
    if (raw == null || raw is! Map) {
      throw StateError('Income statement returned an invalid response');
    }
    final response = Map<String, dynamic>.from(raw);
    final baseCurrency =
        response['base_currency_code']?.toString() ?? _baseCurrencyCode ?? 'YER';
    final symbol = _getCurrencySymbol(baseCurrency);

    List<IncomeStatementItem> parseItems(dynamic source, String type) {
      final rows = source as List? ?? [];
      return rows.map((value) {
        final item = Map<String, dynamic>.from(value as Map);
        return IncomeStatementItem(
          accountCode: item['account_code']?.toString() ?? '',
          accountName: item['account_name']?.toString() ?? '',
          accountNameAr: item['account_name_ar']?.toString() ?? '',
          type: type,
          amount: (item['balance'] as num?)?.toDouble() ?? 0,
          currency: baseCurrency,
          currencySymbol: symbol,
        );
      }).toList();
    }

    final revenues = parseItems(response['revenue'], 'revenue');
    final expenses = parseItems(response['expenses'], 'expense');
    final taxes = parseItems(response['taxes'], 'tax');
    final totalRevenues = (response['total_revenue'] as num?)?.toDouble() ?? 0;
    final totalExpenses = (response['total_expenses'] as num?)?.toDouble() ?? 0;
    final totalTaxes = (response['total_taxes'] as num?)?.toDouble() ?? 0;
    final netIncome = (response['net_income'] as num?)?.toDouble() ??
        totalRevenues - totalExpenses;

    return IncomeStatement(
      revenues: revenues,
      expenses: expenses,
      totalRevenues: totalRevenues,
      totalExpenses: totalExpenses,
      netIncome: netIncome,
      startDate: effectiveStartDate,
      endDate: effectiveEndDate,
      taxes: taxes,
      totalTaxes: totalTaxes,
      netIncomeBeforeTax:
          (response['net_income_before_tax'] as num?)?.toDouble() ??
              netIncome + totalTaxes,
      netIncomeAfterTax:
          (response['net_income_after_tax'] as num?)?.toDouble() ?? netIncome,
      periodId: period?.id ?? periodId,
      periodName: period?.periodName,
      companyCurrency: baseCurrency,
      baseCurrency: baseCurrency,
    );
  }

  // ============================================================
  // 📊 الميزانية العمومية (Balance Sheet) - مع دعم العملات
  // ============================================================
  Future<BalanceSheet> getBalanceSheet({
    required String companyId,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    await _loadCompanyBaseCurrency(companyId);

    FiscalPeriodModel? period;
    if (periodId != null && periodId.isNotEmpty) {
      period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        throw StateError('Fiscal period was not found for this company');
      }
    }
    final effectiveAsOfDate = period?.endDate ?? asOfDate ?? DateTime.now();

    final params = <String, dynamic>{
      'p_company_id': companyId,
      'p_as_of_date': effectiveAsOfDate.toIso8601String().split('T').first,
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

    final cacheKey = _reportCacheKey('balance_sheet', params);
    dynamic raw;
    try {
      raw = await _supabase.rpc('get_balance_sheet', params: params);
      if (raw is Map) {
        await _storeReportSnapshot(companyId, cacheKey, Map<String, dynamic>.from(raw));
      }
    } catch (error) {
      final cached = await _readReportSnapshot(companyId, cacheKey);
      if (cached == null) rethrow;
      raw = cached;
      if (kDebugMode) debugPrint('Using cached balance sheet snapshot: $error');
    }
    if (raw == null || raw is! Map) {
      throw StateError('Balance sheet RPC returned an invalid response');
    }
    final response = Map<String, dynamic>.from(raw);
    final currency =
        response['base_currency_code']?.toString() ?? _baseCurrencyCode ?? 'YER';
    final symbol = _getCurrencySymbol(currency);
    final balanceDate = effectiveAsOfDate.toIso8601String().split('T').first;

    double number(dynamic value) {
      if (value is num) return value.toDouble();
      return double.tryParse(value?.toString() ?? '') ?? 0;
    }

    List<Map<String, dynamic>> rows(String key) {
      final source = response[key] as List? ?? const [];
      return source
          .map((value) => Map<String, dynamic>.from(value as Map))
          .toList();
    }

    FinancialReportRaw toRaw(Map<String, dynamic> item, String fallbackType) {
      final type = item['account_type']?.toString() ?? fallbackType;
      final balance = number(item['balance']);
      final isAsset = type == 'asset';
      final double debit = isAsset
          ? (balance > 0 ? balance : 0.0)
          : (balance < 0 ? -balance : 0.0);
      final double credit = isAsset
          ? (balance < 0 ? -balance : 0.0)
          : (balance > 0 ? balance : 0.0);
      return FinancialReportRaw(
        companyId: companyId,
        companyName: '',
        companyCurrency: currency,
        accountId: item['account_id']?.toString() ?? '',
        accountCode: item['account_code']?.toString() ?? '',
        accountName: item['account_name']?.toString() ?? '',
        accountType: type,
        balanceDate: balanceDate,
        openingDebit: 0,
        openingCredit: 0,
        periodDebit: 0,
        periodCredit: 0,
        closingDebit: debit,
        closingCredit: credit,
        netClosingBalance: balance,
        periodId: period?.id ?? periodId,
        periodName: period?.periodName,
        currency: currency,
        exchangeRate: 1.0,
      );
    }

    final assetRows = rows('assets');
    final liabilityRows = rows('liabilities');
    final equityRows = rows('equity');

    final currentAssets = <FinancialReportRaw>[];
    final fixedAssets = <BalanceSheetItem>[];
    for (final item in assetRows) {
      final code = item['account_code']?.toString() ?? '';
      final balance = number(item['balance']);
      if (code.startsWith('11') ||
          code.startsWith('12') ||
          code.startsWith('13') ||
          code.startsWith('14')) {
        currentAssets.add(toRaw(item, 'asset'));
      } else {
        fixedAssets.add(BalanceSheetItem(
          accountCode: code,
          accountName: item['account_name']?.toString() ?? '',
          accountNameAr: item['account_name_ar']?.toString() ?? '',
          category: 'fixed_asset',
          amount: balance.abs().toDouble(),
          currency: currency,
          currencySymbol: symbol,
        ));
      }
    }

    final currentLiabilities = <FinancialReportRaw>[];
    final longTermLiabilities = <BalanceSheetItem>[];
    for (final item in liabilityRows) {
      final code = item['account_code']?.toString() ?? '';
      final balance = number(item['balance']);
      if (code.startsWith('21')) {
        currentLiabilities.add(toRaw(item, 'liability'));
      } else {
        longTermLiabilities.add(BalanceSheetItem(
          accountCode: code,
          accountName: item['account_name']?.toString() ?? '',
          accountNameAr: item['account_name_ar']?.toString() ?? '',
          category: 'long_term_liability',
          amount: balance.abs().toDouble(),
          currency: currency,
          currencySymbol: symbol,
        ));
      }
    }

    return BalanceSheet(
      currentAssets: currentAssets,
      fixedAssets: fixedAssets,
      currentLiabilities: currentLiabilities,
      longTermLiabilities: longTermLiabilities,
      equity: equityRows.map((item) => toRaw(item, 'equity')).toList(),
      totalAssets: number(response['total_assets']),
      totalLiabilities: number(response['total_liabilities']),
      totalEquity: number(response['total_equity']),
      asOfDate: effectiveAsOfDate,
      periodId: period?.id ?? periodId,
      periodName: period?.periodName,
      companyCurrency: currency,
      baseCurrency: currency,
    );
  }

  Future<Map<String, double>> _getPostedBaseMovement({
    required String companyId,
    required String accountId,
    DateTime? startDate,
    required DateTime endDate,
  }) async {
    if (_baseCurrencyCode == null) {
      await _loadCompanyBaseCurrency(companyId);
    }
    final baseCurrency = _baseCurrencyCode ?? 'YER';
    var query = _supabase
        .from('journal_details')
        .select('debit, credit, base_currency_debit, base_currency_credit, '
            'currency_code, exchange_rate, '
            'journal_entries!inner(date, company_id, is_posted, is_deleted, '
            'exchange_rate, currency_code, currency)')
        .eq('account_id', accountId)
        .eq('journal_entries.company_id', companyId)
        .eq('journal_entries.is_posted', true)
        .lte('journal_entries.date', endDate.toIso8601String().split('T').first);
    if (startDate != null) {
      query = query.gte(
          'journal_entries.date', startDate.toIso8601String().split('T').first);
    }
    final rows = await query;
    double debit = 0;
    double credit = 0;

    double toBase({
      required dynamic snapshot,
      required dynamic amount,
      required String? currencyCode,
      required dynamic exchangeRate,
    }) {
      if (snapshot != null) return (snapshot as num).toDouble();
      final original = (amount as num?)?.toDouble() ?? 0;
      if (original == 0 ||
          (currencyCode ?? baseCurrency).toUpperCase() ==
              baseCurrency.toUpperCase()) {
        return original;
      }
      final rate = (exchangeRate as num?)?.toDouble();
      if (rate == null || rate <= 0) {
        throw StateError(
            'REPORT_CURRENCY_SNAPSHOT_MISSING: missing base snapshot and valid exchange rate');
      }
      return original / rate;
    }

    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw);
      final header = Map<String, dynamic>.from(
          row['journal_entries'] as Map? ?? const {});
      if (header['is_deleted'] == true) continue;
      final currency = (row['currency_code'] ??
              header['currency_code'] ??
              header['currency'])
          ?.toString();
      final rate = row['exchange_rate'] ?? header['exchange_rate'];
      debit += toBase(
        snapshot: row['base_currency_debit'],
        amount: row['debit'],
        currencyCode: currency,
        exchangeRate: rate,
      );
      credit += toBase(
        snapshot: row['base_currency_credit'],
        amount: row['credit'],
        currencyCode: currency,
        exchangeRate: rate,
      );
    }
    return {'debit': debit, 'credit': credit};
  }

  Future<double> _getPostedBaseBalance({
    required String companyId, required AccountModel account, required DateTime asOfDate,
  }) async {
    final movement = await _getPostedBaseMovement(
      companyId: companyId, accountId: account.id!, endDate: asOfDate);
    final debit = movement['debit'] ?? 0;
    final credit = movement['credit'] ?? 0;
    if (account.code == '3200') return credit - debit;
    if (account.code.startsWith('11')) return debit - credit;
    return account.isDebitNormal ? debit - credit : credit - debit;
  }
  // Cash flow is derived from posted cash-account journal movements only.
  Future<CashFlowStatement> getCashFlowStatement({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    if (endDate.isBefore(startDate)) {
      throw ArgumentError('Invalid report date range');
    }
    await _loadCompanyBaseCurrency(companyId);
    final params = <String, dynamic>{
      'p_company_id': companyId,
      'p_start_date': startDate.toIso8601String().split('T').first,
      'p_end_date': endDate.toIso8601String().split('T').first,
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

    final raw = await _supabase.rpc('get_cash_flow', params: params);
    if (raw == null || raw is! Map) {
      throw StateError('Cash-flow report returned an invalid response');
    }
    final response = Map<String, dynamic>.from(raw);
    double number(String key) => (response[key] as num?)?.toDouble() ?? 0;
    final currency =
        response['base_currency_code']?.toString() ?? _baseCurrencyCode ?? 'YER';
    final symbol = _getCurrencySymbol(currency);
    final details = response['details'] as List? ?? [];

    List<CashFlowItem> items(String category) {
      final result = <CashFlowItem>[];
      for (final rawItem in details) {
        final item = Map<String, dynamic>.from(rawItem as Map);
        if (item['category']?.toString() != category) continue;
        final code = item['account_code']?.toString() ?? '';
        final name = item['account_name_ar']?.toString().trim().isNotEmpty == true
            ? item['account_name_ar'].toString()
            : item['account_name']?.toString() ?? '';
        result.add(CashFlowItem(
          description: code.isEmpty ? name : '$code - $name',
          amount: (item['amount'] as num?)?.toDouble() ?? 0,
          category: category,
          currency: currency,
          currencySymbol: symbol,
        ));
      }
      result.sort((a, b) => a.description.compareTo(b.description));
      return result;
    }

    final operating = number('operating_cash_flow');
    final investing = number('investing_cash_flow');
    final financing = number('financing_cash_flow');
    final net = number('net_cash_flow');
    final opening = number('opening_cash_balance');
    final closing = number('closing_cash_balance');
    if ((closing - opening - net).abs() > 0.01 ||
        (net - operating - investing - financing).abs() > 0.01) {
      throw StateError('Cash-flow report failed reconciliation checks');
    }

    return CashFlowStatement(
      operatingActivities: items('operating'),
      investingActivities: items('investing'),
      financingActivities: items('financing'),
      netOperatingCashFlow: operating,
      netInvestingCashFlow: investing,
      netFinancingCashFlow: financing,
      netCashFlow: net,
      beginningCashBalance: opening,
      endingCashBalance: closing,
      startDate: startDate,
      endDate: endDate,
      periodId: periodId,
      companyCurrency: currency,
      baseCurrency: currency,
    );
  }

  // Retained earnings roll-forward from posted ledger balances and movements.
  Future<Map<String, double>> getRetainedEarningsStatement({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    if (endDate.isBefore(startDate)) throw ArgumentError('Invalid report date range');
    final accounts = await _accountingService.getAccounts(companyId);
    final retained = accounts.where((a) => a.code == '3200').toList();
    // A missing 3200 ledger account must not hide the calculated retained earnings; report it as an unreconciled ledger control.
    final withdrawals = accounts.where((a) => a.code == '3300' && a.type == 'equity').toList();
    final priorDate = startDate.subtract(const Duration(days: 1));
    double ledgerOpening = 0, ledgerClosing = 0;
    double priorNetIncome = 0, priorDistributions = 0;
    double netIncome = 0, distributions = 0;
    for (final account in retained) {
      ledgerOpening += await _getPostedBaseBalance(companyId: companyId, account: account, asOfDate: priorDate);
      ledgerClosing += await _getPostedBaseBalance(companyId: companyId, account: account, asOfDate: endDate);
    }
    for (final account in withdrawals) {
      final prior = await _getPostedBaseMovement(companyId: companyId, accountId: account.id!, endDate: priorDate);
      priorDistributions += (prior['debit'] ?? 0) - (prior['credit'] ?? 0);
      final current = await _getPostedBaseMovement(companyId: companyId, accountId: account.id!, startDate: startDate, endDate: endDate);
      distributions += (current['debit'] ?? 0) - (current['credit'] ?? 0);
    }
    for (final account in accounts.where((a) => a.type == 'revenue')) {
      final prior = await _getPostedBaseMovement(companyId: companyId, accountId: account.id!, endDate: priorDate);
      priorNetIncome += (prior['credit'] ?? 0) - (prior['debit'] ?? 0);
      final current = await _getPostedBaseMovement(companyId: companyId, accountId: account.id!, startDate: startDate, endDate: endDate);
      netIncome += (current['credit'] ?? 0) - (current['debit'] ?? 0);
    }
    for (final account in accounts.where((a) => a.type == 'expense')) {
      final prior = await _getPostedBaseMovement(companyId: companyId, accountId: account.id!, endDate: priorDate);
      priorNetIncome -= (prior['debit'] ?? 0) - (prior['credit'] ?? 0);
      final current = await _getPostedBaseMovement(companyId: companyId, accountId: account.id!, startDate: startDate, endDate: endDate);
      netIncome -= (current['debit'] ?? 0) - (current['credit'] ?? 0);
    }
    final opening = ledgerOpening + priorNetIncome - priorDistributions;
    final calculated = opening + netIncome - distributions;
    return {
      'opening_retained_earnings': opening,
      'ledger_opening_retained_earnings': ledgerOpening,
      'has_retained_earnings_account': retained.isEmpty ? 0 : 1,
      'retained_account_nature_invalid': retained.any((a) => a.normalBalance != 'credit') ? 1 : 0,
      'net_income': netIncome,
      'distributions': distributions,
      'calculated_closing_retained_earnings': calculated,
      'ledger_closing_retained_earnings': ledgerClosing,
      'reconciliation_difference': ledgerClosing - calculated,
    };
  }

  // ============================================================
  // 📊 ملخص مالي شامل - مع دعم العملات
  // ============================================================
  Future<Map<String, dynamic>> getFinancialSummary({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? branchId,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕
      final baseCurrency = _baseCurrencyCode ?? 'YER';
      final currencySymbol = _baseCurrencySymbol ?? '﷼';

      FiscalPeriodModel? period;
      DateTime effectiveStartDate;
      DateTime effectiveEndDate;

      if (periodId != null && periodId.isNotEmpty) {
        period = await _periodService.getPeriodById(periodId);
        if (period != null) {
          effectiveStartDate = period.startDate;
          effectiveEndDate = period.endDate;
        } else {
          effectiveStartDate = startDate ?? DateTime.now();
          effectiveEndDate = endDate ?? DateTime.now();
        }
      } else {
        effectiveStartDate = startDate ?? DateTime.now();
        effectiveEndDate = endDate ?? DateTime.now();
      }

      final dashboardSummary = await _accountingService
          .getDashboardSummary(
        companyId,
        periodId: periodId,
        branchId: branchId,
      );

      final incomeStatement = await getIncomeStatement(
        companyId: companyId,
        startDate: effectiveStartDate,
        endDate: effectiveEndDate,
        periodId: periodId,
        branchId: branchId,
      );

      final balanceSheet = await getBalanceSheet(
        companyId: companyId,
        periodId: periodId,
        branchId: branchId,
      );

      return {
        ...dashboardSummary,
        'baseCurrency': baseCurrency, // 🆕
        'currencySymbol': currencySymbol, // 🆕
        'totalRevenues': incomeStatement.totalRevenues,
        'totalExpenses': incomeStatement.totalExpenses,
        'netIncome': incomeStatement.netIncome,
        'totalTaxes': incomeStatement.totalTaxes,
        'netIncomeBeforeTax': incomeStatement.netIncomeBeforeTax,
        'totalAssets': balanceSheet.totalAssets,
        'totalLiabilities': balanceSheet.totalLiabilities,
        'totalEquity': balanceSheet.totalEquity,
        'profitMargin': incomeStatement.totalRevenues > 0
            ? (incomeStatement.netIncome / incomeStatement.totalRevenues) * 100
            : 0,
        'currentRatio': balanceSheet.currentRatio,
        'debtToEquityRatio': balanceSheet.debtToEquityRatio,
        'startDate': effectiveStartDate,
        'endDate': effectiveEndDate,
        'periodId': periodId,
        'periodName': period?.periodName,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting financial summary: $e');
      return {
        'cashBalance': 0.0,
        'bankBalance': 0.0,
        'baseCurrency': 'YER',
        'currencySymbol': '﷼',
        'totalRevenues': 0.0,
        'totalExpenses': 0.0,
        'netIncome': 0.0,
        'totalTaxes': 0.0,
        'netIncomeBeforeTax': 0.0,
        'totalAssets': 0.0,
        'totalLiabilities': 0.0,
        'totalEquity': 0.0,
        'profitMargin': 0.0,
        'currentRatio': 0.0,
        'debtToEquityRatio': 0.0,
        'startDate': DateTime.now(),
        'endDate': DateTime.now(),
        'periodId': null,
        'periodName': null,
      };
    }
  }

// ============================================================
// 📊 أرصدة الحسابات الرئيسية - مع دعم العملات
// ============================================================
  Future<Map<String, dynamic>> getMainAccountBalances({
    required String companyId,
    DateTime? asOfDate,
    String? periodId,
    String? branchId,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId);

      final cashAccount = await _accountingService.getCashAccount(companyId);
      final bankAccount = await _accountingService.getBankAccount(companyId);
      final receivablesAccount =
          await _accountingService.getCustomersAccount(companyId);
      final payablesAccount =
          await _accountingService.getSuppliersAccount(companyId);
      final inventoryAccount =
          await _accountingService.getInventoryAccount(companyId);
      final capitalAccount =
          await _accountingService.getCapitalAccount(companyId);

      double cashBalance = 0;
      double bankBalance = 0;
      double receivablesBalance = 0;
      double payablesBalance = 0;
      double inventoryBalance = 0;
      double capitalBalance = 0;

      if (cashAccount?.id != null) {
        cashBalance = await _accountingService.getAccountBalanceDirect(
          accountId: cashAccount!.id!,
          asOfDate: asOfDate,
          periodId: periodId,
        );
      }

      if (bankAccount?.id != null) {
        bankBalance = await _accountingService.getAccountBalanceDirect(
          accountId: bankAccount!.id!,
          asOfDate: asOfDate,
          periodId: periodId,
        );
      }

      if (receivablesAccount?.id != null) {
        receivablesBalance = await _accountingService.getAccountBalanceDirect(
          accountId: receivablesAccount!.id!,
          asOfDate: asOfDate,
          periodId: periodId,
        );
      }

      if (payablesAccount?.id != null) {
        payablesBalance = await _accountingService.getAccountBalanceDirect(
          accountId: payablesAccount!.id!,
          asOfDate: asOfDate,
          periodId: periodId,
        );
      }

      if (inventoryAccount?.id != null) {
        inventoryBalance = await _accountingService.getAccountBalanceDirect(
          accountId: inventoryAccount!.id!,
          asOfDate: asOfDate,
          periodId: periodId,
        );
      }

      if (capitalAccount?.id != null) {
        capitalBalance = await _accountingService.getAccountBalanceDirect(
          accountId: capitalAccount!.id!,
          asOfDate: asOfDate,
          periodId: periodId,
        );
      }

      return {
        'cash': cashBalance,
        'bank': bankBalance,
        'receivables': receivablesBalance,
        'payables': payablesBalance.abs(),
        'inventory': inventoryBalance,
        'capital': capitalBalance.abs(),
        'totalLiquidAssets': cashBalance + bankBalance,
        'netWorkingCapital': (cashBalance +
                bankBalance +
                receivablesBalance +
                inventoryBalance) -
            payablesBalance.abs(),
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting main account balances: $e');
      return {
        'cash': 0.0,
        'bank': 0.0,
        'receivables': 0.0,
        'payables': 0.0,
        'inventory': 0.0,
        'capital': 0.0,
        'totalLiquidAssets': 0.0,
        'netWorkingCapital': 0.0,
      };
    }
  }

  // ============================================================
  // 📊 مقارنة الفترات المالية
  // ============================================================
  Future<Map<String, dynamic>> comparePeriods({
    required String companyId,
    required DateTime currentStart,
    required DateTime currentEnd,
    required DateTime previousStart,
    required DateTime previousEnd,
    String? currentPeriodId,
    String? previousPeriodId,
    String? branchId,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕

      final currentIncome = await getIncomeStatement(
        companyId: companyId,
        startDate: currentStart,
        endDate: currentEnd,
        periodId: currentPeriodId,
      );

      final previousIncome = await getIncomeStatement(
        companyId: companyId,
        startDate: previousStart,
        endDate: previousEnd,
        periodId: previousPeriodId,
      );

      final revenueChange =
          currentIncome.totalRevenues - previousIncome.totalRevenues;
      final expenseChange =
          currentIncome.totalExpenses - previousIncome.totalExpenses;
      final netIncomeChange =
          currentIncome.netIncome - previousIncome.netIncome;

      final baseCurrency = _baseCurrencyCode ?? 'YER';
      final currencySymbol = _baseCurrencySymbol ?? '﷼';

      return {
        'baseCurrency': baseCurrency, // 🆕
        'currencySymbol': currencySymbol, // 🆕
        'currentPeriod': {
          'revenues': currentIncome.totalRevenues,
          'expenses': currentIncome.totalExpenses,
          'netIncome': currentIncome.netIncome,
          'totalTaxes': currentIncome.totalTaxes,
          'profitMargin': currentIncome.profitMargin,
          'periodId': currentPeriodId,
          'periodName': currentIncome.periodName,
        },
        'previousPeriod': {
          'revenues': previousIncome.totalRevenues,
          'expenses': previousIncome.totalExpenses,
          'netIncome': previousIncome.netIncome,
          'totalTaxes': previousIncome.totalTaxes,
          'profitMargin': previousIncome.profitMargin,
          'periodId': previousPeriodId,
          'periodName': previousIncome.periodName,
        },
        'changes': {
          'revenueChange': revenueChange,
          'expenseChange': expenseChange,
          'netIncomeChange': netIncomeChange,
          'revenueChangePercent': previousIncome.totalRevenues != 0
              ? (revenueChange / previousIncome.totalRevenues) * 100
              : 0,
          'netIncomeChangePercent': previousIncome.netIncome != 0
              ? (netIncomeChange / previousIncome.netIncome.abs()) * 100
              : 0,
        },
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error comparing periods: $e');
      return {};
    }
  }
}

// ============================================================
// 📦 نموذج نتيجة ميزان المراجعة حسب الفترة
// ============================================================

class TrialBalancePeriodResult {
  final bool success;
  final String? error;
  final List<TrialBalanceItem> items;
  final FiscalPeriodModel? period;

  TrialBalancePeriodResult({
    required this.success,
    this.error,
    required this.items,
    this.period,
  });

  bool get isSuccess => success;
  String get periodName => period?.periodName ?? 'lbl_بدون_فترة'.tr();
  int get totalItems => items.length;

  double get totalDebit =>
      items.fold(0.0, (sum, item) => sum + item.closingBalanceDebit);
  double get totalCredit =>
      items.fold(0.0, (sum, item) => sum + item.closingBalanceCredit);
  bool get isBalanced => (totalDebit - totalCredit).abs() < 0.01;
  double get difference => (totalDebit - totalCredit).abs();
}
