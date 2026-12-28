// lib/ai/capabilities/purchase_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';

/// قدرات المشتريات
class PurchaseCapabilities {
  /// الحصول على قائمة قدرات المشتريات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📄 إنشاء فاتورة شراء
      // ============================================================
      AICapability(
        command: 'create_purchase',
        description: 'tr_local_1863ab'.tr(),
        descriptionEn:
            'Create a new purchase invoice from supplier with automatic stock update and accounting posting',
        category: 'purchase',
        adapter: 'PurchaseAdapter',
        method: 'createPurchase',
        requiredParameterNames: [
          'companyId',
          'branchId',
          'userId',
          'supplier',
          'items'
        ],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['شراء', 'فاتورة', 'مورد', 'مشتريات', 'إنشاء'],
        examples: [
          'tr_local_0ef068'.tr(),
          'tr_local_b659d7'.tr(),
          'tr_local_fd80e0'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'branchId',
            description: 'tr_local_c30a54'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          const AIParameter(
            name: 'warehouseId',
            description: 'معرّف المخزن عند توفره؛ لا تخمّنه',
            type: ParameterType.string,
            required: false,
          ),
          const AIParameter(
            name: 'warehouseName',
            description:
                'اسم المخزن كما يظهر في النظام؛ عند وجود مخزن واحد في الفرع سيختاره النظام تلقائياً',
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'userId',
            description: 'tr_local_e6a373'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'supplier',
            description: 'tr_local_590e58'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'tr_local_7b9aa2'.tr(),
          ),
          AIParameter(
            name: 'items',
            description: 'tr_local_f37d62'.tr(),
            type: ParameterType.array,
            required: true,
            subParameters: [
              AIParameter(
                name: 'product',
                description: 'tr_local_e1a3c0'.tr(),
                type: ParameterType.string,
                required: true,
                example: 'tr_local_faa23f'.tr(),
              ),
              AIParameter(
                name: 'quantity',
                description: '_pdf_dynamic_label_0121'.tr(),
                type: ParameterType.number,
                required: true,
                example: '50',
              ),
              AIParameter(
                name: 'unitPrice',
                description: '_pdf_dynamic_label_0247'.tr(),
                type: ParameterType.number,
                required: true,
                example: '15',
              ),
            ],
          ),
          AIParameter(
            name: 'discountPercent',
            description: 'tr_local_19a639'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
            example: '5',
          ),
          AIParameter(
            name: 'paymentMethod',
            description: '_pdf_dynamic_label_0266'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['cash', 'credit', 'bank_transfer', 'check'],
            defaultValue: 'credit',
            example: 'credit',
          ),
          const AIParameter(
            name: 'currency',
            description:
                'عملة الفاتورة؛ اتركها فارغة لاستخدام العملة الأساسية للشركة',
            type: ParameterType.string,
            required: false,
          ),
          const AIParameter(
            name: 'paidAmount',
            description: 'المبلغ المدفوع فعلياً عند إنشاء فاتورة الشراء',
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
          ),
          const AIParameter(
            name: 'invoiceDate',
            description: 'تاريخ إصدار فاتورة الشراء؛ الافتراضي اليوم',
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'dueDate',
            description: '_pdf_dynamic_label_0160'.tr(),
            type: ParameterType.date,
            required: false,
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
            name: 'notes',
            description: 'tr_local_427c43'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب فواتير الشراء
      // ============================================================
      AICapability(
        command: 'get_purchases',
        description: 'tr_local_8fcff0'.tr(),
        descriptionEn:
            'Get purchase invoices list with filtering by supplier, date and status',
        category: 'purchase',
        adapter: 'PurchaseAdapter',
        method: 'getPurchases',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['فواتير', 'شراء', 'مشتريات', 'عرض', 'قائمة'],
        examples: [
          'tr_local_c8ed9a'.tr(),
          'tr_local_d4aa79'.tr(),
          'tr_local_f05dc9'.tr(),
          'tr_local_fc40b2'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'supplier',
            description: 'tr_local_c535e5'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_7b9aa2'.tr(),
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_53183d'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '20',
          ),
          AIParameter(
            name: 'status',
            description: 'tr_local_cc29be'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['unpaid', 'partial', 'paid', 'cancelled'],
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
          AIParameter(
            name: 'cashBoxId',
            description: 'tr_local_dd408f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 إحصائيات المشتريات
      // ============================================================
      AICapability(
        command: 'get_purchase_stats',
        description: 'tr_local_f197df'.tr(),
        descriptionEn:
            'Purchase statistics (total, paid, remaining, taxes) with currency support',
        category: 'purchase',
        adapter: 'PurchaseAdapter',
        method: 'getPurchaseStats',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['إحصائيات', 'مشتريات', 'تقرير', 'إجمالي', 'موردين'],
        examples: [
          'tr_local_83b2f8'.tr(),
          'tr_local_5f67ee'.tr(),
          'tr_local_4251f2'.tr(),
          'tr_local_dffd04'.tr(),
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
            name: 'cashBoxId',
            description: 'tr_local_dd408f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'supplier',
            description: 'tr_local_bbd4fe'.tr(),
            type: ParameterType.string,
            required: false,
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
        ],
      ),
    ];
  }
}
