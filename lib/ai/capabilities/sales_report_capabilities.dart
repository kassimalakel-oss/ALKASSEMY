// lib/ai/capabilities/sales_report_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات تقارير المبيعات
class SalesReportCapabilities {
  /// الحصول على قائمة قدرات تقارير المبيعات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📊 تقرير المبيعات العام
      // ============================================================
      AICapability(
        command: 'get_sales_report',
        description:
            'tr_local_1950aa'.tr(),
        descriptionEn:
            'Comprehensive sales report (invoices and POS) with currency support and filtering by date, customer and status',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getSalesReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['تقرير', 'مبيعات', 'فواتير', 'نقاط بيع', 'عملات', 'تصفية'],
        examples: [
          'tr_local_8d8849'.tr(),
          'tr_local_4c2ae5'.tr(),
          'tr_local_346f2e'.tr(),
          'tr_local_63215b'.tr(),
          'tr_local_1a047b'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_be26f9'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-01',
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_43829d'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-31',
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_c5492a'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'customerName',
            description: 'tr_local_e89c51'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_dd0875'.tr(),
          ),
          AIParameter(
            name: 'status',
            description: 'tr_local_cc29be'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['draft', 'confirmed', 'completed', 'cancelled'],
            example: 'confirmed',
          ),
          AIParameter(
            name: 'paymentStatus',
            description: '_pdf_dynamic_label_0208'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['unpaid', 'partial', 'paid'],
            example: 'paid',
          ),
          AIParameter(
            name: 'transactionType',
            description: 'tr_local_4bb624'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['invoices', 'pos', 'all'],
            defaultValue: 'all',
            example: 'invoices',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المبيعات حسب الجهة (العملاء)
      // ============================================================
      AICapability(
        command: 'get_sales_by_party',
        description:
            'tr_local_e67b66'.tr(),
        descriptionEn:
            'Sales report grouped by parties (customers) with total sales and balances with currency support',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getSalesByParty',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['مبيعات', 'جهات', 'عملاء', 'أرصدة', 'إجمالي'],
        examples: [
          'tr_local_a8e98b'.tr(),
          'tr_local_678948'.tr(),
          'tr_local_19669e'.tr(),
          'tr_local_396f73'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_be26f9'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-01',
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_43829d'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-31',
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_a86f45'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '20',
            example: '10',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),

      // ============================================================
      // 📊 كشف حساب جهة (عميل)
      // ============================================================
      AICapability(
        command: 'get_party_statement',
        description:
            'tr_local_d5855f'.tr(),
        descriptionEn:
            'Party statement (customer) with all transactions (invoices and payments) and balances with currency support',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getPartyStatement',
        requiredParameterNames: ['companyId', 'partyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['كشف', 'حساب', 'جهة', 'عميل', 'معاملات', 'أرصدة'],
        examples: [
          'tr_local_f4781f'.tr(),
          'tr_local_d86d78'.tr(),
          'tr_local_80e3a8'.tr(),
          'tr_local_a5c288'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_673f17'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'partyName',
            description: 'tr_local_f51ddc'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_dd0875'.tr(),
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_be26f9'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-01',
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_43829d'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-31',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير مرتجعات المبيعات
      // ============================================================
      AICapability(
        command: 'get_sales_returns_report',
        description:
            'tr_local_b842f8'.tr(),
        descriptionEn:
            'Sales returns report with details, reasons and total amounts with currency support',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getSalesReturnsReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['مرتجعات', 'مبيعات', 'أسباب', 'إجمالي', 'تقرير'],
        examples: [
          'tr_local_c6f642'.tr(),
          'tr_local_ff8dcc'.tr(),
          'tr_local_5c530e'.tr(),
          'tr_local_609d83'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_be26f9'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-01',
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_43829d'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-31',
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_c5492a'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'customerName',
            description: 'tr_local_e89c51'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_dd0875'.tr(),
          ),
          AIParameter(
            name: 'status',
            description: 'return_status'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['pending', 'approved', 'rejected', 'completed'],
            example: 'completed',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المبيعات اليومية
      // ============================================================
      AICapability(
        command: 'get_daily_sales_report',
        description:
            'tr_local_db5880'.tr(),
        descriptionEn:
            'Daily sales report with details by payment method and time period',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getDailySalesReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['يومية', 'مبيعات', 'تقرير', 'طريقة دفع'],
        examples: [
          'tr_local_63215b'.tr(),
          'tr_local_b7b53a'.tr(),
          'tr_local_35bc3e'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'date',
            description: 'tr_local_1a00ba'.tr(),
            type: ParameterType.date,
            required: false,
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المبيعات الشهرية
      // ============================================================
      AICapability(
        command: 'get_monthly_sales_report',
        description:
            'tr_local_7a5d1e'.tr(),
        descriptionEn:
            'Monthly sales report with month comparison and trend analysis',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getMonthlySalesReport',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 500,
        keywords: ['شهرية', 'مبيعات', 'مقارنة', 'اتجاهات', 'تحليل'],
        examples: [
          'tr_local_221917'.tr(),
          'tr_local_70cb5c'.tr(),
          'tr_local_1e12d4'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'year',
            description: 'tr_local_a25736'.tr(),
            type: ParameterType.number,
            required: false,
            example: '2026',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المبيعات حسب المنتج
      // ============================================================
      AICapability(
        command: 'get_sales_by_product',
        description:
            'tr_local_8f7b30'.tr(),
        descriptionEn:
            'Sales report grouped by products with quantities sold and revenues',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getSalesByProduct',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['مبيعات', 'منتجات', 'كميات', 'إيرادات', 'تقرير'],
        examples: [
          'tr_local_675d15'.tr(),
          'tr_local_e73a11'.tr(),
          'tr_local_58042f'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_be26f9'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-01',
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_43829d'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-31',
          ),
          AIParameter(
            name: 'productId',
            description: 'tr_local_bbd68d'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'productName',
            description: 'tr_local_fd304e'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_faa23f'.tr(),
          ),
          AIParameter(
            name: 'limit',
            description: 'tr_local_94d43a'.tr(),
            type: ParameterType.number,
            required: false,
            defaultValue: '20',
            example: '10',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),

      // ============================================================
      // 📊 تقرير المبيعات حسب طريقة الدفع
      // ============================================================
      AICapability(
        command: 'get_sales_by_payment_method',
        description:
            'tr_local_b36f47'.tr(),
        descriptionEn:
            'Sales report grouped by payment methods (cash, credit, bank transfer, check)',
        category: 'sales_report',
        adapter: 'SalesReportAdapter',
        method: 'getSalesByPaymentMethod',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['مبيعات', 'طرق دفع', 'نقداً', 'آجل', 'تحويل', 'شيك'],
        examples: [
          'tr_local_619631'.tr(),
          'tr_local_a5aff9'.tr(),
          'tr_local_5872d0'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'startDate',
            description: 'tr_local_be26f9'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-01',
          ),
          AIParameter(
            name: 'endDate',
            description: 'tr_local_43829d'.tr(),
            type: ParameterType.date,
            required: false,
            example: '2026-01-31',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_b47ec1'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            example: 'SAR',
          ),
        ],
      ),
    ];
  }
}
