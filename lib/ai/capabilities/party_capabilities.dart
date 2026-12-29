// lib/ai/capabilities/party_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات الذكاء الاصطناعي الخاصة بإدارة الجهات
class PartyCapabilities {
  /// الحصول على قائمة قدرات الجهات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 🔍 جلب الجهات
      // ============================================================
      AICapability(
        command: 'get_parties',
        description: 'tr_local_d3a187'.tr(),
        descriptionEn: 'Get list of parties (customers/suppliers/employees)',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'getParties',
        requiredParameterNames: ['companyId'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'role',
            description: 'tr_local_3ea4a1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['customer', 'supplier', 'employee'],
          ),
          AIParameter(
            name: 'search',
            description: 'tr_local_666bed'.tr(),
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
        examples: ['عرض العملاء', 'جلب الموردين', 'ابحث عن عميل اسمه أحمد'],
        keywords: ['جهات', 'عملاء', 'موردين', 'موظفين', 'بحث'],
        expectedExecutionTimeMs: 300,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 🆕 إنشاء جهة جديدة
      // ============================================================
      AICapability(
        command: 'create_party',
        description: 'tr_local_ae2f4f'.tr(),
        descriptionEn: 'Create new party (customer/supplier/employee)',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'createParty',
        requiredParameterNames: ['companyId', 'name'],
        requiresApproval: true,
        confirmationMessage: 'tr_local_c2935d'.tr(),
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'name',
            description: 'tr_local_6bb927'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'role',
            description: 'tr_local_3ea4a1'.tr(),
            type: ParameterType.string,
            required: false,
            defaultValue: 'customer',
            enumValues: ['customer', 'supplier', 'employee'],
          ),
          AIParameter(
            name: 'roles',
            description: 'الأدوار التي ستُسند إلى الجهة نفسها؛ استخدم أكثر من دور عند الحاجة.',
            type: ParameterType.array,
            required: false,
            subParameters: [
              AIParameter(
                name: 'role',
                description: 'دور الجهة',
                type: ParameterType.string,
                required: true,
                enumValues: ['customer', 'supplier', 'employee'],
              ),
            ],
          ),
          AIParameter(
            name: 'phone',
            description: 'phone'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'email',
            description: 'supplierEmail'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'address',
            description: 'warehouseAddress'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
        examples: [
          'tr_local_0f3fbc'.tr(),
          'tr_local_cf41a7'.tr()
        ],
        keywords: ['إنشاء', 'إضافة', 'عميل', 'مورد', 'موظف'],
        expectedExecutionTimeMs: 500,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 🔍 البحث عن جهة محددة
      // ============================================================
      AICapability(
        command: 'find_party',
        description: 'tr_local_e43703'.tr(),
        descriptionEn: 'Find a specific party by name or code',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'findParty',
        requiredParameterNames: ['companyId', 'query'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'query',
            description: 'tr_local_5c189f'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'role',
            description: 'tr_local_7c3cbc'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['customer', 'supplier', 'employee'],
          ),
        ],
        examples: ['ابحث عن عميل رقم 123', 'ابحث عن مورد اسمه محمد'],
        keywords: ['بحث', 'عثور', 'جهة', 'عميل', 'مورد'],
        expectedExecutionTimeMs: 200,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 💰 أرصدة الجهات
      // ============================================================
      AICapability(
        command: 'get_party_balances',
        description: 'tr_local_624609'.tr(),
        descriptionEn: 'Get party balances (customers/suppliers)',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'getPartyBalances',
        requiredParameterNames: ['companyId'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'role',
            description: 'tr_local_5d56bb'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['customer', 'supplier'],
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_3bda2a'.tr(),
            type: ParameterType.string,
            required: false,
            defaultValue: 'YER',
          ),
        ],
        examples: [
          'tr_local_27fc94'.tr(),
          'openingSuppliers'.tr(),
          'tr_local_2eb34f'.tr()
        ],
        keywords: ['أرصدة', 'مدين', 'دائن', 'عملاء', 'موردين'],
        expectedExecutionTimeMs: 400,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 📊 إحصائيات الجهات
      // ============================================================
      AICapability(
        command: 'get_party_stats',
        description: 'tr_local_e06041'.tr(),
        descriptionEn: 'Get party statistics',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'getPartyStats',
        requiredParameterNames: ['companyId'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
        examples: ['إحصائيات الجهات', 'عدد العملاء والموردين'],
        keywords: ['إحصائيات', 'عدد', 'عملاء', 'موردين'],
        expectedExecutionTimeMs: 200,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 📊 إحصائيات العملاء والموردين مع الأرصدة
      // ============================================================
      AICapability(
        command: 'get_customer_supplier_stats',
        description: 'tr_local_d41c7b'.tr(),
        descriptionEn: 'Get customer and supplier statistics with balances',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'getCustomerSupplierStats',
        requiredParameterNames: ['companyId'],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_3bda2a'.tr(),
            type: ParameterType.string,
            required: false,
            defaultValue: 'YER',
          ),
        ],
        examples: ['إحصائيات العملاء والموردين', 'تقرير العملاء والموردين'],
        keywords: ['إحصائيات', 'عملاء', 'موردين', 'أرصدة'],
        expectedExecutionTimeMs: 400,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 💰 تحديث العملة المفضلة
      // ============================================================
      AICapability(
        command: 'update_preferred_currency',
        description: 'tr_local_765d6b'.tr(),
        descriptionEn: 'Update preferred currency for a party',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'updatePreferredCurrency',
        requiredParameterNames: ['partyId', 'currencyCode'],
        requiresApproval: true,
        confirmationMessage: 'tr_local_0bf3f5'.tr(),
        parameters: [
          AIParameter(
            name: 'partyId',
            description: 'tr_local_673f17'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'currencyCode',
            description: 'tr_local_10edf7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
        examples: ['تغيير عملة العميل إلى دولار', 'تحديث عملة المورد إلى ريال'],
        keywords: ['عملة', 'تحديث', 'تفضيل', 'عميل', 'مورد'],
        expectedExecutionTimeMs: 300,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 🔄 تغيير حالة الجهة
      // ============================================================
      AICapability(
        command: 'toggle_party_status',
        description: 'tr_local_5ee2c4'.tr(),
        descriptionEn: 'Activate or deactivate a party',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'togglePartyStatus',
        requiredParameterNames: ['partyId', 'isActive'],
        requiresApproval: true,
        confirmationMessage: 'tr_local_eea26e'.tr(),
        parameters: [
          AIParameter(
            name: 'partyId',
            description: 'tr_local_673f17'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'isActive',
            description: 'tr_local_28e8fb'.tr(),
            type: ParameterType.boolean,
            required: true,
          ),
        ],
        examples: ['تعطيل العميل رقم 123', 'تفعيل المورد رقم 456'],
        keywords: ['تفعيل', 'تعطيل', 'حالة', 'عميل', 'مورد'],
        expectedExecutionTimeMs: 300,
        requiresDatabase: true,
        isProductionReady: true,
      ),

      // ============================================================
      // 🔄 تحديث معلومات الجهة
      // ============================================================
      AICapability(
        command: 'update_party',
        description: 'tr_local_dbcd95'.tr(),
        descriptionEn: 'Update party information',
        category: 'party',
        adapter: 'PartyAdapter',
        method: 'updateParty',
        requiredParameterNames: ['partyId'],
        requiresApproval: true,
        confirmationMessage: 'tr_local_8213df'.tr(),
        parameters: [
          AIParameter(
            name: 'partyId',
            description: 'tr_local_673f17'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'name',
            description: 'tr_local_bcf41f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'phone',
            description: 'tr_local_82f88c'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'email',
            description: 'tr_local_70ebd2'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'address',
            description: 'tr_local_9ded01'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
        examples: ['تحديث معلومات العميل 123', 'تعديل بيانات المورد 456'],
        keywords: ['تحديث', 'تعديل', 'معلومات', 'بيانات', 'جهة'],
        expectedExecutionTimeMs: 300,
        requiresDatabase: true,
        isProductionReady: true,
      ),
    ];
  }
}
