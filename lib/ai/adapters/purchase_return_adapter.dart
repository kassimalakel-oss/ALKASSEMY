// lib/ai/adapters/purchase_return_adapter.dart

import 'package:flutter/foundation.dart' show kDebugMode;

import '../utils/party_resolver.dart';
import '../../services/purchase_return_service.dart';
import '../../services/party_service.dart';
import '../../services/product_service.dart';
import '../../models/purchase_return_model.dart';
import '../../models/purchase_return_item_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة مرتجعات المشتريات
class PurchaseReturnAdapter {
  final PurchaseReturnService _purchaseReturnService;
  final PartyService _partyService;
  final ProductService _productService;

  PurchaseReturnAdapter({
    PurchaseReturnService? purchaseReturnService,
    PartyService? partyService,
    ProductService? productService,
  })  : _purchaseReturnService =
            purchaseReturnService ?? PurchaseReturnService(),
        _partyService = partyService ?? PartyService(),
        _productService = productService ?? ProductService();

  // ============================================================
  // ↩️ إنشاء مرتجع مشتريات
  // ============================================================
  Future<Map<String, dynamic>> createReturn(Map<String, dynamic> params) async {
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

      final warehouseId = params['warehouseId'] as String?;
      if (warehouseId == null || warehouseId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_e90fae'.tr(),
        };
      }

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_92ba21'.tr(),
        };
      }

      // يدعم قراءة purchaseId أو originalPurchaseId من أوامر الذكاء الاصطناعي لضمان التوافق
      final purchaseId =
          (params['purchaseId'] ?? params['originalPurchaseId']) as String?;
      if (purchaseId == null || purchaseId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1a28ae'.tr(),
        };
      }

      final itemsData = params['items'] as List?;
      if (itemsData == null || itemsData.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7a8178'.tr(),
        };
      }

      final reason = params['reason'] as String?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final branchId = params['branchId'] as String?;

      // 1. جلب معلومات فاتورة الشراء الأصلية
      final originalPurchase =
          await _purchaseReturnService.getPurchaseReturnWithDetails(
        purchaseId,
        cashBoxId: cashBoxId,
      );

      String partyId;
      String? partyName;

      if (originalPurchase != null) {
        partyId = originalPurchase.partyId ?? '';
        partyName = originalPurchase.party?.displayName;
      } else {
        return {
          'success': false,
          'message': 'tr_local_8925e8'.tr(),
        };
      }

      if (partyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_440c7a'.tr(),
        };
      }

      // 2. تجهيز الأصناف المرتجعة
      final items = <PurchaseReturnItemModel>[];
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

        // التحقق من المنتج
        final product = await _productService.getProductById(productId);
        if (product == null) {
          return {
            'success': false,
            'message': '❌ المنتج غير موجود: $productId',
          };
        }

        items.add(PurchaseReturnItemModel(
          returnId: '', // سيتم تعيينه لاحقاً
          productId: productId,
          productName: product.name,
          quantity: quantity,
          unitPrice: unitPrice,
          discountAmount: 0,
          taxAmount: 0,
          total: quantity * unitPrice,
          reason: null,
          createdAt: DateTime.now(),
          product: product,
        ));
      }

      // 3. إنشاء المرتجع
      final purchaseReturn = await _purchaseReturnService.createPurchaseReturn(
        purchaseId: purchaseId, // ✅ تم التعديل هنا
        partyId: partyId,
        branchId: branchId,
        warehouseId: warehouseId,
        returnDate: DateTime.now(),
        items: items,
        reason: reason,
        currency: 'YER',
        exchangeRate: 1.0,
        bonusAmount: 0,
        companyId: companyId,
        userId: userId,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );

      if (purchaseReturn == null) {
        return {
          'success': false,
          'message': 'tr_local_e61d76'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_f27f2b'.tr(),
        'data': {
          'returnId': purchaseReturn.id,
          'returnNumber': purchaseReturn.returnNumber,
          'totalAmount': purchaseReturn.totalAmount,
          'itemsCount': items.length,
          'partyName': partyName ?? 'not_specified'.tr(),
          'purchaseId': purchaseId,
          'periodId': purchaseReturn.periodId,
          'cashBoxId': purchaseReturn.cashBoxId,
        },
        'command': 'create_purchase_return',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء مرتجع المشتريات: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب مرتجعات المشتريات
  // ============================================================
  Future<Map<String, dynamic>> getReturns(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'returns': []},
        };
      }

      final supplierQuery = params['supplier'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      String? partyId;
      if (supplierQuery != null && supplierQuery.trim().isNotEmpty) {
        final resolution = await AIPartyResolver.resolve(
          service: _partyService,
          companyId: companyId,
          query: supplierQuery,
          entityLabel: 'المورد',
          role: 'supplier',
        );
        if (!resolution.success) {
          return {
            'success': false,
            'message': resolution.error,
            'data': {'candidates': resolution.candidates, 'returns': []},
          };
        }
        partyId = resolution.id;
      }

      List<PurchaseReturnModel> returns;
      if (fromDate != null && toDate != null) {
        returns = await _purchaseReturnService.getReturnsByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
          cashBoxId: cashBoxId,
          periodId: periodId,
        );
      } else if (partyId != null) {
        returns = await _purchaseReturnService.getReturnsByParty(
          companyId: companyId,
          partyId: partyId,
          cashBoxId: cashBoxId,
          periodId: periodId,
        );
      } else {
        returns = await _purchaseReturnService.getPurchaseReturns(
          companyId,
          cashBoxId: cashBoxId,
          periodId: periodId,
        );
      }
      if (partyId != null) {
        returns = returns.where((item) => item.partyId == partyId).toList();
      }
      if (branchId != null && branchId.isNotEmpty) {
        returns = returns.where((item) => item.branchId == branchId).toList();
      }

      // ✅ حساب الإجماليات
      double totalAmount = 0;
      for (final r in returns) {
        totalAmount += r.totalAmount;
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${returns.length} مرتجع مشتريات',
        'data': {
          'count': returns.length,
          'totalAmount': totalAmount,
          'returns': returns
              .map((r) => ({
                    'id': r.id,
                    'number': r.returnNumber,
                    'date': r.returnDate.toString(),
                    'supplier': r.party?.displayName ?? 'not_specified'.tr(),
                    'total': r.totalAmount,
                    'currency': r.currency,
                    'status': r.statusName,
                    'reason': r.reason,
                    'purchaseId': r.purchaseId, // ✅ تم التعديل هنا
                    'periodId': r.periodId,
                    'cashBoxId': r.cashBoxId,
                  }))
              .toList(),
        },
        'command': 'get_purchase_returns',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب مرتجعات المشتريات: $e',
        'data': {'returns': []},
      };
    }
  }

  // ============================================================
  // 📋 جلب مرتجع مشتريات معين بالمعرف
  // ============================================================
  Future<Map<String, dynamic>> getReturnById(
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

      final returnId = params['returnId'] as String?;
      if (returnId == null || returnId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_3b928d'.tr(),
        };
      }

      final cashBoxId = params['cashBoxId'] as String?;

      // ✅ استخدام الدالة الموجودة getPurchaseReturnWithDetails
      final returnData =
          await _purchaseReturnService.getPurchaseReturnWithDetails(
        returnId,
        cashBoxId: cashBoxId,
      );

      if (returnData == null) {
        return {
          'success': false,
          'message': 'tr_local_b39627'.tr(),
        };
      }

      // ✅ جلب الأصناف
      List<Map<String, dynamic>> itemsList = [];
      try {
        final items =
            await _purchaseReturnService.getPurchaseReturnItems(returnId);
        itemsList = items
            .map((item) => ({
                  'productId': item.productId,
                  'productName': item.productName,
                  'quantity': item.quantity,
                  'unitPrice': item.unitPrice,
                  'total': item.total,
                }))
            .toList();
      } catch (e) {
        if (kDebugMode) {
          // debugPrint('⚠️ Error fetching return items: $e');
        }
      }

      return {
        'success': true,
        'message': 'tr_local_809c9f'.tr(),
        'data': {
          'id': returnData.id,
          'number': returnData.returnNumber,
          'date': returnData.returnDate.toString(),
          'supplier': returnData.party?.displayName ?? 'not_specified'.tr(),
          'total': returnData.totalAmount,
          'currency': returnData.currency,
          'status': returnData.statusName,
          'reason': returnData.reason,
          'purchaseId': returnData.purchaseId, // ✅ تم تصحيح حرف p الصغير هنا
          'items': itemsList,
          'periodId': returnData.periodId,
          'cashBoxId': returnData.cashBoxId,
        },
        'command': 'get_purchase_return_by_id',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب مرتجع المشتريات: $e',
      };
    }
  }

  /// Cancels a purchase return through the atomic reversal workflow.
  Future<Map<String, dynamic>> deleteReturn(Map<String, dynamic> params) async {
    final returnId = params['returnId'] as String?;
    if (returnId == null || returnId.trim().isEmpty) {
      return {
        'success': false,
        'message': 'معرّف مرتجع المشتريات مطلوب.',
        'command': 'delete_purchase_return',
      };
    }
    try {
      final cancelled =
          await _purchaseReturnService.deletePurchaseReturn(returnId);
      return {
        'success': cancelled,
        'message': cancelled
            ? 'تم إلغاء مرتجع المشتريات وعكس آثاره عبر المسار المحاسبي الذري.'
            : 'تعذر إلغاء مرتجع المشتريات. لم يتم تأكيد نجاح العملية.',
        'data': {'returnId': returnId, 'cancelled': cancelled},
        'command': 'delete_purchase_return',
      };
    } catch (error) {
      return {
        'success': false,
        'message': 'تعذر إلغاء مرتجع المشتريات: $error',
        'command': 'delete_purchase_return',
      };
    }
  }

}
