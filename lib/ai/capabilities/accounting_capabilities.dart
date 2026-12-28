// lib/ai/capabilities/accounting_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';

/// قدرات المحاسبة والتقارير المالية
class AccountingCapabilities {
  /// الحصول على قائمة قدرات المحاسبة
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 🧾 إنشاء حساب في شجرة الحسابات
      // ============================================================
      const AICapability(
        command: 'create_account',
        description: 'إنشاء حساب جديد في شجرة الحسابات',
        descriptionEn: 'Create a chart of accounts entry',
        category: 'accounting',
        adapter: 'AccountingAdapter',
        method: 'createAccount',
        requiredParameterNames: ['companyId', 'code', 'name', 'type'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'معرّف الشركة النشطة',
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'code',
            description: 'رمز الحساب الفريد داخل الشركة',
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'name',
            description: 'اسم الحساب',
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'nameAr',
            description: 'اسم الحساب بالعربية',
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'type',
            description: 'تصنيف الحساب',
            type: ParameterType.string,
            required: true,
            enumValues: ['asset', 'liability', 'equity', 'revenue', 'expense'],
          ),
          AIParameter(
            name: 'parentId',
            description: 'معرّف الحساب الأب عند إنشاء حساب فرعي',
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'isParent',
            description: 'هل يسمح الحساب بوجود حسابات فرعية؟',
            type: ParameterType.boolean,
            required: false,
          ),
          AIParameter(
            name: 'isContra',
            description: 'هل الحساب حساب مقابل؟',
            type: ParameterType.boolean,
            required: false,
          ),
          AIParameter(
            name: 'normalBalance',
            description: 'الطبيعة المحاسبية للحساب',
            type: ParameterType.string,
            required: false,
            enumValues: ['debit', 'credit'],
          ),
        ],
        examples: [
          'أضف حساب مصروفات برمز 6301',
          'أنشئ حساب بنك فرعي تحت الأصول المتداولة',
        ],
        keywords: ['إضافة حساب', 'إنشاء حساب', 'شجرة الحسابات', 'حساب جديد'],
        requiresApproval: true,
        permissionLevel: 'accounts.create',
        expectedExecutionTimeMs: 500,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 📊 ميزان المراجعة (الميزانية العمومية)
      // ============================================================
      // ============================================================
      // 📊 قائمة الدخل (الأرباح والخسائر)
      // ============================================================
      // ============================================================
      // 📊 التدفقات النقدية
      // ============================================================
      AICapability(
        command: 'get_cash_flow',
        description: 'tr_local_bef7bb'.tr(),
        descriptionEn: 'Get cash flow statement for a specific period',
        category: 'accounting',
        adapter: 'AccountingAdapter',
        method: 'getCashFlow',
        requiredParameterNames: ['companyId', 'fromDate', 'toDate'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'fromDate',
            description: 'tr_local_13e7cf'.tr(),
            type: ParameterType.date,
            required: true,
          ),
          AIParameter(
            name: 'toDate',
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
        examples: [
          'tr_local_2821c1'.tr(),
          'tr_local_f192bb'.tr(),
          'tr_local_970e64'.tr(),
        ],
        keywords: ['تدفق', 'نقدي', 'سيولة', 'نقد'],
        expectedExecutionTimeMs: 500,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 📋 جلب القيود المحاسبية
      // ============================================================
      AICapability(
        command: 'get_journal_entries',
        description: 'tr_local_64de9d'.tr(),
        descriptionEn: 'Get journal entries with filtering options',
        category: 'accounting',
        adapter: 'AccountingAdapter',
        method: 'getJournalEntries',
        requiredParameterNames: ['companyId'],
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
            name: 'cashBoxId',
            description: 'tr_local_dd408f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_5cdf59'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: 50,
          ),
        ],
        examples: [
          'tr_local_a004e6'.tr(),
          'tr_local_da6825'.tr(),
          'tr_local_5af095'.tr(),
          'tr_local_644355'.tr(),
        ],
        keywords: ['قيد', 'محاسبي', 'يومية', 'حركات'],
        expectedExecutionTimeMs: 300,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 💰 رصيد حساب محدد
      // ============================================================
      AICapability(
        command: 'get_account_balance',
        description: 'tr_local_75b02f'.tr(),
        descriptionEn: 'Get balance for a specific account',
        category: 'accounting',
        adapter: 'AccountingAdapter',
        method: 'getAccountBalance',
        requiredParameterNames: ['companyId', 'accountCode'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'accountCode',
            description: 'tr_local_05e959'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          const AIParameter(
            name: 'asOfDate',
            description: 'تاريخ احتساب الرصيد حتى هذا اليوم',
            type: ParameterType.date,
            required: false,
          ),
          const AIParameter(
            name: 'cashBoxId',
            description: 'معرّف الصندوق عند تصفية الحسابات النقدية',
            type: ParameterType.string,
            required: false,
          )
        ],
        examples: [
          'tr_local_419997'.tr(),
          'tr_local_1fd8b3'.tr(),
          'tr_local_f885ed'.tr(),
          'tr_local_5f4e67'.tr(),
        ],
        keywords: ['رصيد', 'حساب', 'ميزان', 'مدين', 'دائن'],
        expectedExecutionTimeMs: 200,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 📊 لوحة التحكم المالية
      // ============================================================
      AICapability(
        command: 'get_dashboard_summary',
        description: 'tr_local_c92344'.tr(),
        descriptionEn: 'Get comprehensive financial dashboard summary',
        category: 'accounting',
        adapter: 'AccountingAdapter',
        method: 'getDashboardSummary',
        requiredParameterNames: ['companyId'],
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
            name: 'cashBoxId',
            description: 'tr_local_dd408f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
        examples: [
          'tr_local_2c707a'.tr(),
          'tr_local_18c49a'.tr(),
          'tr_local_3a2d06'.tr(),
          'tr_local_62156f'.tr(),
        ],
        keywords: ['لوحة', 'تحكم', 'ملخص', 'مالي', 'داشبورد'],
        expectedExecutionTimeMs: 400,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 📊 الأستاذ العام لحساب (دفتر الأستاذ)
      // ============================================================
      AICapability(
        command: 'get_account_ledger',
        description: 'tr_local_8d6c19'.tr(),
        descriptionEn: 'Get general ledger for a specific account',
        category: 'accounting',
        adapter: 'AccountingAdapter',
        method: 'getAccountLedger',
        requiredParameterNames: ['companyId', 'accountCode'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'accountCode',
            description: 'tr_local_05e959'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'fromDate',
            description: 'tr_local_13e7cf'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'toDate',
            description: 'tr_local_a41631'.tr(),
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
        examples: [
          'tr_local_f2e7f4'.tr(),
          'tr_local_de79a9'.tr(),
          'tr_local_92f333'.tr(),
          'tr_local_c985e6'.tr(),
          'tr_local_cae8b5'.tr(),
        ],
        keywords: ['أستاذ', 'حركات', 'دفتر', 'حساب', 'ترحيل'],
        expectedExecutionTimeMs: 300,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 📊 أرصدة الحسابات الرئيسية
      // ============================================================
      // ============================================================
      // 📊 مقارنة الفترات المالية
      // ============================================================
    ];
  }
}
