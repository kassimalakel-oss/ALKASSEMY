// lib/ai/adapters/voucher_adapter.dart

import '../utils/party_resolver.dart';
import '../../services/voucher_service.dart';
import '../../services/party_service.dart';
import '../../services/period_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة السندات (قبض وصرف)
class VoucherAdapter {
  final VoucherService _voucherService;
  final PartyService _partyService;

  // ✅ قائمة طرق الدفع المسموحة
  static const List<String> validPaymentMethods = [
    'cash',
    'bank',
    'check',
    'card',
    'transfer'
  ];

  // ✅ قائمة العملات المسموحة
  static const List<String> validCurrencies = ['YER', 'USD', 'SAR', 'EUR'];

  VoucherAdapter({
    VoucherService? voucherService,
    PartyService? partyService,
    PeriodService? periodService,
  })  : _voucherService = voucherService ?? VoucherService(),
        _partyService = partyService ?? PartyService();

  // ============================================================
  // 🔧 دوال مساعدة للتحقق من المعاملات
  // ============================================================

  String? _validatePaymentMethod(String? method) {
    if (method == null) return null;
    if (!validPaymentMethods.contains(method)) {
      return 'طريقة الدفع غير معروفة: $method. الطرق المسموحة: ${validPaymentMethods.join(", ")}';
    }
    return null;
  }

  String? _validateCurrency(String? currency) {
    if (currency == null) return null;
    if (!validCurrencies.contains(currency)) {
      return 'العملة غير معروفة: $currency. العملات المسموحة: ${validCurrencies.join(", ")}';
    }
    return null;
  }

  // ============================================================
  // 📥 إنشاء سند قبض
  // ============================================================
  Future<Map<String, dynamic>> createReceiptVoucher(
      Map<String, dynamic> params) async {
    try {
      // 1. استخراج المعاملات المطلوبة
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final branchId = params['branchId'] as String?;
      if (branchId == null || branchId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_0d0168'.tr(),
        };
      }

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_92ba21'.tr(),
        };
      }

      final amount = (params['amount'] as num?)?.toDouble();
      if (amount == null || amount <= 0) {
        return {
          'success': false,
          'message': 'tr_local_dce9b6'.tr(),
        };
      }

      // 2. استخراج المعاملات الاختيارية مع التحقق
      final paymentMethod = params['paymentMethod'] as String? ?? 'cash';
      final paymentMethodError = _validatePaymentMethod(paymentMethod);
      if (paymentMethodError != null) {
        return {
          'success': false,
          'message': '❌ $paymentMethodError',
        };
      }

      final currency = params['currency'] as String? ?? 'YER';
      final currencyError = _validateCurrency(currency);
      if (currencyError != null) {
        return {
          'success': false,
          'message': '❌ $currencyError',
        };
      }

      final partyName = params['partyName'] as String?;
      final partyId = params['partyId'] as String?;
      final referenceNumber = params['referenceNumber'] as String?;
      final bankName = params['bankName'] as String?;
      final notes = params['notes'] as String?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      // 3. البحث عن الجهة إذا تم إعطاء اسم وليس معرف
      String? finalPartyId = partyId;
      String? finalPartyName = partyName;

      if ((partyId == null || partyId.isEmpty) &&
          partyName != null &&
          partyName.trim().isNotEmpty) {
        final resolution = await AIPartyResolver.resolve(
          service: _partyService,
          companyId: companyId,
          query: partyName,
          entityLabel: 'الجهة',
        );
        if (!resolution.success) {
          return {
            'success': false,
            'message': resolution.error,
            'data': {'candidates': resolution.candidates},
          };
        }
        finalPartyId = resolution.id;
        finalPartyName = resolution.name;
      }

      // 4. إنشاء سند القبض
      final receiptVoucher = await _voucherService.createReceiptVoucher(
        date: DateTime.now(),
        branchId: branchId,
        partyId: finalPartyId,
        partyName: finalPartyName,
        amount: amount,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currency: currency,
        exchangeRate: 1.0,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );

      if (receiptVoucher == null) {
        return {
          'success': false,
          'message': 'tr_local_eb461a'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'receipt_voucher_created'.tr(),
        'data': {
          'voucherId': receiptVoucher.id,
          'voucherNumber': receiptVoucher.voucherNumber,
          'amount': receiptVoucher.amount,
          'currency': receiptVoucher.currency,
          'partyName': receiptVoucher.displayPartyName,
          'paymentMethod': receiptVoucher.paymentMethodName,
          'periodId': receiptVoucher.periodId,
          'cashBoxId': receiptVoucher.cashBoxId,
        },
        'command': 'create_receipt_voucher',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء سند القبض: $e',
      };
    }
  }

  // ============================================================
  // 📤 إنشاء سند صرف
  // ============================================================
  Future<Map<String, dynamic>> createPaymentVoucher(
      Map<String, dynamic> params) async {
    try {
      // 1. استخراج المعاملات المطلوبة
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final branchId = params['branchId'] as String?;
      if (branchId == null || branchId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_0d0168'.tr(),
        };
      }

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_92ba21'.tr(),
        };
      }

      final amount = (params['amount'] as num?)?.toDouble();
      if (amount == null || amount <= 0) {
        return {
          'success': false,
          'message': 'tr_local_dce9b6'.tr(),
        };
      }

      // 2. استخراج المعاملات الاختيارية مع التحقق
      final paymentMethod = params['paymentMethod'] as String? ?? 'cash';
      final paymentMethodError = _validatePaymentMethod(paymentMethod);
      if (paymentMethodError != null) {
        return {
          'success': false,
          'message': '❌ $paymentMethodError',
        };
      }

      final currency = params['currency'] as String? ?? 'YER';
      final currencyError = _validateCurrency(currency);
      if (currencyError != null) {
        return {
          'success': false,
          'message': '❌ $currencyError',
        };
      }

      final partyName = params['partyName'] as String?;
      final partyId = params['partyId'] as String?;
      final referenceNumber = params['referenceNumber'] as String?;
      final bankName = params['bankName'] as String?;
      final notes = params['notes'] as String?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final costCenterId = params['costCenterId'] as String?;

      // 3. البحث عن الجهة إذا تم إعطاء اسم وليس معرف
      String? finalPartyId = partyId;
      String? finalPartyName = partyName;

      if ((partyId == null || partyId.isEmpty) &&
          partyName != null &&
          partyName.trim().isNotEmpty) {
        final resolution = await AIPartyResolver.resolve(
          service: _partyService,
          companyId: companyId,
          query: partyName,
          entityLabel: 'الجهة',
        );
        if (!resolution.success) {
          return {
            'success': false,
            'message': resolution.error,
            'data': {'candidates': resolution.candidates},
          };
        }
        finalPartyId = resolution.id;
        finalPartyName = resolution.name;
      }

      // 4. إنشاء سند الصرف
      final paymentVoucher = await _voucherService.createPaymentVoucher(
        date: DateTime.now(),
        branchId: branchId,
        partyId: finalPartyId,
        partyName: finalPartyName,
        amount: amount,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currency: currency,
        exchangeRate: 1.0,
        cashBoxId: cashBoxId,
        periodId: periodId,
        costCenterId: costCenterId,
      );

      if (paymentVoucher == null) {
        return {
          'success': false,
          'message': 'tr_local_82fff9'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_227630'.tr(),
        'data': {
          'voucherId': paymentVoucher.id,
          'voucherNumber': paymentVoucher.voucherNumber,
          'amount': paymentVoucher.amount,
          'currency': paymentVoucher.currency,
          'partyName': paymentVoucher.displayPartyName,
          'paymentMethod': paymentVoucher.paymentMethodName,
          'periodId': paymentVoucher.periodId,
          'cashBoxId': paymentVoucher.cashBoxId,
          'costCenterId': paymentVoucher.costCenterId,
        },
        'command': 'create_payment_voucher',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء سند الصرف: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب سندات القبض
  // ============================================================
  Future<Map<String, dynamic>> getReceiptVouchers(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final partyId = params['partyId'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      final branchId = params['branchId'] as String?;
      // Fetch vouchers only from the active branch when one is selected.
      var vouchers = branchId != null && branchId.isNotEmpty
          ? await _voucherService.getReceiptVouchersByBranch(
              companyId: companyId,
              branchId: branchId,
              cashBoxId: cashBoxId,
              periodId: periodId,
            )
          : await _voucherService.getReceiptVouchers(
              companyId,
              cashBoxId: cashBoxId,
              periodId: periodId,
            );

      // تطبيق التصفية حسب التاريخ
      if (fromDate != null) {
        vouchers = vouchers
            .where((v) =>
                v.date.isAfter(fromDate.subtract(const Duration(days: 1))))
            .toList();
      }
      if (toDate != null) {
        vouchers = vouchers
            .where((v) => v.date.isBefore(toDate.add(const Duration(days: 1))))
            .toList();
      }

      // تطبيق التصفية حسب الجهة
      if (partyId != null && partyId.isNotEmpty) {
        vouchers = vouchers.where((v) => v.partyId == partyId).toList();
      }

      // حساب الإجماليات
      double totalAmount = 0;
      for (final v in vouchers) {
        totalAmount += v.amount;
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${vouchers.length} سند قبض',
        'data': {
          'count': vouchers.length,
          'totalAmount': totalAmount,
          'vouchers': vouchers
              .map((v) => {
                    'id': v.id,
                    'number': v.voucherNumber,
                    'date': v.formattedDate,
                    'partyName': v.displayPartyName,
                    'amount': v.amount,
                    'currency': v.currency,
                    'paymentMethod': v.paymentMethodName,
                    'status': v.statusName,
                    'periodId': v.periodId,
                    'cashBoxId': v.cashBoxId,
                  })
              .toList(),
        },
        'command': 'get_receipt_vouchers',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب سندات القبض: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب سندات الصرف
  // ============================================================
  Future<Map<String, dynamic>> getPaymentVouchers(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final partyId = params['partyId'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      final branchId = params['branchId'] as String?;
      // Fetch vouchers only from the active branch when one is selected.
      var vouchers = branchId != null && branchId.isNotEmpty
          ? await _voucherService.getPaymentVouchersByBranch(
              companyId: companyId,
              branchId: branchId,
              cashBoxId: cashBoxId,
              periodId: periodId,
            )
          : await _voucherService.getPaymentVouchers(
              companyId,
              cashBoxId: cashBoxId,
              periodId: periodId,
            );

      // تطبيق التصفية حسب التاريخ
      if (fromDate != null) {
        vouchers = vouchers
            .where((v) =>
                v.date.isAfter(fromDate.subtract(const Duration(days: 1))))
            .toList();
      }
      if (toDate != null) {
        vouchers = vouchers
            .where((v) => v.date.isBefore(toDate.add(const Duration(days: 1))))
            .toList();
      }

      // تطبيق التصفية حسب الجهة
      if (partyId != null && partyId.isNotEmpty) {
        vouchers = vouchers.where((v) => v.partyId == partyId).toList();
      }

      // حساب الإجماليات
      double totalAmount = 0;
      for (final v in vouchers) {
        totalAmount += v.amount;
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${vouchers.length} سند صرف',
        'data': {
          'count': vouchers.length,
          'totalAmount': totalAmount,
          'vouchers': vouchers
              .map((v) => {
                    'id': v.id,
                    'number': v.voucherNumber,
                    'date': v.formattedDate,
                    'partyName': v.displayPartyName,
                    'amount': v.amount,
                    'currency': v.currency,
                    'paymentMethod': v.paymentMethodName,
                    'status': v.statusName,
                    'periodId': v.periodId,
                    'cashBoxId': v.cashBoxId,
                    'costCenterId': v.costCenterId,
                  })
              .toList(),
        },
        'command': 'get_payment_vouchers',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب سندات الصرف: $e',
      };
    }
  }

  /// Fetches a receipt voucher by id with its current party and cash balances.
  Future<Map<String, dynamic>> getReceiptVoucherById(
    Map<String, dynamic> params,
  ) async {
    final voucherId = params['voucherId'] as String?;
    if (voucherId == null || voucherId.trim().isEmpty) {
      return {'success': false, 'message': 'معرّف سند القبض مطلوب.'};
    }
    try {
      final result = await _voucherService.getReceiptVoucherWithBalance(voucherId);
      if (result['exists'] != true || result['voucher'] == null) {
        return {'success': false, 'message': result['error'] ?? 'سند القبض غير موجود.'};
      }
      final voucher = result['voucher'];
      final voucherData = Map<String, dynamic>.from(voucher.toJson() as Map);
      voucherData['id'] = voucher.id;
      return {
        'success': true,
        'message': 'تم جلب سند القبض.',
        'data': {
          'voucher': voucherData,
          'partyBalance': result['partyBalance'],
          'cashBalances': result['cashBalances'],
          'cashBoxName': result['cashBoxName'],
        },
        'command': 'get_receipt_voucher_by_id',
      };
    } catch (error) {
      return {'success': false, 'message': 'تعذر جلب سند القبض: $error'};
    }
  }

  /// Fetches a payment voucher by id with its current party and cash balances.
  Future<Map<String, dynamic>> getPaymentVoucherById(
    Map<String, dynamic> params,
  ) async {
    final voucherId = params['voucherId'] as String?;
    if (voucherId == null || voucherId.trim().isEmpty) {
      return {'success': false, 'message': 'معرّف سند الصرف مطلوب.'};
    }
    try {
      final result = await _voucherService.getPaymentVoucherWithBalance(voucherId);
      if (result['exists'] != true || result['voucher'] == null) {
        return {'success': false, 'message': result['error'] ?? 'سند الصرف غير موجود.'};
      }
      final voucher = result['voucher'];
      final voucherData = Map<String, dynamic>.from(voucher.toJson() as Map);
      voucherData['id'] = voucher.id;
      return {
        'success': true,
        'message': 'تم جلب سند الصرف.',
        'data': {
          'voucher': voucherData,
          'partyBalance': result['partyBalance'],
          'cashBalances': result['cashBalances'],
          'cashBoxName': result['cashBoxName'],
        },
        'command': 'get_payment_voucher_by_id',
      };
    } catch (error) {
      return {'success': false, 'message': 'تعذر جلب سند الصرف: $error'};
    }
  }

}
