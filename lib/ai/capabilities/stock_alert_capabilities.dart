// lib/ai/capabilities/stock_alert_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات تنبيهات المخزون
class StockAlertCapabilities {
  /// الحصول على قائمة قدرات تنبيهات المخزون
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📋 جلب تنبيهات المخزون
      // ============================================================
      AICapability(
        command: 'get_stock_alerts',
        description: 'tr_local_ef8da8'.tr(),
        descriptionEn: 'Get list of unresolved stock alerts',
        category: 'stock_alert',
        adapter: 'StockAlertAdapter',
        method: 'getStockAlerts',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['تنبيهات', 'مخزون', 'غير محلول', 'عرض', 'قائمة'],
        examples: [
          'tr_local_407a27'.tr(),
          'tr_local_a0bfed'.tr(),
          'tr_local_f97d89'.tr(),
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
            description: 'tr_local_2308be'.tr(),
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
            name: 'onlyUnresolved',
            description: 'tr_local_9967ee'.tr(),
            type: ParameterType.boolean,
            required: false,
            defaultValue: true,
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب تنبيهات منتج معين
      // ============================================================
      AICapability(
        command: 'get_product_alerts',
        description: 'tr_local_310562'.tr(),
        descriptionEn: 'Get alerts for a specific product',
        category: 'stock_alert',
        adapter: 'StockAlertAdapter',
        method: 'getProductAlerts',
        requiredParameterNames: ['companyId', 'productId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['تنبيهات', 'منتج', 'مخزون', 'عرض'],
        examples: [
          'tr_local_39aef0'.tr(),
          'tr_local_1d0b8f'.tr(),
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
            description: 'tr_local_2af68f'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),

      // ============================================================
      // ✅ حل تنبيه
      // ============================================================
      AICapability(
        command: 'resolve_stock_alert',
        description: 'tr_local_c3d33f'.tr(),
        descriptionEn:
            'Resolve a specific stock alert after handling the issue',
        category: 'stock_alert',
        adapter: 'StockAlertAdapter',
        method: 'resolveStockAlert',
        requiredParameterNames: ['companyId', 'alertId', 'resolvedBy'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_c0fb70'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['حل', 'تنبيه', 'مخزون', 'تأكيد'],
        examples: [
          'tr_local_a8dd6a'.tr(),
          'tr_local_d9a3c0'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'alertId',
            description: 'tr_local_322bd6'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'resolvedBy',
            description: 'tr_local_7db179'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'resolutionNotes',
            description: 'tr_local_ae5066'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // ✅ حل جميع تنبيهات منتج
      // ============================================================
      AICapability(
        command: 'resolve_product_alerts',
        description: 'tr_local_3c9226'.tr(),
        descriptionEn: 'Resolve all alerts for a specific product',
        category: 'stock_alert',
        adapter: 'StockAlertAdapter',
        method: 'resolveProductAlerts',
        requiredParameterNames: ['companyId', 'productId', 'resolvedBy'],
        requiresApproval: true,
        confirmationMessage: 'tr_local_62dc13'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['حل', 'تنبيهات', 'منتج', 'مخزون', 'جميع'],
        examples: [
          'tr_local_c531c9'.tr(),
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
            description: 'tr_local_2af68f'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'resolvedBy',
            description: 'tr_local_7db179'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),

      // ============================================================
      // 🔍 فحص وإنشاء تنبيهات تلقائية
      // ============================================================
      AICapability(
        command: 'check_and_create_alerts',
        description:
            'tr_local_16a174'.tr(),
        descriptionEn:
            'Check inventory and automatically create alerts for low stock products',
        category: 'stock_alert',
        adapter: 'StockAlertAdapter',
        method: 'checkAndCreateAlerts',
        requiredParameterNames: ['companyId'],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['فحص', 'إنشاء', 'تنبيهات', 'مخزون', 'تلقائي'],
        examples: [
          'tr_local_8e5314'.tr(),
          'tr_local_653b5c'.tr(),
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
            name: 'createdBy',
            description: 'tr_local_e6a373'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 إحصائيات التنبيهات
      // ============================================================
      AICapability(
        command: 'get_alert_stats',
        description:
            'tr_local_ab9733'.tr(),
        descriptionEn:
            'Stock alerts statistics (count, resolved, unresolved, by level)',
        category: 'stock_alert',
        adapter: 'StockAlertAdapter',
        method: 'getAlertStats',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 250,
        keywords: ['إحصائيات', 'تنبيهات', 'مخزون', 'تقرير'],
        examples: [
          'tr_local_26f869'.tr(),
          'tr_local_f65744'.tr(),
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
        ],
      ),

      // ============================================================
      // 🧹 تنظيف التنبيهات القديمة
      // ============================================================
      AICapability(
        command: 'clean_old_alerts',
        description:
            'tr_local_c6ac43'.tr(),
        descriptionEn:
            'Clean old and resolved alerts older than specified days',
        category: 'stock_alert',
        adapter: 'StockAlertAdapter',
        method: 'cleanOldAlerts',
        requiredParameterNames: ['companyId'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_fc8414'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['تنظيف', 'تنبيهات', 'قديمة', 'مخزون', 'حذف'],
        examples: [
          'tr_local_55a7a1'.tr(),
          'tr_local_d7dd61'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'daysOld',
            description: 'tr_local_06987a'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: 90,
          ),
        ],
      ),
    ];
  }
}
