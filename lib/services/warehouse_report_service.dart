// lib/services/warehouse_report_service.dart
// ============================================================
// 🔧 نسخة مُصحَّحة — إغلاق آخر مصادر التضاعف:
// 1. getWarehouseInventory: كانت تقرأ after_quantity للسطر الأخير
//    (وكانت مسمومة في النظام القديم: 10+10=20 — رقم التضاعف الذي
//    رأيته!) + fallback لproduct.quantity لكل مخزن (مضاعفة أفقية:
//    نفس كمية الشركة تظهر في كل مخزن) + N+1 (استعلام لكل صنف×مخزن).
//    الآن: لقطة get_inventory_valuation مع fallback إلى product_stock.
// 2. getWarehouseStockCard: current_quantity كانت product.quantity
//    (إجمالي الشركة!) — الآن رصيد هذا المخزن من الكاش.
// 3. reversal_in كانت تُحسب خارجة — إضافة كل الأنواع الجديدة.
// 4. الرصيد الافتتاحي عند فلترة التاريخ كان صفراً — الآن يُحسب
//    من الحركات قبل بداية الفترة (بطاقة صنف حقيقية).
// ⚠️ يتطلب: تنفيذ سكربت الترحيل + SELECT rebuild_stock_caches();
//    (fallback تلقائي للحساب من الحركات إن كان الكاش فارغاً)
// ============================================================
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/product_model.dart';
import '../models/warehouse_model.dart';
import '../models/stock_movement_model.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class WarehouseReportService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // ============================================================
  // 🧭 اتجاهات أنواع الحركة (المصدر الواحد للقراءة في التقارير)
  // 🔧 إضافة reversal_in + الأنواع القديمة (in/opening_stock)
  // ============================================================
  static const Set<String> _incomingTypes = {
    'in',
    'purchase_in',
    'return_in',
    'transfer_in',
    'adjustment_in',
    'initial_balance',
    'opening_stock',
    'reversal_in',
  };

  double _asDouble(dynamic v, [double fallback = 0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  // ============================================================
  // 💱 تحديد العملة وسعر الصرف (مساعد موحد)
  // ============================================================
  Future<Map<String, dynamic>> _resolveCurrency(
      String companyId, String? targetCurrency) async {
    final baseCurrency =
        await _currencyService.getCompanyBaseCurrency(companyId);
    final baseCurrencyCode = baseCurrency?.code;
    if (baseCurrencyCode == null || baseCurrencyCode.isEmpty) {
      throw StateError('عملة الشركة الأساسية غير محددة؛ لا يمكن تقييم المخزون');
    }
    final displayCurrency = targetCurrency ?? baseCurrencyCode;

    double exchangeRate = 1.0;
    if (displayCurrency != baseCurrencyCode) {
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: baseCurrencyCode,
        toCurrencyCode: displayCurrency,
        companyId: companyId,
      );
      if (rate == null || !rate.isFinite || rate <= 0) {
        throw StateError('سعر الصرف غير متاح أو غير صالح لتحويل تقييم المخزون');
      }
      exchangeRate = rate;
    }
    return {
      'base': baseCurrencyCode,
      'display': displayCurrency,
      'rate': exchangeRate,
    };
  }

  // ============================================================
  // 📊 تقرير جرد المخازن - المنتجات حسب المخزن (مع دعم العملات)
  // 🔧 من N×M استعلام إلى 3-4 استعلامات فقط + مصدر واحد
  // ============================================================
  Future<List<Map<String, dynamic>>> getWarehouseInventory({
    required String companyId,
    String? warehouseId,
    String? targetCurrency,
    bool rethrowOnError = false,
  }) async {
    try {
      final currency = await _resolveCurrency(companyId, targetCurrency);
      final baseCurrencyCode = currency['base'] as String;
      final displayCurrency = currency['display'] as String;
      final exchangeRate = currency['rate'] as double;

      // 1) المخازن (استعلام واحد)
      var warehouseQuery = _supabase
          .from('warehouses')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true);

      if (warehouseId != null) {
        warehouseQuery = warehouseQuery.eq('id', warehouseId);
      }

      final warehousesResponse = await warehouseQuery.order('name');
      final warehouses = warehousesResponse
          .map((json) => WarehouseModel.fromJson(json))
          .toList();
      if (warehouses.isEmpty) return [];


      // One database valuation snapshot returns each product/warehouse
      // position with the same moving-average cost engine used by POS COGS.
      List<Map<String, dynamic>> balances = [];
      try {
        final rawValuation =
            await _supabase.rpc('get_inventory_valuation', params: {
          'p_company_id': companyId,
          'p_product_id': null,
          'p_warehouse_id': warehouseId,
        });
        final valuation = rawValuation is Map
            ? Map<String, dynamic>.from(rawValuation)
            : <String, dynamic>{};
        final rawPositions = valuation['positions'] as List? ?? const [];
        balances = rawPositions
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      } catch (rpcError) {
        if (kDebugMode) {
          print('⚠️ Inventory valuation RPC unavailable; using stock projection: $rpcError');
        }
      }

      // Quantity reporting must remain available even if the valuation RPC is
      // unavailable to the current role. product_stock is the company-scoped
      // canonical warehouse projection maintained by the same DB trigger.
      if (balances.isEmpty) {
        var stockQuery = _supabase
            .from('product_stock')
            .select('product_id, warehouse_id, quantity')
            .eq('company_id', companyId);
        if (warehouseId != null && warehouseId.isNotEmpty) {
          stockQuery = stockQuery.eq('warehouse_id', warehouseId);
        }
        final stockRows = await stockQuery;
        balances = stockRows
            .where((row) => _asDouble(row['quantity']) != 0)
            .map((row) => <String, dynamic>{
                  'product_id': row['product_id'],
                  'warehouse_id': row['warehouse_id'],
                  'quantity': row['quantity'],
                  'average_cost': null,
                })
            .toList();
      }
      if (balances.isEmpty) return [];

      // 3) بيانات الأصناف المعنية (استعلام واحد)
      final productIds =
          balances.map((b) => b['product_id'] as String).toSet().toList();
      final productsResponse = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .inFilter('id', productIds)
          .eq('is_active', true);
      final productsMap = {
        for (var p in productsResponse) p['id']: ProductModel.fromJson(p)
      };
      final warehousesMap = {for (var w in warehouses) w.id!: w};

      // 4) بناء التقرير (في الذاكرة — بلا استعلامات)
      final List<Map<String, dynamic>> report = [];
      for (var b in balances) {
        final pid = b['product_id'] as String;
        final wid = b['warehouse_id'] as String;
        final product = productsMap[pid];
        final warehouse = warehousesMap[wid];
        if (product == null || warehouse == null) continue;

        final currentQty = _asDouble(b['quantity']);
        if (currentQty == 0) continue;

        final rawAverageCost = b['average_cost'];
        final costReliable = rawAverageCost is num &&
            rawAverageCost.isFinite &&
            rawAverageCost >= 0;
        final convertedAverageCost = costReliable
            ? rawAverageCost.toDouble() * exchangeRate
            : null;
        final convertedSellingPrice = product.sellingPrice * exchangeRate;
        final totalCost = convertedAverageCost == null
            ? null
            : currentQty * convertedAverageCost;
        final totalSalesValue = currentQty * convertedSellingPrice;
        final expectedProfit = totalCost == null
            ? null
            : totalSalesValue - totalCost;

        report.add({
          'product_id': product.id,
          'product_code': product.code,
          'product_name': product.nameAr ?? product.name,
          'product_unit': product.unit,
          'warehouse_id': warehouse.id,
          'warehouse_name': warehouse.name,
          'quantity': currentQty,
          'min_quantity': product.minQuantity,
          'purchase_price': convertedAverageCost,
          'selling_price': convertedSellingPrice,
          'total_cost': totalCost,
          'total_sales_value': totalSalesValue,
          'expected_profit': expectedProfit,
          'cost_reliable': costReliable,
          'stock_status': currentQty <= 0
              ? 'نفد'
              : (currentQty <= product.minQuantity
                  ? 'منخفض'
                  : '_pdf_dynamic_label_0313'.tr()),
          'currency_code': displayCurrency,
          'base_currency_code': baseCurrencyCode,
          'exchange_rate': exchangeRate,
        });
      }

      return report;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting warehouse inventory report: $e');
      if (rethrowOnError) rethrow;
      return [];
    }
  }

  // ============================================================
  // 📊 تقييم المخزون (مع دعم العملات)
  // ============================================================
  Future<Map<String, dynamic>> getWarehouseStockValuation({
    required String companyId,
    String? warehouseId,
    String? targetCurrency,
    bool rethrowOnError = false,
  }) async {
    try {
      final currency = await _resolveCurrency(companyId, targetCurrency);
      final baseCurrencyCode = currency['base'] as String;
      final displayCurrency = currency['display'] as String;

      final warehouseData = await getWarehouseInventory(
        companyId: companyId,
        warehouseId: warehouseId,
        targetCurrency: displayCurrency,
        rethrowOnError: rethrowOnError,
      );

      double totalCost = 0;
      double totalSalesValue = 0;
      double totalExpectedProfit = 0;
      int totalProducts = 0;
      int lowStockProducts = 0;
      int outOfStockProducts = 0;
      int unvaluedPositions = 0;

      for (final item in warehouseData) {
        final qty = (item['quantity'] as num?)?.toDouble() ?? 0;
        final salesValue =
            (item['total_sales_value'] as num?)?.toDouble() ?? 0;
        totalSalesValue += salesValue;

        if (qty > 0) totalProducts++;
        if (qty > 0 && qty <= ((item['min_quantity'] as num?)?.toDouble() ?? 0)) {
          lowStockProducts++;
        }
        if (qty <= 0) outOfStockProducts++;

        if (item['cost_reliable'] == true) {
          totalCost += (item['total_cost'] as num?)?.toDouble() ?? 0;
          totalExpectedProfit += (item['expected_profit'] as num?)?.toDouble() ?? 0;
        } else if (qty > 0) {
          unvaluedPositions++;
        }
      }

      return {
        'items': warehouseData,
        'summary': {
          'total_products': totalProducts,
          'low_stock': lowStockProducts,
          'out_of_stock': outOfStockProducts,
          'total_cost': totalCost,
          'total_sales_value': totalSalesValue,
          'total_expected_profit': totalExpectedProfit,
          'unvalued_stock_positions': unvaluedPositions,
          'profit_margin':
              totalCost > 0 ? (totalExpectedProfit / totalCost) * 100 : 0,
          'currency_code': displayCurrency,
          'base_currency_code': baseCurrencyCode,
        },
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting warehouse stock valuation: $e');
      if (rethrowOnError) rethrow;
      return {'items': [], 'summary': {}};
    }
  }

  // ============================================================
  // 📊 بطاقة مخزون - حركات منتج في مخزن (الأسعار والعملة)
  // 🔧 الإصلاحات:
  //    - current_quantity: رصيد هذا المخزن (كان إجمالي الشركة!)
  //    - افتتاحية الفترة تُحسب من الحركات قبل startDate (كانت صفراً)
  //    - reversal_in ضمن الوارد (كانت تُحسب خارجة!)
  // ============================================================
  Future<Map<String, dynamic>> getWarehouseStockCard({
    required String productId,
    required String warehouseId,
    DateTime? startDate,
    DateTime? endDate,
    String? targetCurrency,
  }) async {
    try {
      final productData = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('id', productId)
          .maybeSingle();
      final product =
          productData != null ? ProductModel.fromJson(productData) : null;
      if (product == null) {
        return {
          'product': null,
          'warehouse': null,
          'movements': [],
          'summary': {},
        };
      }

      final warehouseData = await _supabase
          .from('warehouses')
          .select()
          .eq('id', warehouseId)
          .maybeSingle();
      final warehouse =
          warehouseData != null ? WarehouseModel.fromJson(warehouseData) : null;

      final companyId = product.companyId;
      final currency = await _resolveCurrency(companyId, targetCurrency);
      final displayCurrency = currency['display'] as String;
      final exchangeRate = currency['rate'] as double;

      // Rebuild the weighted-average sequence from the complete warehouse
      // ledger so opening balances and historical line values share one basis.
      final ledger = await _supabase
          .from('stock_movements')
          .select('id, type, quantity, unit_cost, reference_type, reference_id, notes, created_at')
          .eq('product_id', productId)
          .eq('warehouse_id', warehouseId)
          .order('created_at', ascending: true)
          .order('id', ascending: true);

      double runningBalance = 0;
      double inventoryValue = 0;
      double averageCost = 0;
      bool valuationReliable = true;
      double openingBalance = 0;
      double? openingValue;
      bool openingCostReliable = true;
      final List<Map<String, dynamic>> movements = [];

      for (final item in ledger) {
        final movementDate = DateTime.parse(item['created_at'].toString());
        if (endDate != null && movementDate.isAfter(endDate)) break;

        final type = item['type']?.toString() ?? '';
        final quantity = _asDouble(item['quantity']);
        if (quantity <= 0) {
          valuationReliable = false;
          continue;
        }
        final rawMovementCost = item['unit_cost'];
        final movementCostReliable = rawMovementCost is num &&
            rawMovementCost.isFinite &&
            rawMovementCost >= 0;
        final movementCost = movementCostReliable
            ? rawMovementCost.toDouble()
            : null;
        final isIncoming = _incomingTypes.contains(type);

        final qtyIn = isIncoming ? quantity : 0.0;
        final qtyOut = isIncoming ? 0.0 : quantity;

        if (isIncoming) {
          runningBalance += quantity;
          if (valuationReliable && movementCost != null) {
            inventoryValue += quantity * movementCost;
            averageCost = runningBalance > 0 ? inventoryValue / runningBalance : 0;
          } else {
            valuationReliable = false;
          }
        } else {
          if (quantity > runningBalance + 0.000001) {
            valuationReliable = false;
          }
          runningBalance -= quantity;
          if (runningBalance < -0.000001) {
            valuationReliable = false;
          } else if (valuationReliable) {
            if (runningBalance <= 0.000001) {
              runningBalance = 0;
              inventoryValue = 0;
              averageCost = 0;
            } else {
              inventoryValue -= quantity * averageCost;
              averageCost = inventoryValue / runningBalance;
            }
          }
        }

        if (startDate != null && movementDate.isBefore(startDate)) {
          openingBalance = runningBalance;
          openingValue = valuationReliable ? inventoryValue * exchangeRate : null;
          openingCostReliable = valuationReliable;
          continue;
        }

        final convertedMovementCost =
            movementCost == null ? null : movementCost * exchangeRate;
        final convertedAverageCost =
            valuationReliable ? averageCost * exchangeRate : null;
        movements.add({
          'date': movementDate,
          'type': type,
          'type_name': StockMovementModel.getMovementTypeNameStatic(type),
          'reference': item['reference_type'] ?? '',
          'reference_id': item['reference_id'] ?? '',
          'qty_in': qtyIn,
          'qty_out': qtyOut,
          'balance': runningBalance,
          'unit_cost': convertedMovementCost,
          'average_cost': convertedAverageCost,
          'total_value':
              valuationReliable ? inventoryValue * exchangeRate : null,
          'cost_reliable': valuationReliable,
          'movement_cost_reliable': movementCostReliable,
          'notes': item['notes'] ?? '',
          'currency_code': displayCurrency,
        });
      }

      final cacheRow = await _supabase
          .from('item_warehouse_stock')
          .select('quantity')
          .eq('product_id', productId)
          .eq('warehouse_id', warehouseId)
          .maybeSingle();
      final currentWarehouseQty = _asDouble(cacheRow?['quantity']);
      final rawCurrentCost = await _supabase.rpc(
        'get_product_warehouse_average_cost',
        params: {
          'p_company_id': companyId,
          'p_product_id': productId,
          'p_warehouse_id': warehouseId,
        },
      );
      final currentCostReliable = rawCurrentCost is num &&
          rawCurrentCost.isFinite &&
          rawCurrentCost >= 0;
      final convertedCurrentCost = currentCostReliable
          ? rawCurrentCost.toDouble() * exchangeRate
          : null;
      final convertedSellingPrice = product.sellingPrice * exchangeRate;

      return {
        'product': {
          'id': product.id,
          'code': product.code,
          'name': product.nameAr ?? product.name,
          'unit': product.unit,
          'purchase_price': convertedCurrentCost,
          'cost_reliable': currentCostReliable,
          'selling_price': convertedSellingPrice,
          'current_quantity': currentWarehouseQty,
          'currency_code': displayCurrency,
        },
        'warehouse': warehouse != null
            ? {
                'id': warehouse.id,
                'name': warehouse.name,
                'code': warehouse.code,
              }
            : null,
        'movements': movements,
        'summary': {
          'total_in': movements.fold<double>(
              0.0, (sum, movement) => sum + (movement['qty_in'] as double)),
          'total_out': movements.fold<double>(
              0.0, (sum, movement) => sum + (movement['qty_out'] as double)),
          'opening_balance': openingBalance,
          'opening_value': openingValue,
          'opening_cost_reliable': openingCostReliable,
          'closing_balance': runningBalance,
          'closing_value': valuationReliable ? inventoryValue * exchangeRate : null,
          'closing_cost_reliable': valuationReliable,
          'currency_code': displayCurrency,
        },
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting warehouse stock card: $e');
      return {
        'product': null,
        'warehouse': null,
        'movements': [],
        'summary': {},
      };
    }
  }

  // ============================================================
  // 📊 ملخص المخازن (مع دعم العملات)
  // 🔧 select('id') بدل select('*') — عدّ فقط بلا تحميل بيانات
  // ============================================================
  Future<Map<String, dynamic>> getWarehouseSummary(
    String companyId, {
    String? targetCurrency,
  }) async {
    try {
      final valuation = await getWarehouseStockValuation(
        companyId: companyId,
        targetCurrency: targetCurrency,
      );
      final summary = valuation['summary'] as Map<String, dynamic>;

      final warehousesCount = await _supabase
          .from('warehouses')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true);

      final productsCount = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true);

      return {
        ...summary,
        'total_warehouses': (warehousesCount as List).length,
        'total_products_count': (productsCount as List).length,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting warehouse summary: $e');
      return {};
    }
  }

  // ============================================================
  // 📊 المنتجات منخفضة المخزون (مع دعم العملات)
  // ✅ تعمل على كاش products.quantity (المصان من التريغر) — سليمة الآن
  // ============================================================
  Future<List<Map<String, dynamic>>> getWarehouseLowStockProducts(
    String companyId, {
    String? targetCurrency,
  }) async {
    try {
      final currency = await _resolveCurrency(companyId, targetCurrency);
      final displayCurrency = currency['display'] as String;
      final exchangeRate = currency['rate'] as double;

      final products = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('quantity');

      final lowStockProducts = products
          .map((json) => ProductModel.fromJson(json))
          .where((p) => p.isLowStock || p.isOutOfStock)
          .map((p) => {
                'product_id': p.id,
                'product_code': p.code,
                'product_name': p.nameAr ?? p.name,
                'quantity': p.quantity,
                'min_quantity': p.minQuantity,
                'unit': p.unit,
                'status': p.stockStatus,
                'purchase_price': p.purchasePrice * exchangeRate,
                'selling_price': p.sellingPrice * exchangeRate,
                'currency_code': displayCurrency,
              })
          .toList();

      return lowStockProducts;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting warehouse low stock: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 حركات مخزن معين (مع دعم العملات)
  // 🔧 الأنواع الجديدة (reversal) + تحويلات آمنة
  // ============================================================
  Future<List<Map<String, dynamic>>> getWarehouseMovementsReport({
    required String warehouseId,
    String? companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? targetCurrency,
  }) async {
    try {
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId ?? '');
      final baseCurrencyCode = baseCurrency?.code ?? 'USD';
      final displayCurrency = targetCurrency ?? baseCurrencyCode;

      double exchangeRate = 1.0;
      if (displayCurrency != baseCurrencyCode && companyId != null) {
        final rate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: baseCurrencyCode,
          toCurrencyCode: displayCurrency,
          companyId: companyId,
        );
        exchangeRate = rate ?? 1.0;
      }

      var query = _supabase
          .from('stock_movements')
          .select('*, products:product_id(name, name_ar, code, unit)')
          .eq('warehouse_id', warehouseId);

      if (companyId != null) {
        query = query.filter('company_id', 'eq', companyId);
      }
      if (startDate != null) {
        query = query.filter('created_at', 'gte', startDate.toIso8601String());
      }
      if (endDate != null) {
        query = query.filter('created_at', 'lte', endDate.toIso8601String());
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((item) {
        final productData = item['products'] as Map<String, dynamic>?;
        final rawUnitCost = item['unit_cost'];
        final costReliable = rawUnitCost is num &&
            rawUnitCost.isFinite &&
            rawUnitCost >= 0;
        final unitCost = costReliable
            ? rawUnitCost.toDouble() * exchangeRate
            : null;

        return {
          'date': DateTime.parse(item['created_at']),
          'type': item['type'] ?? '',
          'type_name':
              StockMovementModel.getMovementTypeNameStatic(item['type'] ?? ''),
          'product_name': productData?['name_ar'] ?? productData?['name'] ?? '',
          'product_code': productData?['code'] ?? '',
          'quantity': _asDouble(item['quantity']),
          'is_incoming': _incomingTypes.contains(item['type']),
          'unit_cost': unitCost,
          'cost_reliable': costReliable,
          'reference_type': item['reference_type'] ?? '',
          'notes': item['notes'] ?? '',
          'currency_code': displayCurrency,
        };
      }).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting warehouse movements report: $e');
      return [];
    }
  }
}
