// lib/ai/capabilities/sales_return_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات مرتجعات المبيعات
class SalesReturnCapabilities {
  /// الحصول على قائمة قدرات مرتجعات المبيعات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // ↩️ إنشاء مرتجع مبيعات
      // ============================================================
      AICapability(
        command: 'create_sales_return',
        description:
            'tr_local_add8d1'.tr(),
        descriptionEn:
            'Create a sales return from customer with automatic stock update and accounting posting',
        category: 'sales_return',
        adapter: 'SalesReturnAdapter',
        method: 'createReturn',
        requiredParameterNames: [
          'companyId',
          'branchId',
          'warehouseId',
          'userId',
          'originalInvoiceId',
          'items'
        ],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_6aa475'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['مرتجع', 'إرجاع', 'مبيعات', 'عميل', 'استرجاع'],
        examples: [
          'tr_local_5945d1'.tr(),
          'tr_local_fc1dff'.tr(),
          'tr_local_038883'.tr(),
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
            description: 'tr_local_eed0dc'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'userId',
            description: 'tr_local_e6a373'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'originalInvoiceId',
            description: 'tr_local_f1bc30'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'items',
            description: 'tr_local_c42ea3'.tr(),
            type: ParameterType.array,
            required: true,
            subParameters: [
              AIParameter(
                name: 'productId',
                description: 'tr_local_2af68f'.tr(),
                type: ParameterType.string,
                required: true,
              ),
              AIParameter(
                name: 'quantity',
                description: 'return_quantity'.tr(),
                type: ParameterType.number,
                required: true,
              ),
              AIParameter(
                name: 'unitPrice',
                description: '_pdf_dynamic_label_0247'.tr(),
                type: ParameterType.number,
                required: true,
              ),
              AIParameter(
                name: 'reason',
                description: 'return_reason'.tr(),
                type: ParameterType.string,
                required: false,
              ),
            ],
          ),
          AIParameter(
            name: 'reason',
            description: 'tr_local_227119'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'damaged_product'.tr(),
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
      // 📋 جلب مرتجعات المبيعات
      // ============================================================
      AICapability(
        command: 'get_sales_returns',
        description: 'tr_local_dc70bf'.tr(),
        descriptionEn: 'Get sales returns list with filtering options',
        category: 'sales_return',
        adapter: 'SalesReturnAdapter',
        method: 'getReturns',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['مرتجعات', 'مبيعات', 'عرض', 'قائمة', 'تصفية'],
        examples: [
          'tr_local_c6cd42'.tr(),
          'tr_local_ff8dcc'.tr(),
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
            name: 'customer',
            description: 'tr_local_f79c65'.tr(),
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
      // 📊 إحصائيات مرتجعات المبيعات
      // ============================================================
      AICapability(
        command: 'get_sales_return_stats',
        description: 'tr_local_d800a6'.tr(),
        descriptionEn: 'Sales returns statistics (total, count, by period)',
        category: 'sales_return',
        adapter: 'SalesReturnAdapter',
        method: 'getReturnStats',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 250,
        keywords: ['إحصائيات', 'مرتجعات', 'مبيعات', 'تقرير'],
        examples: [
          'tr_local_d8d456'.tr(),
          'tr_local_b69a7a'.tr(),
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
        ],
      ),

      // ============================================================
      // 📋 جلب مرتجع مبيعات محدد
      // ============================================================
      AICapability(
        command: 'get_sales_return_by_id',
        description: 'tr_local_8dd4fe'.tr(),
        descriptionEn: 'Get specific sales return details with all items',
        category: 'sales_return',
        adapter: 'SalesReturnAdapter',
        method: 'getReturnById',
        requiredParameterNames: ['companyId', 'returnId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['مرتجع', 'تفاصيل', 'عرض', 'مبيعات'],
        examples: [
          'tr_local_abeee4'.tr(),
          'tr_local_5f830e'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'returnId',
            description: 'tr_local_daeb4d'.tr(),
            type: ParameterType.string,
            required: true,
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
      // 🗑️ حذف مرتجع مبيعات
      // ============================================================
      AICapability(
        command: 'delete_sales_return',
        description: 'tr_local_ce88e6'.tr(),
        descriptionEn:
            'Delete an existing sales return and reverse its effects',
        category: 'sales_return',
        adapter: 'SalesReturnAdapter',
        method: 'deleteReturn',
        requiredParameterNames: ['companyId', 'returnId'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_7628cd'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['حذف', 'مرتجع', 'إلغاء', 'مبيعات'],
        examples: [
          'tr_local_21be51'.tr(),
          'tr_local_6452f1'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'returnId',
            description: 'tr_local_daeb4d'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),
    ];
  }
}
