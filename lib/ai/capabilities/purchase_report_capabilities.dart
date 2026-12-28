// lib/ai/capabilities/purchase_report_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات تقارير المشتريات
class PurchaseReportCapabilities {
  /// الحصول على قائمة قدرات تقارير المشتريات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📊 تقرير المشتريات العام
      // ============================================================
      AICapability(
        command: 'get_purchase_report',
        description: 'tr_local_3c15ce'.tr(),
        descriptionEn:
            'Comprehensive purchase report with currency support and filtering',
        category: 'purchase_report',
        adapter: 'PurchaseReportAdapter',
        method: 'getPurchaseReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['تقرير', 'مشتريات', 'فواتير', 'موردين', 'عملات', 'تصفية'],
        examples: [
          'tr_local_92fb19'.tr(),
          'tr_local_dd84ac'.tr(),
          'tr_local_566c47'.tr(),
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
            required: false,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_a41631'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_b31af4'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'status',
            description: 'tr_local_cc29be'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['draft', 'confirmed', 'completed', 'cancelled'],
          ),
          AIParameter(
            name: 'targetCurrencyCode',
            description: 'tr_local_f60c88'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المشتريات حسب الجهة
      // ============================================================
      AICapability(
        command: 'get_purchases_by_party',
        description:
            'tr_local_75d6f9'.tr(),
        descriptionEn:
            'Purchase report grouped by parties (suppliers) with currency support',
        category: 'purchase_report',
        adapter: 'PurchaseReportAdapter',
        method: 'getPurchasesByParty',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['مشتريات', 'جهات', 'موردين', 'إجمالي', 'تقرير'],
        examples: [
          'tr_local_1fc211'.tr(),
          'tr_local_e7ef1c'.tr(),
          'tr_local_40d680'.tr(),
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
            required: false,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_a41631'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'targetCurrencyCode',
            description: 'tr_local_f60c88'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 كشف حساب جهة (مورد)
      // ============================================================
      AICapability(
        command: 'get_purchase_party_statement',
        description:
            'tr_local_d54249'.tr(),
        descriptionEn:
            'Party statement (supplier) with all transactions and balances with currency support',
        category: 'purchase_report',
        adapter: 'PurchaseReportAdapter',
        method: 'getPurchasePartyStatement',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['كشف', 'حساب', 'جهة', 'مورد', 'معاملات', 'أرصدة'],
        examples: [
          'tr_local_e3958f'.tr(),
          'tr_local_52cad9'.tr(),
          'tr_local_591073'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_673f17'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'partyName',
            description: 'اسم المورد أو الجهة',
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_13e7cf'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_a41631'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'targetCurrencyCode',
            description: 'tr_local_f60c88'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 مرتجعات المشتريات
      // ============================================================
      AICapability(
        command: 'get_purchase_returns_report',
        description: 'tr_local_19d529'.tr(),
        descriptionEn: 'Purchase returns report with currency support',
        category: 'purchase_report',
        adapter: 'PurchaseReportAdapter',
        method: 'getPurchaseReturnsReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['مرتجعات', 'مشتريات', 'تقرير', 'موردين'],
        examples: [
          'tr_local_0160d8'.tr(),
          'tr_local_6c97bb'.tr(),
          'tr_local_5c530e'.tr(),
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
            required: false,
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_a41631'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_b31af4'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'targetCurrencyCode',
            description: 'tr_local_f60c88'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المشتريات اليومية
      // ============================================================
      AICapability(
        command: 'get_daily_purchase_report',
        description: 'tr_local_bbf0df'.tr(),
        descriptionEn: 'Daily purchase report with details by supplier',
        category: 'purchase_report',
        adapter: 'PurchaseReportAdapter',
        method: 'getDailyPurchaseReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['يومية', 'مشتريات', 'تقرير', 'موردين'],
        examples: [
          'tr_local_0c9813'.tr(),
          'tr_local_5f67ee'.tr(),
          'tr_local_170991'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'date',
            description: 'tr_local_1a00ba'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'targetCurrencyCode',
            description: 'tr_local_f60c88'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),
    ];
  }
}
