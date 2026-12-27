// lib/models/financial_report_model.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
// ============================================================
// 📦 نموذج البيانات الأولي من قاعدة البيانات (Raw Financial Report)
// ============================================================
class FinancialReportRaw {
  final String companyId;
  final String companyName;
  final String companyCurrency;
  final String accountId;
  final String accountCode;
  final String accountName;
  final String accountType;
  final String balanceDate;
  final double openingDebit;
  final double openingCredit;
  final double periodDebit;
  final double periodCredit;
  final double closingDebit;
  final double closingCredit;
  final double netClosingBalance;

  // ✅ الفترة
  final String? periodId;
  final String? periodName;

  // 🆕 دعم العملات
  final String currency;
  final double exchangeRate;

  FinancialReportRaw({
    required this.companyId,
    required this.companyName,
    required this.companyCurrency,
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    required this.accountType,
    required this.balanceDate,
    required this.openingDebit,
    required this.openingCredit,
    required this.periodDebit,
    required this.periodCredit,
    required this.closingDebit,
    required this.closingCredit,
    required this.netClosingBalance,
    this.periodId,
    this.periodName,
    this.currency = 'YER',
    this.exchangeRate = 1.0,
  });

  factory FinancialReportRaw.fromJson(Map<String, dynamic> json) {
    final period = json['period'] as Map<String, dynamic>?;

    return FinancialReportRaw(
      companyId: json['company_id'] ?? '',
      companyName: json['company_name'] ?? '',
      companyCurrency: json['company_currency'] ?? 'YER',
      accountId: json['account_id'] ?? '',
      accountCode: json['account_code'] ?? '',
      accountName: json['account_name'] ?? '',
      accountType: json['account_type'] ?? '',
      balanceDate: json['balance_date'] ?? '',
      openingDebit:
          double.tryParse(json['opening_debit']?.toString() ?? '0') ?? 0.0,
      openingCredit:
          double.tryParse(json['opening_credit']?.toString() ?? '0') ?? 0.0,
      periodDebit:
          double.tryParse(json['period_debit']?.toString() ?? '0') ?? 0.0,
      periodCredit:
          double.tryParse(json['period_credit']?.toString() ?? '0') ?? 0.0,
      closingDebit:
          double.tryParse(json['closing_debit']?.toString() ?? '0') ?? 0.0,
      closingCredit:
          double.tryParse(json['closing_credit']?.toString() ?? '0') ?? 0.0,
      netClosingBalance:
          double.tryParse(json['net_closing_balance']?.toString() ?? '0') ??
              0.0,
      periodId: json['period_id'] ?? period?['id'],
      periodName: json['period_name'] ?? period?['period_name'],
      currency: json['currency'] ?? 'YER',
      exchangeRate: (json['exchange_rate'] ?? 1.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'company_name': companyName,
      'company_currency': companyCurrency,
      'account_id': accountId,
      'account_code': accountCode,
      'account_name': accountName,
      'account_type': accountType,
      'balance_date': balanceDate,
      'opening_debit': openingDebit,
      'opening_credit': openingCredit,
      'period_debit': periodDebit,
      'period_credit': periodCredit,
      'closing_debit': closingDebit,
      'closing_credit': closingCredit,
      'net_closing_balance': netClosingBalance,
      if (periodId != null) 'period_id': periodId,
      'currency': currency,
      'exchange_rate': exchangeRate,
    };
  }

  // خصائص محسوبة
  double get openingBalance => openingDebit - openingCredit;
  double get periodMovement => periodDebit - periodCredit;
  double get closingBalance => closingDebit - closingCredit;

  bool get isDebitBalance => netClosingBalance > 0;
  bool get isCreditBalance => netClosingBalance < 0;
  bool get isZero => netClosingBalance == 0;
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  // 🆕 خصائص العملة
  String get currencySymbol {
    switch (currency) {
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
        return currency;
    }
  }

  bool get isBaseCurrency => currency == 'YER';

  double get baseAmount =>
      isBaseCurrency ? netClosingBalance : netClosingBalance * exchangeRate;

  String get formattedNetClosingBalance =>
      '${netClosingBalance.toStringAsFixed(2)} $currencySymbol';
  String get formattedBaseAmount =>
      '${baseAmount.toStringAsFixed(2)} ${_getBaseSymbol()}';

  String _getBaseSymbol() => '﷼';

  // تصنيف الحساب بالعربية
  String get accountTypeAr {
    switch (accountType.toLowerCase()) {
      case 'asset':
        return 'tr_local_91bfa3'.tr();
      case 'liability':
        return 'tr_local_c057e1'.tr();
      case 'equity':
        return 'equity'.tr();
      case 'revenue':
        return 'tr_local_768b1f'.tr();
      case 'expense':
        return 'tr_local_b3b0af'.tr();
      default:
        return accountType;
    }
  }

  Color get accountTypeColor {
    switch (accountType.toLowerCase()) {
      case 'asset':
        return Colors.blue;
      case 'liability':
        return Colors.red;
      case 'equity':
        return Colors.green;
      case 'revenue':
        return Colors.teal;
      case 'expense':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  bool get isBalanceSheet =>
      ['asset', 'liability', 'equity'].contains(accountType.toLowerCase());
  bool get isIncomeStatement =>
      ['revenue', 'expense'].contains(accountType.toLowerCase());
}

// ============================================================
// 📦 نموذج تقرير مالي مجمع (Aggregated Financial Report)
// ============================================================
class AggregatedFinancialReport {
  final String companyName;
  final String companyCurrency;
  final String balanceDate;
  final List<FinancialReportRaw> accounts;

  final String? periodId;
  final String? periodName;

  // 🆕 العملة الأساسية للمجموع
  final String? baseCurrency;

  late final List<FinancialReportRaw> assets;
  late final List<FinancialReportRaw> liabilities;
  late final List<FinancialReportRaw> equity;
  late final List<FinancialReportRaw> revenues;
  late final List<FinancialReportRaw> expenses;

  late final double totalAssets;
  late final double totalLiabilities;
  late final double totalEquity;
  late final double totalRevenues;
  late final double totalExpenses;
  late final double netIncome;

  // 🆕 المجاميع بالعملة الأساسية
  late final double totalAssetsBase;
  late final double totalLiabilitiesBase;
  late final double totalEquityBase;
  late final double totalRevenuesBase;
  late final double totalExpensesBase;
  late final double netIncomeBase;

  AggregatedFinancialReport({
    required this.companyName,
    required this.companyCurrency,
    required this.balanceDate,
    required this.accounts,
    this.periodId,
    this.periodName,
    this.baseCurrency,
  }) {
    assets = accounts.where((a) => a.accountType == 'asset').toList();
    liabilities = accounts.where((a) => a.accountType == 'liability').toList();
    equity = accounts.where((a) => a.accountType == 'equity').toList();
    revenues = accounts.where((a) => a.accountType == 'revenue').toList();
    expenses = accounts.where((a) => a.accountType == 'expense').toList();

    totalAssets = _sumNetBalance(assets);
    totalLiabilities = _sumNetBalance(liabilities);
    totalEquity = _sumNetBalance(equity);
    totalRevenues = _sumNetBalance(revenues);
    totalExpenses = _sumNetBalance(expenses);
    netIncome = totalRevenues - totalExpenses;

    // 🆕 حساب المجاميع بالعملة الأساسية
    totalAssetsBase = _sumBaseAmount(assets);
    totalLiabilitiesBase = _sumBaseAmount(liabilities);
    totalEquityBase = _sumBaseAmount(equity);
    totalRevenuesBase = _sumBaseAmount(revenues);
    totalExpensesBase = _sumBaseAmount(expenses);
    netIncomeBase = totalRevenuesBase - totalExpensesBase;
  }

  double _sumNetBalance(List<FinancialReportRaw> items) {
    return items.fold(0.0, (sum, item) => sum + item.netClosingBalance);
  }

  double _sumBaseAmount(List<FinancialReportRaw> items) {
    return items.fold(0.0, (sum, item) => sum + item.baseAmount);
  }

  // 🆕 تنسيق المجاميع بالعملات
  String get formattedTotalAssets =>
      '${totalAssets.toStringAsFixed(2)} $companyCurrency';
  String get formattedTotalLiabilities =>
      '${totalLiabilities.toStringAsFixed(2)} $companyCurrency';
  String get formattedTotalEquity =>
      '${totalEquity.toStringAsFixed(2)} $companyCurrency';
  String get formattedNetIncome =>
      '${netIncome.toStringAsFixed(2)} $companyCurrency';

  String get formattedTotalAssetsBase =>
      '${totalAssetsBase.toStringAsFixed(2)} ${_getBaseSymbol()}';
  String get formattedTotalLiabilitiesBase =>
      '${totalLiabilitiesBase.toStringAsFixed(2)} ${_getBaseSymbol()}';
  String get formattedTotalEquityBase =>
      '${totalEquityBase.toStringAsFixed(2)} ${_getBaseSymbol()}';
  String get formattedNetIncomeBase =>
      '${netIncomeBase.toStringAsFixed(2)} ${_getBaseSymbol()}';

  String _getBaseSymbol() =>
      baseCurrency != null ? _getCurrencySymbol(baseCurrency!) : '﷼';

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

  TrialBalance toTrialBalance() {
    return TrialBalance(
      items: accounts
          .map((acc) => TrialBalanceItem(
                accountCode: acc.accountCode,
                accountName: acc.accountName,
                accountNameAr: acc.accountTypeAr,
                accountType: acc.accountType,
                openingBalanceDebit: acc.openingDebit,
                openingBalanceCredit: acc.openingCredit,
                periodDebit: acc.periodDebit,
                periodCredit: acc.periodCredit,
                closingBalanceDebit: acc.closingDebit,
                closingBalanceCredit: acc.closingCredit,
                currency: acc.currency,
                currencySymbol: acc.currencySymbol,
                exchangeRate: acc.exchangeRate,
              ))
          .toList(),
      totalDebit: accounts.fold(0.0, (sum, a) => sum + a.closingDebit),
      totalCredit: accounts.fold(0.0, (sum, a) => sum + a.closingCredit),
      asOfDate: DateTime.tryParse(balanceDate) ?? DateTime.now(),
      periodId: periodId,
      periodName: periodName,
      companyCurrency: companyCurrency,
      baseCurrency: baseCurrency ?? 'YER',
    );
  }

  IncomeStatement toIncomeStatement() {
    final taxAccounts = liabilities
        .where((l) => l.accountCode == '2140' || l.accountCode == '2145')
        .toList();

    final totalTaxAmount = _sumNetBalance(taxAccounts).abs();

    return IncomeStatement(
      revenues: revenues
          .map((r) => IncomeStatementItem(
                accountCode: r.accountCode,
                accountName: r.accountName,
                accountNameAr: r.accountTypeAr,
                type: 'revenue',
                amount: r.netClosingBalance.abs(),
                currency: r.currency,
                currencySymbol: r.currencySymbol,
              ))
          .toList(),
      expenses: expenses
          .map((e) => IncomeStatementItem(
                accountCode: e.accountCode,
                accountName: e.accountName,
                accountNameAr: e.accountTypeAr,
                type: 'expense',
                amount: e.netClosingBalance,
                currency: e.currency,
                currencySymbol: e.currencySymbol,
              ))
          .toList(),
      totalRevenues: totalRevenues.abs(),
      totalExpenses: totalExpenses,
      netIncome: netIncome,
      startDate: DateTime.tryParse(balanceDate) ?? DateTime.now(),
      endDate: DateTime.tryParse(balanceDate) ?? DateTime.now(),
      taxes: taxAccounts
          .map((t) => IncomeStatementItem(
                accountCode: t.accountCode,
                accountName: t.accountName,
                accountNameAr: t.accountTypeAr,
                type: 'tax',
                amount: t.netClosingBalance.abs(),
                currency: t.currency,
                currencySymbol: t.currencySymbol,
              ))
          .toList(),
      totalTaxes: totalTaxAmount,
      netIncomeBeforeTax: netIncome + totalTaxAmount,
      netIncomeAfterTax: netIncome,
      periodId: periodId,
      periodName: periodName,
      companyCurrency: companyCurrency,
      baseCurrency: baseCurrency ?? 'YER',
    );
  }

  BalanceSheet toBalanceSheet() {
    return BalanceSheet(
      currentAssets: assets,
      fixedAssets: [],
      currentLiabilities: liabilities,
      longTermLiabilities: [],
      equity: equity,
      totalAssets: totalAssets,
      totalLiabilities: totalLiabilities,
      totalEquity: totalEquity,
      asOfDate: DateTime.tryParse(balanceDate) ?? DateTime.now(),
      periodId: periodId,
      periodName: periodName,
      companyCurrency: companyCurrency,
      baseCurrency: baseCurrency ?? 'YER',
    );
  }
}

// ============================================================
// 📊 نموذج ميزان المراجعة (Trial Balance) - مع دعم العملات
// ============================================================
class TrialBalanceItem {
  final String accountCode;
  final String accountName;
  final String accountNameAr;
  final String accountType;
  final double openingBalanceDebit;
  final double openingBalanceCredit;
  final double periodDebit;
  final double periodCredit;
  final double closingBalanceDebit;
  final double closingBalanceCredit;

  // 🆕 دعم العملات
  final String currency;
  final String currencySymbol;
  final double exchangeRate;

  TrialBalanceItem({
    required this.accountCode,
    required this.accountName,
    required this.accountNameAr,
    required this.accountType,
    required this.openingBalanceDebit,
    required this.openingBalanceCredit,
    required this.periodDebit,
    required this.periodCredit,
    required this.closingBalanceDebit,
    required this.closingBalanceCredit,
    this.currency = 'YER',
    this.currencySymbol = '﷼',
    this.exchangeRate = 1.0,
  });

  double get openingBalance => openingBalanceDebit - openingBalanceCredit;
  double get periodMovement => periodDebit - periodCredit;
  double get closingBalance => closingBalanceDebit - closingBalanceCredit;

  bool get isDebitBalance => closingBalanceDebit > closingBalanceCredit;
  bool get isCreditBalance => closingBalanceCredit > closingBalanceDebit;

  // 🆕 المبالغ بالعملة الأساسية
  double get openingBalanceBase => openingBalance * exchangeRate;
  double get periodMovementBase => periodMovement * exchangeRate;
  double get closingBalanceBase => closingBalance * exchangeRate;

  String get openingBalanceFormatted =>
      '${openingBalance.abs().toStringAsFixed(2)} $currencySymbol';
  String get periodMovementFormatted =>
      '${periodMovement.abs().toStringAsFixed(2)} $currencySymbol';
  String get closingBalanceFormatted =>
      '${closingBalance.abs().toStringAsFixed(2)} $currencySymbol';
}

class TrialBalance {
  final List<TrialBalanceItem> items;
  final double totalDebit;
  final double totalCredit;
  final DateTime asOfDate;

  final String? periodId;
  final String? periodName;
  final String companyCurrency;
  final String baseCurrency;

  // 🆕 المجاميع بالعملة الأساسية
  late final double totalDebitBase;
  late final double totalCreditBase;

  TrialBalance({
    required this.items,
    required this.totalDebit,
    required this.totalCredit,
    required this.asOfDate,
    this.periodId,
    this.periodName,
    this.companyCurrency = 'YER',
    this.baseCurrency = 'YER',
  }) {
    totalDebitBase = items.fold(
        0.0, (sum, item) => sum + item.closingBalanceDebit * item.exchangeRate);
    totalCreditBase = items.fold(0.0,
        (sum, item) => sum + item.closingBalanceCredit * item.exchangeRate);
  }

  bool get isBalanced => (totalDebit - totalCredit).abs() < 0.01;
  String get difference => (totalDebit - totalCredit).abs().toStringAsFixed(2);

  String get differenceBase =>
      (totalDebitBase - totalCreditBase).abs().toStringAsFixed(2);

  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  String get displayPeriodName => periodName ?? 'lbl_بدون_فترة'.tr();

  String get currencySymbol {
    switch (companyCurrency) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      default:
        return companyCurrency;
    }
  }
}

// ============================================================
// 📊 نموذج قائمة الدخل (Income Statement) - مع دعم العملات
// ============================================================
class IncomeStatementItem {
  final String accountCode;
  final String accountName;
  final String accountNameAr;
  final String type;
  final double amount;
  final String currency;
  final String currencySymbol;

  IncomeStatementItem({
    required this.accountCode,
    required this.accountName,
    required this.accountNameAr,
    required this.type,
    required this.amount,
    this.currency = 'YER',
    this.currencySymbol = '﷼',
  });

  String get formattedAmount =>
      '${amount.abs().toStringAsFixed(2)} $currencySymbol';
}

class IncomeStatement {
  final List<IncomeStatementItem> revenues;
  final List<IncomeStatementItem> expenses;
  final double totalRevenues;
  final double totalExpenses;
  final double netIncome;
  final DateTime startDate;
  final DateTime endDate;
  final List<IncomeStatementItem> taxes;
  final double totalTaxes;
  final double netIncomeBeforeTax;
  final double netIncomeAfterTax;

  final String? periodId;
  final String? periodName;
  final String companyCurrency;
  final String baseCurrency;

  // 🆕 المجاميع بالعملة الأساسية
  late final double totalRevenuesBase;
  late final double totalExpensesBase;
  late final double netIncomeBase;
  late final double totalTaxesBase;

  IncomeStatement({
    required this.revenues,
    required this.expenses,
    required this.totalRevenues,
    required this.totalExpenses,
    required this.netIncome,
    required this.startDate,
    required this.endDate,
    this.taxes = const [],
    this.totalTaxes = 0,
    this.netIncomeBeforeTax = 0,
    this.netIncomeAfterTax = 0,
    this.periodId,
    this.periodName,
    this.companyCurrency = 'YER',
    this.baseCurrency = 'YER',
  }) {
    // حساب المجاميع بالعملة الأساسية (تقريباً، لأننا نفتقر لسعر الصرف لكل بند)
    // يمكن تحسين هذا لاحقاً بإضافة سعر الصرف لكل بند
    totalRevenuesBase = totalRevenues;
    totalExpensesBase = totalExpenses;
    netIncomeBase = netIncome;
    totalTaxesBase = totalTaxes;
  }

  bool get isProfit => netIncome > 0;
  bool get isLoss => netIncome < 0;
  double get profitMargin =>
      totalRevenues != 0 ? (netIncome / totalRevenues * 100) : 0;
  String get netIncomeText => isProfit ? 'صافي الربح' : '_pdf_fragment_0141'.tr();
  Color get netIncomeColor => isProfit ? Colors.green : Colors.red;

  double get effectiveTaxRate =>
      netIncomeBeforeTax != 0 ? (totalTaxes / netIncomeBeforeTax * 100) : 0;
  bool get hasTaxes => taxes.isNotEmpty && totalTaxes > 0;

  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  String get displayPeriodName => periodName ?? 'lbl_بدون_فترة'.tr();

  String get currencySymbol {
    switch (companyCurrency) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      default:
        return companyCurrency;
    }
  }

  String get formattedTotalRevenues =>
      '${totalRevenues.abs().toStringAsFixed(2)} $currencySymbol';
  String get formattedTotalExpenses =>
      '${totalExpenses.abs().toStringAsFixed(2)} $currencySymbol';
  String get formattedNetIncome =>
      '${netIncome.abs().toStringAsFixed(2)} $currencySymbol';
}

// ============================================================
// 📊 نموذج الميزانية العمومية (Balance Sheet) - مع دعم العملات
// ============================================================
class BalanceSheetItem {
  final String accountCode;
  final String accountName;
  final String accountNameAr;
  final String category;
  final double amount;
  final String currency;
  final String currencySymbol;

  BalanceSheetItem({
    required this.accountCode,
    required this.accountName,
    required this.accountNameAr,
    required this.category,
    required this.amount,
    this.currency = 'YER',
    this.currencySymbol = '﷼',
  });
}

class BalanceSheet {
  final List<FinancialReportRaw> currentAssets;
  final List<BalanceSheetItem> fixedAssets;
  final List<FinancialReportRaw> currentLiabilities;
  final List<BalanceSheetItem> longTermLiabilities;
  final List<FinancialReportRaw> equity;

  final double totalAssets;
  final double totalLiabilities;
  final double totalEquity;
  final DateTime asOfDate;

  final String? periodId;
  final String? periodName;
  final String companyCurrency;
  final String baseCurrency;

  BalanceSheet({
    required this.currentAssets,
    required this.fixedAssets,
    required this.currentLiabilities,
    required this.longTermLiabilities,
    required this.equity,
    required this.totalAssets,
    required this.totalLiabilities,
    required this.totalEquity,
    required this.asOfDate,
    this.periodId,
    this.periodName,
    this.companyCurrency = 'YER',
    this.baseCurrency = 'YER',
  });

  bool get isBalanced =>
      (totalAssets - totalLiabilities - totalEquity).abs() < 0.01;
  double get difference => totalAssets - totalLiabilities - totalEquity;

  double get currentRatio {
    final currentAssetsTotal = currentAssets.fold(
        0.0, (sum, item) => sum + item.netClosingBalance.abs());
    final currentLiabilitiesTotal = currentLiabilities.fold(
        0.0, (sum, item) => sum + item.netClosingBalance.abs());
    return currentLiabilitiesTotal != 0
        ? currentAssetsTotal / currentLiabilitiesTotal
        : 0;
  }

  double get debtToEquityRatio {
    double equityTotal =
        equity.fold(0.0, (sum, item) => sum + item.netClosingBalance.abs());
    return equityTotal != 0 ? (totalLiabilities / equityTotal) : 0;
  }

  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  String get displayPeriodName => periodName ?? 'lbl_بدون_فترة'.tr();

  String get currencySymbol {
    switch (companyCurrency) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      default:
        return companyCurrency;
    }
  }

  String get formattedTotalAssets =>
      '${totalAssets.abs().toStringAsFixed(2)} $currencySymbol';
  String get formattedTotalLiabilities =>
      '${totalLiabilities.abs().toStringAsFixed(2)} $currencySymbol';
  String get formattedTotalEquity =>
      '${totalEquity.abs().toStringAsFixed(2)} $currencySymbol';
}

// ============================================================
// 📊 نموذج التدفقات النقدية (Cash Flow Statement) - مع دعم العملات
// ============================================================
class CashFlowItem {
  final String description;
  final double amount;
  final String category;
  final String currency;
  final String currencySymbol;

  CashFlowItem({
    required this.description,
    required this.amount,
    required this.category,
    this.currency = 'YER',
    this.currencySymbol = '﷼',
  });

  String get formattedAmount =>
      '${amount.abs().toStringAsFixed(2)} $currencySymbol';
}

class CashFlowStatement {
  final List<CashFlowItem> operatingActivities;
  final List<CashFlowItem> investingActivities;
  final List<CashFlowItem> financingActivities;
  final double netOperatingCashFlow;
  final double netInvestingCashFlow;
  final double netFinancingCashFlow;
  final double netCashFlow;
  final double beginningCashBalance;
  final double endingCashBalance;
  final DateTime startDate;
  final DateTime endDate;

  final String? periodId;
  final String? periodName;
  final String companyCurrency;
  final String baseCurrency;

  CashFlowStatement({
    required this.operatingActivities,
    required this.investingActivities,
    required this.financingActivities,
    required this.netOperatingCashFlow,
    required this.netInvestingCashFlow,
    required this.netFinancingCashFlow,
    required this.netCashFlow,
    required this.beginningCashBalance,
    required this.endingCashBalance,
    required this.startDate,
    required this.endDate,
    this.periodId,
    this.periodName,
    this.companyCurrency = 'YER',
    this.baseCurrency = 'YER',
  });

  bool get isPositiveCashFlow => netCashFlow > 0;
  Color get cashFlowColor => isPositiveCashFlow ? Colors.green : Colors.red;

  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  String get displayPeriodName => periodName ?? 'lbl_بدون_فترة'.tr();

  String get currencySymbol {
    switch (companyCurrency) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      default:
        return companyCurrency;
    }
  }

  String get formattedNetCashFlow =>
      '${netCashFlow.abs().toStringAsFixed(2)} $currencySymbol';
}

// ============================================================
// 📦 Extension: تحويلات مساعدة
// ============================================================
extension FinancialReportExtensions on List<FinancialReportRaw> {
  Map<String, List<FinancialReportRaw>> groupByAccountType() {
    Map<String, List<FinancialReportRaw>> grouped = {};
    for (var item in this) {
      grouped.putIfAbsent(item.accountType, () => []).add(item);
    }
    return grouped;
  }

  double totalNetBalanceByType(String accountType) {
    return where((item) => item.accountType == accountType)
        .fold(0.0, (sum, item) => sum + item.netClosingBalance);
  }

  AggregatedFinancialReport toAggregatedReport({
    required String companyName,
    required String companyCurrency,
    required String balanceDate,
    String? periodId,
    String? periodName,
    String? baseCurrency,
  }) {
    return AggregatedFinancialReport(
      companyName: companyName,
      companyCurrency: companyCurrency,
      balanceDate: balanceDate,
      accounts: this,
      periodId: periodId,
      periodName: periodName,
      baseCurrency: baseCurrency,
    );
  }
}
