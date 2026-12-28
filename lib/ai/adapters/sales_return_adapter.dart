// lib/ai/adapters/sales_return_adapter.dart

import '../utils/party_resolver.dart';
import '../../services/sales_return_service.dart';
import '../../services/party_service.dart';
import '../../services/product_service.dart';
import '../../services/period_service.dart';
import '../../models/sales_return_model.dart';
import '../../models/sales_return_item_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة مرتجعات المبيعات
class SalesReturnAdapter {
  final SalesReturnService _salesReturnService;
  final PartyService _partyService;
  final ProductService _productService;

  SalesReturnAdapter({
    SalesReturnService? salesReturnService,
    PartyService? partyService,
    ProductService? productService,
    PeriodService? periodService,
  })  : _salesReturnService = salesReturnService ?? SalesReturnService(),
        _partyService = partyService ?? PartyService(),
        _productService = productService ?? ProductService();

  // ============================================================
  // ↩️ إنشاء مرتجع مبيعات
  // ============================================================
  Future<Map<String, dynamic>> createReturn(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من المعاملات المطلوبة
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

      final originalInvoiceId = params['originalInvoiceId'] as String?;
      if (originalInvoiceId == null || originalInvoiceId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_db552a'.tr(),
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

      // 1. جلب معلومات الفاتورة الأصلية للحصول على العميل
      final originalInvoice =
          await _salesReturnService.getSalesReturnWithDetails(
        originalInvoiceId,
        cashBoxId: cashBoxId,
      );

      String partyId;
      String? partyName;

      if (originalInvoice != null) {
        partyId = originalInvoice.partyId ?? '';
        partyName = originalInvoice.party?.displayName;
      } else {
        return {
          'success': false,
          'message': 'tr_local_081039'.tr(),
        };
      }

      if (partyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_3d69b9'.tr(),
        };
      }

      // 2. تجهيز الأصناف المرتجعة
      final items = <SalesReturnItemModel>[];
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

        final itemReason = itemData['reason'] as String?;

        // التحقق من المنتج
        final product = await _productService.getProductById(productId);
        if (product == null) {
          return {
            'success': false,
            'message': '❌ المنتج غير موجود: $productId',
          };
        }

        items.add(SalesReturnItemModel(
          returnId: '', // سيتم تعيينه لاحقاً
          productId: productId,
          productName: product.name,
          quantity: quantity,
          unitPrice: unitPrice,
          discountAmount: 0,
          taxAmount: 0,
          total: quantity * unitPrice,
          reason: itemReason,
          createdAt: DateTime.now(),
          product: product,
        ));
      }

      // 3. إنشاء المرتجع
      final salesReturn = await _salesReturnService.createSalesReturn(
        originalInvoiceId: originalInvoiceId,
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

      if (salesReturn == null) {
        return {
          'success': false,
          'message': 'tr_local_cbcebc'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_b4fb40'.tr(),
        'data': {
          'returnId': salesReturn.id,
          'returnNumber': salesReturn.returnNumber,
          'totalAmount': salesReturn.totalAmount,
          'itemsCount': items.length,
          'partyName': partyName ?? 'not_specified'.tr(),
          'originalInvoiceId': originalInvoiceId,
          'periodId': salesReturn.periodId,
          'cashBoxId': salesReturn.cashBoxId,
        },
        'command': 'create_sales_return',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء مرتجع المبيعات: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب مرتجعات المبيعات
  // ============================================================
  Future<Map<String, dynamic>> getReturns(Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'returns': []},
        };
      }

      final customerQuery = params['customer'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final branchId = params['branchId'] as String?;

      String? partyId;
      if (customerQuery != null && customerQuery.trim().isNotEmpty) {
        final resolution = await AIPartyResolver.resolve(
          service: _partyService,
          companyId: companyId,
          query: customerQuery,
          entityLabel: 'العميل',
          role: 'customer',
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

      List<SalesReturnModel> returns;
      if (fromDate != null && toDate != null) {
        returns = await _salesReturnService.getReturnsByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
          cashBoxId: cashBoxId,
          periodId: periodId,
        );
      } else if (partyId != null) {
        returns = await _salesReturnService.getReturnsByParty(
          companyId: companyId,
          partyId: partyId,
          cashBoxId: cashBoxId,
          periodId: periodId,
        );
      } else {
        returns = await _salesReturnService.getSalesReturns(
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
        'message': '✅ تم جلب ${returns.length} مرتجع مبيعات',
        'data': {
          'count': returns.length,
          'totalAmount': totalAmount,
          'returns': returns
              .map((r) => {
                    'id': r.id,
                    'number': r.returnNumber,
                    'date': r.returnDate.toString(),
                    'customer': r.party?.displayName ?? 'not_specified'.tr(),
                    'total': r.totalAmount,
                    'currency': r.currency,
                    'status': r.statusName,
                    'reason': r.reason,
                    'originalInvoiceId': r.originalInvoiceId,
                    'periodId': r.periodId,
                    'cashBoxId': r.cashBoxId,
                  })
              .toList(),
        },
        'command': 'get_sales_returns',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب مرتجعات المبيعات: $e',
        'data': {'returns': []},
      };
    }
  }

  // ============================================================
  // 📋 جلب مرتجع معين بالمعرف
  // ============================================================
  Future<Map<String, dynamic>> getReturnById(
      Map<String, dynamic> params) async {
    try {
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

      // ✅ استخدام الدالة الموجودة getSalesReturnWithDetails
      final returnData = await _salesReturnService.getSalesReturnWithDetails(
        returnId,
        cashBoxId: cashBoxId,
      );

      if (returnData == null) {
        return {
          'success': false,
          'message': 'tr_local_ad3f81'.tr(),
        };
      }

      // ✅ استخدام الدالة الصحيحة getSalesReturnItems
      List<Map<String, dynamic>> itemsList = [];
      try {
        final items = await _salesReturnService.getSalesReturnItems(returnId);
        itemsList = items
            .map((item) => {
                  'productId': item.productId,
                  'productName': item.productName,
                  'quantity': item.quantity,
                  'unitPrice': item.unitPrice,
                  'total': item.total,
                  'reason': item.reason,
                })
            .toList();
      } catch (e) {
        //if (kDebugMode) print('⚠️ Error fetching return items: $e');
      }

      return {
        'success': true,
        'message': 'tr_local_535801'.tr(),
        'data': {
          'id': returnData.id,
          'number': returnData.returnNumber,
          'date': returnData.returnDate.toString(),
          'customer': returnData.party?.displayName ?? 'not_specified'.tr(),
          'total': returnData.totalAmount,
          'currency': returnData.currency,
          'status': returnData.statusName,
          'reason': returnData.reason,
          'originalInvoiceId': returnData.originalInvoiceId,
          'items': itemsList,
          'periodId': returnData.periodId,
          'cashBoxId': returnData.cashBoxId,
        },
        'command': 'get_sales_return_by_id',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب مرتجع المبيعات: $e',
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات مرتجعات المبيعات
  // ============================================================
  Future<Map<String, dynamic>> getReturnStats(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      final stats = await _salesReturnService.getSalesReturnStats(
        companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );

      return {
        'success': true,
        'message': 'tr_local_a3e98a'.tr(),
        'data': stats,
        'command': 'get_sales_return_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب إحصائيات مرتجعات المبيعات: $e',
      };
    }
  }

  // ============================================================
  // 🗑️ حذف مرتجع مبيعات
  // ============================================================
  Future<Map<String, dynamic>> deleteReturn(Map<String, dynamic> params) async {
    try {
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

      // ✅ التحقق من وجود المرتجع أولاً
      final returnData = await _salesReturnService.getSalesReturnWithDetails(
        returnId,
      );

      if (returnData == null) {
        return {
          'success': false,
          'message': 'tr_local_ad3f81'.tr(),
        };
      }

      // ✅ حذف المرتجع (الدالة لا تستقبل companyId)
      final success = await _salesReturnService.deleteSalesReturn(
        returnId,
      );

      if (!success) {
        return {
          'success': false,
          'message': 'tr_local_767c9a'.tr(),
        };
      }

      return {
        'success': true,
        'message': '✅ تم حذف مرتجع المبيعات "${returnData.returnNumber}" بنجاح',
        'data': {
          'returnId': returnId,
          'returnNumber': returnData.returnNumber,
        },
        'command': 'delete_sales_return',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في حذف مرتجع المبيعات: $e',
      };
    }
  }
}
