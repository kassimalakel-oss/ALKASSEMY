// lib/ai/capabilities/purchase_return_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات مرتجعات المشتريات
class PurchaseReturnCapabilities {
  /// الحصول على قائمة قدرات مرتجعات المشتريات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // ↩️ إنشاء مرتجع مشتريات
      // ============================================================
      AICapability(
        command: 'create_purchase_return',
        description:
            'tr_local_0b7fc3'.tr(),
        descriptionEn:
            'Create a purchase return for supplier with automatic stock update and accounting posting',
        category: 'purchase_return',
        adapter: 'PurchaseReturnAdapter',
        method: 'createReturn',
        requiredParameterNames: [
          'companyId',
          'branchId',
          'warehouseId',
          'userId',
          'originalPurchaseId',
          'items'
        ],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_2d0271'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['مرتجع', 'إرجاع', 'مشتريات', 'مورد', 'استرجاع'],
        examples: [
          'tr_local_d19d84'.tr(),
          'tr_local_88b24c'.tr(),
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
            name: 'originalPurchaseId',
            description: 'tr_local_a812fc'.tr(),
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
            ],
          ),
          AIParameter(
            name: 'reason',
            description: 'returnReason'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_c1b331'.tr(),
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
      // 📋 جلب مرتجعات المشتريات
      // ============================================================
      AICapability(
        command: 'get_purchase_returns',
        description: 'tr_local_0b0585'.tr(),
        descriptionEn: 'Get purchase returns list with filtering options',
        category: 'purchase_return',
        adapter: 'PurchaseReturnAdapter',
        method: 'getReturns',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['مرتجعات', 'مشتريات', 'عرض', 'قائمة', 'تصفية'],
        examples: [
          'tr_local_8797a8'.tr(),
          'tr_local_6c97bb'.tr(),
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
            description: 'tr_local_8a28fc'.tr(),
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
      // 📋 جلب مرتجع مشتريات محدد
      // ============================================================
      AICapability(
        command: 'get_purchase_return_by_id',
        description: 'tr_local_121f0a'.tr(),
        descriptionEn: 'Get specific purchase return details with all items',
        category: 'purchase_return',
        adapter: 'PurchaseReturnAdapter',
        method: 'getReturnById',
        requiredParameterNames: ['companyId', 'returnId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['مرتجع', 'تفاصيل', 'عرض', 'مشتريات'],
        examples: [
          'tr_local_16f513'.tr(),
          'tr_local_f16e58'.tr(),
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
      // 🗑️ حذف مرتجع مشتريات
      // ============================================================
      AICapability(
        command: 'delete_purchase_return',
        description: 'tr_local_3e4e3b'.tr(),
        descriptionEn:
            'Delete an existing purchase return and reverse its effects',
        category: 'purchase_return',
        adapter: 'PurchaseReturnAdapter',
        method: 'deleteReturn',
        requiredParameterNames: ['companyId', 'returnId'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_101354'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['حذف', 'مرتجع', 'إلغاء', 'مشتريات'],
        examples: [
          'tr_local_e9bc2e'.tr(),
          'tr_local_4edadf'.tr(),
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
