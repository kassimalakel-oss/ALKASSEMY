// lib/ai/adapters/pos_adapter.dart

import '../utils/party_resolver.dart';
import '../../services/pos_service.dart';
import '../../services/party_service.dart';
import '../../services/product_service.dart';
import '../../models/pos_transaction_item_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة نقاط البيع (POS)
class PosAdapter {
  final PosService _posService;
  final PartyService _partyService;
  final ProductService _productService;

  PosAdapter({
    PosService? posService,
    PartyService? partyService,
    ProductService? productService,
  })  : _posService = posService ?? PosService(),
        _partyService = partyService ?? PartyService(),
        _productService = productService ?? ProductService();

  // ============================================================
  // 🔓 فتح جلسة POS
  // ============================================================
  Future<Map<String, dynamic>> openSession(Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {'success': false, 'message': 'tr_local_1992df'.tr()};
      }

      final branchId = params['branchId'] as String?;
      if (branchId == null || branchId.isEmpty) {
        return {'success': false, 'message': 'tr_local_0d0168'.tr()};
      }

      final warehouseId = params['warehouseId'] as String?;
      if (warehouseId == null || warehouseId.isEmpty) {
        return {'success': false, 'message': 'tr_local_e90fae'.tr()};
      }

      final cashierId = params['cashierId'] as String?;
      if (cashierId == null || cashierId.isEmpty) {
        return {'success': false, 'message': 'tr_local_f9c7ee'.tr()};
      }

      final openingBalance = params['openingBalance'] as double? ?? 0;

      final result = await _posService.openSession(
        companyId: companyId,
        branchId: branchId,
        warehouseId: warehouseId,
        cashierId: cashierId,
        openingBalance: openingBalance,
      );

      if (result.isFailure) {
        return {
          'success': false,
          'message': '❌ ${result.failureOrThrow.message}',
        };
      }

      final session = result.successOrThrow;

      return {
        'success': true,
        'message': 'tr_local_408cd4'.tr(),
        'data': {
          'sessionId': session.id,
          'sessionNumber': session.sessionNumber,
          'cashierId': session.cashierId,
          'cashierName': session.cashierName,
          'openingBalance': session.openingBalance,
          'openedAt': session.openedAt.toString(),
          'status': session.statusText,
          'companyId': companyId,
          'branchId': branchId,
          'warehouseId': warehouseId,
        },
        'command': 'open_pos_session',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في فتح جلسة POS: $e',
      };
    }
  }

  // ============================================================
  // 🔒 إغلاق جلسة POS
  // ============================================================
  Future<Map<String, dynamic>> closeSession(Map<String, dynamic> params) async {
    try {
      final sessionId = params['sessionId'] as String?;
      if (sessionId == null || sessionId.isEmpty) {
        return {'success': false, 'message': 'tr_local_79b3c5'.tr()};
      }

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {'success': false, 'message': 'tr_local_92ba21'.tr()};
      }

      final actualCash = (params['actualCash'] as num?)?.toDouble();
      if (actualCash == null || actualCash < 0) {
        return {
          'success': false,
          'message': 'tr_local_29cc04'.tr(),
        };
      }

      final result = await _posService.closeSession(
        sessionId: sessionId,
        actualCash: actualCash,
        userId: userId,
      );

      if (result.isFailure) {
        return {
          'success': false,
          'message': '❌ ${result.failureOrThrow.message}',
        };
      }

      final session = result.successOrThrow;

      return {
        'success': true,
        'message': 'tr_local_defa0c'.tr(),
        'data': {
          'sessionId': session.id,
          'sessionNumber': session.sessionNumber,
          'totalSales': session.totalSales,
          'totalTransactions': session.totalTransactions,
          'expectedCash': session.expectedCash,
          'actualCash': session.actualCash,
          'cashDifference': session.cashDifference,
          'closedAt': session.closedAt?.toString(),
          'status': session.statusText,
        },
        'command': 'close_pos_session',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إغلاق جلسة POS: $e',
      };
    }
  }

  // ============================================================
  // 🛒 إنشاء معاملة POS
  // ============================================================
  Future<Map<String, dynamic>> createTransaction(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {'success': false, 'message': 'tr_local_1992df'.tr()};
      }

      final sessionId = params['sessionId'] as String?;
      if (sessionId == null || sessionId.isEmpty) {
        return {'success': false, 'message': 'tr_local_79b3c5'.tr()};
      }

      final branchId = params['branchId'] as String?;
      if (branchId == null || branchId.isEmpty) {
        return {'success': false, 'message': 'tr_local_0d0168'.tr()};
      }

      final warehouseId = params['warehouseId'] as String?;
      if (warehouseId == null || warehouseId.isEmpty) {
        return {'success': false, 'message': 'tr_local_e90fae'.tr()};
      }

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {'success': false, 'message': 'tr_local_92ba21'.tr()};
      }

      final itemsData = params['items'] as List?;
      if (itemsData == null || itemsData.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7a8178'.tr(),
        };
      }

      final paymentMethod = params['paymentMethod'] as String? ?? 'cash';
      final discountPercent = params['discountPercent'] as double? ?? 0;
      final customerId = params['customerId'] as String?;
      final customerName = params['customerName'] as String?;
      final currency = params['currency'] as String? ?? 'YER';
      final periodId = params['periodId'] as String?;

      // 1. البحث عن العميل
      String? finalCustomerId = customerId;
      String? finalCustomerName = customerName;

      if ((customerId == null || customerId.isEmpty) &&
          customerName != null &&
          customerName.trim().isNotEmpty) {
        final resolution = await AIPartyResolver.resolve(
          service: _partyService,
          companyId: companyId,
          query: customerName,
          entityLabel: 'العميل',
          role: 'customer',
        );
        if (!resolution.success) {
          return {
            'success': false,
            'message': resolution.error,
            'data': {'candidates': resolution.candidates},
          };
        }
        finalCustomerId = resolution.id;
        finalCustomerName = resolution.name;
      }

      // 2. تجهيز الأصناف
      final items = <PosTransactionItemModel>[];
      for (final itemData in itemsData) {
        final productId = itemData['productId'] as String?;
        if (productId == null || productId.isEmpty) {
          return {
            'success': false,
            'message': 'tr_local_d7fb19'.tr(),
          };
        }

        final quantity = (itemData['quantity'] as num?)?.toDouble();
        if (quantity == null || quantity <= 0) {
          return {
            'success': false,
            'message':
                '❌ الكمية مطلوبة ويجب أن تكون أكبر من صفر للمنتج $productId',
          };
        }

        final unitPrice = (itemData['unitPrice'] as num?)?.toDouble();
        if (unitPrice == null || unitPrice < 0) {
          return {
            'success': false,
            'message': '❌ سعر الوحدة مطلوب للمنتج $productId',
          };
        }

        final product = await _productService.getProductById(productId);
        if (product == null) {
          return {
            'success': false,
            'message': '❌ المنتج غير موجود: $productId',
          };
        }

        if (product.quantity < quantity) {
          return {
            'success': false,
            'message':
                '❌ المخزون غير كافٍ للمنتج ${product.name}. المتوفر: ${product.quantity}',
          };
        }

        items.add(PosTransactionItemModel(
          productId: productId,
          productName: product.displayName,
          barcode: product.barcode,
          quantity: quantity,
          unitPrice: unitPrice,
          costPerUnit: product.purchasePrice,
          discountPercent: 0,
          discountAmount: 0,
          taxRate: 0,
          taxAmount: 0,
          total: quantity * unitPrice,
        ));
      }

      // 3. إنشاء المعاملة
      final result = await _posService.createTransaction(
        sessionId: sessionId,
        companyId: companyId,
        branchId: branchId,
        warehouseId: warehouseId,
        userId: userId,
        items: items,
        paymentMethod: paymentMethod,
        discountPercent: discountPercent,
        taxRate: 0,
        customerId: finalCustomerId,
        customerName: finalCustomerName,
        periodId: periodId,
        currency: currency,
        exchangeRate: 1.0,
      );

      if (result.isFailure) {
        return {
          'success': false,
          'message': '❌ ${result.failureOrThrow.message}',
        };
      }

      final data = result.successOrThrow;

      return {
        'success': true,
        'message': 'tr_local_3de533'.tr(),
        'data': {
          'transactionId': data['transaction_id'],
          'transactionNumber': data['transaction_number'],
          'totalAmount': data['total_amount'],
          'currency': currency,
          'isPosted': data['is_posted'],
          'itemsCount': items.length,
          'customerName': finalCustomerName ?? 'cash_customer'.tr(),
          'periodId': data['period_id'],
          'cashBoxId': data['cash_box_id'],
        },
        'command': 'create_pos_transaction',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء معاملة POS: $e',
      };
    }
  }

  // ============================================================
  // ↩️ إنشاء مرتجع POS
  // ============================================================
  Future<Map<String, dynamic>> createReturn(Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {'success': false, 'message': 'tr_local_1992df'.tr()};
      }

      final originalTransactionId = params['originalTransactionId'] as String?;
      if (originalTransactionId == null || originalTransactionId.isEmpty) {
        return {'success': false, 'message': 'tr_local_2c9e6b'.tr()};
      }

      final sessionId = params['sessionId'] as String?;
      if (sessionId == null || sessionId.isEmpty) {
        return {'success': false, 'message': 'tr_local_79b3c5'.tr()};
      }

      final branchId = params['branchId'] as String?;
      if (branchId == null || branchId.isEmpty) {
        return {'success': false, 'message': 'tr_local_0d0168'.tr()};
      }

      final warehouseId = params['warehouseId'] as String?;
      if (warehouseId == null || warehouseId.isEmpty) {
        return {'success': false, 'message': 'tr_local_e90fae'.tr()};
      }

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {'success': false, 'message': 'tr_local_92ba21'.tr()};
      }

      final itemsData = params['items'] as List?;
      if (itemsData == null || itemsData.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7a8178'.tr(),
        };
      }

      final reason = params['reason'] as String?;
      final currency = params['currency'] as String? ?? 'YER';
      final periodId = params['periodId'] as String?;

      // تجهيز الأصناف المرتجعة
      final items = <PosTransactionItemModel>[];
      for (final itemData in itemsData) {
        final productId = itemData['productId'] as String?;
        if (productId == null || productId.isEmpty) {
          return {
            'success': false,
            'message': 'tr_local_d7fb19'.tr(),
          };
        }

        final quantity = (itemData['quantity'] as num?)?.toDouble();
        if (quantity == null || quantity <= 0) {
          return {
            'success': false,
            'message':
                '❌ الكمية مطلوبة ويجب أن تكون أكبر من صفر للمنتج $productId',
          };
        }

        final unitPrice = (itemData['unitPrice'] as num?)?.toDouble();
        if (unitPrice == null || unitPrice < 0) {
          return {
            'success': false,
            'message': '❌ سعر الوحدة مطلوب للمنتج $productId',
          };
        }

        final product = await _productService.getProductById(productId);
        if (product == null) {
          return {
            'success': false,
            'message': '❌ المنتج غير موجود: $productId',
          };
        }

        items.add(PosTransactionItemModel(
          productId: productId,
          productName: product.displayName,
          barcode: product.barcode,
          quantity: quantity,
          unitPrice: unitPrice,
          costPerUnit: product.purchasePrice,
          discountPercent: 0,
          discountAmount: 0,
          taxRate: 0,
          taxAmount: 0,
          total: quantity * unitPrice,
        ));
      }

      // إنشاء المرتجع
      final result = await _posService.createReturnTransaction(
        originalTransactionId: originalTransactionId,
        sessionId: sessionId,
        companyId: companyId,
        branchId: branchId,
        warehouseId: warehouseId,
        userId: userId,
        items: items,
        reason: reason,
        periodId: periodId,
        currency: currency,
        exchangeRate: 1.0,
      );

      if (result.isFailure) {
        return {
          'success': false,
          'message': '❌ ${result.failureOrThrow.message}',
        };
      }

      final data = result.successOrThrow;

      return {
        'success': true,
        'message': 'tr_local_f6d3b8'.tr(),
        'data': {
          'returnId': data['return_id'],
          'returnNumber': data['return_number'],
          'totalAmount': data['total_amount'],
          'currency': currency,
          'isPosted': data['is_posted'],
          'itemsCount': items.length,
          'reason': reason ?? 'tr_local_7f3a03'.tr(),
          'periodId': data['period_id'],
          'cashBoxId': data['cash_box_id'],
        },
        'command': 'create_pos_return',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء مرتجع POS: $e',
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات الكاشير
  // ============================================================
  Future<Map<String, dynamic>> getCashierStats(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {'success': false, 'message': 'tr_local_1992df'.tr()};
      }

      final cashierId = params['cashierId'] as String?;
      if (cashierId == null || cashierId.isEmpty) {
        return {'success': false, 'message': 'tr_local_f9c7ee'.tr()};
      }

      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;

      final stats = await _posService.getCashierStats(
        cashierId: cashierId,
        companyId: companyId,
        startDate: fromDate,
        endDate: toDate,
      );

      return {
        'success': true,
        'message': 'tr_local_bd4fb3'.tr(),
        'data': stats,
        'command': 'get_cashier_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب إحصائيات الكاشير: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب معاملات POS
  // ============================================================
  Future<Map<String, dynamic>> getTransactions(
      Map<String, dynamic> params) async {
    try {
      final sessionId = params['sessionId'] as String?;
      if (sessionId == null || sessionId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_79b3c5'.tr(),
          'data': {'transactions': []},
        };
      }

      final limit = params['limit'] as int? ?? 50;

      final transactions = await _posService.getSessionTransactions(
        sessionId: sessionId,
        limit: limit,
      );

      double totalAmount = 0;
      for (final t in transactions) {
        totalAmount += t.totalAmount;
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${transactions.length} معاملة POS',
        'data': {
          'count': transactions.length,
          'totalAmount': totalAmount,
          'transactions': transactions
              .map((t) => ({
                    'id': t.id,
                    'number': t.transactionNumber,
                    'date': t.createdAt.toString(),
                    'customerName': t.customerName ?? 'cash_customer'.tr(),
                    'total': t.totalAmount,
                    'currency': t.currency,
                    'paymentMethod': t.paymentMethodName,
                    'itemsCount': t.itemsCount,
                    'isPosted': t.paymentStatus == 'paid',
                    'periodId': t.periodId,
                    'cashBoxId': t.cashBoxId,
                  }))
              .toList(),
        },
        'command': 'get_pos_transactions',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب معاملات POS: $e',
        'data': {'transactions': []},
      };
    }
  }

  /// Lists POS sessions scoped to the active company and optional status.
  Future<Map<String, dynamic>> getSessions(Map<String, dynamic> params) async {
    final companyId = params['companyId'] as String?;
    if (companyId == null || companyId.trim().isEmpty) {
      return {'success': false, 'message': 'معرّف الشركة مطلوب.', 'data': {'sessions': []}};
    }
    try {
      final limit = (params['limit'] as num?)?.toInt() ?? 100;
      final offset = (params['offset'] as num?)?.toInt() ?? 0;
      final status = params['status'] as String?;
      final branchId = params['branchId'] as String?;
      final fetchedSessions = await _posService.getSessions(
        companyId: companyId,
        limit: limit.clamp(1, 500).toInt(),
        offset: offset < 0 ? 0 : offset,
        status: status,
        branchId: branchId,
      );
      final sessions = branchId == null || branchId.isEmpty
          ? fetchedSessions
          : fetchedSessions.where((session) => session.branchId == branchId).toList();
      return {
        'success': true,
        'message': 'تم جلب ${sessions.length} جلسة نقاط بيع.',
        'data': {
          'count': sessions.length,
          'sessions': sessions.map((session) => {
            'id': session.id,
            'sessionNumber': session.sessionNumber,
            'cashier': session.cashierName,
            'warehouse': session.warehouseName,
            'branchId': session.branchId,
            'openedAt': session.openedAt.toIso8601String(),
            'closedAt': session.closedAt?.toIso8601String(),
            'status': session.status,
            'openingBalance': session.openingBalance,
            'closingBalance': session.closingBalance,
            'totalSales': session.totalSales,
            'totalTransactions': session.totalTransactions,
            'cashBoxId': session.cashBoxId,
            'periodId': session.periodId,
          }).toList(),
        },
        'command': 'get_pos_sessions',
      };
    } catch (error) {
      return {
        'success': false,
        'message': 'تعذر جلب جلسات نقاط البيع: $error',
        'data': {'sessions': []},
      };
    }
  }

}
