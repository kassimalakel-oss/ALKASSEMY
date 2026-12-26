// lib/ai/capabilities/inventory_report_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات تقارير المخزون
class InventoryReportCapabilities {
  /// الحصول على قائمة قدرات تقارير المخزون
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📊 تقرير المخزون العام
      // ============================================================
      AICapability(
        command: 'get_inventory_report',
        description:
            'tr_local_221c43'.tr(),
        descriptionEn:
            'Comprehensive inventory report across all warehouses with values and statistics',
        category: 'inventory_report',
        adapter: 'InventoryReportAdapter',
        method: 'getInventoryReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['تقرير', 'مخزون', 'جرد', 'قيمة', 'إحصائيات'],
        examples: [
          'tr_local_bd37c5'.tr(),
          'tr_local_d2fd8b'.tr(),
          'tr_local_5855d1'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'warehouseId',
            description: 'tr_local_7f554a'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'category',
            description: 'tr_local_6f87dc'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_462f30'.tr(),
          ),
          AIParameter(
            name: 'includeZeroStock',
            description: 'tr_local_5ed78d'.tr(),
            type: ParameterType.boolean,
            required: false,
            defaultValue: false,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_d5ce07'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المخزون حسب الفئة
      // ============================================================
      AICapability(
        command: 'get_inventory_by_category',
        description: 'tr_local_709a32'.tr(),
        descriptionEn:
            'Inventory report grouped by categories with statistics for each category',
        category: 'inventory_report',
        adapter: 'InventoryReportAdapter',
        method: 'getInventoryByCategory',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['تقرير', 'مخزون', 'فئة', 'تصنيف', 'إحصائيات'],
        examples: [
          'tr_local_e86bf4'.tr(),
          'tr_local_6e87d8'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'warehouseId',
            description: 'tr_local_ee371c'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_d5ce07'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير حركات المخزون
      // ============================================================
      AICapability(
        command: 'get_inventory_movements',
        description: 'tr_local_33828c'.tr(),
        descriptionEn:
            'Inventory movements report (in/out) with filtering options',
        category: 'inventory_report',
        adapter: 'InventoryReportAdapter',
        method: 'getInventoryMovements',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['حركات', 'مخزون', 'دخول', 'خروج', 'تقرير'],
        examples: [
          'tr_local_b9e4c5'.tr(),
          'tr_local_fa2c9b'.tr(),
          'tr_local_89de34'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'productId',
            description: 'tr_local_f0da43'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'warehouseId',
            description: 'tr_local_aedf13'.tr(),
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
            name: 'limit',
            description: 'tr_local_85313b'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: 100,
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المنتجات منخفضة المخزون
      // ============================================================
      AICapability(
        command: 'get_low_stock_report',
        description: 'tr_local_b8bccb'.tr(),
        descriptionEn:
            'Report of products that have reached minimum stock level',
        category: 'inventory_report',
        adapter: 'InventoryReportAdapter',
        method: 'getLowStockReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['منخفض', 'مخزون', 'تنبيه', 'حد أدنى', 'تقرير'],
        examples: [
          'tr_local_2a6f7c'.tr(),
          'tr_local_54962c'.tr(),
          'tr_local_0e9e67'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'warehouseId',
            description: 'tr_local_ee371c'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_d5ce07'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 تقييم المخزون
      // ============================================================
      AICapability(
        command: 'get_inventory_valuation',
        description:
            'tr_local_e088a4'.tr(),
        descriptionEn:
            'Inventory valuation (total value, expected profit, distribution by category)',
        category: 'inventory_report',
        adapter: 'InventoryReportAdapter',
        method: 'getInventoryValuation',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['تقييم', 'مخزون', 'قيمة', 'ربح', 'توزيع'],
        examples: [
          'tr_local_b9d59e'.tr(),
          'tr_local_365071'.tr(),
          'tr_local_756201'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'warehouseId',
            description: 'tr_local_ee371c'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'category',
            description: 'tr_local_197e07'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_d5ce07'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
          ),
        ],
      ),

      // ============================================================
      // 📊 ملخص المخزون السريع
      // ============================================================
      AICapability(
        command: 'get_inventory_quick_summary',
        description:
            'tr_local_2b530c'.tr(),
        descriptionEn:
            'Quick inventory summary (product count, low stock, out of stock, value, today movements)',
        category: 'inventory_report',
        adapter: 'InventoryReportAdapter',
        method: 'getInventoryQuickSummary',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['ملخص', 'مخزون', 'سريع', 'حالة', 'تقرير'],
        examples: [
          'tr_local_a8abfb'.tr(),
          'tr_local_8c2839'.tr(),
          'tr_local_65a202'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'warehouseId',
            description: 'tr_local_ee371c'.tr(),
            type: ParameterType.string,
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
    ];
  }
}
