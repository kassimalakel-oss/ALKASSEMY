// lib/ai/adapters/payment_adapter.dart

import '../../services/payment_service.dart';
import '../../services/party_service.dart';
import '../../services/period_service.dart';
import '../../models/payment_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة المدفوعات
class PaymentAdapter {
  final PaymentService _paymentService;
  final PartyService _partyService;

  PaymentAdapter({
    PaymentService? paymentService,
    PartyService? partyService,
    PeriodService? periodService,
  })  : _paymentService = paymentService ?? PaymentService(),
        _partyService = partyService ?? PartyService();

  // ============================================================
  // 💰 إنشاء دفعة (سند قبض)
  // ============================================================
  Future<Map<String, dynamic>> createReceipt(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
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

      final partyId = params['partyId'] as String?;
      if (partyId == null || partyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_748097'.tr(),
        };
      }

      final invoiceId = params['invoiceId'] as String?;
      if (invoiceId == null || invoiceId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_a6d5b2'.tr(),
        };
      }

      final amount = (params['amount'] as num?)?.toDouble();
      if (amount == null || amount <= 0) {
        return {
          'success': false,
          'message': 'tr_local_dce9b6'.tr(),
        };
      }

      final paymentMethod = params['paymentMethod'] as String? ?? 'cash';
      final currency = params['currency'] as String? ?? 'YER';
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final notes = params['notes'] as String?;
      final referenceNumber = params['referenceNumber'] as String?;
      final bankName = params['bankName'] as String?;

      // التحقق من وجود العميل
      final party = await _partyService.getPartyById(partyId);
      if (party == null) {
        return {
          'success': false,
          'message': 'tr_local_8c2f5c'.tr(),
        };
      }

      // إنشاء الدفعة (سند قبض)
      final payment = await _paymentService.createPartyReceipt(
        partyId: partyId,
        invoiceId: invoiceId,
        branchId: branchId,
        amount: amount,
        paymentMethod: paymentMethod,
        paymentDate: DateTime.now(),
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currencyCode: currency,
        exchangeRate: 1.0,
        cashBoxId: cashBoxId,
        periodId: periodId,
        costCenterId: null,
      );

      if (payment == null) {
        return {
          'success': false,
          'message': 'tr_local_1cc647'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_c1b2e9'.tr(), // ✅ تم إصلاح الخطأ الإملائي
        'data': {
          'paymentId': payment.id,
          'paymentNumber': payment.paymentNumber,
          'amount': payment.amount,
          'currency': payment.currencyCode,
          'partyName': party.displayName,
          'partyId': partyId,
          'invoiceId': invoiceId,
          'paymentMethod': payment.paymentMethodName,
          'periodId': payment.periodId,
          'cashBoxId': payment.cashBoxId,
          'referenceNumber': referenceNumber,
        },
        'command': 'create_party_receipt',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء الدفعة: $e',
      };
    }
  }

  // ============================================================
  // 💰 إنشاء دفعة (سند صرف)
  // ============================================================
  Future<Map<String, dynamic>> createPayment(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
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

      final partyId = params['partyId'] as String?;
      if (partyId == null || partyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_748097'.tr(),
        };
      }

      final purchaseId = params['purchaseId'] as String?;
      if (purchaseId == null || purchaseId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1a28ae'.tr(),
        };
      }

      final amount = (params['amount'] as num?)?.toDouble();
      if (amount == null || amount <= 0) {
        return {
          'success': false,
          'message': 'tr_local_dce9b6'.tr(),
        };
      }

      final paymentMethod = params['paymentMethod'] as String? ?? 'cash';
      final currency = params['currency'] as String? ?? 'YER';
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final notes = params['notes'] as String?;
      final referenceNumber = params['referenceNumber'] as String?;
      final bankName = params['bankName'] as String?;

      // التحقق من وجود المورد
      final party = await _partyService.getPartyById(partyId);
      if (party == null) {
        return {
          'success': false,
          'message': 'tr_local_e354be'.tr(),
        };
      }

      // إنشاء الدفعة (سند صرف)
      final payment = await _paymentService.createPartyPayment(
        partyId: partyId,
        purchaseId: purchaseId,
        branchId: branchId,
        amount: amount,
        paymentMethod: paymentMethod,
        paymentDate: DateTime.now(),
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currencyCode: currency,
        exchangeRate: 1.0,
        cashBoxId: cashBoxId,
        periodId: periodId,
        costCenterId: null,
      );

      if (payment == null) {
        return {
          'success': false,
          'message': 'tr_local_1cc647'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_c1b2e9'.tr(),
        'data': {
          'paymentId': payment.id,
          'paymentNumber': payment.paymentNumber,
          'amount': payment.amount,
          'currency': payment.currencyCode,
          'partyName': party.displayName,
          'partyId': partyId,
          'purchaseId': purchaseId,
          'paymentMethod': payment.paymentMethodName,
          'periodId': payment.periodId,
          'cashBoxId': payment.cashBoxId,
          'referenceNumber': referenceNumber,
        },
        'command': 'create_party_payment',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء الدفعة: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب المدفوعات
  // ============================================================
  Future<Map<String, dynamic>> getPayments(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'payments': []},
        };
      }

      final partyId = params['partyId'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final paymentType = params['paymentType'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      List<PaymentModel> payments;

      if (fromDate != null && toDate != null) {
        payments = await _paymentService.getPaymentsByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
          cashBoxId: cashBoxId,
        );
      } else if (cashBoxId != null && cashBoxId.isNotEmpty) {
        payments = await _paymentService.getPaymentsByCashBox(
          companyId: companyId,
          cashBoxId: cashBoxId,
        );
      } else if (partyId != null && partyId.isNotEmpty) {
        payments = await _paymentService.getPayments(companyId);
        payments = payments.where((p) => p.partyId == partyId).toList();
      } else {
        payments = await _paymentService.getPayments(companyId);
      }

      // تطبيق التصفية حسب نوع الدفعة
      if (paymentType != null) {
        if (paymentType == 'receipt') {
          payments = payments.where((p) => p.isReceipt).toList();
        } else if (paymentType == 'payment') {
          payments = payments.where((p) => p.isPayment).toList();
        }
      }

      // حساب الإجماليات
      double totalReceipts = 0;
      double totalPayments = 0;
      for (final p in payments) {
        if (p.isReceipt) {
          totalReceipts += p.amount;
        } else {
          totalPayments += p.amount;
        }
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${payments.length} دفعة',
        'data': {
          'count': payments.length,
          'totalReceipts': totalReceipts,
          'totalPayments': totalPayments,
          'netCashFlow': totalReceipts - totalPayments,
          'payments': payments
              .map((p) => ({
                    'id': p.id,
                    'number': p.paymentNumber,
                    'date': p.formattedDate,
                    'partyName': p.displayPartyName,
                    'partyId': p.partyId,
                    'amount': p.amount,
                    'currency': p.currencyCode,
                    'type': p.paymentTypeName,
                    'paymentMethod': p.paymentMethodName,
                    'invoiceId': p.invoiceId,
                    'purchaseId': p.purchaseId,
                    'periodId': p.periodId,
                    'cashBoxId': p.cashBoxId,
                    'referenceNumber': p.referenceNumber,
                  }))
              .toList(),
        },
        'command': 'get_payments',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب المدفوعات: $e',
        'data': {'payments': []},
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات المدفوعات
  // ============================================================
  Future<Map<String, dynamic>> getPaymentStats(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final cashBoxId = params['cashBoxId'] as String?;

      Map<String, dynamic> stats;

      if (fromDate != null && toDate != null) {
        stats = await _paymentService.getPaymentStatsByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
        );
      } else if (cashBoxId != null && cashBoxId.isNotEmpty) {
        stats = await _paymentService.getPaymentStatsByCashBox(
          companyId: companyId,
          cashBoxId: cashBoxId,
        );
      } else {
        stats = await _paymentService.getPaymentStats(companyId);
      }

      return {
        'success': true,
        'message': 'tr_local_296949'.tr(),
        'data': stats,
        'command': 'get_payment_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب إحصائيات المدفوعات: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب دفعة معينة بالمعرف
  // ============================================================
  Future<Map<String, dynamic>> getPaymentById(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final paymentId = params['paymentId'] as String?;
      if (paymentId == null || paymentId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_dffb62'.tr(),
        };
      }

      final payment = await _paymentService.getPaymentById(paymentId);

      if (payment == null) {
        return {
          'success': false,
          'message': 'tr_local_c5237f'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_8bc3eb'.tr(),
        'data': {
          'id': payment.id,
          'number': payment.paymentNumber,
          'date': payment.formattedDate,
          'partyName': payment.displayPartyName,
          'partyId': payment.partyId,
          'amount': payment.amount,
          'currency': payment.currencyCode,
          'type': payment.paymentTypeName,
          'paymentMethod': payment.paymentMethodName,
          'invoiceId': payment.invoiceId,
          'purchaseId': payment.purchaseId,
          'referenceNumber': payment.referenceNumber,
          'bankName': payment.bankName,
          'notes': payment.notes,
          'periodId': payment.periodId,
          'cashBoxId': payment.cashBoxId,
          'createdAt': payment.createdAt.toString(),
        },
        'command': 'get_payment_by_id',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الدفعة: $e',
      };
    }
  }
}
