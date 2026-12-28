// lib/ai/adapters/inventory_report_adapter.dart

import '../../services/inventory_report_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/product_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة تقارير المخزون
class InventoryReportAdapter {
  final InventoryReportService _inventoryReportService;

  InventoryReportAdapter({
    InventoryReportService? inventoryReportService,
    WarehouseService? warehouseService,
    ProductService? productService,
  })  : _inventoryReportService =
            inventoryReportService ?? InventoryReportService();

  // ============================================================
  // 📊 تقرير المخزون العام
  // ============================================================
  Future<Map<String, dynamic>> getInventoryReport(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'items': [], 'summary': {}},
        };
      }

      final warehouseId = params['warehouseId'] as String?;
      final category = params['category'] as String?;
      final includeZeroStock = params['includeZeroStock'] as bool? ?? false;
      final periodId = params['periodId'] as String?;
      final targetCurrency = params['currency'] as String?;
      final branchId = params['branchId'] as String?;

      final result = await _inventoryReportService.getInventoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        category: category,
        includeZeroStock: includeZeroStock,
        periodId: periodId,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );

      // ✅ التأكد من أن النتيجة تحتوي على البيانات المطلوبة
      if (result['success'] == false) {
        return result;
      }

      // ✅ إضافة معلومات إضافية
      final summary = result['data']?['summary'] ?? {};

      return {
        'success': true,
        'message': 'tr_local_a9eaa4'.tr(),
        'data': {
          'items': result['data']?['items'] ?? [],
          'summary': {
            'totalItems': summary['total_items'] ?? 0,
            'totalValue': summary['total_value'] ?? 0,
            'lowStockItems': summary['low_stock_items'] ?? 0,
            'outOfStockItems': summary['out_of_stock_items'] ?? 0,
            'currency': targetCurrency ?? 'YER',
          },
          'filters': {
            'warehouseId': warehouseId,
            'category': category,
            'includeZeroStock': includeZeroStock,
            'periodId': periodId,
          },
        },
        'command': 'get_inventory_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المخزون: $e',
        'data': {'items': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المخزون حسب الفئة
  // ============================================================
  Future<Map<String, dynamic>> getInventoryByCategory(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'categories': [], 'total_categories': 0},
        };
      }

      final warehouseId = params['warehouseId'] as String?;
      final periodId = params['periodId'] as String?;
      final targetCurrency = params['currency'] as String?;
      final branchId = params['branchId'] as String?;

      final result = await _inventoryReportService.getInventoryByCategory(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );
      if (result['success'] != true) return result;

      // ✅ حساب الإجماليات
      final categories = result['data']?['categories'] ?? [];
      double totalValue = 0;
      int totalItems = 0;

      for (final category in categories) {
        totalValue += (category['total_value'] as double?) ?? 0;
        totalItems += (category['total_items'] as int?) ?? 0;
      }

      return {
        'success': true,
        'message': 'tr_local_d4a7c7'.tr(),
        'data': {
          'categories': categories,
          'total_categories': categories.length,
          'total_items': totalItems,
          'total_value': totalValue,
          'currency': targetCurrency ?? 'YER',
        },
        'command': 'get_inventory_by_category',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المخزون حسب الفئة: $e',
        'data': {'categories': [], 'total_categories': 0},
      };
    }
  }

  // ============================================================
  // 📊 تقرير حركات المخزون
  // ============================================================
  Future<Map<String, dynamic>> getInventoryMovements(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'movements': [], 'summary': {}},
        };
      }

      final productId = params['productId'] as String?;
      final warehouseId = params['warehouseId'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final limit = params['limit'] as int? ?? 100;
      final branchId = params['branchId'] as String?;

      final result = await _inventoryReportService.getInventoryMovementsReport(
        companyId: companyId,
        productId: productId,
        warehouseId: warehouseId,
        startDate: fromDate,
        endDate: toDate,
        periodId: periodId,
        branchId: branchId,
        limit: limit,
      );
      if (result['success'] != true) return result;

      // ✅ حساب الإجماليات
      final movements = result['data']?['movements'] ?? [];
      double totalIn = 0;
      double totalOut = 0;

      for (final movement in movements) {
        final quantity = (movement['quantity'] as double?) ?? 0;
        if ((movement['type'] as String?) == 'in') {
          totalIn += quantity;
        } else {
          totalOut += quantity;
        }
      }

      return {
        'success': true,
        'message': 'tr_local_458364'.tr(),
        'data': {
          'movements': movements,
          'summary': {
            'total_movements': movements.length,
            'total_in': totalIn,
            'total_out': totalOut,
            'net_change': totalIn - totalOut,
          },
          'filters': {
            'productId': productId,
            'warehouseId': warehouseId,
            'fromDate': fromDate?.toString(),
            'toDate': toDate?.toString(),
            'limit': limit,
          },
        },
        'command': 'get_inventory_movements',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير حركات المخزون: $e',
        'data': {'movements': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المنتجات منخفضة المخزون
  // ============================================================
  Future<Map<String, dynamic>> getLowStockReport(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'items': [], 'summary': {}},
        };
      }

      final warehouseId = params['warehouseId'] as String?;
      final periodId = params['periodId'] as String?;
      final targetCurrency = params['currency'] as String?;
      final branchId = params['branchId'] as String?;

      final result = await _inventoryReportService.getLowStockReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );
      if (result['success'] != true) return result;

      // ✅ حساب الإجماليات
      final items = result['data']?['items'] ?? [];
      int lowStockCount = 0;
      int outOfStockCount = 0;

      for (final item in items) {
        final quantity = (item['quantity'] as double?) ?? 0;
        final minStock = (item['min_stock'] as double?) ?? 0;
        if (quantity <= 0) {
          outOfStockCount++;
        } else if (quantity < minStock) {
          lowStockCount++;
        }
      }

      return {
        'success': true,
        'message': 'tr_local_a489c4'.tr(),
        'data': {
          'items': items,
          'summary': {
            'total_items': items.length,
            'low_stock_items': lowStockCount,
            'out_of_stock_items': outOfStockCount,
            'currency': targetCurrency ?? 'YER',
          },
        },
        'command': 'get_low_stock_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المنتجات منخفضة المخزون: $e',
        'data': {'items': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقييم المخزون
  // ============================================================
  Future<Map<String, dynamic>> getInventoryValuation(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'valuation': {}, 'items': []},
        };
      }

      final warehouseId = params['warehouseId'] as String?;
      final category = params['category'] as String?;
      final periodId = params['periodId'] as String?;
      final targetCurrency = params['currency'] as String?;
      final branchId = params['branchId'] as String?;

      final result = await _inventoryReportService.getInventoryValuation(
        companyId: companyId,
        warehouseId: warehouseId,
        category: category,
        periodId: periodId,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );
      if (result['success'] != true) return result;

      return {
        'success': true,
        'message': 'tr_local_20f194'.tr(),
        'data': {
          'valuation': result['data']?['valuation'] ?? {},
          'items': result['data']?['items'] ?? [],
          'currency': targetCurrency ?? 'YER',
        },
        'command': 'get_inventory_valuation',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقييم المخزون: $e',
        'data': {'valuation': {}, 'items': []},
      };
    }
  }

  // ============================================================
  // 📊 ملخص المخزون السريع
  // ============================================================
  Future<Map<String, dynamic>> getInventoryQuickSummary(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {},
        };
      }

      final warehouseId = params['warehouseId'] as String?;
      final periodId = params['periodId'] as String?;
      final branchId = params['branchId'] as String?;

      final result = await _inventoryReportService.getInventoryQuickSummary(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        branchId: branchId,
      );
      if (result['success'] != true) return result;

      return {
        'success': true,
        'message': 'tr_local_696511'.tr(),
        'data': result['data'] ?? {},
        'command': 'get_inventory_quick_summary',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في ملخص المخزون السريع: $e',
        'data': {},
      };
    }
  }
}
