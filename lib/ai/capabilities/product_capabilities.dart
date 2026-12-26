// lib/ai/capabilities/product_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات المنتجات والمخزون
class ProductCapabilities {
  /// الحصول على قائمة قدرات المنتجات والمخزون
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 🔍 جلب المنتجات
      // ============================================================
      AICapability(
        command: 'get_products',
        description:
            'tr_local_05b5b7'.tr(),
        descriptionEn:
            'Get products list with search and filtering by category and stock',
        category: 'product',
        adapter: 'ProductAdapter',
        method: 'getProducts',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['منتجات', 'عرض', 'بحث', 'تصفية', 'مخزون', 'فئة'],
        examples: [
          'tr_local_0277f2'.tr(),
          'tr_local_6e276c'.tr(),
          'tr_local_2a6f7c'.tr(),
          'tr_local_3a5b3b'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'search',
            description: 'tr_local_158adb'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_faa23f'.tr(),
          ),
          AIParameter(
            name: 'category',
            description: 'tr_local_008c25'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_462f30'.tr(),
          ),
          AIParameter(
            name: 'lowStock',
            description: 'tr_local_881ba9'.tr(),
            type: ParameterType.boolean,
            required: false,
            defaultValue: false,
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_85313b'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '50',
            example: '20',
          ),
        ],
      ),

      // ============================================================
      // 🆕 إنشاء منتج جديد
      // ============================================================
      AICapability(
        command: 'create_product',
        description:
            'tr_local_05df7b'.tr(),
        descriptionEn: 'Create a new product with price and initial stock',
        category: 'product',
        adapter: 'ProductAdapter',
        method: 'createProduct',
        requiredParameterNames: ['companyId', 'name', 'salePrice'],
        requiresApproval: true,
        confirmationMessage: 'tr_local_9d412b'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['إنشاء', 'منتج', 'إضافة', 'سعر', 'مخزون'],
        examples: [
          'tr_local_f7c699'.tr(),
          'tr_local_971632'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'name',
            description: 'productName'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'tr_local_faa23f'.tr(),
          ),
          AIParameter(
            name: 'salePrice',
            description: '_pdf_dynamic_label_0244'.tr(),
            type: ParameterType.number,
            required: true,
            example: '20',
          ),
          AIParameter(
            name: 'purchasePrice',
            description: 'purchase_price'.tr(),
            type: ParameterType.number,
            required: false,
            example: '15',
          ),
          AIParameter(
            name: 'category',
            description: 'tr_local_bace77'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_462f30'.tr(),
          ),
          AIParameter(
            name: 'unit',
            description: 'unit'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['قطعة', 'كيس', 'كيلو', 'لتر', 'كرتونة', 'حبة', 'متر'],
            defaultValue: 'piece'.tr(),
            example: 'tr_local_78f859'.tr(),
          ),
          AIParameter(
            name: 'minStock',
            description: 'tr_local_ce058c'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
            example: '10',
          ),
          AIParameter(
            name: 'initialStock',
            description: 'tr_local_94c904'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
            example: '100',
          ),
          AIParameter(
            name: 'barcode',
            description: 'barcode'.tr(),
            type: ParameterType.string,
            required: false,
            example: '1234567890',
          ),
        ],
      ),

      // ============================================================
      // 🔄 تحديث مخزون المنتج
      // ============================================================
      AICapability(
        command: 'update_stock',
        description:
            'tr_local_9b6496'.tr(),
        descriptionEn:
            'Update product stock (increase or decrease) with stock movement recording',
        category: 'product',
        adapter: 'ProductAdapter',
        method: 'updateStock',
        requiredParameterNames: ['companyId', 'productId', 'quantity'],
        requiresApproval: true,
        confirmationMessage: 'tr_local_ea38d6'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['تحديث', 'مخزون', 'إضافة', 'نقصان', 'حركة'],
        examples: [
          'tr_local_5b4128'.tr(),
          'tr_local_c0fb0a'.tr(),
          'tr_local_edc5e9'.tr(),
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
            description: 'tr_local_ac2f13'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'tr_local_faa23f'.tr(),
          ),
          AIParameter(
            name: 'quantity',
            description: 'tr_local_5b58c8'.tr(),
            type: ParameterType.number,
            required: true,
            example: '50',
          ),
          AIParameter(
            name: 'reason',
            description: 'tr_local_9625a0'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['purchase', 'adjustment', 'return', 'damage', 'sales'],
            defaultValue: 'adjustment',
            example: 'purchase',
          ),
          AIParameter(
            name: 'warehouseId',
            description: 'tr_local_eed0dc'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'notes',
            description: 'tr_local_427c43'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_4da5db'.tr(),
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المخزون
      // ============================================================
      AICapability(
        command: 'get_stock_report',
        description: 'tr_local_2378c2'.tr(),
        descriptionEn:
            'Comprehensive report on current stock status with values and statistics',
        category: 'product',
        adapter: 'ProductAdapter',
        method: 'getStockReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['تقرير', 'مخزون', 'قيم', 'إحصائيات', 'حالة'],
        examples: [
          'tr_local_81c8b0'.tr(),
          'tr_local_1972bd'.tr(),
          'tr_local_d55b5d'.tr(),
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
            description: 'tr_local_1945ec'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_faa23f'.tr(),
          ),
          AIParameter(
            name: 'includeZero',
            description: 'tr_local_5ed78d'.tr(),
            type: ParameterType.boolean,
            required: false,
            defaultValue: false,
          ),
        ],
      ),

      // ============================================================
      // 🔍 البحث السريع عن منتج
      // ============================================================
      AICapability(
        command: 'quick_search_products',
        description: 'tr_local_3f29a6'.tr(),
        descriptionEn: 'Quick product search (for POS use)',
        category: 'product',
        adapter: 'ProductAdapter',
        method: 'quickSearch',
        requiredParameterNames: ['companyId', 'query'],
        isProductionReady: true,
        expectedExecutionTimeMs: 150,
        keywords: ['بحث', 'سريع', 'منتج', 'POS', 'باركود'],
        examples: [
          'tr_local_9237ba'.tr(),
          'tr_local_92c7aa'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'query',
            description: 'tr_local_158adb'.tr(),
            type: ParameterType.string,
            required: true,
            example: 'tr_local_faa23f'.tr(),
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_85313b'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '10',
          ),
        ],
      ),

      // ============================================================
      // 📊 المنتجات منخفضة المخزون
      // ============================================================
      AICapability(
        command: 'get_low_stock_products',
        description: 'tr_local_879cdd'.tr(),
        descriptionEn:
            'Get list of products that have reached minimum stock level',
        category: 'product',
        adapter: 'ProductAdapter',
        method: 'getLowStockProducts',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 250,
        keywords: ['منخفض', 'مخزون', 'تنبيه', 'حد أدنى', 'نفاذ'],
        examples: [
          'tr_local_2a6f7c'.tr(),
          'tr_local_54962c'.tr(),
          'tr_local_d3efa1'.tr(),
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
    ];
  }
}
