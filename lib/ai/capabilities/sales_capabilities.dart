// lib/ai/capabilities/sales_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات المبيعات
class SalesCapabilities {
  /// الحصول على قائمة قدرات المبيعات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📄 إنشاء فاتورة مبيعات
      // ============================================================
      AICapability(
        command: 'create_sales_invoice',
        description:
            'tr_local_5dff83'.tr(),
        descriptionEn:
            'Create a new sales invoice for customer with automatic stock update and accounting posting',
        category: 'sales',
        adapter: 'SalesAdapter',
        method: 'createInvoice',
        requiredParameterNames: [
          'companyId',
          'branchId',
          'userId',
          'customer',
          'items'
        ],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['بيع', 'فاتورة', 'عميل', 'مبيعات', 'إنشاء'],
        examples: [
          'tr_local_e46ec5'.tr(),
          'tr_local_172b77'.tr(),
          'tr_local_45939c'.tr(),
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
          AIParameter(
            name: 'warehouseId',
            description: 'معرّف المخزن عند توفره؛ لا تخمّنه',
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'warehouseName',
            description: 'اسم المخزن كما يظهر في النظام؛ عند وجود مخزن واحد في الفرع سيختاره النظام تلقائياً',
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
            name: 'customer',
            description: 'tr_local_69513a'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'tr_local_dd0875'.tr(),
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
                example: '20',
              ),
              AIParameter(
                name: 'unitPrice',
                description: 'tr_local_149042'.tr(),
                type: ParameterType.number,
                required: false,
                example: '20',
              ),
              AIParameter(
                name: 'discountPercent',
                description: 'tr_local_9799f8'.tr(),
                type: ParameterType.number,
                required: false,
                defaultValue: '0',
                example: '5',
              ),
            ],
          ),
          AIParameter(
            name: 'discountPercent',
            description: 'tr_local_ec34a6'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
            example: '10',
          ),
          AIParameter(
            name: 'paymentMethod',
            description: '_pdf_dynamic_label_0266'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['cash', 'credit', 'bank_transfer', 'check'],
            defaultValue: 'credit',
            example: 'cash',
          ),
          AIParameter(
            name: 'paidAmount',
            description: 'tr_local_6ba046'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
            example: '1000',
          ),
          AIParameter(
            name: 'currency',
            description: 'عملة الفاتورة؛ اتركها فارغة لاستخدام العملة الأساسية للشركة',
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'invoiceDate',
            description: 'تاريخ إصدار فاتورة المبيعات؛ الافتراضي اليوم',
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'dueDate',
            description: 'tr_local_e4dc0c'.tr(),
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
            example: 'tr_local_f68f78'.tr(),
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب فواتير المبيعات
      // ============================================================
      AICapability(
        command: 'get_sales_invoices',
        description:
            'tr_local_0aa950'.tr(),
        descriptionEn:
            'Get sales invoices list with filtering by customer, date and status',
        category: 'sales',
        adapter: 'SalesAdapter',
        method: 'getInvoices',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['فواتير', 'مبيعات', 'عرض', 'قائمة', 'تصفية'],
        examples: [
          'tr_local_8eef20'.tr(),
          'tr_local_b9317a'.tr(),
          'tr_local_4a60d2'.tr(),
          'tr_local_b433e6'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'customer',
            description: 'tr_local_2f6100'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_6b58cc'.tr(),
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_53183d'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '20',
            example: '10',
          ),
          AIParameter(
            name: 'status',
            description: 'tr_local_cc29be'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['unpaid', 'partial', 'paid', 'cancelled'],
            example: 'unpaid',
          ),
          AIParameter(
            name: 'fromDate',
            description: 'tr_local_be26f9'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'toDate',
            description: 'tr_local_43829d'.tr(),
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
      // 📄 جلب فاتورة محددة
      // ============================================================
      AICapability(
        command: 'get_sales_invoice',
        description:
            'tr_local_93ac64'.tr(),
        descriptionEn:
            'Get detailed sales invoice with all items and information',
        category: 'sales',
        adapter: 'SalesAdapter',
        method: 'getInvoice',
        requiredParameterNames: ['companyId', 'invoiceNumber'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['فاتورة', 'تفاصيل', 'عرض', 'مبيعات'],
        examples: [
          'tr_local_4932cd'.tr(),
          'tr_local_568971'.tr(),
          'tr_local_6f3c57'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'invoiceNumber',
            description: '_pdf_dynamic_label_0239'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'INV-2026-001',
          ),
          AIParameter(
            name: 'invoiceId',
            description: 'tr_local_7f44fd'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // ❌ إلغاء فاتورة
      // ============================================================
      AICapability(
        command: 'cancel_sales_invoice',
        description:
            'tr_local_e8f952'.tr(),
        descriptionEn:
            'Cancel an existing sales invoice and reverse its effect on stock and accounting',
        category: 'sales',
        adapter: 'SalesAdapter',
        method: 'cancelInvoice',
        requiredParameterNames: ['companyId', 'invoiceNumber'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_a88ef9'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['إلغاء', 'فاتورة', 'حذف', 'مبيعات'],
        examples: [
          'tr_local_095841'.tr(),
          'tr_local_62478f'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'invoiceNumber',
            description: '_pdf_dynamic_label_0239'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'INV-2026-001',
          ),
          AIParameter(
            name: 'reason',
            description: 'tr_local_1f6019'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_79f1d5'.tr(),
          ),
        ],
      ),

      // ============================================================
      // 📊 إحصائيات المبيعات
      // ============================================================
      AICapability(
        command: 'get_sales_stats',
        description:
            'tr_local_603eff'.tr(),
        descriptionEn:
            'Sales statistics (total, paid, remaining, taxes) with currency support',
        category: 'sales',
        adapter: 'SalesAdapter',
        method: 'getSalesStats',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['إحصائيات', 'مبيعات', 'تقرير', 'إجمالي', 'عملات'],
        examples: [
          'tr_local_0c49ca'.tr(),
          'tr_local_b7b53a'.tr(),
          'tr_local_221917'.tr(),
          'tr_local_c15c07'.tr(),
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
            name: 'customer',
            description: 'tr_local_f15fbe'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_6b58cc'.tr(),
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
