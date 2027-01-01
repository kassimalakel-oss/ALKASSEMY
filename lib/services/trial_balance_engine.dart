// lib/services/trial_balance_engine.dart
// ============================================================
// 📊 محرك ميزان المراجعة - النسخة النهائية المُصححة
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/period_service.dart';
import '../services/currency_service.dart';
import '../models/fiscal_period_model.dart';

import 'package:easy_localization/easy_localization.dart';
// ============================================================
// 📊 المحرك الرئيسي
// ============================================================

/// Matches get_trial_balance_report_v1: the configured normal side is
/// metadata; closing debit/credit columns follow the signed ledger net.
String resolveTrialBalanceNormalBalance({
  required String accountType,
  String? configuredNormalBalance,
}) {
  final configured = configuredNormalBalance?.trim().toLowerCase();
  if (configured == 'debit' || configured == 'credit') return configured!;
  return const ['liability', 'equity', 'revenue'].contains(
    accountType.trim().toLowerCase(),
  )
      ? 'credit'
      : 'debit';
}

Map<String, double> calculateTrialBalanceClosingSides(double netBalance) => {
      'debit': netBalance > 0 ? netBalance : 0.0,
      'credit': netBalance < 0 ? -netBalance : 0.0,
    };

class TrialBalanceEngine {
  final SupabaseClient _supabase = Supabase.instance.client;
  final PeriodService _periodService = PeriodService();
  final CurrencyService _currencyService = CurrencyService();

  // ✅ كاش لأسعار الصرف
  final Map<String, double> _exchangeRateCache = {};

  // ✅ كاش للأرصدة الافتتاحية - ثلاثة مستويات (المفتاح -> الحساب -> الرصيد)
  Map<String, Map<String, Map<String, double>>>? _openingBalancesCache;

  // ============================================================
  // 📊 توليد ميزان المراجعة
  // ============================================================
  Future<TrialBalanceReport> generateTrialBalance({
    required String companyId,
    required String periodId,
    DateTime? asOfDate,
    String? baseCurrencyCode,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        throw Exception('tr_local_ad632b'.tr());
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final displayCurrency = baseCurrencyCode ?? baseCurrency?.code ?? 'USD';

      // Do not reuse balances after journal data may have changed.
      _openingBalancesCache = null;

      final startDate = period.startDate;
      final endDate = asOfDate ?? period.endDate;
      final excludedTypes = excludedEntryTypes ?? ['CLOSING', 'OPENING'];

      debugPrint(
          '📊 Generating trial balance for period: ${period.periodName}');

      final allAccounts = await _supabase
          .from('chart_of_accounts')
          .select('*')
          .eq('company_id', companyId)
          .or('is_active.is.null,is_active.eq.true')
          .order('code');

      if (allAccounts.isEmpty) {
        debugPrint('⚠️ No active accounts found');
        return TrialBalanceReport(
          periodId: periodId,
          periodName: period.periodName,
          asOfDate: endDate,
          accounts: [],
          totalDebit: 0,
          totalCredit: 0,
          isBalanced: true,
          generatedAt: DateTime.now(),
          baseCurrencyCode: displayCurrency,
        );
      }

      debugPrint('✅ Found ${allAccounts.length} active accounts');

      // ✅ بناء الاستعلام - بدون period_id
      var query = _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              *,
              account:chart_of_accounts(*)
            )
          ''')
          .eq('company_id', companyId)
          .gte('date', startDate.toIso8601String().split('T').first)
          .lte('date', endDate.toIso8601String().split('T').first)
          .eq('is_posted', true)
          .or('is_deleted.is.null,is_deleted.eq.false');

      for (var type in excludedTypes) {
        query = query.neq('entry_type', type);
      }

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }

      final entries = await query;
      debugPrint('📝 Found ${entries.length} journal entries');

      Map<String, double> periodDebitMap = {};
      Map<String, double> periodCreditMap = {};
      Map<String, CurrencySummary> currencySummaries = {};

      _exchangeRateCache.clear();

      for (var entry in entries) {
        if (entry['is_deleted'] == true) continue;
        final entryPeriodId = entry['period_id']?.toString();
        if (entryPeriodId != null && entryPeriodId != period.id) continue;
        final entryCurrency = entry['currency_code'] as String? ?? 'USD';
        final entryDate = DateTime.parse(entry['date']);
        final details = entry['journal_details'] as List? ?? [];

        for (var line in details) {
          if (cashBoxId != null && cashBoxId.isNotEmpty &&
              (line['cash_box_id'] ?? entry['cash_box_id'])?.toString() != cashBoxId) {
            continue;
          }
          final account = line['account'];
          if (account == null) continue;

          final accountId = account['id'] as String;
          double debit = (line['debit'] ?? 0).toDouble();
          double credit = (line['credit'] ?? 0).toDouble();
          final lineCurrency =
              line['currency_code'] as String? ?? entryCurrency;

          final useBaseSnapshots = displayCurrency == baseCurrency?.code;
          final debitSnapshot = line['base_currency_debit'];
          final creditSnapshot = line['base_currency_credit'];
          final debitInBase = useBaseSnapshots && debitSnapshot is num
              ? debitSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: debit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );
          final creditInBase = useBaseSnapshots && creditSnapshot is num
              ? creditSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: credit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );

          periodDebitMap[accountId] =
              (periodDebitMap[accountId] ?? 0) + debitInBase;
          periodCreditMap[accountId] =
              (periodCreditMap[accountId] ?? 0) + creditInBase;

          if (!currencySummaries.containsKey(lineCurrency)) {
            currencySummaries[lineCurrency] = CurrencySummary(
              currencyCode: lineCurrency,
              totalDebit: 0,
              totalCredit: 0,
            );
          }
          currencySummaries[lineCurrency]!.totalDebit += debit;
          currencySummaries[lineCurrency]!.totalCredit += credit;
        }
      }

      // ✅ جلب الأرصدة الافتتاحية - محسوبة من جميع القيود السابقة
      final openingBalances = await _getOpeningBalances(
        companyId: companyId,
        period: period,
        displayCurrency: displayCurrency,
        useBaseSnapshots: displayCurrency == baseCurrency?.code,
        excludedEntryTypes: excludedTypes,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      debugPrint('📊 Retrieved ${openingBalances.length} opening balances');

      List<AccountTrialBalance> finalBalances = [];
      double totalDebit = 0;
      double totalCredit = 0;

      for (var account in allAccounts) {
        final accountId = account['id'] as String;
        final accountCode = account['code'] ?? '';
        final accountName = account['name_ar'] ?? account['name'] ?? '';
        final accountType =
            (account['account_type'] ?? account['type'] ?? '').toString();
        final normalBalance = resolveTrialBalanceNormalBalance(
          accountType: accountType,
          configuredNormalBalance: account['normal_balance']?.toString(),
        );

        final opening =
            openingBalances[accountId] ?? {'debit': 0.0, 'credit': 0.0};
        final openingDebit = opening['debit'] ?? 0.0;
        final openingCredit = opening['credit'] ?? 0.0;

        final periodDebit = periodDebitMap[accountId] ?? 0.0;
        final periodCredit = periodCreditMap[accountId] ?? 0.0;

        final netBalance = openingDebit +
            periodDebit -
            openingCredit -
            periodCredit;
        final closingSides = calculateTrialBalanceClosingSides(netBalance);
        final closingDebit = closingSides['debit']!;
        final closingCredit = closingSides['credit']!;

        final accountBalance = AccountTrialBalance(
          accountId: accountId,
          accountCode: accountCode,
          accountName: accountName,
          accountType: accountType,
          normalBalance: normalBalance,
          openingDebitBalance: openingDebit,
          openingCreditBalance: openingCredit,
          periodDebitBalance: periodDebit,
          periodCreditBalance: periodCredit,
          debitBalance: closingDebit,
          creditBalance: closingCredit,
          currencyCode: displayCurrency,
        );

        finalBalances.add(accountBalance);
        totalDebit += closingDebit;
        totalCredit += closingCredit;
      }

      finalBalances.sort((a, b) => a.accountCode.compareTo(b.accountCode));

      final isBalanced = (totalDebit - totalCredit).abs() < 0.01;

      debugPrint('✅ Trial balance generated successfully');
      debugPrint('📊 Total Debit: $totalDebit, Total Credit: $totalCredit');

      return TrialBalanceReport(
        periodId: periodId,
        periodName: period.periodName,
        asOfDate: endDate,
        accounts: finalBalances,
        totalDebit: totalDebit,
        totalCredit: totalCredit,
        isBalanced: isBalanced,
        generatedAt: DateTime.now(),
        baseCurrencyCode: displayCurrency,
        currencySummaries: currencySummaries,
        usedCurrencies: currencySummaries.keys.toList(),
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
    } catch (e) {
      debugPrint('❌ Error generating trial balance: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 جلب الأرصدة الافتتاحية - النسخة المُصححة
  // ============================================================
  Future<Map<String, Map<String, double>>> _getOpeningBalances({
    required String companyId,
    required FiscalPeriodModel period,
    required String displayCurrency,
    required bool useBaseSnapshots,
    required List<String> excludedEntryTypes,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      // ✅ استخدام الكاش
      final cacheKey =
          '${companyId}_${period.id}_${displayCurrency}_${cashBoxId ?? ''}_${branchId ?? ''}_${costCenterId ?? ''}';

      if (_openingBalancesCache != null &&
          _openingBalancesCache!.containsKey(cacheKey)) {
        debugPrint('✅ Returning cached opening balances for: $cacheKey');
        return _openingBalancesCache![cacheKey]!;
      }

      // ✅ حساب الأرصدة الافتتاحية من جميع القيود السابقة للفترة
      debugPrint(
          '📊 Calculating opening balances from entries before: ${period.startDate}');

      // ✅ جلب جميع القيود قبل بداية الفترة (بغض النظر عن period_id)
      final result = await _calculateOpeningBalancesFromEntriesByDate(
        companyId: companyId,
        endDate: period.startDate,
        displayCurrency: displayCurrency,
        useBaseSnapshots: useBaseSnapshots,
        excludedEntryTypes: excludedEntryTypes,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      // ✅ تخزين في الكاش
      _openingBalancesCache ??= {};
      _openingBalancesCache![cacheKey] = result;
      return result;
    } catch (e) {
      debugPrint('❌ Error getting opening balances: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 حساب الأرصدة الافتتاحية من القيود حسب التاريخ (بدون period_id)
  // ============================================================
  Future<Map<String, Map<String, double>>>
      _calculateOpeningBalancesFromEntriesByDate({
    required String companyId,
    required DateTime endDate,
    required String displayCurrency,
    required bool useBaseSnapshots,
    required List<String> excludedEntryTypes,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      // ✅ جلب جميع الحسابات النشطة
      final accounts = await _supabase
          .from('chart_of_accounts')
          .select('id')
          .eq('company_id', companyId)
          .or('is_active.is.null,is_active.eq.true');

      final Map<String, Map<String, double>> balances = {};
      for (var account in accounts) {
        final accountId = account['id'] as String;
        balances[accountId] = {'debit': 0.0, 'credit': 0.0};
      }

      // ✅ استعلام بدون period_id، يعتمد على التاريخ فقط
      var query = _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              account_id,
              debit,
              credit,
              currency_code,
              base_currency_debit,
              base_currency_credit,
              exchange_rate,
              cash_box_id
            )
          ''')
          .eq('company_id', companyId)
          .lt('date', endDate.toIso8601String().split('T').first)
          .eq('is_posted', true)
          .or('is_deleted.is.null,is_deleted.eq.false');

      for (final type in excludedEntryTypes) {
        query = query.neq('entry_type', type);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }

      final entries = await query;

      debugPrint('📊 Found ${entries.length} entries before $endDate');

      // ✅ تجميع الأرصدة
      for (var entry in entries) {
        if (entry['is_deleted'] == true) continue;
        final details = entry['journal_details'] as List? ?? [];
        for (var line in details) {
          if (cashBoxId != null && cashBoxId.isNotEmpty &&
              (line['cash_box_id'] ?? entry['cash_box_id'])?.toString() != cashBoxId) {
            continue;
          }
          final accountId = line['account_id'] as String;
          if (!balances.containsKey(accountId)) continue;

          final debit = (line['debit'] ?? 0).toDouble();
          final credit = (line['credit'] ?? 0).toDouble();
          final lineCurrency = line['currency_code'] as String? ??
              entry['currency_code'] as String? ??
              entry['currency'] as String? ??
              displayCurrency;
          final entryDate = DateTime.parse(entry['date'].toString());
          final debitSnapshot = line['base_currency_debit'];
          final creditSnapshot = line['base_currency_credit'];
          final debitInBase = useBaseSnapshots && debitSnapshot is num
              ? debitSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: debit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );
          final creditInBase = useBaseSnapshots && creditSnapshot is num
              ? creditSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: credit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );

          balances[accountId]!['debit'] =
              (balances[accountId]!['debit'] ?? 0) + debitInBase;
          balances[accountId]!['credit'] =
              (balances[accountId]!['credit'] ?? 0) + creditInBase;
        }
      }

      debugPrint(
          '✅ Calculated ${balances.length} opening balances from entries by date');
      return balances;
    } catch (e) {
      debugPrint('❌ Error calculating opening balances by date: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 حساب الأرصدة الافتتاحية من القيود (للتوافق مع الإصدارات السابقة)
  // ============================================================
  // ============================================================
  // 💱 جلب سعر الصرف مع كاش
  // ============================================================
  Future<double> _convertToDisplayCurrency({
    required double amount,
    required String lineCurrency,
    required String displayCurrency,
    required String companyId,
    required DateTime date,
  }) async {
    if (amount == 0 || lineCurrency == displayCurrency) return amount;
    final rate = await _getExchangeRate(
      fromCurrency: lineCurrency,
      toCurrency: displayCurrency,
      companyId: companyId,
      date: date,
    );
    return amount / rate;
  }

  Future<double> _getExchangeRate({
    required String fromCurrency,
    required String toCurrency,
    required String companyId,
    DateTime? date,
  }) async {
    if (fromCurrency == toCurrency) return 1.0;

    final dateKey = date?.toIso8601String().split('T').first ?? 'latest';
    final cacheKey = '$companyId-$fromCurrency-$toCurrency-$dateKey';

    if (_exchangeRateCache.containsKey(cacheKey)) {
      return _exchangeRateCache[cacheKey]!;
    }

    final rate = await _currencyService.getExchangeRateValue(
      fromCurrencyCode: fromCurrency,
      toCurrencyCode: toCurrency,
      companyId: companyId,
      date: date,
    );

    if (rate == null || rate <= 0) {
      throw StateError(
        'Missing historical exchange rate: $fromCurrency -> $toCurrency on $dateKey',
      );
    }
    _exchangeRateCache[cacheKey] = rate;
    return rate;
  }

  // ============================================================
  // 🧹 مسح الكاش
  // ============================================================
  void clearCache() {
    _exchangeRateCache.clear();
    _openingBalancesCache = null;
    debugPrint('🧹 Cache cleared');
  }

  // ============================================================
  // 📈 توليد قائمة الدخل
  // ============================================================
  Future<IncomeStatementReport> generateIncomeStatement({
    required String companyId,
    required String periodId,
    String? baseCurrencyCode,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        throw Exception('tr_local_ad632b'.tr());
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final displayCurrency = baseCurrencyCode ?? baseCurrency?.code ?? 'USD';

      final excludedTypes = excludedEntryTypes ?? ['CLOSING', 'OPENING'];

      debugPrint(
          '📈 Generating income statement for period: ${period.periodName}');

      // ✅ استعلام بدون period_id، يعتمد على التاريخ
      var query = _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              *,
              account:chart_of_accounts(*)
            )
          ''')
          .eq('company_id', companyId)
          .gte('date', period.startDate.toIso8601String().split('T').first)
          .lte('date', period.endDate.toIso8601String().split('T').first)
          .eq('is_posted', true)
          .or('is_deleted.is.null,is_deleted.eq.false');

      for (var type in excludedTypes) {
        query = query.neq('entry_type', type);
      }

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }

      final entries = await query;

      double revenue = 0;
      double expenses = 0;
      Map<String, double> revenueDetails = {};
      Map<String, double> expenseDetails = {};
      Map<String, double> revenueByCurrency = {};
      Map<String, double> expensesByCurrency = {};

      _exchangeRateCache.clear();

      for (var entry in entries) {
        final entryCurrency = entry['currency_code'] as String? ?? 'USD';
        final entryDate = DateTime.parse(entry['date']);
        final details = entry['journal_details'] as List? ?? [];

        for (var line in details) {
          if (cashBoxId != null && cashBoxId.isNotEmpty &&
              (line['cash_box_id'] ?? entry['cash_box_id'])?.toString() != cashBoxId) {
            continue;
          }
          final account = line['account'];
          if (account == null) continue;

          final accountType =
              account['type'] ?? account['account_type'] ?? '';
          double debit = (line['debit'] ?? 0).toDouble();
          double credit = (line['credit'] ?? 0).toDouble();
          final lineCurrency =
              line['currency_code'] as String? ?? entryCurrency;

          final useBaseSnapshots = displayCurrency == baseCurrency?.code;
          final debitSnapshot = line['base_currency_debit'];
          final creditSnapshot = line['base_currency_credit'];
          final debitInBase = useBaseSnapshots && debitSnapshot is num
              ? debitSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: debit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );
          final creditInBase = useBaseSnapshots && creditSnapshot is num
              ? creditSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: credit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );
          final amountInBase = creditInBase - debitInBase;

          if (accountType == 'revenue' && amountInBase != 0) {
            revenue += amountInBase;
            final name = account['name_ar'] ?? account['name'] ?? 'غير معروف';
            revenueDetails[name] = (revenueDetails[name] ?? 0) + amountInBase;
            final amount = credit - debit;
            revenueByCurrency[lineCurrency] =
                (revenueByCurrency[lineCurrency] ?? 0) + amount;
          } else if (accountType == 'expense' && amountInBase != 0) {
            expenses += amountInBase;
            final name = account['name_ar'] ?? account['name'] ?? 'غير معروف';
            expenseDetails[name] = (expenseDetails[name] ?? 0) + amountInBase;
            final amount = debit - credit;
            expensesByCurrency[lineCurrency] =
                (expensesByCurrency[lineCurrency] ?? 0) + amount;
          }
        }
      }

      final netIncome = revenue - expenses;

      debugPrint(
          '📊 Revenue: $revenue, Expenses: $expenses, Net Income: $netIncome');

      return IncomeStatementReport(
        periodId: periodId,
        periodName: period.periodName,
        startDate: period.startDate,
        endDate: period.endDate,
        revenue: revenue,
        revenueDetails: revenueDetails,
        expenses: expenses,
        expenseDetails: expenseDetails,
        netIncome: netIncome,
        baseCurrencyCode: displayCurrency,
        revenueByCurrency: revenueByCurrency,
        expensesByCurrency: expensesByCurrency,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
    } catch (e) {
      debugPrint('❌ Error generating income statement: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 توليد الميزانية العمومية
  // ============================================================
  Future<BalanceSheetReport> generateBalanceSheet({
    required String companyId,
    required String periodId,
    String? baseCurrencyCode,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        throw Exception('tr_local_ad632b'.tr());
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final displayCurrency = baseCurrencyCode ?? baseCurrency?.code ?? 'USD';

      final excludedTypes = excludedEntryTypes ?? ['CLOSING', 'OPENING'];

      debugPrint('📊 Generating balance sheet as of: ${period.endDate}');

      final trialBalance = await generateTrialBalance(
        companyId: companyId,
        periodId: periodId,
        asOfDate: period.endDate,
        baseCurrencyCode: displayCurrency,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        excludedEntryTypes: excludedTypes,
      );

      final assetAccounts = <BalanceSheetItem>[];
      final liabilityAccounts = <BalanceSheetItem>[];
      final equityAccounts = <BalanceSheetItem>[];

      double totalAssets = 0;
      double totalLiabilities = 0;
      double totalEquity = 0;

      for (var account in trialBalance.accounts) {
        if (account.debitBalance == 0 && account.creditBalance == 0) continue;

        final amount = account.normalBalance == 'debit'
            ? account.debitBalance
            : account.creditBalance;

        if (amount == 0) continue;

        final item = BalanceSheetItem(
          accountId: account.accountId,
          accountCode: account.accountCode,
          accountName: account.accountName,
          accountType: account.accountType,
          amount: amount,
          currencyCode: displayCurrency,
        );

        if (account.accountType == 'asset') {
          assetAccounts.add(item);
          totalAssets += amount;
        } else if (account.accountType == 'liability') {
          liabilityAccounts.add(item);
          totalLiabilities += amount;
        } else if (account.accountType == 'equity') {
          equityAccounts.add(item);
          totalEquity += amount;
        }
      }

      assetAccounts.sort((a, b) => a.accountCode.compareTo(b.accountCode));
      liabilityAccounts.sort((a, b) => a.accountCode.compareTo(b.accountCode));
      equityAccounts.sort((a, b) => a.accountCode.compareTo(b.accountCode));

      final isBalanced =
          (totalAssets - (totalLiabilities + totalEquity)).abs() < 0.01;
      final difference = (totalAssets - (totalLiabilities + totalEquity)).abs();

      debugPrint(
          '📊 Assets: $totalAssets, Liabilities: $totalLiabilities, Equity: $totalEquity');
      debugPrint('⚖️ Is Balanced: $isBalanced, Difference: $difference');

      return BalanceSheetReport(
        periodId: periodId,
        periodName: period.periodName,
        asOfDate: period.endDate,
        assetAccounts: assetAccounts,
        liabilityAccounts: liabilityAccounts,
        equityAccounts: equityAccounts,
        totalAssets: totalAssets,
        totalLiabilities: totalLiabilities,
        totalEquity: totalEquity,
        baseCurrencyCode: displayCurrency,
        usedCurrencies: trialBalance.usedCurrencies,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
    } catch (e) {
      debugPrint('❌ Error generating balance sheet: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 توليد التدفقات النقدية
  // ============================================================
  Future<CashFlowReport> generateCashFlow({
    required String companyId,
    required String periodId,
    String? baseCurrencyCode,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        throw Exception('tr_local_ad632b'.tr());
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final displayCurrency = baseCurrencyCode ?? baseCurrency?.code ?? 'USD';

      final excludedTypes = excludedEntryTypes ?? ['CLOSING', 'OPENING'];

      debugPrint(
          '💵 Generating cash flow statement for period: ${period.periodName}');

      final cashAccounts = await _supabase
          .from('chart_of_accounts')
          .select('id, code, name_ar')
          .eq('company_id', companyId)
          .inFilter('code', ['1100', '1110', '1120', '1130', '1140'])
          .or('is_active.is.null,is_active.eq.true');

      final cashAccountIds =
          cashAccounts.map((a) => a['id'] as String).toList();

      if (cashAccountIds.isEmpty) {
        debugPrint('⚠️ No cash accounts found');
        return CashFlowReport(
          periodId: periodId,
          periodName: period.periodName,
          startDate: period.startDate,
          endDate: period.endDate,
          operatingCashFlow: 0,
          investingCashFlow: 0,
          financingCashFlow: 0,
          netCashFlow: 0,
          openingCashBalance: 0,
          closingCashBalance: 0,
          baseCurrencyCode: displayCurrency,
          details: [],
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        );
      }

      // ✅ استعلام بدون period_id، يعتمد على التاريخ
      var query = _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              *,
              account:chart_of_accounts(*)
            )
          ''')
          .eq('company_id', companyId)
          .gte('date', period.startDate.toIso8601String().split('T').first)
          .lte('date', period.endDate.toIso8601String().split('T').first)
          .eq('is_posted', true)
          .or('is_deleted.is.null,is_deleted.eq.false');

      for (var type in excludedTypes) {
        query = query.neq('entry_type', type);
      }

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }

      final entries = await query;

      double operatingCashFlow = 0;
      double investingCashFlow = 0;
      double financingCashFlow = 0;
      List<CashFlowDetail> details = [];

      _exchangeRateCache.clear();

      for (var entry in entries) {
        final entryCurrency = entry['currency_code'] as String? ?? 'USD';
        final entryDate = DateTime.parse(entry['date']);
        final detailsList = entry['journal_details'] as List? ?? [];

        for (var line in detailsList) {
          if (cashBoxId != null && cashBoxId.isNotEmpty &&
              (line['cash_box_id'] ?? entry['cash_box_id'])?.toString() != cashBoxId) {
            continue;
          }
          final account = line['account'];
          if (account == null) continue;

          final accountId = account['id'] as String;
          final accountType =
              account['type'] ?? account['account_type'] ?? '';
          final isCashAccount = cashAccountIds.contains(accountId);

          if (!isCashAccount) continue;

          double debit = (line['debit'] ?? 0).toDouble();
          double credit = (line['credit'] ?? 0).toDouble();
          final lineCurrency =
              line['currency_code'] as String? ?? entryCurrency;

          final useBaseSnapshots = displayCurrency == baseCurrency?.code;
          final debitSnapshot = line['base_currency_debit'];
          final creditSnapshot = line['base_currency_credit'];
          debit = useBaseSnapshots && debitSnapshot is num
              ? debitSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: debit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );
          credit = useBaseSnapshots && creditSnapshot is num
              ? creditSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: credit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );

          final netCash = debit - credit;

          if (accountType == 'asset' && netCash < 0) {
            investingCashFlow += netCash;
          } else if (accountType == 'liability' || accountType == 'equity') {
            financingCashFlow += netCash;
          } else {
            operatingCashFlow += netCash;
          }

          details.add(CashFlowDetail(
            date: entryDate,
            description: entry['description'] ?? '',
            amount: netCash,
            type: _getCashFlowType(accountType, netCash),
            reference: entry['reference'],
            currencyCode: displayCurrency,
          ));
        }
      }

      final openingBalance = await _getOpeningCashBalance(
        companyId: companyId,
        period: period,
        cashAccountIds: cashAccountIds,
        displayCurrency: displayCurrency,
        useBaseSnapshots: displayCurrency == baseCurrency?.code,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      final netCashFlow =
          operatingCashFlow + investingCashFlow + financingCashFlow;
      final closingCashBalance = openingBalance + netCashFlow;

      return CashFlowReport(
        periodId: periodId,
        periodName: period.periodName,
        startDate: period.startDate,
        endDate: period.endDate,
        operatingCashFlow: operatingCashFlow,
        investingCashFlow: investingCashFlow,
        financingCashFlow: financingCashFlow,
        netCashFlow: netCashFlow,
        openingCashBalance: openingBalance,
        closingCashBalance: closingCashBalance,
        baseCurrencyCode: displayCurrency,
        details: details,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
    } catch (e) {
      debugPrint('❌ Error generating cash flow: $e');
      rethrow;
    }
  }

  // ============================================================
  // 🧮 حساب الرصيد الافتتاحي للنقدية
  // ============================================================
  Future<double> _getOpeningCashBalance({
    required String companyId,
    required FiscalPeriodModel period,
    required List<String> cashAccountIds,
    required String displayCurrency,
    required bool useBaseSnapshots,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              *,
              account:chart_of_accounts(*)
            )
          ''')
          .eq('company_id', companyId)
          .lt('date', period.startDate.toIso8601String().split('T').first)
          .eq('is_posted', true)
          .or('is_deleted.is.null,is_deleted.eq.false');

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }

      final entries = await query;

      double balance = 0;

      for (var entry in entries) {
        if (entry['is_deleted'] == true) continue;
        final entryCurrency = entry['currency_code'] as String? ?? 'USD';
        final entryDate = DateTime.parse(entry['date']);
        final details = entry['journal_details'] as List? ?? [];

        for (var line in details) {
          if (cashBoxId != null && cashBoxId.isNotEmpty &&
              (line['cash_box_id'] ?? entry['cash_box_id'])?.toString() != cashBoxId) {
            continue;
          }
          final accountId = line['account_id'] as String?;
          if (accountId == null || !cashAccountIds.contains(accountId)) {
            continue;
          }

          double debit = (line['debit'] ?? 0).toDouble();
          double credit = (line['credit'] ?? 0).toDouble();
          final lineCurrency =
              line['currency_code'] as String? ?? entryCurrency;

          final debitSnapshot = line['base_currency_debit'];
          final creditSnapshot = line['base_currency_credit'];
          final debitInBase = useBaseSnapshots && debitSnapshot is num
              ? debitSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: debit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );
          final creditInBase = useBaseSnapshots && creditSnapshot is num
              ? creditSnapshot.toDouble()
              : await _convertToDisplayCurrency(
                  amount: credit,
                  lineCurrency: lineCurrency,
                  displayCurrency: displayCurrency,
                  companyId: companyId,
                  date: entryDate,
                );

          balance += debitInBase - creditInBase;
        }
      }

      return balance;
    } catch (e) {
      debugPrint('❌ Error calculating opening cash balance: $e');
      rethrow;
    }
  }

  // ============================================================
  // 🏷️ تحديد نوع التدفق النقدي
  // ============================================================
  String _getCashFlowType(String accountType, double amount) {
    if (amount > 0) {
      return 'tr_local_bab4d6'.tr();
    } else if (amount < 0) {
      return 'tr_local_554820'.tr();
    }
    return 'tr_local_9d7155'.tr();
  }
}

// ============================================================
// 📦 نماذج التقارير
// ============================================================

class AccountTrialBalance {
  final String accountId;
  final String accountCode;
  final String accountName;
  final String accountType;
  final String normalBalance;

  final double openingDebitBalance;
  final double openingCreditBalance;
  final double periodDebitBalance;
  final double periodCreditBalance;
  final double debitBalance;
  final double creditBalance;
  final String? currencyCode;

  AccountTrialBalance({
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    required this.accountType,
    required this.normalBalance,
    this.openingDebitBalance = 0,
    this.openingCreditBalance = 0,
    this.periodDebitBalance = 0,
    this.periodCreditBalance = 0,
    required this.debitBalance,
    required this.creditBalance,
    this.currencyCode,
  });

  double get openingNetBalance => openingDebitBalance - openingCreditBalance;
  double get periodNetBalance => periodDebitBalance - periodCreditBalance;
  double get closingNetBalance => debitBalance - creditBalance;
  bool get isDebitNormal => normalBalance == 'debit';
  bool get isCreditNormal => normalBalance == 'credit';
  bool get hasBalance => debitBalance > 0 || creditBalance > 0;
  String get displayCurrency => currencyCode ?? 'USD';
}

class TrialBalanceReport {
  final String periodId;
  final String periodName;
  final DateTime asOfDate;
  final List<AccountTrialBalance> accounts;
  final double totalDebit;
  final double totalCredit;
  final bool isBalanced;
  final DateTime generatedAt;
  final String? baseCurrencyCode;
  final Map<String, CurrencySummary>? currencySummaries;
  final List<String>? usedCurrencies;
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;

  TrialBalanceReport({
    required this.periodId,
    required this.periodName,
    required this.asOfDate,
    required this.accounts,
    required this.totalDebit,
    required this.totalCredit,
    required this.isBalanced,
    required this.generatedAt,
    this.baseCurrencyCode,
    this.currencySummaries,
    this.usedCurrencies,
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
  });

  double get difference => (totalDebit - totalCredit).abs();
  int get totalAccounts => accounts.length;
  String get displayCurrency => baseCurrencyCode ?? 'USD';
  bool get hasFilters =>
      cashBoxId != null || branchId != null || costCenterId != null;
}

class CurrencySummary {
  final String currencyCode;
  double totalDebit;
  double totalCredit;

  CurrencySummary({
    required this.currencyCode,
    required this.totalDebit,
    required this.totalCredit,
  });

  double get netBalance => totalDebit - totalCredit;
}

class IncomeStatementReport {
  final String periodId;
  final String periodName;
  final DateTime startDate;
  final DateTime endDate;
  final double revenue;
  final Map<String, double> revenueDetails;
  final double expenses;
  final Map<String, double> expenseDetails;
  final double netIncome;
  final String? baseCurrencyCode;
  final Map<String, double>? revenueByCurrency;
  final Map<String, double>? expensesByCurrency;
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;

  IncomeStatementReport({
    required this.periodId,
    required this.periodName,
    required this.startDate,
    required this.endDate,
    required this.revenue,
    required this.revenueDetails,
    required this.expenses,
    required this.expenseDetails,
    required this.netIncome,
    this.baseCurrencyCode,
    this.revenueByCurrency,
    this.expensesByCurrency,
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
  });

  String get displayCurrency => baseCurrencyCode ?? 'USD';
  bool get isProfitable => netIncome > 0;
  bool get hasFilters =>
      cashBoxId != null || branchId != null || costCenterId != null;
}

class BalanceSheetItem {
  final String accountId;
  final String accountCode;
  final String accountName;
  final String accountType;
  final double amount;
  final String? currencyCode;

  BalanceSheetItem({
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    required this.accountType,
    required this.amount,
    this.currencyCode,
  });

  String get displayCurrency => currencyCode ?? 'USD';
}

class BalanceSheetReport {
  final String periodId;
  final String periodName;
  final DateTime asOfDate;
  final List<BalanceSheetItem> assetAccounts;
  final List<BalanceSheetItem> liabilityAccounts;
  final List<BalanceSheetItem> equityAccounts;
  final double totalAssets;
  final double totalLiabilities;
  final double totalEquity;
  final String? baseCurrencyCode;
  final List<String>? usedCurrencies;
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;

  BalanceSheetReport({
    required this.periodId,
    required this.periodName,
    required this.asOfDate,
    required this.assetAccounts,
    required this.liabilityAccounts,
    required this.equityAccounts,
    required this.totalAssets,
    required this.totalLiabilities,
    required this.totalEquity,
    this.baseCurrencyCode,
    this.usedCurrencies,
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
  });

  bool get isBalanced =>
      (totalAssets - (totalLiabilities + totalEquity)).abs() < 0.01;
  double get difference =>
      (totalAssets - (totalLiabilities + totalEquity)).abs();
  String get displayCurrency => baseCurrencyCode ?? 'USD';
  bool get hasFilters =>
      cashBoxId != null || branchId != null || costCenterId != null;
}

class CashFlowReport {
  final String periodId;
  final String periodName;
  final DateTime startDate;
  final DateTime endDate;
  final double operatingCashFlow;
  final double investingCashFlow;
  final double financingCashFlow;
  final double netCashFlow;
  final double openingCashBalance;
  final double closingCashBalance;
  final String? baseCurrencyCode;
  final List<CashFlowDetail> details;
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;

  CashFlowReport({
    required this.periodId,
    required this.periodName,
    required this.startDate,
    required this.endDate,
    required this.operatingCashFlow,
    required this.investingCashFlow,
    required this.financingCashFlow,
    required this.netCashFlow,
    required this.openingCashBalance,
    required this.closingCashBalance,
    this.baseCurrencyCode,
    this.details = const [],
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
  });

  String get displayCurrency => baseCurrencyCode ?? 'USD';
  bool get isPositive => netCashFlow > 0;
  bool get hasFilters =>
      cashBoxId != null || branchId != null || costCenterId != null;
}

class CashFlowDetail {
  final DateTime date;
  final String description;
  final double amount;
  final String type;
  final String? reference;
  final String? currencyCode;

  CashFlowDetail({
    required this.date,
    required this.description,
    required this.amount,
    required this.type,
    this.reference,
    this.currencyCode,
  });

  String get displayCurrency => currencyCode ?? 'USD';
}
