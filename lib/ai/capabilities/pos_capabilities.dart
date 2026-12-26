// lib/ai/capabilities/pos_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات نقاط البيع (POS)
class PosCapabilities {
  /// الحصول على قائمة قدرات نقاط البيع
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 🔓 فتح جلسة POS
      // ============================================================
      AICapability(
        command: 'open_pos_session',
        description: 'tr_local_9adc73'.tr(),
        descriptionEn: 'Open a new POS session for a specific cashier',
        category: 'pos',
        adapter: 'PosAdapter',
        method: 'openSession',
        requiredParameterNames: [
          'companyId',
          'branchId',
          'warehouseId',
          'cashierId'
        ],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['POS', 'جلسة', 'كاشير', 'نقطة بيع', 'فتح'],
        examples: [
          'tr_local_15ab7d'.tr(),
          'tr_local_043e2b'.tr(),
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
            name: 'cashierId',
            description: 'tr_local_233450'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'openingBalance',
            description: 'tr_local_909318'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
          ),
          AIParameter(
            name: 'notes',
            description: '_pdf_dynamic_label_0344'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 🔒 إغلاق جلسة POS
      // ============================================================
      AICapability(
        command: 'close_pos_session',
        description: 'tr_local_cca26e'.tr(),
        descriptionEn: 'Close POS session with cash reconciliation',
        category: 'pos',
        adapter: 'PosAdapter',
        method: 'closeSession',
        requiredParameterNames: ['sessionId', 'userId', 'actualCash'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_bdc1e8'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['POS', 'جلسة', 'إغلاق', 'تسوية', 'نقطة بيع'],
        examples: [
          'tr_local_f46e55'.tr(),
          'tr_local_f98429'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'sessionId',
            description: 'tr_local_5061dd'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'userId',
            description: 'user_id'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'actualCash',
            description: 'tr_local_f33f6b'.tr(),
            type: ParameterType.number,
            required: true,
            example: '1500',
          ),
          AIParameter(
            name: 'notes',
            description: 'tr_local_86a10d'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 🛒 إنشاء معاملة POS
      // ============================================================
      AICapability(
        command: 'create_pos_transaction',
        description: 'tr_local_7f06fc'.tr(),
        descriptionEn:
            'Create a sales transaction in POS (fast alternative to invoices)',
        category: 'pos',
        adapter: 'PosAdapter',
        method: 'createTransaction',
        requiredParameterNames: [
          'sessionId',
          'companyId',
          'branchId',
          'warehouseId',
          'userId',
          'items'
        ],
        requiresApproval: false,
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['POS', 'بيع', 'معاملة', 'نقطة بيع', 'فاتورة'],
        examples: [
          'tr_local_7b9b0d'.tr(),
          'tr_local_fa41dc'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'sessionId',
            description: 'tr_local_1e6ecd'.tr(),
            type: ParameterType.string,
            required: true,
          ),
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
            description: 'user_id'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'items',
            description: 'tr_local_47cc65'.tr(),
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
                description: '_pdf_dynamic_label_0121'.tr(),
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
            name: 'paymentMethod',
            description: '_pdf_dynamic_label_0266'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['cash', 'card', 'transfer', 'wallet'],
            defaultValue: 'cash',
          ),
          AIParameter(
            name: 'discountPercent',
            description: 'discount_percent'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '0',
          ),
          AIParameter(
            name: 'customerId',
            description: 'tr_local_0751cb'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'customerName',
            description: 'tr_local_81d685'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_4be7b2'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            defaultValue: 'YER',
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // ↩️ إنشاء مرتجع POS
      // ============================================================
      AICapability(
        command: 'create_pos_return',
        description: 'tr_local_339059'.tr(),
        descriptionEn: 'Create a return in POS from a previous transaction',
        category: 'pos',
        adapter: 'PosAdapter',
        method: 'createReturn',
        requiredParameterNames: [
          'originalTransactionId',
          'sessionId',
          'companyId',
          'branchId',
          'warehouseId',
          'userId',
          'items'
        ],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_e44708'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['POS', 'مرتجع', 'إرجاع', 'نقطة بيع', 'استرجاع'],
        examples: [
          'tr_local_dae270'.tr(),
          'tr_local_499a20'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'originalTransactionId',
            description: 'tr_local_9f1daa'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'sessionId',
            description: 'tr_local_1e6ecd'.tr(),
            type: ParameterType.string,
            required: true,
          ),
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
            description: 'user_id'.tr(),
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
            example: 'damaged_product'.tr(),
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_9303a0'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            defaultValue: 'YER',
          ),
          AIParameter(
            name: 'periodId',
            description: 'tr_local_15578f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📊 إحصائيات الكاشير
      // ============================================================
      AICapability(
        command: 'get_cashier_stats',
        description:
            'tr_local_b0e0f7'.tr(),
        descriptionEn:
            'Cashier performance statistics in POS (sales, transactions, revenue)',
        category: 'pos',
        adapter: 'PosAdapter',
        method: 'getCashierStats',
        requiredParameterNames: ['companyId', 'cashierId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['كاشير', 'إحصائيات', 'POS', 'أداء', 'مبيعات'],
        examples: [
          'tr_local_710693'.tr(),
          'tr_local_59b9dc'.tr(),
          'tr_local_a4a18a'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'cashierId',
            description: 'tr_local_233450'.tr(),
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
        ],
      ),

      // ============================================================
      // 📋 جلب معاملات POS
      // ============================================================
      AICapability(
        command: 'get_pos_transactions',
        description: 'tr_local_ec7bf5'.tr(),
        descriptionEn: 'Get POS transactions list for a specific session',
        category: 'pos',
        adapter: 'PosAdapter',
        method: 'getTransactions',
        requiredParameterNames: ['sessionId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 250,
        keywords: ['POS', 'معاملات', 'جلسة', 'نقطة بيع', 'عرض'],
        examples: [
          'tr_local_27c13f'.tr(),
          'tr_local_e45b2d'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'sessionId',
            description: 'tr_local_5061dd'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_85313b'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '50',
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب جلسات POS
      // ============================================================
      AICapability(
        command: 'get_pos_sessions',
        description:
            'tr_local_ba0fd2'.tr(),
        descriptionEn:
            'Get POS sessions list with filtering by cashier and date',
        category: 'pos',
        adapter: 'PosAdapter',
        method: 'getSessions',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 250,
        keywords: ['POS', 'جلسات', 'نقطة بيع', 'عرض', 'قائمة'],
        examples: [
          'tr_local_efbb9a'.tr(),
          'tr_local_17d10c'.tr(),
          'tr_local_8fdae9'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'cashierId',
            description: 'tr_local_735101'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'status',
            description: 'tr_local_501304'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['open', 'closed', 'all'],
            defaultValue: 'all',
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
            name: 'limit',
            description: 'tr_local_85313b'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '20',
          ),
        ],
      ),
    ];
  }
}
