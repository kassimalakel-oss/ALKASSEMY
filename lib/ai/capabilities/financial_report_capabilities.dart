// lib/ai/capabilities/financial_report_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات التقارير المالية
class FinancialReportCapabilities {
  /// الحصول على قائمة قدرات التقارير المالية
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📊 ميزان المراجعة
      // ============================================================
      AICapability(
        command: 'get_trial_balance',
        description:
            'tr_local_76671c'.tr(),
        descriptionEn:
            'Get trial balance for a specific period with currency support',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'getTrialBalance',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['ميزان', 'مراجعة', 'محاسبة', 'أرصدة', 'مدين', 'دائن'],
        examples: [
          'tr_local_f35382'.tr(),
          'tr_local_3ac144'.tr(),
          'tr_local_8ce599'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_ae909c'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_2a33a8'.tr(),
            type: ParameterType.date,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 قائمة الدخل
      // ============================================================
      AICapability(
        command: 'get_income_statement',
        description:
            'tr_local_9a0c59'.tr(),
        descriptionEn:
            'Get income statement (profit and loss) for a specific period with currency support',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'getIncomeStatement',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['دخل', 'أرباح', 'خسائر', 'إيرادات', 'مصروفات', 'صافي'],
        examples: [
          'tr_local_341c06'.tr(),
          'tr_local_a653c1'.tr(),
          'tr_local_6b3abb'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_ae909c'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_2a33a8'.tr(),
            type: ParameterType.date,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 الميزانية العمومية
      // ============================================================
      AICapability(
        command: 'get_balance_sheet',
        description:
            'tr_local_4552dc'.tr(),
        descriptionEn:
            'Get balance sheet at a specific date with currency support',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'getBalanceSheet',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['ميزانية', 'عمومية', 'أصول', 'خصوم', 'ملكية', 'مركز مالي'],
        examples: [
          'tr_local_123560'.tr(),
          'tr_local_073a2d'.tr(),
          'tr_local_d4bbff'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'asOfDate',
            description: 'tr_local_1a00ba'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 التدفقات النقدية
      // ============================================================
      AICapability(
        command: 'get_cash_flow_statement',
        description:
            'tr_local_119ee6'.tr(),
        descriptionEn:
            'Get cash flow statement for a specific period with currency support',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'getCashFlowStatement',
        requiredParameterNames: ['companyId', 'startDate', 'endDate'],
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: [
          'tr_local_7577d4'.tr(),
          'cash'.tr(),
          'tr_local_02d7a6'.tr(),
          'tr_local_4d15e5'.tr(),
          'tr_local_994454'.tr(),
          'tr_local_45783f'.tr(),
          'tr_local_08360c'.tr()
        ],
        examples: [
          'tr_local_970e64'.tr(),
          'tr_local_e032b7'.tr(),
          'tr_local_c52619'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_13e7cf'.tr(),
            type: ParameterType.date,
            required: true,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_a41631'.tr(),
            type: ParameterType.date,
            required: true,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 ملخص مالي شامل
      // ============================================================
      AICapability(
        command: 'get_financial_summary',
        description:
            'tr_local_0e559d'.tr(),
        descriptionEn:
            'Comprehensive financial summary (revenues, expenses, profits, assets, liabilities) with currency support',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'getFinancialSummary',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: [
          'summary'.tr(),
          'tr_local_6f3ac5'.tr(),
          'tr_local_dc1c40'.tr(),
          'tr_local_768b1f'.tr(),
          'tr_local_b3b0af'.tr(),
          'tr_local_a3d03b'.tr(),
          'tr_local_91bfa3'.tr(),
          'tr_local_c057e1'.tr()
        ],
        examples: [
          'tr_local_62156f'.tr(),
          'tr_local_15c4e8'.tr(),
          'tr_local_36ccfe'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_ae909c'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_2a33a8'.tr(),
            type: ParameterType.date,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 مقارنة الفترات المالية
      // ============================================================
      AICapability(
        command: 'compare_periods',
        description:
            'tr_local_017fb7'.tr(),
        descriptionEn:
            'Compare financial performance between two periods (revenues, expenses, profits)',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'comparePeriods',
        requiredParameterNames: [
          'companyId',
          'currentStart',
          'currentEnd',
          'previousStart',
          'previousEnd'
        ],
        isProductionReady: true,
        expectedExecutionTimeMs: 600,
        keywords: ['مقارنة', 'تحليل', 'فترات', 'أداء', 'نمو', 'تطور'],
        examples: [
          'tr_local_1a7d07'.tr(),
          'tr_local_d1d964'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'currentStart',
            description: 'tr_local_2f42ee'.tr(),
            type: ParameterType.date,
            required: true,
          ),
          AIParameter(
            name: 'currentEnd',
            description: 'tr_local_6baf3f'.tr(),
            type: ParameterType.date,
            required: true,
          ),
          AIParameter(
            name: 'previousStart',
            description: 'tr_local_f79189'.tr(),
            type: ParameterType.date,
            required: true,
          ),
          AIParameter(
            name: 'previousEnd',
            description: 'tr_local_463c0a'.tr(),
            type: ParameterType.date,
            required: true,
          ),
          AIParameter(
            name: 'currentPeriodId',
            description: 'tr_local_7e6ce7'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'previousPeriodId',
            description: 'tr_local_b1b13e'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 أرصدة الحسابات الرئيسية
      // ============================================================
      AICapability(
        command: 'get_main_account_balances',
        description:
            'tr_local_80e785'.tr(),
        descriptionEn:
            'Get main account balances (cash, bank, customers, suppliers, inventory, capital)',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'getMainAccountBalances',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: [
          'tr_local_f4f3b7'.tr(),
          'tr_local_ed861b'.tr(),
          'tr_local_ec12ce'.tr(),
          'tr_local_c2b3e5'.tr(),
          'tr_local_a2c63b'.tr(),
          'tr_local_abacf5'.tr(),
          'tr_local_49562b'.tr(),
          'tr_local_97830d'.tr()
        ],
        examples: [
          'tr_local_c83109'.tr(),
          'tr_local_6ae162'.tr(),
          'tr_local_90f5c3'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'asOfDate',
            description: 'tr_local_1a00ba'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 النسب المالية
      // ============================================================
      AICapability(
        command: 'get_financial_ratios',
        description:
            'tr_local_d1f842'.tr(),
        descriptionEn:
            'Get key financial ratios (liquidity, profitability, debt)',
        category: 'financial_report',
        adapter: 'FinancialReportAdapter',
        method: 'getFinancialRatios',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['نسب', 'مالية', 'سيولة', 'ربحية', 'مديونية', 'تحليل'],
        examples: [
          'tr_local_c79031'.tr(),
          'tr_local_dee3ee'.tr(),
          'tr_local_ff6976'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'asOfDate',
            description: 'tr_local_1a00ba'.tr(),
            type: ParameterType.date,
            required: false,
          ),
        ],
      ),
    ];
  }
}
