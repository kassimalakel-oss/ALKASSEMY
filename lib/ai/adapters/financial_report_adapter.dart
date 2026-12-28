// lib/ai/adapters/financial_report_adapter.dart

import '../../services/financial_report_service.dart';
import '../../services/period_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة التقارير المالية
class FinancialReportAdapter {
  final FinancialReportService _financialReportService;
  final PeriodService _periodService;

  FinancialReportAdapter({
    FinancialReportService? financialReportService,
    PeriodService? periodService,
  })  : _financialReportService =
            financialReportService ?? FinancialReportService(),
        _periodService = periodService ?? PeriodService();

  // ============================================================
  // 📊 ميزان المراجعة
  // ============================================================
  Future<Map<String, dynamic>> getTrialBalance(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'items': []},
        };
      }

      final periodId = params['periodId'] as String?;
      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;

      String? finalPeriodId = periodId;
      DateTime? finalStartDate = startDate;
      DateTime? finalEndDate = endDate;

      if (periodId != null && periodId.isNotEmpty) {
        final period = await _periodService.getPeriodById(periodId);
        if (period != null) {
          finalStartDate = period.startDate;
          finalEndDate = period.endDate;
        }
      }

      final trialBalance = await _financialReportService.getTrialBalance(
        companyId: companyId,
        startDate: finalStartDate,
        endDate: finalEndDate,
        periodId: finalPeriodId,
        branchId: params['branchId'] as String?,
      );

      double totalDebit = 0;
      double totalCredit = 0;
      for (final item in trialBalance) {
        totalDebit += item.closingBalanceDebit;
        totalCredit += item.closingBalanceCredit;
      }

      return {
        'success': true,
        'message': 'tr_local_b5d749'.tr(),
        'data': {
          'total_items': trialBalance.length,
          'total_debit': totalDebit,
          'total_credit': totalCredit,
          'difference': (totalDebit - totalCredit).abs(),
          'is_balanced': (totalDebit - totalCredit).abs() < 0.01,
          'items': trialBalance
              .map((item) => ({
                    'account_code': item.accountCode,
                    'account_name': item.accountName,
                    'account_name_ar': item.accountName,
                    'account_type': item.accountType,
                    'opening_debit': item.openingBalanceDebit,
                    'opening_credit': item.openingBalanceCredit,
                    'period_debit': item.periodDebit,
                    'period_credit': item.periodCredit,
                    'closing_debit': item.closingBalanceDebit,
                    'closing_credit': item.closingBalanceCredit,
                    'currency': item.currency,
                    'currency_symbol': item.currencySymbol,
                  }))
              .toList(),
        },
        'command': 'get_trial_balance',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب ميزان المراجعة: $e',
        'data': {'items': []},
      };
    }
  }

  // ============================================================
  // 📊 قائمة الدخل
  // ============================================================
  Future<Map<String, dynamic>> getIncomeStatement(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;
      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;

      final incomeStatement = await _financialReportService.getIncomeStatement(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        branchId: params['branchId'] as String?,
      );

      return {
        'success': true,
        'message': 'tr_local_6e7177'.tr(),
        'data': {
          'period': {
            'start_date': incomeStatement.startDate.toString(),
            'end_date': incomeStatement.endDate.toString(),
            'period_name': incomeStatement.periodName,
          },
          'revenues': incomeStatement.revenues
              .map((r) => ({
                    'account_code': r.accountCode,
                    'account_name': r.accountName,
                    'account_name_ar': r.accountName,
                    'amount': r.amount,
                    'currency': r.currency,
                    'currency_symbol': r.currencySymbol,
                  }))
              .toList(),
          'expenses': incomeStatement.expenses
              .map((e) => ({
                    'account_code': e.accountCode,
                    'account_name': e.accountName,
                    'account_name_ar': e.accountName,
                    'amount': e.amount,
                    'currency': e.currency,
                    'currency_symbol': e.currencySymbol,
                  }))
              .toList(),
          'taxes': incomeStatement.taxes
              .map((t) => ({
                    'account_code': t.accountCode,
                    'account_name': t.accountName,
                    'account_name_ar': t.accountName,
                    'amount': t.amount,
                    'currency': t.currency,
                    'currency_symbol': t.currencySymbol,
                  }))
              .toList(),
          'summary': {
            'total_revenues': incomeStatement.totalRevenues,
            'total_expenses': incomeStatement.totalExpenses,
            'total_taxes': incomeStatement.totalTaxes,
            'net_income_before_tax': incomeStatement.netIncomeBeforeTax,
            'net_income': incomeStatement.netIncome,
            'profit_margin': incomeStatement.profitMargin,
            'currency': incomeStatement.companyCurrency,
          },
        },
        'command': 'get_income_statement',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب قائمة الدخل: $e',
      };
    }
  }

  // ============================================================
  // 📊 الميزانية العمومية
  // ============================================================
  Future<Map<String, dynamic>> getBalanceSheet(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final asOfDate = params['asOfDate'] as DateTime?;
      final periodId = params['periodId'] as String?;

      final balanceSheet = await _financialReportService.getBalanceSheet(
        companyId: companyId,
        asOfDate: asOfDate,
        periodId: periodId,
        branchId: params['branchId'] as String?,
      );

      return {
        'success': true,
        'message': 'tr_local_409c1f'.tr(),
        'data': {
          'as_of_date': balanceSheet.asOfDate.toString(),
          'period_name': balanceSheet.periodName,
          'current_assets': balanceSheet.currentAssets
              .map((a) => ({
                    'account_code': a.accountCode,
                    'account_name': a.accountName,
                    'account_name_ar': a.accountName,
                    'amount': a.netClosingBalance,
                    'currency': a.currency,
                  }))
              .toList(),
          'fixed_assets': balanceSheet.fixedAssets
              .map((a) => ({
                    'account_code': a.accountCode,
                    'account_name': a.accountName,
                    'account_name_ar': a.accountName,
                    'amount': a.amount,
                    'currency': a.currency,
                    'currency_symbol': a.currencySymbol,
                  }))
              .toList(),
          'current_liabilities': balanceSheet.currentLiabilities
              .map((a) => ({
                    'account_code': a.accountCode,
                    'account_name': a.accountName,
                    'account_name_ar': a.accountName,
                    'amount': a.netClosingBalance,
                    'currency': a.currency,
                  }))
              .toList(),
          'long_term_liabilities': balanceSheet.longTermLiabilities
              .map((a) => ({
                    'account_code': a.accountCode,
                    'account_name': a.accountName,
                    'account_name_ar': a.accountName,
                    'amount': a.amount,
                    'currency': a.currency,
                    'currency_symbol': a.currencySymbol,
                  }))
              .toList(),
          'equity': balanceSheet.equity
              .map((e) => ({
                    'account_code': e.accountCode,
                    'account_name': e.accountName,
                    'account_name_ar': e.accountName,
                    'amount': e.netClosingBalance,
                    'currency': e.currency,
                  }))
              .toList(),
          'summary': {
            'total_assets': balanceSheet.totalAssets,
            'total_liabilities': balanceSheet.totalLiabilities,
            'total_equity': balanceSheet.totalEquity,
            'current_ratio': balanceSheet.currentRatio,
            'debt_to_equity_ratio': balanceSheet.debtToEquityRatio,
            'currency': balanceSheet.companyCurrency,
          },
        },
        'command': 'get_balance_sheet',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الميزانية العمومية: $e',
      };
    }
  }

  // ============================================================
  // 📊 التدفقات النقدية
  // ============================================================
  Future<Map<String, dynamic>> getCashFlowStatement(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final startDate = params['startDate'] as DateTime?;
      if (startDate == null) {
        return {
          'success': false,
          'message': 'tr_local_dbb29c'.tr(),
        };
      }

      final endDate = params['endDate'] as DateTime?;
      if (endDate == null) {
        return {
          'success': false,
          'message': 'tr_local_722b3b'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;

      final cashFlow = await _financialReportService.getCashFlowStatement(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        branchId: params['branchId'] as String?,
      );

      return {
        'success': true,
        'message': 'tr_local_1b146f'.tr(),
        'data': {
          'period': {
            'start_date': cashFlow.startDate.toString(),
            'end_date': cashFlow.endDate.toString(),
          },
          'operating_activities': cashFlow.operatingActivities
              .map((o) => ({
                    'description': o.description,
                    'amount': o.amount,
                    'currency': o.currency,
                    'currency_symbol': o.currencySymbol,
                  }))
              .toList(),
          'investing_activities': cashFlow.investingActivities
              .map((i) => ({
                    'description': i.description,
                    'amount': i.amount,
                    'currency': i.currency,
                    'currency_symbol': i.currencySymbol,
                  }))
              .toList(),
          'financing_activities': cashFlow.financingActivities
              .map((f) => ({
                    'description': f.description,
                    'amount': f.amount,
                    'currency': f.currency,
                    'currency_symbol': f.currencySymbol,
                  }))
              .toList(),
          'summary': {
            'net_operating_cash_flow': cashFlow.netOperatingCashFlow,
            'net_investing_cash_flow': cashFlow.netInvestingCashFlow,
            'net_financing_cash_flow': cashFlow.netFinancingCashFlow,
            'net_cash_flow': cashFlow.netCashFlow,
            'beginning_cash_balance': cashFlow.beginningCashBalance,
            'ending_cash_balance': cashFlow.endingCashBalance,
            'currency': cashFlow.companyCurrency,
          },
        },
        'command': 'get_cash_flow_statement',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب التدفقات النقدية: $e',
      };
    }
  }

  // ============================================================
  // 📊 ملخص مالي شامل
  // ============================================================
  Future<Map<String, dynamic>> getFinancialSummary(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {},
        };
      }

      final periodId = params['periodId'] as String?;
      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;

      final summary = await _financialReportService.getFinancialSummary(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        branchId: params['branchId'] as String?,
      );

      return {
        'success': true,
        'message': 'tr_local_7f1259'.tr(),
        'data': summary,
        'command': 'get_financial_summary',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الملخص المالي: $e',
        'data': {},
      };
    }
  }

  // ============================================================
  // 📊 مقارنة الفترات المالية
  // ============================================================
  Future<Map<String, dynamic>> comparePeriods(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {},
        };
      }

      final currentStart = params['currentStart'] as DateTime?;
      if (currentStart == null) {
        return {
          'success': false,
          'message': 'tr_local_6803d1'.tr(),
        };
      }

      final currentEnd = params['currentEnd'] as DateTime?;
      if (currentEnd == null) {
        return {
          'success': false,
          'message': 'tr_local_aa40f7'.tr(),
        };
      }

      final previousStart = params['previousStart'] as DateTime?;
      if (previousStart == null) {
        return {
          'success': false,
          'message': 'tr_local_0300ab'.tr(),
        };
      }

      final previousEnd = params['previousEnd'] as DateTime?;
      if (previousEnd == null) {
        return {
          'success': false,
          'message': 'tr_local_e49057'.tr(),
        };
      }

      final currentPeriodId = params['currentPeriodId'] as String?;
      final previousPeriodId = params['previousPeriodId'] as String?;

      final comparison = await _financialReportService.comparePeriods(
        companyId: companyId,
        currentStart: currentStart,
        currentEnd: currentEnd,
        previousStart: previousStart,
        previousEnd: previousEnd,
        currentPeriodId: currentPeriodId,
        previousPeriodId: previousPeriodId,
        branchId: params['branchId'] as String?,
      );

      return {
        'success': true,
        'message': 'tr_local_990a87'.tr(),
        'data': comparison,
        'command': 'compare_periods',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في مقارنة الفترات المالية: $e',
        'data': {},
      };
    }
  }

  // ============================================================
  // 📊 أرصدة الحسابات الرئيسية
  // ============================================================
  Future<Map<String, dynamic>> getMainAccountBalances(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {},
        };
      }

      final asOfDate = params['asOfDate'] as DateTime?;
      final periodId = params['periodId'] as String?;

      final balances = await _financialReportService.getMainAccountBalances(
        companyId: companyId,
        asOfDate: asOfDate,
        periodId: periodId,
        branchId: params['branchId'] as String?,
      );

      return {
        'success': true,
        'message': 'tr_local_12426b'.tr(),
        'data': balances,
        'command': 'get_main_account_balances',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب أرصدة الحسابات الرئيسية: $e',
        'data': {},
      };
    }
  }

  /// Returns ratios already calculated by the audited financial summary service.
  Future<Map<String, dynamic>> getFinancialRatios(
    Map<String, dynamic> params,
  ) async {
    final companyId = params['companyId'] as String?;
    if (companyId == null || companyId.trim().isEmpty) {
      return {'success': false, 'message': 'معرّف الشركة مطلوب.', 'data': {}};
    }
    try {
      final summary = await _financialReportService.getFinancialSummary(
        companyId: companyId,
        startDate: params['startDate'] as DateTime?,
        endDate: params['endDate'] as DateTime?,
        periodId: params['periodId'] as String?,
        branchId: params['branchId'] as String?,
      );
      return {
        'success': true,
        'message': 'تم جلب النسب المالية من ملخص القوائم المالية.',
        'data': {
          'currentRatio': summary['currentRatio'] ?? 0,
          'profitMargin': summary['profitMargin'] ?? 0,
          'debtToEquityRatio': summary['debtToEquityRatio'] ?? 0,
          'totalAssets': summary['totalAssets'] ?? 0,
          'totalLiabilities': summary['totalLiabilities'] ?? 0,
          'totalEquity': summary['totalEquity'] ?? 0,
          'netIncome': summary['netIncome'] ?? 0,
          'totalRevenues': summary['totalRevenues'] ?? 0,
          'baseCurrency': summary['baseCurrency'],
          'periodId': summary['periodId'],
          'periodName': summary['periodName'],
          'formulas': {
            'currentRatio': 'current assets / current liabilities',
            'profitMargin': 'net income / total revenues * 100',
            'debtToEquityRatio': 'total liabilities / total equity',
          },
        },
        'command': 'get_financial_ratios',
      };
    } catch (error) {
      return {'success': false, 'message': 'تعذر احتساب النسب المالية: $error', 'data': {}};
    }
  }

}
