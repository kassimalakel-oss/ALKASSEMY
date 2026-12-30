// lib/services/inventory_report_service.dart

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/warehouse_model.dart';
import 'product_service.dart';
import 'warehouse_service.dart';
import 'stock_movement_service.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// خدمة تقارير المخزون المتقدمة
class InventoryReportService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final ProductService _productService = ProductService();
  final WarehouseService _warehouseService = WarehouseService();
  final StockMovementService _stockMovementService = StockMovementService();
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // ============================================================
  // 📊 تقرير المخزون العام (جميع المنتجات والمخازن)
  // ============================================================
  Future<Map<String, dynamic>> getInventoryReport({
    required String companyId,
    String? warehouseId,
    String? category,
    bool includeZeroStock = false,
    String? periodId,
    String? targetCurrencyCode,
    String? branchId,
  }) async {
    try {
      // جلب العملة الأساسية
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'YER';
      final targetCurrency = targetCurrencyCode ?? baseCurrencyCode;

      // جلب جميع المنتجات
      final products = await _productService.getProducts(
        companyId,
        branchId: branchId,
      );

      // تصفية حسب الفئة
      var filteredProducts = products;
      if (category != null && category.isNotEmpty) {
        filteredProducts =
            products.where((p) => p.category == category).toList();
      }

      // جلب المخازن
      List<WarehouseModel> warehouses;
      if (warehouseId != null && warehouseId.isNotEmpty) {
        final warehouse = await _warehouseService.getWarehouseById(warehouseId);
        warehouses = warehouse != null &&
                warehouse.companyId == companyId &&
                (branchId == null ||
                    warehouse.branchId == null ||
                    warehouse.branchId == branchId)
            ? [warehouse]
            : [];
      } else if (branchId != null && branchId.isNotEmpty) {
        final companyWarehouses = await _warehouseService.getWarehouses(companyId);
        warehouses = companyWarehouses
            .where((warehouse) =>
                warehouse.branchId == null || warehouse.branchId == branchId)
            .toList();
      } else {
        warehouses = await _warehouseService.getWarehouses(companyId);
      }

      // Evaluate each real warehouse position; unknown cost must not be presented as zero.
      final List<Map<String, dynamic>> reportItems = [];
      double totalStockValue = 0;
      double totalSalesValue = 0;
      double totalExpectedProfit = 0;
      int totalItems = 0;
      int lowStockItems = 0;
      int outOfStockItems = 0;
      int unvaluedStockPositions = 0;

      double? targetRate;
      if (baseCurrencyCode != targetCurrency) {
        targetRate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: baseCurrencyCode,
          toCurrencyCode: targetCurrency,
          companyId: companyId,
        );
        if (targetRate == null || !targetRate.isFinite || targetRate <= 0) {
          throw StateError('لا يوجد سعر صرف موثوق لتحويل تقرير المخزون إلى $targetCurrency');
        }
      }

      for (final product in filteredProducts) {
        for (final warehouse in warehouses) {
          final stockData = await _getCurrentWarehouseStock(
            productId: product.id!,
            warehouseId: warehouse.id!,
            periodId: periodId,
          );
          final currentQty = (stockData['quantity'] as num?)?.toDouble() ?? 0.0;
          if (!includeZeroStock && currentQty == 0) continue;

          final costReliable = stockData['costReliable'] == true;
          final baseUnitCost = costReliable
              ? (stockData['unitCost'] as num).toDouble()
              : null;
          final baseSalePrice = (stockData['salePrice'] as num?)?.toDouble() ?? 0.0;
          final unitCostInTarget = baseUnitCost == null
              ? null
              : baseUnitCost * (targetRate ?? 1.0);
          final salePriceInTarget = baseSalePrice * (targetRate ?? 1.0);
          final totalCostInTarget = unitCostInTarget == null
              ? null
              : currentQty * unitCostInTarget;
          final totalSaleValueInTarget = currentQty * salePriceInTarget;
          final expectedProfitInTarget = totalCostInTarget == null
              ? null
              : totalSaleValueInTarget - totalCostInTarget;

          final isLowStock = currentQty <= product.minQuantity && currentQty > 0;
          final isOutOfStock = currentQty <= 0;
          reportItems.add({
            'product_id': product.id,
            'product_code': product.code,
            'product_name': product.displayName,
            'product_category': product.category ?? 'tr_local_fbbd3c'.tr(),
            'product_unit': product.unit,
            'warehouse_id': warehouse.id,
            'warehouse_name': warehouse.name,
            'quantity': currentQty,
            'unit_cost': unitCostInTarget,
            'cost_reliable': costReliable,
            'sale_price': salePriceInTarget,
            'total_cost': totalCostInTarget,
            'total_sales_value': totalSaleValueInTarget,
            'expected_profit': expectedProfitInTarget,
            'min_quantity': product.minQuantity,
            'is_low_stock': isLowStock,
            'is_out_of_stock': isOutOfStock,
            'stock_status': isOutOfStock
                ? 'نفذ'
                : (isLowStock ? 'منخفض' : '_pdf_dynamic_label_0313'.tr()),
            'last_updated': stockData['lastUpdated'],
          });

          if (currentQty > 0) {
            totalItems++;
            totalSalesValue += totalSaleValueInTarget;
            if (totalCostInTarget == null || expectedProfitInTarget == null) {
              unvaluedStockPositions++;
            } else {
              totalStockValue += totalCostInTarget;
              totalExpectedProfit += expectedProfitInTarget;
            }
          }
          if (isLowStock) lowStockItems++;
          if (isOutOfStock) outOfStockItems++;
        }
      }

      // الحصول على رمز العملة
      final currency = await _currencyService.getCurrencyByCode(targetCurrency);
      final currencySymbol = currency?.symbol ?? targetCurrency;

      return {
        'success': true,
        'message': 'tr_local_d827e8'.tr(),
        'data': {
          'items': reportItems,
          'summary': {
            'total_items': totalItems,
            'low_stock_items': lowStockItems,
            'out_of_stock_items': outOfStockItems,
            'total_stock_value': totalStockValue,
            'total_sales_value': totalSalesValue,
            'total_expected_profit': totalExpectedProfit,
            'unvalued_stock_positions': unvaluedStockPositions,
            'profit_margin': totalStockValue > 0
                ? (totalExpectedProfit / totalStockValue) * 100
                : 0,
            'currency_code': targetCurrency,
            'currency_symbol': currencySymbol,
            'base_currency_code': baseCurrencyCode,
          },
          'filters': {
            'warehouse_id': warehouseId,
            'category': category,
            'include_zero_stock': includeZeroStock,
            'period_id': periodId,
          },
        },
        'command': 'get_inventory_report',
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting inventory report: $e');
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
  Future<Map<String, dynamic>> getInventoryByCategory({
    required String companyId,
    String? warehouseId,
    String? periodId,
    String? targetCurrencyCode,
    String? branchId,
  }) async {
    try {
      final report = await getInventoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        includeZeroStock: false,
        periodId: periodId,
        targetCurrencyCode: targetCurrencyCode,
        branchId: branchId,
      );

      if (!report['success']) return report;

      final items = report['data']['items'] as List<Map<String, dynamic>>;
      final Map<String, Map<String, dynamic>> categorySummary = {};

      for (final item in items) {
        final category = item['product_category'] ?? 'tr_local_fbbd3c';
        if (!categorySummary.containsKey(category)) {
          categorySummary[category] = {
            'category': category,
            'total_products': 0,
            'total_quantity': 0.0,
            'total_cost': 0.0,
            'total_sales_value': 0.0,
            'total_expected_profit': 0.0,
            'low_stock': 0,
            'out_of_stock': 0,
            'products': [],
          };
        }

        final summary = categorySummary[category]!;
        summary['total_products'] = summary['total_products'] + 1;
        summary['total_quantity'] =
            summary['total_quantity'] + (item['quantity'] as num).toDouble();
        summary['total_cost'] =
            summary['total_cost'] + (item['total_cost'] as num).toDouble();
        summary['total_sales_value'] = summary['total_sales_value'] +
            (item['total_sales_value'] as num).toDouble();
        summary['total_expected_profit'] = summary['total_expected_profit'] +
            (item['expected_profit'] as num).toDouble();
        if (item['is_low_stock'] == true) {
          summary['low_stock'] = summary['low_stock'] + 1;
        }
        if (item['is_out_of_stock'] == true) {
          summary['out_of_stock'] = summary['out_of_stock'] + 1;
        }
        summary['products'].add(item);
      }

      // ترتيب الفئات حسب القيمة
      final sortedCategories = categorySummary.values.toList()
        ..sort((a, b) =>
            (b['total_cost'] as num).compareTo(a['total_cost'] as num));

      return {
        'success': true,
        'message': 'tr_local_d4a7c7'.tr(),
        'data': {
          'categories': sortedCategories,
          'total_categories': sortedCategories.length,
        },
        'command': 'get_inventory_by_category',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المخزون حسب الفئة: $e',
      };
    }
  }

  // ============================================================
  // 📊 تقرير حركات المخزون
  // ============================================================
  Future<Map<String, dynamic>> getInventoryMovementsReport({
    required String companyId,
    String? productId,
    String? warehouseId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? branchId,
    int limit = 100,
  }) async {
    try {
      List<dynamic> movements;

      if (productId != null && productId.isNotEmpty) {
        // حركات منتج محدد
        movements = await _stockMovementService.getProductMovements(
          productId,
          periodId: periodId,
        );
      } else if (warehouseId != null && warehouseId.isNotEmpty) {
        // حركات مخزن محدد
        movements = await _stockMovementService.getWarehouseMovements(
          warehouseId: warehouseId,
          companyId: companyId,
          periodId: periodId,
        );
      } else if (startDate != null && endDate != null) {
        // حركات حسب الفترة الزمنية
        movements = await _stockMovementService.getMovementsByDateRange(
          companyId: companyId,
          startDate: startDate,
          endDate: endDate,
          periodId: periodId,
        );
      } else {
        // جميع الحركات
        movements = await _stockMovementService.getStockMovements(companyId);
      }

      if (branchId != null && branchId.isNotEmpty) {
        final companyWarehouses = await _warehouseService.getWarehouses(companyId);
        final branchWarehouses = companyWarehouses
            .where((warehouse) =>
                warehouse.branchId == null || warehouse.branchId == branchId)
            .toList();
        final warehouseIds = branchWarehouses
            .map((warehouse) => warehouse.id)
            .whereType<String>()
            .toSet();
        movements = movements
            .where((movement) => warehouseIds.contains(movement.warehouseId))
            .toList();
      }

      // تطبيق الحد
      if (movements.length > limit) {
        movements = movements.take(limit).toList();
      }

      // تجميع الإحصائيات
      double totalIn = 0;
      double totalOut = 0;
      double totalValue = 0;
      final Map<String, int> movementTypeCount = {};

      for (final movement in movements) {
        if (movement.isIncoming) {
          totalIn += movement.quantity;
        } else {
          totalOut += movement.quantity;
        }
        totalValue += movement.quantity * (movement.unitCost ?? 0);

        final type = movement.movementType ?? 'unknown';
        movementTypeCount[type] = (movementTypeCount[type] ?? 0) + 1;
      }

      return {
        'success': true,
        'message': 'tr_local_458364'.tr(),
        'data': {
          'movements': movements
              .map((m) => {
                    'id': m.id,
                    'movement_number': m.movementNumber,
                    'date': m.createdAt.toString(),
                    'type': m.movementType,
                    'type_name': m.movementTypeName,
                    'product_name':
                        m.product?.displayName ?? m.productName ?? 'not_specified'.tr(),
                    'product_code': m.product?.code ?? '',
                    'warehouse_name': m.warehouse?.name ?? 'not_specified'.tr(),
                    'quantity': m.quantity,
                    'unit_cost': m.unitCost ?? 0,
                    'is_incoming': m.isIncoming,
                    'reference_type': m.referenceType ?? '',
                    'reference_id': m.referenceId ?? '',
                    'notes': m.notes ?? '',
                    'period_id': m.periodId,
                  })
              .toList(),
          'summary': {
            'total_movements': movements.length,
            'total_in': totalIn,
            'total_out': totalOut,
            'net_change': totalIn - totalOut,
            'total_value': totalValue,
            'movement_types': movementTypeCount,
          },
          'filters': {
            'product_id': productId,
            'warehouse_id': warehouseId,
            'start_date': startDate?.toString(),
            'end_date': endDate?.toString(),
            'period_id': periodId,
            'limit': limit,
          },
        },
        'command': 'get_inventory_movements',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير حركات المخزون: $e',
      };
    }
  }

  // ============================================================
  // 📊 تقرير المنتجات منخفضة المخزون
  // ============================================================
  Future<Map<String, dynamic>> getLowStockReport({
    required String companyId,
    String? warehouseId,
    String? periodId,
    String? targetCurrencyCode,
    String? branchId,
  }) async {
    try {
      final report = await getInventoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        targetCurrencyCode: targetCurrencyCode,
        includeZeroStock: true,
        branchId: branchId,
      );
      if (report['success'] != true) return report;

      final data = Map<String, dynamic>.from(report['data'] as Map);
      final allItems = (data['items'] as List).cast<Map<String, dynamic>>();
      final items = allItems
          .where((item) =>
              item['is_low_stock'] == true || item['is_out_of_stock'] == true)
          .toList();

      double totalSalesValue = 0;
      double knownCost = 0;
      double knownExpectedProfit = 0;
      var unvaluedPositions = 0;
      for (final item in items) {
        totalSalesValue += (item['total_sales_value'] as num?)?.toDouble() ?? 0;
        final cost = (item['total_cost'] as num?)?.toDouble();
        final profit = (item['expected_profit'] as num?)?.toDouble();
        if (cost == null || profit == null) {
          unvaluedPositions++;
        } else {
          knownCost += cost;
          knownExpectedProfit += profit;
        }
      }

      return {
        'success': true,
        'message': 'تم جلب المنتجات منخفضة المخزون حسب الفرع والمخزن المحددين.',
        'data': {
          'items': items,
          'summary': {
            'total_products': items.length,
            'total_cost_known': knownCost,
            'total_sales_value': totalSalesValue,
            'expected_profit_known': knownExpectedProfit,
            'unvalued_positions': unvaluedPositions,
            'currency_code': data['summary']?['currency_code'],
            'currency_symbol': data['summary']?['currency_symbol'],
          },
          'filters': {
            'warehouse_id': warehouseId,
            'branch_id': branchId,
            'period_id': periodId,
          },
        },
        'command': 'get_low_stock_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'تعذر إعداد تقرير المخزون المنخفض: $e',
        'data': {'items': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقييم المخزون (Valuation Report)
  // ============================================================
  Future<Map<String, dynamic>> getInventoryValuation({
    required String companyId,
    String? warehouseId,
    String? category,
    String? periodId,
    String? targetCurrencyCode,
    String? branchId,
  }) async {
    try {
      final report = await getInventoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        category: category,
        includeZeroStock: true,
        periodId: periodId,
        targetCurrencyCode: targetCurrencyCode,
        branchId: branchId,
      );

      if (!report['success']) return report;

      final items = report['data']['items'] as List<Map<String, dynamic>>;
      final summary = report['data']['summary'];

      // حساب إضافات التقييم
      double totalCost = summary['total_stock_value'] ?? 0;
      double totalSalesValue = summary['total_sales_value'] ?? 0;
      double totalProfit = summary['total_expected_profit'] ?? 0;
      double profitMargin = summary['profit_margin'] ?? 0;

      // توزيع القيمة حسب الفئات
      final Map<String, double> valueByCategory = {};
      for (final item in items) {
        final categoryName = item['product_category'] ?? 'tr_local_fbbd3c';
        final cost = (item['total_cost'] as num).toDouble();
        valueByCategory[categoryName] =
            (valueByCategory[categoryName] ?? 0) + cost;
      }

      // توزيع القيمة حسب المخازن
      final Map<String, double> valueByWarehouse = {};
      for (final item in items) {
        final warehouseName = item['warehouse_name'] ?? 'غير محدد';
        final cost = (item['total_cost'] as num).toDouble();
        valueByWarehouse[warehouseName] =
            (valueByWarehouse[warehouseName] ?? 0) + cost;
      }

      return {
        'success': true,
        'message': 'tr_local_20f194'.tr(),
        'data': {
          'valuation': {
            'total_items': summary['total_items'],
            'total_cost': totalCost,
            'total_sales_value': totalSalesValue,
            'total_expected_profit': totalProfit,
            'profit_margin': profitMargin,
            'value_by_category': valueByCategory,
            'value_by_warehouse': valueByWarehouse,
            'currency_code': summary['currency_code'],
            'currency_symbol': summary['currency_symbol'],
          },
          'items': items,
        },
        'command': 'get_inventory_valuation',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقييم المخزون: $e',
      };
    }
  }

  // ============================================================
  // 📊 ملخص المخزون السريع (لللوحة الرئيسية)
  // ============================================================
  Future<Map<String, dynamic>> getInventoryQuickSummary({
    required String companyId,
    String? warehouseId,
    String? periodId,
    String? branchId,
  }) async {
    try {
      final report = await getInventoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        includeZeroStock: true,
        branchId: branchId,
      );
      if (report['success'] != true) return report;

      final data = Map<String, dynamic>.from(report['data'] as Map);
      final items = (data['items'] as List).cast<Map<String, dynamic>>();
      final summary = Map<String, dynamic>.from(data['summary'] as Map);
      final allProductIds =
          items.map((item) => item['product_id']).whereType<String>().toSet();
      final lowStockProductIds = items
          .where((item) => item['is_low_stock'] == true)
          .map((item) => item['product_id'])
          .whereType<String>()
          .toSet();
      final outOfStockProductIds = items
          .where((item) => item['is_out_of_stock'] == true)
          .map((item) => item['product_id'])
          .whereType<String>()
          .toSet();
      final totalProducts = allProductIds.length;
      final affectedProductIds = {...lowStockProductIds, ...outOfStockProductIds};

      final today = DateTime.now();
      final todayStart = DateTime(today.year, today.month, today.day);
      final todayEnd = todayStart.add(const Duration(days: 1));
      var todayMovements = await _stockMovementService.getMovementsByDateRange(
        companyId: companyId,
        startDate: todayStart,
        endDate: todayEnd,
        periodId: periodId,
      );
      if (branchId != null && branchId.isNotEmpty) {
        final companyWarehouses = await _warehouseService.getWarehouses(companyId);
        final branchWarehouses = companyWarehouses
            .where((warehouse) =>
                warehouse.branchId == null || warehouse.branchId == branchId)
            .toList();
        final ids = branchWarehouses
            .map((warehouse) => warehouse.id)
            .whereType<String>()
            .toSet();
        todayMovements = todayMovements
            .where((movement) => ids.contains(movement.warehouseId))
            .toList();
      } else if (warehouseId != null && warehouseId.isNotEmpty) {
        todayMovements = todayMovements
            .where((movement) => movement.warehouseId == warehouseId)
            .toList();
      }

      double todayIn = 0;
      double todayOut = 0;
      for (final movement in todayMovements) {
        if (movement.isIncoming) {
          todayIn += movement.quantity;
        } else {
          todayOut += movement.quantity;
        }
      }

      final companyWarehouses = await _warehouseService.getWarehouses(companyId);
      final warehouses = branchId != null && branchId.isNotEmpty
          ? companyWarehouses
              .where((warehouse) =>
                  warehouse.branchId == null || warehouse.branchId == branchId)
              .toList()
          : companyWarehouses;

      return {
        'success': true,
        'message': 'ملخص المخزون للفرع والمخزن المحددين.',
        'data': {
          'total_products': totalProducts,
          'low_stock': lowStockProductIds.length,
          'out_of_stock': outOfStockProductIds.length,
          'healthy_stock': totalProducts - affectedProductIds.length,
          'total_stock_value': summary['total_stock_value'] ?? 0,
          'unvalued_stock_positions': summary['unvalued_stock_positions'] ?? 0,
          'total_warehouses': warehouses.length,
          'today_movements': {
            'in': todayIn,
            'out': todayOut,
            'net': todayIn - todayOut,
          },
          'period_id': periodId,
          'branch_id': branchId,
          'warehouse_id': warehouseId,
        },
        'command': 'get_inventory_quick_summary',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'تعذر إعداد ملخص المخزون السريع: $e',
        'data': {},
      };
    }
  }

  // ============================================================
  // 🔧 دالة مساعدة للحصول على المخزون الحالي لمنتج في مخزن
  // ============================================================
  Future<Map<String, dynamic>> _getCurrentWarehouseStock({
    required String productId,
    required String warehouseId,
    String? periodId,
  }) async {
    // Read the company-scoped canonical projection. Do not read the legacy
    // item_warehouse_stock mirror: RLS enables it but intentionally exposes
    // no authenticated SELECT policy, which made valid stock look like zero.
    final product = await _productService.getProductById(productId);
    if (product == null || product.companyId.isEmpty) {
      return {
        'quantity': 0.0,
        'unitCost': 0.0,
        'costReliable': false,
        'salePrice': 0.0,
        'lastUpdated': null,
      };
    }

    final response = await _supabase
        .from('product_stock')
        .select('quantity, updated_at')
        .eq('company_id', product.companyId)
        .eq('product_id', productId)
        .eq('warehouse_id', warehouseId)
        .maybeSingle();

    final rawCost = await _supabase.rpc(
      'get_product_warehouse_average_cost',
      params: {
        'p_company_id': product.companyId,
        'p_product_id': productId,
        'p_warehouse_id': warehouseId,
      },
    );
    final costIsReliable = rawCost is num && rawCost.isFinite && rawCost >= 0;
    return {
      'quantity': (response?['quantity'] as num?)?.toDouble() ?? 0.0,
      'unitCost': costIsReliable ? rawCost.toDouble() : 0.0,
      'costReliable': costIsReliable,
      'salePrice': product.sellingPrice,
      'lastUpdated': response?['updated_at'],
    };
  }
}
