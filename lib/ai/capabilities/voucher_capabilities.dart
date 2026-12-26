// lib/ai/capabilities/voucher_capabilities.dart

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// قدرات السندات (قبض وصرف)
class VoucherCapabilities {
  /// الحصول على قائمة قدرات السندات
  static List<AICapability> getCapabilities() {
    return [
      // ============================================================
      // 📥 إنشاء سند قبض
      // ============================================================
      AICapability(
        command: 'create_receipt_voucher',
        description:
            'tr_local_4a69df'.tr(),
        descriptionEn:
            'Create a receipt voucher from customer or party with automatic accounting posting',
        category: 'voucher',
        adapter: 'VoucherAdapter',
        method: 'createReceiptVoucher',
        requiredParameterNames: ['companyId', 'branchId', 'userId', 'amount'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_99baf1'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['سند', 'قبض', 'عميل', 'دفع', 'نقدي'],
        examples: [
          'tr_local_52152d'.tr(),
          'tr_local_3b2661'.tr(),
          'tr_local_a3c7d6'.tr(),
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
            description: 'tr_local_ab7058'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'partyName',
            description: 'tr_local_27f96f'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_dd0875'.tr(),
          ),
          AIParameter(
            name: 'amount',
            description: '_pdf_dynamic_label_0124'.tr(),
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
            example: 'cash',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_6694b7'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            defaultValue: 'YER',
            example: 'SAR',
          ),
          AIParameter(
            name: 'referenceNumber',
            description: 'tr_local_ba3411'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'bankName',
            description: 'tr_local_b80aa8'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'notes',
            description: '_pdf_dynamic_label_0344'.tr(),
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
        ],
      ),

      // ============================================================
      // 📤 إنشاء سند صرف
      // ============================================================
      AICapability(
        command: 'create_payment_voucher',
        description: 'tr_local_9a15d4'.tr(),
        descriptionEn:
            'Create a payment voucher for supplier or party with automatic accounting posting',
        category: 'voucher',
        adapter: 'VoucherAdapter',
        method: 'createPaymentVoucher',
        requiredParameterNames: ['companyId', 'branchId', 'userId', 'amount'],
        requiresApproval: true,
        confirmationMessage:
            'tr_local_a4c45e'.tr(),
        isProductionReady: true,
        expectedExecutionTimeMs: 400,
        keywords: ['سند', 'صرف', 'مورد', 'دفع', 'نقدي'],
        examples: [
          'tr_local_ea5065'.tr(),
          'tr_local_4450fa'.tr(),
          'tr_local_701691'.tr(),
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
            description: 'tr_local_f59a13'.tr(),
            type: ParameterType.string,
            required: false,
          ),
          AIParameter(
            name: 'partyName',
            description: 'tr_local_27f96f'.tr(),
            type: ParameterType.string,
            required: false,
            example: 'tr_local_7b9aa2'.tr(),
          ),
          AIParameter(
            name: 'amount',
            description: '_pdf_dynamic_label_0124'.tr(),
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
            example: 'bank_transfer',
          ),
          AIParameter(
            name: 'currency',
            description: 'tr_local_6694b7'.tr(),
            type: ParameterType.string,
            required: false,
            enumValues: ['YER', 'SAR', 'USD', 'AED'],
            defaultValue: 'YER',
            example: 'SAR',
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
            name: 'notes',
            description: '_pdf_dynamic_label_0344'.tr(),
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
            name: 'costCenterId',
            description: 'tr_local_d7ff4c'.tr(),
            type: ParameterType.string,
            required: false,
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب سندات القبض
      // ============================================================
      AICapability(
        command: 'get_receipt_vouchers',
        description: 'tr_local_f0c254'.tr(),
        descriptionEn: 'Get receipt vouchers list with filtering options',
        category: 'voucher',
        adapter: 'VoucherAdapter',
        method: 'getReceiptVouchers',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['سندات', 'قبض', 'عرض', 'قائمة', 'تصفية'],
        examples: [
          'tr_local_b72c98'.tr(),
          'tr_local_710a7d'.tr(),
          'tr_local_ee9455'.tr(),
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
      // 📋 جلب سندات الصرف
      // ============================================================
      AICapability(
        command: 'get_payment_vouchers',
        description: 'tr_local_1cd77f'.tr(),
        descriptionEn: 'Get payment vouchers list with filtering options',
        category: 'voucher',
        adapter: 'VoucherAdapter',
        method: 'getPaymentVouchers',
        requiredParameterNames: ['companyId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 300,
        keywords: ['سندات', 'صرف', 'عرض', 'قائمة', 'تصفية'],
        examples: [
          'tr_local_3ede47'.tr(),
          'tr_local_ea0e52'.tr(),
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
      // 📋 جلب سند قبض محدد
      // ============================================================
      AICapability(
        command: 'get_receipt_voucher_by_id',
        description: 'tr_local_2dcf22'.tr(),
        descriptionEn: 'Get specific receipt voucher details',
        category: 'voucher',
        adapter: 'VoucherAdapter',
        method: 'getReceiptVoucherById',
        requiredParameterNames: ['companyId', 'voucherId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['سند', 'قبض', 'تفاصيل', 'عرض'],
        examples: [
          'tr_local_037f23'.tr(),
          'tr_local_6e54f1'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'voucherId',
            description: 'tr_local_e2e93d'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),

      // ============================================================
      // 📋 جلب سند صرف محدد
      // ============================================================
      AICapability(
        command: 'get_payment_voucher_by_id',
        description: 'tr_local_bac1eb'.tr(),
        descriptionEn: 'Get specific payment voucher details',
        category: 'voucher',
        adapter: 'VoucherAdapter',
        method: 'getPaymentVoucherById',
        requiredParameterNames: ['companyId', 'voucherId'],
        isProductionReady: true,
        expectedExecutionTimeMs: 200,
        keywords: ['سند', 'صرف', 'تفاصيل', 'عرض'],
        examples: [
          'tr_local_0a2148'.tr(),
          'tr_local_a3be60'.tr(),
        ],
        parameters: [
          AIParameter(
            name: 'companyId',
            description: 'tr_local_71e4c7'.tr(),
            type: ParameterType.string,
            required: true,
          ),
          AIParameter(
            name: 'voucherId',
            description: 'tr_local_e2e93d'.tr(),
            type: ParameterType.string,
            required: true,
          ),
        ],
      ),
    ];
  }
}
