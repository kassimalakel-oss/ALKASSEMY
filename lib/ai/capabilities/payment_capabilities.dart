// lib/ai/capabilities/payment_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات المدفوعات
class PaymentCapabilities {
  /// الحصول على قائمة قدرات المدفوعات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 💰 إنشاء دفعة (سند قبض لفاتورة)
      // ============================================================
      AICapability(
        command: 'create_party_receipt',
        description:
            'tr_local_329810'.tr(),
        descriptionEn:
            'Record a receipt from customer against sales invoice with invoice status update',
        category: 'payment',
        adapter: 'PaymentAdapter',
        method: 'createReceipt',
        requiredParameterNames: [
          'companyId',
          'branchId',
          'userId',
          'partyId',
          'invoiceId',
          'amount'
        ],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_505dd4'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['دفعة', 'قبض', 'عميل', 'فاتورة', 'تسديد'],
        examples: [
          'tr_local_9d871b'.tr(),
          'tr_local_f64546'.tr(),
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
            name: 'userId',
            description: 'tr_local_e6a373'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_886c64'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'invoiceId',
            description: 'tr_local_93dab2'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'amount',
            description: '_pdf_dynamic_label_0126'.tr(),
            type: ParameterType.number,
            required: true,
            example: '1000',
          ),
          AIParameter(
            name: 'paymentMethod',
            description: '_pdf_dynamic_label_0266'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['cash', 'bank_transfer', 'check', 'credit_card'],
            defaultValue: 'cash',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_c00026'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            defaultValue: 'YER',
          ),
          AIParameter(
            name: 'referenceNumber',
            description: 'tr_local_a3adb6'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'bankName',
            description: 'bankName'.tr(),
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
            name: 'cashBoxId',
            description: 'tr_local_dd408f'.tr(),
            type: ParameterType.string,
            required: false,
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
      // 💰 إنشاء دفعة (سند صرف لفاتورة)
      // ============================================================
      AICapability(
        command: 'create_party_payment',
        description:
            'tr_local_e2bc69'.tr(),
        descriptionEn:
            'Record a payment to supplier against purchase invoice with invoice status update',
        category: 'payment',
        adapter: 'PaymentAdapter',
        method: 'createPayment',
        requiredParameterNames: [
          'companyId',
          'branchId',
          'userId',
          'partyId',
          'purchaseId',
          'amount'
        ],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_505dd4'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['دفعة', 'صرف', 'مورد', 'فاتورة', 'تسديد'],
        examples: [
          'tr_local_c04c0c'.tr(),
          'tr_local_24c128'.tr(),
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
            name: 'userId',
            description: 'tr_local_e6a373'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'partyId',
            description: 'tr_local_bdc091'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'purchaseId',
            description: 'tr_local_fc5e06'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'amount',
            description: '_pdf_dynamic_label_0126'.tr(),
            type: ParameterType.number,
            required: true,
            example: '2000',
          ),
          AIParameter(
            name: 'paymentMethod',
            description: '_pdf_dynamic_label_0266'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['cash', 'bank_transfer', 'check', 'credit_card'],
            defaultValue: 'cash',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_c00026'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            defaultValue: 'YER',
          ),
          AIParameter(
            name: 'referenceNumber',
            description: 'tr_local_a3adb6'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'bankName',
            description: 'bankName'.tr(),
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
            name: 'cashBoxId',
            description: 'tr_local_dd408f'.tr(),
            type: ParameterType.string,
            required: false,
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
      // 📋 جلب المدفوعات
      // ============================================================
      AICapability(
        command: 'get_payments',
        description: 'tr_local_cbcbb4'.tr(),
        descriptionEn:
            'Get payments list (receipts and payments) with filtering options',
        category: 'payment',
        adapter: 'PaymentAdapter',
        method: 'getPayments',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['مدفوعات', 'قبض', 'صرف', 'عرض', 'قائمة'],
        examples: [
          'tr_local_6ce0a9'.tr(),
          'tr_local_3e6f43'.tr(),
          'tr_local_71e963'.tr(),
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
            description: 'tr_local_71ca12'.tr(),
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
            name: 'paymentType',
            description: 'paymentType'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['receipt', 'payment'],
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
      // 📊 إحصائيات المدفوعات
      // ============================================================
      AICapability(
        command: 'get_payment_stats',
        description:
            'tr_local_d9cda9'.tr(),
        descriptionEn:
            'Payment statistics (total, receipts, payments, cash flow)',
        category: 'payment',
        adapter: 'PaymentAdapter',
        method: 'getPaymentStats',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 250,
        keywords: ['إحصائيات', 'مدفوعات', 'تدفق', 'نقدي', 'تقرير'],
        examples: [
          'tr_local_389722'.tr(),
          'tr_local_1e26e7'.tr(),
          'tr_local_62b853'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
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
          AIParameter(
            name: 'cashBoxId',
            description: 'tr_local_dd408f'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب دفعة محددة
      // ============================================================
      AICapability(
        command: 'get_payment_by_id',
        description: 'tr_local_08b4e4'.tr(),
        descriptionEn: 'Get specific payment details',
        category: 'payment',
        adapter: 'PaymentAdapter',
        method: 'getPaymentById',
        requiredParameterNames: ['companyId', 'paymentId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['دفعة', 'تفاصيل', 'عرض', 'مدفوعات'],
        examples: [
          'tr_local_8c82f4'.tr(),
          'tr_local_08798b'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'paymentId',
            description: 'tr_local_364930'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),
    ];
  }
}
