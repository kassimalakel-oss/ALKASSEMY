// lib/services/financial_report_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/financial_report_model.dart';
import '../models/fiscal_period_model.dart';
import 'accounting_service.dart';
import 'period_service.dart';
import '../models/account_model.dart';
import 'package:easy_localization/easy_localization.dart';
// 🆕 إضافة

class FinancialReportService {
  final SupabaseClient _supabase = SupabaseConfig.client;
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
  // 🧮 دالة مساعدة لجلب رصيد حساب في تاريخ معين (مع دعم العملة)
  // ============================================================
  Future<Map<String, double>> _getAccountBalanceUpToDate({
    required String accountId,
    required DateTime upToDate,
    String? periodId, // 🆕
  }) async {
    try {
      final balance = await _accountingService.getAccountBalanceDirect(
        accountId: accountId,
        asOfDate: upToDate,
        periodId: periodId,
      );

      final account = await _accountingService.getAccountById(accountId);
      final isDebitNature =
          account?.type == 'asset' || account?.type == 'expense';

      if (isDebitNature) {
        return balance >= 0
            ? {'debit': balance, 'credit': 0}
            : {'debit': 0, 'credit': balance.abs()};
      } else {
        return balance >= 0
            ? {'debit': 0, 'credit': balance}
            : {'debit': balance.abs(), 'credit': 0};
      }
    } catch (e) {
      if (kDebugMode) print('❌ Error getting account balance: $e');
      return {'debit': 0, 'credit': 0};
    }
  }

  // ============================================================
  // 🧮 دالة مساعدة لجلب حركات حساب في فترة معينة
  // ============================================================
  Future<Map<String, double>> _getAccountMovementsInPeriod({
    required String accountId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
  }) async {
    try {
      final details = await _accountingService.getJournalDetailsByAccount(
        accountId: accountId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
      );

      double debit = 0;
      double credit = 0;

      for (var detail in details) {
        debit += detail.debit;
        credit += detail.credit;
      }

      return {'debit': debit, 'credit': credit};
    } catch (e) {
      if (kDebugMode) print('❌ Error getting account movements: $e');
      return {'debit': 0, 'credit': 0};
    }
  }

  // ============================================================
  // 🧮 دالة مساعدة لتصفية الحسابات حسب النوع
  // ============================================================
  Future<List<AccountModel>> _getAccountsByType(
      String companyId, String type) async {
    final accounts = await _accountingService.getAccounts(companyId);
    return accounts.where((a) => a.type == type).toList();
  }

  // ============================================================
  // 🆕 جلب سعر الصرف للعملة
  // ============================================================
  // ============================================================
  // 📊 ميزان المراجعة (Trial Balance) - مع دعم العملات
  // ============================================================
  Future<List<TrialBalanceItem>> getTrialBalance({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕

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

      final rpcResult = await _accountingService.getTrialBalanceByPeriod(
        companyId: companyId,
        periodId: periodId ?? '',
      );

      if (rpcResult.isNotEmpty) {
        return rpcResult.map((item) {
          final openingDebit = (item['opening_debit'] ?? 0).toDouble();
          final openingCredit = (item['opening_credit'] ?? 0).toDouble();
          final periodDebit = (item['period_debit'] ?? 0).toDouble();
          final periodCredit = (item['period_credit'] ?? 0).toDouble();
          final closingDebit = (item['closing_debit'] ?? 0).toDouble();
          final closingCredit = (item['closing_credit'] ?? 0).toDouble();
          final currency = item['currency'] ?? 'YER';
          final exchangeRate = (item['exchange_rate'] ?? 1.0).toDouble();

          return TrialBalanceItem(
            accountCode: item['account_code'] ?? '',
            accountName: item['account_name'] ?? '',
            accountNameAr: item['account_name_ar'] ?? '',
            accountType: item['account_type'] ?? '',
            openingBalanceDebit: openingDebit,
            openingBalanceCredit: openingCredit,
            periodDebit: periodDebit,
            periodCredit: periodCredit,
            closingBalanceDebit: closingDebit,
            closingBalanceCredit: closingCredit,
            currency: currency, // 🆕
            currencySymbol: _getCurrencySymbol(currency), // 🆕
            exchangeRate: exchangeRate, // 🆕
          );
        }).toList();
      }

      // Fallback: حساب يدوي
      final accounts = await _accountingService.getAccounts(companyId);
      final List<TrialBalanceItem> trialBalance = [];

      for (var account in accounts) {
        final openingDate = DateTime(effectiveStartDate.year,
            effectiveStartDate.month, effectiveStartDate.day - 1);
        final openingBalance = await _getAccountBalanceUpToDate(
          accountId: account.id!,
          upToDate: openingDate,
          periodId: periodId,
        );

        final periodMovements = await _getAccountMovementsInPeriod(
          accountId: account.id!,
          startDate: effectiveStartDate,
          endDate: effectiveEndDate,
          periodId: periodId,
        );

        final openingDebit = openingBalance['debit'] ?? 0;
        final openingCredit = openingBalance['credit'] ?? 0;
        final periodDebit = periodMovements['debit'] ?? 0;
        final periodCredit = periodMovements['credit'] ?? 0;

        final closingDebit = openingDebit + periodDebit;
        final closingCredit = openingCredit + periodCredit;

        final currency = _baseCurrencyCode ?? 'YER';
        const exchangeRate = 1.0;

        trialBalance.add(TrialBalanceItem(
          accountCode: account.code,
          accountName: account.name,
          accountNameAr: account.nameAr,
          accountType: account.type,
          openingBalanceDebit: openingDebit,
          openingBalanceCredit: openingCredit,
          periodDebit: periodDebit,
          periodCredit: periodCredit,
          closingBalanceDebit: closingDebit,
          closingBalanceCredit: closingCredit,
          currency: currency, // 🆕
          currencySymbol: _getCurrencySymbol(currency), // 🆕
          exchangeRate: exchangeRate, // 🆕
        ));
      }

      return trialBalance;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting trial balance: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 ميزان المراجعة حسب الفترة (Trial Balance By Period)
  // ============================================================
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
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕
      final baseCurrency = _baseCurrencyCode ?? 'YER';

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

      final revenueAccounts = await _getAccountsByType(companyId, 'revenue');
      final expenseAccounts = await _getAccountsByType(companyId, 'expense');

      final allAccounts = await _accountingService.getAccounts(companyId);
      final taxAccounts = allAccounts
          .where((a) => a.code == '2140' || a.code == '2145')
          .toList();

      final List<IncomeStatementItem> revenues = [];
      final List<IncomeStatementItem> expenses = [];
      final List<IncomeStatementItem> taxes = [];

      double totalRevenues = 0;
      double totalExpenses = 0;
      double totalTaxes = 0;

      // حساب إيرادات الفترة
      for (var account in revenueAccounts) {
        final movement = await _getAccountMovementsInPeriod(
          accountId: account.id!,
          startDate: effectiveStartDate,
          endDate: effectiveEndDate,
          periodId: periodId,
        );
        final movementCredit = movement['credit'] ?? 0;
        final movementDebit = movement['debit'] ?? 0;
        final amount = movementCredit - movementDebit;

        if (amount.abs() > 0.01) {
          revenues.add(IncomeStatementItem(
            accountCode: account.code,
            accountName: account.name,
            accountNameAr: account.nameAr,
            type: 'revenue',
            amount: amount,
            currency: baseCurrency, // 🆕
            currencySymbol: _getCurrencySymbol(baseCurrency), // 🆕
          ));
          totalRevenues += amount;
        }
      }

      // حساب مصروفات الفترة
      for (var account in expenseAccounts) {
        final movement = await _getAccountMovementsInPeriod(
          accountId: account.id!,
          startDate: effectiveStartDate,
          endDate: effectiveEndDate,
          periodId: periodId,
        );
        final movementDebit = movement['debit'] ?? 0;
        final movementCredit = movement['credit'] ?? 0;
        final amount = movementDebit - movementCredit;

        if (amount.abs() > 0.01) {
          expenses.add(IncomeStatementItem(
            accountCode: account.code,
            accountName: account.name,
            accountNameAr: account.nameAr,
            type: 'expense',
            amount: amount,
            currency: baseCurrency, // 🆕
            currencySymbol: _getCurrencySymbol(baseCurrency), // 🆕
          ));
          totalExpenses += amount;
        }
      }

      // حساب الضرائب
      for (var account in taxAccounts) {
        final movement = await _getAccountMovementsInPeriod(
          accountId: account.id!,
          startDate: effectiveStartDate,
          endDate: effectiveEndDate,
          periodId: periodId,
        );
        final movementCredit = movement['credit'] ?? 0;
        final movementDebit = movement['debit'] ?? 0;
        final taxAmount = (movementCredit - movementDebit).abs();

        if (taxAmount > 0.01) {
          taxes.add(IncomeStatementItem(
            accountCode: account.code,
            accountName: account.name,
            accountNameAr: account.nameAr,
            type: 'tax',
            amount: taxAmount,
            currency: baseCurrency, // 🆕
            currencySymbol: _getCurrencySymbol(baseCurrency), // 🆕
          ));
          totalTaxes += taxAmount;
        }
      }

      revenues.sort((a, b) => a.accountCode.compareTo(b.accountCode));
      expenses.sort((a, b) => a.accountCode.compareTo(b.accountCode));
      taxes.sort((a, b) => a.accountCode.compareTo(b.accountCode));

      final netIncome = totalRevenues - totalExpenses;
      final netIncomeBeforeTax = netIncome + totalTaxes;
      final effectivePeriodId = period?.id ?? periodId;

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
        netIncomeBeforeTax: netIncomeBeforeTax,
        netIncomeAfterTax: netIncome,
        periodId: effectivePeriodId,
        periodName: period?.periodName,
        companyCurrency: _baseCurrencyCode ?? 'YER', // 🆕
        baseCurrency: baseCurrency, // 🆕
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error getting income statement: $e');
      return IncomeStatement(
        revenues: [],
        expenses: [],
        totalRevenues: 0,
        totalExpenses: 0,
        netIncome: 0,
        startDate: DateTime.now(),
        endDate: DateTime.now(),
        taxes: [],
        totalTaxes: 0,
        netIncomeBeforeTax: 0,
        netIncomeAfterTax: 0,
        periodId: null,
        periodName: null,
        companyCurrency: 'YER',
        baseCurrency: 'YER',
      );
    }
  }

  // ============================================================
  // 📊 الميزانية العمومية (Balance Sheet) - مع دعم العملات
  // ============================================================
  Future<BalanceSheet> getBalanceSheet({
    required String companyId,
    DateTime? asOfDate,
    String? periodId,
  }) async {
    try {
      await _loadCompanyBaseCurrency(companyId); // 🆕
      final baseCurrency = _baseCurrencyCode ?? 'YER';

      FiscalPeriodModel? period;
      DateTime effectiveAsOfDate;

      if (periodId != null && periodId.isNotEmpty) {
        period = await _periodService.getPeriodById(periodId);
        if (period != null) {
          effectiveAsOfDate = period.endDate;
        } else {
          effectiveAsOfDate = asOfDate ?? DateTime.now();
        }
      } else {
        effectiveAsOfDate = asOfDate ?? DateTime.now();
      }

      final accounts = await _accountingService.getAccounts(companyId);

      final List<FinancialReportRaw> currentAssets = [];
      final List<BalanceSheetItem> fixedAssets = [];
      final List<FinancialReportRaw> currentLiabilities = [];
      final List<BalanceSheetItem> longTermLiabilities = [];
      final List<FinancialReportRaw> equity = [];

      double totalAssets = 0;
      double totalLiabilities = 0;
      double totalEquity = 0;

      for (var account in accounts) {
        if (account.isParent || !account.isActive) continue;

        final balance = await _accountingService.getAccountBalanceDirect(
          accountId: account.id!,
          asOfDate: effectiveAsOfDate,
          periodId: periodId,
        );

        if (balance.abs() < 0.01) continue;

        final rawItem = FinancialReportRaw(
          companyId: companyId,
          companyName: '',
          companyCurrency: baseCurrency, // 🆕
          accountId: account.id!,
          accountCode: account.code,
          accountName: account.name,
          accountType: account.type,
          balanceDate: effectiveAsOfDate.toIso8601String().split('T')[0],
          openingDebit: 0,
          openingCredit: 0,
          periodDebit: 0,
          periodCredit: 0,
          closingDebit: account.type == 'asset' || account.type == 'expense'
              ? balance.abs()
              : 0,
          closingCredit: account.type == 'liability' ||
                  account.type == 'equity' ||
                  account.type == 'revenue'
              ? balance.abs()
              : 0,
          netClosingBalance: balance,
          currency: baseCurrency, // 🆕
          exchangeRate: 1.0, // 🆕
        );

        if (account.type == 'asset') {
          if (account.code.startsWith('11') ||
              account.code.startsWith('12') ||
              account.code.startsWith('13') ||
              account.code.startsWith('14')) {
            currentAssets.add(rawItem);
          } else {
            fixedAssets.add(BalanceSheetItem(
              accountCode: account.code,
              accountName: account.name,
              accountNameAr: account.nameAr,
              category: 'fixed_asset',
              amount: balance,
              currency: baseCurrency, // 🆕
              currencySymbol: _getCurrencySymbol(baseCurrency), // 🆕
            ));
          }
          totalAssets += balance;
        } else if (account.type == 'liability') {
          if (account.code.startsWith('21')) {
            currentLiabilities.add(rawItem);
          } else {
            longTermLiabilities.add(BalanceSheetItem(
              accountCode: account.code,
              accountName: account.name,
              accountNameAr: account.nameAr,
              category: 'long_term_liability',
              amount: balance.abs(),
              currency: baseCurrency, // 🆕
              currencySymbol: _getCurrencySymbol(baseCurrency), // 🆕
            ));
          }
          totalLiabilities += balance.abs();
        } else if (account.type == 'equity') {
          equity.add(rawItem);
          totalEquity += balance.abs();
        }
      }

      final effectivePeriodId = period?.id ?? periodId;

      return BalanceSheet(
        currentAssets: currentAssets,
        fixedAssets: fixedAssets,
        currentLiabilities: currentLiabilities,
        longTermLiabilities: longTermLiabilities,
        equity: equity,
        totalAssets: totalAssets,
        totalLiabilities: totalLiabilities,
        totalEquity: totalEquity,
        asOfDate: effectiveAsOfDate,
        periodId: effectivePeriodId,
        periodName: period?.periodName,
        companyCurrency: baseCurrency, // 🆕
        baseCurrency: baseCurrency, // 🆕
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error getting balance sheet: $e');
      return BalanceSheet(
        currentAssets: [],
        fixedAssets: [],
        currentLiabilities: [],
        longTermLiabilities: [],
        equity: [],
        totalAssets: 0,
        totalLiabilities: 0,
        totalEquity: 0,
        asOfDate: DateTime.now(),
        periodId: null,
        periodName: null,
        companyCurrency: 'YER',
        baseCurrency: 'YER',
      );
    }
  }

  Future<Map<String, double>> _getPostedBaseMovement({
    required String companyId, required String accountId,
    DateTime? startDate, required DateTime endDate,
  }) async {
    var query = _supabase.from('journal_details').select('debit, credit, base_currency_debit, base_currency_credit, exchange_rate, journal_entries!inner(date, company_id, is_posted, is_deleted, exchange_rate)')
      .eq('account_id', accountId)
      .eq('journal_entries.company_id', companyId)
      .eq('journal_entries.is_posted', true)
      .lte('journal_entries.date', endDate.toIso8601String().split('T').first);
    if (startDate != null) {
      query = query.gte('journal_entries.date', startDate.toIso8601String().split('T').first);
    }
    final rows = await query;
    double debit = 0, credit = 0;
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw);
      if (row['journal_entries']?['is_deleted'] == true) continue;
      final rate = (row['exchange_rate'] as num?)?.toDouble() ??
          (row['journal_entries']?['exchange_rate'] as num?)?.toDouble() ?? 1;
      debit += (row['base_currency_debit'] as num?)?.toDouble() ??
          ((row['debit'] as num?)?.toDouble() ?? 0) * rate;
      credit += (row['base_currency_credit'] as num?)?.toDouble() ??
          ((row['credit'] as num?)?.toDouble() ?? 0) * rate;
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
  }) async {
    if (endDate.isBefore(startDate)) throw ArgumentError('Invalid report date range');
    await _loadCompanyBaseCurrency(companyId);
    final currency = _baseCurrencyCode ?? 'YER';
    final symbol = _baseCurrencySymbol ?? '﷼';
    final accounts = await _accountingService.getAccounts(companyId);
    final cashAccounts = accounts.where((a) =>
        a.type == 'asset' && a.code.startsWith('11') && a.code.length >= 4).toList();
    if (cashAccounts.isEmpty) {
      throw StateError('No cash or bank accounts (11xx) are configured');
    }
    final cashIds = cashAccounts.map((a) => a.id!).toSet();
    double opening = 0, closing = 0;
    for (final account in cashAccounts) {
      opening += await _getPostedBaseBalance(companyId: companyId, account: account, asOfDate: startDate.subtract(const Duration(days: 1)));
      closing += await _getPostedBaseBalance(companyId: companyId, account: account, asOfDate: endDate);
    }

    var query = _supabase.from('journal_details').select('''
      entry_id, account_id, debit, credit, base_currency_debit,
      base_currency_credit, exchange_rate,
      journal_entries!inner(id, date, description, company_id, is_posted, is_deleted, period_id, exchange_rate)
    ''')
      .eq('journal_entries.company_id', companyId)
      .eq('journal_entries.is_posted', true)
      .gte('journal_entries.date', startDate.toIso8601String().split('T').first)
      .lte('journal_entries.date', endDate.toIso8601String().split('T').first);
    if (periodId != null && periodId.isNotEmpty) {
      query = query.eq('journal_entries.period_id', periodId);
    }
    final rows = await query;
    final accountById = {for (final account in accounts) account.id!: account};
    final entries = <String, List<Map<String, dynamic>>>{};
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw);
      if (row['journal_entries']?['is_deleted'] == true) continue;
      final id = row['entry_id']?.toString();
      if (id != null) entries.putIfAbsent(id, () => []).add(row);
    }

    double debit(Map<String, dynamic> row) {
      final value = row['base_currency_debit'];
      if (value != null) return (value as num).toDouble();
      return ((row['debit'] ?? 0) as num).toDouble() *
          ((row['exchange_rate'] ?? row['journal_entries']?['exchange_rate'] ?? 1) as num).toDouble();
    }
    double credit(Map<String, dynamic> row) {
      final value = row['base_currency_credit'];
      if (value != null) return (value as num).toDouble();
      return ((row['credit'] ?? 0) as num).toDouble() *
          ((row['exchange_rate'] ?? row['journal_entries']?['exchange_rate'] ?? 1) as num).toDouble();
    }
    String category(Map<String, dynamic> row) {
      final account = accountById[row['account_id']?.toString()];
      if (account == null) return 'operating';
      if (account.type == 'asset' && account.code.startsWith('15')) return 'investing';
      if (account.type == 'equity' ||
          (account.type == 'liability' && account.code.startsWith('25'))) {
        return 'financing';
      }
      return 'operating';
    }

    final totals = <String, double>{'operating': 0, 'investing': 0, 'financing': 0};
    final grouped = <String, Map<String, double>>{
      'operating': {}, 'investing': {}, 'financing': {}
    };
    for (final lines in entries.values) {
      final cashLines = lines.where((r) => cashIds.contains(r['account_id']?.toString())).toList();
      if (cashLines.isEmpty) continue;
      final cashChange = cashLines.fold<double>(0, (s, r) => s + debit(r) - credit(r));
      if (cashChange.abs() < 0.005) continue;
      final counterpart = lines.where((r) => !cashIds.contains(r['account_id']?.toString())).toList();
      final weightTotal = counterpart.fold<double>(0, (s, r) => s + debit(r).abs() + credit(r).abs());
      if (counterpart.isEmpty || weightTotal <= 0) continue;
      for (final line in counterpart) {
        final weight = (debit(line).abs() + credit(line).abs()) / weightTotal;
        final kind = category(line);
        final amount = cashChange * weight;
        totals[kind] = totals[kind]! + amount;
        final account = accountById[line['account_id']?.toString()];
        final label = account == null ? 'Journal entry' : account.code + ' - ' + account.nameAr;
        grouped[kind]![label] = (grouped[kind]![label] ?? 0) + amount;
      }
    }
    List<CashFlowItem> items(String kind) {
      final result = grouped[kind]!.entries
          .where((e) => e.value.abs() >= 0.005)
          .map((e) => CashFlowItem(
                description: e.key, amount: e.value, category: kind,
                currency: currency, currencySymbol: symbol))
          .toList();
      result.sort((x, y) => x.description.compareTo(y.description));
      return result;
    }
    final netOperating = totals['operating']!;
    final netInvesting = totals['investing']!;
    final netFinancing = totals['financing']!;
    final classifiedNetChange = netOperating + netInvesting + netFinancing;
    final actualNetChange = closing - opening;
    if ((actualNetChange - classifiedNetChange).abs() > 0.01) {
      throw StateError('Cash-flow activities do not reconcile to the cash balance change');
    }
    return CashFlowStatement(
      operatingActivities: items('operating'),
      investingActivities: items('investing'),
      financingActivities: items('financing'),
      netOperatingCashFlow: netOperating,
      netInvestingCashFlow: netInvesting,
      netFinancingCashFlow: netFinancing,
      netCashFlow: actualNetChange,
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
          .getDashboardSummary(companyId, periodId: periodId);

      final incomeStatement = await getIncomeStatement(
        companyId: companyId,
        startDate: effectiveStartDate,
        endDate: effectiveEndDate,
        periodId: periodId,
      );

      final balanceSheet = await getBalanceSheet(
        companyId: companyId,
        periodId: periodId,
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
