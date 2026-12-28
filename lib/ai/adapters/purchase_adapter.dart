// lib/ai/adapters/purchase_adapter.dart

import '../utils/party_resolver.dart';
import '../utils/product_resolver.dart';
import '../utils/warehouse_resolver.dart';
import '../../services/purchase_service.dart';
import '../../services/party_service.dart';
import '../../services/product_service.dart';
import '../../services/period_service.dart';
import '../../services/currency_service.dart';
import '../../services/warehouse_service.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_item_model.dart';
import '../../models/party_model.dart';
import '../../models/product_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة المشتريات
class PurchaseAdapter {
  final PurchaseService _purchaseService;
  final PartyService _partyService;
  final ProductService _productService;
  final CurrencyService _currencyService;
  final WarehouseService _warehouseService;

  PurchaseAdapter({
    PurchaseService? purchaseService,
    PartyService? partyService,
    ProductService? productService,
    PeriodService? periodService,
    CurrencyService? currencyService,
    WarehouseService? warehouseService,
  })  : _purchaseService = purchaseService ?? PurchaseService(),
        _partyService = partyService ?? PartyService(),
        _productService = productService ?? ProductService(),
        _currencyService = currencyService ?? CurrencyService(),
        _warehouseService = warehouseService ?? WarehouseService();

  // ============================================================
  // 📄 إنشاء فاتورة شراء
  // ============================================================
  Future<Map<String, dynamic>> createPurchase(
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

      final requestedWarehouseId = params['warehouseId'] as String?;
      final warehouseName = params['warehouseName'] as String?;
      final warehouseResolution = await AIWarehouseResolver.resolve(
        service: _warehouseService,
        companyId: companyId,
        branchId: branchId,
        query: warehouseName,
        warehouseId: requestedWarehouseId,
      );
      if (!warehouseResolution.success) {
        return {
          'success': false,
          'message': warehouseResolution.error,
          'data': {'candidates': warehouseResolution.candidates},
        };
      }
      final warehouseId = warehouseResolution.id!;

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_92ba21'.tr(),
        };
      }

      final supplierQuery = params['supplier'] as String?;
      if (supplierQuery == null || supplierQuery.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_800f0a'.tr(),
        };
      }

      final itemsData = params['items'] as List?;
      if (itemsData == null || itemsData.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7a8178'.tr(),
        };
      }

      final invoiceDate = params['invoiceDate'] as DateTime? ?? DateTime.now();
      final discountPercent =
          (params['discountPercent'] as num?)?.toDouble() ?? 0;
      final paymentMethod = params['paymentMethod'] as String? ?? 'credit';
      final paidAmount = (params['paidAmount'] as num?)?.toDouble() ?? 0;
      if (discountPercent < 0 || discountPercent > 100 || paidAmount < 0) {
        return {
          'success': false,
          'message': 'نسبة الخصم يجب أن تكون بين 0 و100، والمبلغ المدفوع لا يمكن أن يكون سالباً.',
        };
      }
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      if (baseCurrency == null || baseCurrency.code.trim().isEmpty) {
        return {
          'success': false,
          'message': 'لم يتم ضبط العملة الأساسية للشركة؛ أوقفنا إنشاء فاتورة الشراء لتجنب تسجيل مبلغ بعملة خاطئة.',
        };
      }
      final requestedCurrency = params['currency'] as String?;
      final currency = requestedCurrency == null ||
              requestedCurrency.trim().isEmpty
          ? baseCurrency.code
          : requestedCurrency.trim().toUpperCase();
      final transactionCurrency = currency == baseCurrency.code
          ? baseCurrency
          : await _currencyService.getCurrencyByCode(currency);
      if (transactionCurrency == null) {
        return {
          'success': false,
          'message': 'العملة $currency غير معرفة أو غير متاحة للشركة.',
        };
      }
      final exchangeRate = currency == baseCurrency.code
          ? 1.0
          : await _currencyService.getExchangeRateValue(
              fromCurrencyCode: baseCurrency.code,
              toCurrencyCode: currency,
              companyId: companyId,
              date: invoiceDate,
            );
      if (exchangeRate == null || exchangeRate <= 0) {
        return {
          'success': false,
          'message': 'لا يوجد سعر صرف صالح من ${baseCurrency.code} إلى $currency؛ لم يتم إنشاء فاتورة الشراء.',
        };
      }
      final dueDate = params['dueDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final notes = params['notes'] as String?;

      // 1. التحقق من المورد الموجود دون إنشاء جهة ضمنياً
      final supplier = await _resolveSupplier(companyId, supplierQuery);

      // 2. تجهيز الأصناف
      final items = <PurchaseItemModel>[];
      for (final itemData in itemsData) {
        final productQuery = itemData['product'] as String?;
        if (productQuery == null || productQuery.isEmpty) {
          return {
            'success': false,
            'message': 'tr_local_5884a2'.tr(),
          };
        }

        final quantity = (itemData['quantity'] as num?)?.toDouble();
        if (quantity == null || quantity <= 0) {
          return {
            'success': false,
            'message': 'tr_local_966f6f'.tr(),
          };
        }

        final unitPrice = (itemData['unitPrice'] as num?)?.toDouble();
        if (unitPrice == null || unitPrice < 0) {
          return {
            'success': false,
            'message': '❌ سعر الوحدة مطلوب للمنتج $productQuery',
          };
        }

        final product = await _getProduct(companyId, productQuery);
        if (product == null) {
          return {
            'success': false,
            'message': '❌ المنتج غير موجود: $productQuery',
          };
        }

        items.add(PurchaseItemModel(
          purchaseId: '', // سيتم تعيينه لاحقاً
          productId: product.id,
          productName: product.name,
          quantity: quantity,
          unitPrice: unitPrice,
          discountPercent: 0,
          taxRate: 0,
          total: quantity * unitPrice,
          createdAt: DateTime.now(),
        ));
      }

      // 3. إنشاء الفاتورة
      final estimatedGross =
          items.fold<double>(0, (total, item) => total + item.total);
      final estimatedNet =
          estimatedGross * (1 - (discountPercent / 100));
      if (paymentMethod != 'credit' && paidAmount <= 0) {
        return {
          'success': false,
          'message': 'حدّد المبلغ المدفوع عند اختيار طريقة دفع غير آجلة.',
        };
      }
      if (paidAmount > estimatedNet + 0.000001) {
        return {
          'success': false,
          'message': 'المبلغ المدفوع يتجاوز صافي قيمة فاتورة الشراء.',
        };
      }
      final paymentStatus = paidAmount <= 0
          ? PurchaseModel.paymentUnpaid
          : paidAmount + 0.000001 >= estimatedNet
              ? PurchaseModel.paymentPaid
              : PurchaseModel.paymentPartial;
      final purchase = await _purchaseService.createPurchase(
        partyId: supplier.id!,
        branchId: branchId,
        warehouseId: warehouseId,
        date: invoiceDate,
        dueDate: dueDate,
        items: items,
        discountPercent: discountPercent,
        taxRate: 0,
        bonusPercent: 0,
        bonusAmount: 0,
        currency: currency,
        exchangeRate: exchangeRate,
        paymentMethod: paymentMethod,
        paidAmount: paidAmount,
        paymentStatus: paymentStatus,
        notes: notes,
        companyId: companyId,
        userId: userId,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );

      if (purchase == null) {
        return {
          'success': false,
          'message': 'tr_local_d36e11'.tr(),
        };
      }

      // ✅ حساب netAmount = totalAmount - discountAmount
      final netAmount = purchase.totalAmount - purchase.discountAmount;

      return {
        'success': true,
        'message': 'tr_local_cc7070'.tr(),
        'data': {
          'purchaseId': purchase.id,
          'purchaseNumber': purchase.purchaseNumber,
          'totalAmount': purchase.totalAmount,
          'netAmount': netAmount,
          'taxAmount': purchase.taxAmount,
          'discountAmount': purchase.discountAmount,
          'currency': purchase.currency,
          'paymentMethod': purchase.paymentMethod,
          'paymentStatus': purchase.paymentStatus,
          'supplierName': supplier.displayName,
          'supplierCode': supplier.code,
          'itemsCount': items.length,
          'periodId': purchase.periodId,
          'cashBoxId': purchase.cashBoxId,
        },
        'command': 'create_purchase',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء فاتورة الشراء: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب فواتير الشراء
  // ============================================================
  Future<Map<String, dynamic>> getPurchases(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'purchases': []},
        };
      }

      final supplierQuery = params['supplier'] as String?;
      final limit = params['limit'] as int? ?? 20;
      final status = params['status'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final branchId = params['branchId'] as String?;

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
            'data': {'candidates': resolution.candidates},
          };
        }
        partyId = resolution.id;
      }

      List<PurchaseModel> purchases;

      if (fromDate != null && toDate != null) {
        purchases = await _purchaseService.getPurchasesByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      } else if (partyId != null) {
        purchases = await _purchaseService.getPurchasesByParty(
          companyId: companyId,
          partyId: partyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      } else {
        purchases = await _purchaseService.getPurchases(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      }
      if (partyId != null) {
        purchases = purchases.where((purchase) => purchase.partyId == partyId).toList();
      }

      // تطبيق الفلتر حسب الحالة
      if (status != null) {
        purchases = purchases.where((p) => p.paymentStatus == status).toList();
      }

      // تطبيق الحد
      if (purchases.length > limit) {
        purchases = purchases.take(limit).toList();
      }

      // حساب الإجماليات
      double totalAmount = 0;
      double totalPaid = 0;
      double totalRemaining = 0;
      for (final p in purchases) {
        totalAmount += p.totalAmount;
        totalPaid += p.paidAmount;
        totalRemaining += p.remainingAmount;
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${purchases.length} فاتورة شراء',
        'data': {
          'count': purchases.length,
          'totalAmount': totalAmount,
          'totalPaid': totalPaid,
          'totalRemaining': totalRemaining,
          'purchases': purchases
              .map((p) => {
                    'id': p.id,
                    'number': p.purchaseNumber,
                    'date': p.date.toString(),
                    'supplier': p.party?.displayName ?? 'not_specified'.tr(),
                    'total': p.totalAmount,
                    'net': p.totalAmount - p.discountAmount,
                    'tax': p.taxAmount,
                    'discount': p.discountAmount,
                    'currency': p.currency,
                    'paymentStatus': p.paymentStatus,
                    'paymentMethod': p.paymentMethod,
                    'paidAmount': p.paidAmount,
                    'remainingAmount': p.remainingAmount,
                    'dueDate': p.dueDate?.toString(),
                    'periodId': p.periodId,
                    'cashBoxId': p.cashBoxId,
                  })
              .toList(),
        },
        'command': 'get_purchases',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب فواتير الشراء: $e',
        'data': {'purchases': []},
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات المشتريات
  // ============================================================
  Future<Map<String, dynamic>> getPurchaseStats(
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

      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final supplierQuery = params['supplier'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final branchId = params['branchId'] as String?;

      List<PurchaseModel> purchases;

      if (fromDate != null && toDate != null) {
        purchases = await _purchaseService.getPurchasesByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      } else {
        purchases = await _purchaseService.getPurchases(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      }

      // تصفية حسب المورد
      if (supplierQuery != null && supplierQuery.isNotEmpty) {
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
            'data': {'candidates': resolution.candidates},
          };
        }
        final resolvedPartyId = resolution.id;
        purchases = purchases
            .where((purchase) => purchase.partyId == resolvedPartyId)
            .toList();
      }

      double totalPurchases = 0;
      double totalPaid = 0;
      double totalRemaining = 0;
      double totalTax = 0;
      int totalCount = 0;

      for (final p in purchases) {
        if (p.status == PurchaseModel.statusConfirmed ||
            p.status == PurchaseModel.statusCompleted) {
          totalPurchases += p.totalAmount;
          totalPaid += p.paidAmount;
          totalRemaining += p.remainingAmount;
          totalTax += p.taxAmount;
          totalCount++;
        }
      }

      return {
        'success': true,
        'message': 'tr_local_1514d8'.tr(),
        'data': {
          'totalPurchases': purchases.length,
          'confirmedPurchases': totalCount,
          'totalAmount': totalPurchases,
          'totalPaid': totalPaid,
          'totalRemaining': totalRemaining,
          'totalTax': totalTax,
          'averagePurchase': totalCount > 0 ? totalPurchases / totalCount : 0,
          'periodId': periodId,
          'cashBoxId': cashBoxId,
        },
        'command': 'get_purchase_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب إحصائيات المشتريات: $e',
      };
    }
  }

  // ============================================================
  // 📄 جلب فاتورة شراء محددة
  // ============================================================
  Future<Map<String, dynamic>> getPurchaseById(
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

      final purchaseId = params['purchaseId'] as String?;
      if (purchaseId == null || purchaseId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1a28ae'.tr(),
        };
      }

      final cashBoxId = params['cashBoxId'] as String?;

      final purchase = await _purchaseService.getPurchaseWithDetails(
        purchaseId,
        cashBoxId: cashBoxId,
      );

      if (purchase == null) {
        return {
          'success': false,
          'message': 'tr_local_a84cc7'.tr(),
        };
      }

      // جلب تفاصيل الفاتورة
      final items = await _purchaseService.getPurchaseItems(purchaseId);

      return {
        'success': true,
        'message': 'tr_local_f4f4e2'.tr(),
        'data': {
          'id': purchase.id,
          'number': purchase.purchaseNumber,
          'date': purchase.date.toString(),
          'supplier': purchase.party?.displayName ?? 'not_specified'.tr(),
          'supplierId': purchase.partyId,
          'subtotal': purchase.subtotal,
          'discountPercent': purchase.discountPercent,
          'discountAmount': purchase.discountAmount,
          'taxRate': purchase.taxRate,
          'taxAmount': purchase.taxAmount,
          'totalAmount': purchase.totalAmount,
          'netAmount': purchase.totalAmount - purchase.discountAmount,
          'currency': purchase.currency,
          'paymentMethod': purchase.paymentMethod,
          'paymentStatus': purchase.paymentStatus,
          'paidAmount': purchase.paidAmount,
          'remainingAmount': purchase.remainingAmount,
          'dueDate': purchase.dueDate?.toString(),
          'periodId': purchase.periodId,
          'cashBoxId': purchase.cashBoxId,
          'items': items
              .map((item) => ({
                    'productId': item.productId,
                    'productName': item.productName,
                    'quantity': item.quantity,
                    'unitPrice': item.unitPrice,
                    'discountPercent': item.discountPercent,
                    'discountAmount': item.discountAmount,
                    'taxRate': item.taxRate,
                    'taxAmount': item.taxAmount,
                    'total': item.total,
                  }))
              .toList(),
        },
        'command': 'get_purchase_by_id',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب فاتورة الشراء: $e',
      };
    }
  }

  // ============================================================
  // 🏭 دوال مساعدة
  // ============================================================
  Future<PartyModel> _resolveSupplier(
    String companyId,
    String? query,
  ) async {
    if (query == null || query.trim().isEmpty) {
      throw StateError('اسم المورد مطلوب لإنشاء فاتورة الشراء.');
    }
    final resolution = await AIPartyResolver.resolve(
      service: _partyService,
      companyId: companyId,
      query: query,
      entityLabel: 'المورد',
      role: 'supplier',
    );
    if (!resolution.success) {
      throw StateError(resolution.error ?? 'تعذر تحديد المورد.');
    }
    return resolution.party!;
  }

  Future<ProductModel?> _getProduct(String companyId, String query) async {
    final resolution = await AIProductResolver.resolve(
      service: _productService,
      companyId: companyId,
      query: query,
    );
    if (!resolution.success) {
      if (resolution.candidates.isNotEmpty) {
        throw StateError(resolution.error ?? 'اسم المنتج غير محدد.');
      }
      return null;
    }
    return resolution.product;
  }

}
