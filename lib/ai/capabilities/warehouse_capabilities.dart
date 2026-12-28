// lib/ai/capabilities/warehouse_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات إدارة المخازن
class WarehouseCapabilities {
  /// الحصول على قائمة قدرات المخازن
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📋 جلب المخازن
      // ============================================================
      AICapability(
        command: 'get_warehouses',
        description:
            'tr_local_839cdf'.tr(),
        descriptionEn: 'Get warehouses list with filtering by branch',
        category: 'warehouse',
        adapter: 'WarehouseAdapter',
        method: 'getWarehouses',
        requiredParameterNames: ['companyId'],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['مخازن', 'عرض', 'قائمة', 'فروع', 'مستودعات'],
        examples: [
          'tr_local_899be0'.tr(),
          'tr_local_2b04de'.tr(),
          'tr_local_aa88a7'.tr(),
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
            description: 'tr_local_dd2ff4'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'onlyActive',
            description: 'tr_local_92381f'.tr(),
            type: ParameterType.boolean,
            required: false,
            defaultValue: true,
          ),
        ],
      ),

      // ============================================================
      // 🆕 إنشاء مخزن جديد
      // ============================================================
      AICapability(
        command: 'create_warehouse',
        description: 'tr_local_e1d93d'.tr(),
        descriptionEn: 'Create a new warehouse in the company or branch',
        category: 'warehouse',
        adapter: 'WarehouseAdapter',
        method: 'createWarehouse',
        requiredParameterNames: ['companyId', 'branchId', 'name'],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['إنشاء', 'مخزن', 'إضافة', 'مستودع', 'جديد'],
        examples: [
          'tr_local_c0ee22'.tr(),
          'tr_local_5fec6b'.tr(),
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
            description: 'tr_local_b44616'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'name',
            description: 'warehouse_name'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'tr_local_7b6967'.tr(),
          ),
          AIParameter(
            name: 'code',
            description: 'tr_local_82297c'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'address',
            description: 'tr_local_c46f6c'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'managerName',
            description: 'tr_local_29ac4f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'phone',
            description: 'tr_local_9ee0ee'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'isDefault',
            description: 'tr_local_3c95c8'.tr(),
            type: ParameterType.boolean,
            required: false,
            defaultValue: false,
          ),
        ],
      ),

      // ============================================================
      // 🔄 تحديث مخزن
      // ============================================================
      AICapability(
        command: 'update_warehouse',
        description: 'tr_local_cfd057'.tr(),
        descriptionEn: 'Update existing warehouse information',
        category: 'warehouse',
        adapter: 'WarehouseAdapter',
        method: 'updateWarehouse',
        requiredParameterNames: ['companyId', 'warehouseId'],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['تحديث', 'مخزن', 'تعديل', 'مستودع'],
        examples: [
          'tr_local_119d1b'.tr(),
          'tr_local_411961'.tr(),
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
            description: 'tr_local_eed0dc'.tr(),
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
            name: 'address',
            description: 'tr_local_9ded01'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'managerName',
            description: 'tr_local_c29dfc'.tr(),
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
            name: 'isDefault',
            description: 'tr_local_e42f85'.tr(),
            type: ParameterType.boolean,
            required: false,
          ),
          AIParameter(
            name: 'isActive',
            description: 'tr_local_49f880'.tr(),
            type: ParameterType.boolean,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 🗑️ حذف مخزن
      // ============================================================
      AICapability(
        command: 'delete_warehouse',
        description: 'tr_local_e372d4'.tr(),
        descriptionEn: 'Delete (disable) an existing warehouse',
        category: 'warehouse',
        adapter: 'WarehouseAdapter',
        method: 'deleteWarehouse',
        requiredParameterNames: ['companyId', 'warehouseId'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_7b3a7b'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['حذف', 'مخزن', 'تعطيل', 'مستودع', 'إلغاء'],
        examples: [
          'tr_local_dc4b2a'.tr(),
          'tr_local_a51604'.tr(),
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
            description: 'tr_local_eed0dc'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),

      // ============================================================
      // 📊 إحصائيات المخازن
      // ============================================================
      AICapability(
        command: 'get_warehouse_stats',
        description: 'tr_local_4c0d57'.tr(),
        descriptionEn: 'Warehouse statistics (count, active, default)',
        category: 'warehouse',
        adapter: 'WarehouseAdapter',
        method: 'getWarehouseStatsWithParams',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['إحصائيات', 'مخازن', 'عدد', 'نشط', 'افتراضي'],
        examples: [
          'tr_local_d677d5'.tr(),
          'tr_local_7190c0'.tr(),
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
            description: 'tr_local_e94a90'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب مخزن محدد
      // ============================================================
      AICapability(
        command: 'get_warehouse_by_id',
        description: 'tr_local_ab2d40'.tr(),
        descriptionEn: 'Get specific warehouse details',
        category: 'warehouse',
        adapter: 'WarehouseAdapter',
        method: 'getWarehouseById',
        requiredParameterNames: ['companyId', 'warehouseId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['مخزن', 'تفاصيل', 'عرض', 'مستودع'],
        examples: [
          'tr_local_ca88e4'.tr(),
          'tr_local_2dd470'.tr(),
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
            description: 'tr_local_eed0dc'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),
    ];
  }
}
