// lib/ai/adapters/product_adapter.dart

import '../utils/product_resolver.dart';
import '../../services/product_service.dart';
import '../../services/inventory_report_service.dart';
import '../../services/stock_movement_service.dart';
import '../../models/product_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة المنتجات
class ProductAdapter {
  final ProductService _productService;
  final InventoryReportService _inventoryReportService;
  final StockMovementService _stockMovementService;

  ProductAdapter({
    ProductService? productService,
    InventoryReportService? inventoryReportService,
    StockMovementService? stockMovementService,
  })  : _productService = productService ?? ProductService(),
        _inventoryReportService =
            inventoryReportService ?? InventoryReportService(),
        _stockMovementService = stockMovementService ?? StockMovementService();

  // ============================================================
  // 🔍 جلب المنتجات
  // ============================================================
  Future<Map<String, dynamic>> getProducts(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'products': []},
        };
      }

      final search = params['search'] as String?;
      final category = params['category'] as String?;
      final lowStock = params['lowStock'] as bool? ?? false;
      final limit = params['limit'] as int? ?? 50;

      List<ProductModel> products;

      if (search != null && search.isNotEmpty) {
        products = await _productService.searchProducts(companyId, search);
      } else if (category != null && category.isNotEmpty) {
        products = await _productService.getProducts(companyId);
        products = products.where((p) => p.category == category).toList();
      } else if (lowStock) {
        products = await _productService.getLowStockProducts(companyId);
      } else {
        products = await _productService.getProducts(companyId);
      }

      // تطبيق الحد
      if (products.length > limit) {
        products = products.take(limit).toList();
      }

      // حساب الإجماليات
      double totalStockValue = 0;
      double totalSalesValue = 0;
      for (final p in products) {
        totalStockValue += p.quantity * p.purchasePrice;
        totalSalesValue += p.quantity * p.sellingPrice;
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${products.length} منتج',
        'data': {
          'count': products.length,
          'totalStockValue': totalStockValue,
          'totalSalesValue': totalSalesValue,
          'products': products
              .map((p) => {
                    'id': p.id,
                    'name': p.name,
                    'nameAr': p.nameAr,
                    'displayName': p.displayName,
                    'code': p.code,
                    'barcode': p.barcode,
                    'category': p.category,
                    'brand': p.brand,
                    'unit': p.unit,
                    'purchasePrice': p.purchasePrice,
                    'salePrice': p.sellingPrice,
                    'stock': p.quantity,
                    'minStock': p.minQuantity,
                    'maxStock': p.maxQuantity,
                    'isLowStock': p.isLowStock,
                    'isOutOfStock': p.isOutOfStock,
                    'stockStatus': p.stockStatus,
                    'inventoryValue': p.inventoryValue,
                    'profitPerUnit': p.profitPerUnit,
                    'profitMargin': p.profitMargin,
                  })
              .toList(),
        },
        'command': 'get_products',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب المنتجات: $e',
        'data': {'products': []},
      };
    }
  }

  // ============================================================
  // 🆕 إنشاء منتج جديد
  // ============================================================
  Future<Map<String, dynamic>> createProduct(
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

      final name = params['name'] as String?;
      if (name == null || name.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_2b9510'.tr(),
        };
      }

      final salePrice = (params['salePrice'] as num?)?.toDouble();
      if (salePrice == null || salePrice < 0) {
        return {
          'success': false,
          'message': 'tr_local_3d2497'.tr(),
        };
      }

      final purchasePrice = (params['purchasePrice'] as num?)?.toDouble() ?? 0;
      final category = params['category'] as String?;
      final unit = params['unit'] as String? ?? 'قطعة';
      final minStock = (params['minStock'] as num?)?.toDouble() ?? 0;
      final initialStock = (params['initialStock'] as num?)?.toDouble() ?? 0;
      final barcode = params['barcode'] as String?;

      // توليد كود تلقائي
      final code = await _productService.generateProductCode(companyId);

      final product = ProductModel(
        code: code,
        barcode: barcode,
        name: name,
        unit: unit,
        purchasePrice: purchasePrice,
        sellingPrice: salePrice,
        quantity: initialStock,
        minQuantity: minStock,
        category: category,
        companyId: companyId,
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final created = await _productService.createProduct(product);

      if (created == null) {
        return {
          'success': false,
          'message': 'tr_local_0e821e'.tr(),
        };
      }

      return {
        'success': true,
        'message': '✅ تم إنشاء المنتج ${created.name}',
        'data': {
          'id': created.id,
          'code': created.code,
          'name': created.name,
          'salePrice': created.sellingPrice,
          'purchasePrice': created.purchasePrice,
          'unit': created.unit,
          'stock': created.quantity,
          'category': created.category,
        },
        'command': 'create_product',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء المنتج: $e',
      };
    }
  }

  // ============================================================
  // 🔄 تحديث مخزون المنتج
  // ============================================================
  Future<Map<String, dynamic>> updateStock(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final productQuery = params['productId'] as String?;
      if (productQuery == null || productQuery.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_cd3df5'.tr(),
        };
      }

      final quantity = (params['quantity'] as num?)?.toDouble();
      if (quantity == null) {
        return {
          'success': false,
          'message': 'tr_local_486086'.tr(),
        };
      }

      final reason = params['reason'] as String? ?? 'adjustment';
      final warehouseId = params['warehouseId'] as String?;
      final branchId = params['branchId'] as String?;
      final notes = params['notes'] as String?;
      if (branchId == null || branchId.trim().isEmpty) {
        return {
          'success': false,
          'message': 'يجب تحديد الفرع النشط قبل تسوية المخزون.',
        };
      }

      // البحث عن المنتج
      final resolution = await AIProductResolver.resolve(
        service: _productService,
        companyId: companyId,
        query: productQuery,
      );
      if (!resolution.success) {
        return {
          'success': false,
          'message': resolution.error,
          'data': {'candidates': resolution.candidates},
        };
      }
      final product = resolution.product!;
      final targetWarehouseId = warehouseId ?? product.warehouseId;
      if (targetWarehouseId == null || targetWarehouseId.isEmpty) {
        return {
          'success': false,
          'message': 'حدّد المخزن قبل تسوية رصيد المنتج.',
        };
      }

      final currentWarehouseQuantity =
          await _stockMovementService.getWarehouseBalance(
        productId: product.id!,
        warehouseId: targetWarehouseId,
      );
      final newWarehouseQuantity = currentWarehouseQuantity + quantity;
      if (newWarehouseQuantity < 0) {
        return {
          'success': false,
          'message':
              'لا يمكن أن يصبح رصيد المخزن سالباً. الرصيد الحالي: $currentWarehouseQuantity والكمية المطلوبة: $quantity',
        };
      }

      // ProductService creates an auditable stock movement for the exact
      // warehouse balance; never use the product-wide aggregate as this base.
      final success = await _productService.updateProductQuantity(
        productId: product.id!,
        newQuantity: newWarehouseQuantity,
        branchId: branchId,
        warehouseId: targetWarehouseId,
      );

      if (!success) {
        return {
          'success': false,
          'message': 'tr_local_5cf535'.tr(),
        };
      }

      final updatedProduct = await _productService.getProductById(product.id!);

      return {
        'success': true,
        'message': '✅ تم تحديث مخزون ${product.name}',
        'data': {
          'productId': product.id,
          'productName': product.name,
          'change': quantity,
          'newStock': updatedProduct?.quantity ?? 0,
          'reason': reason,
          'notes': notes,
        },
        'command': 'update_stock',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تحديث المخزون: $e',
      };
    }
  }

  // ============================================================
  // 📊 تقرير المخزون
  // ============================================================
  Future<Map<String, dynamic>> getStockReport(
    Map<String, dynamic> params,
  ) async {
    final companyId = params['companyId'] as String?;
    if (companyId == null || companyId.trim().isEmpty) {
      return {'success': false, 'message': 'معرّف الشركة مطلوب.', 'data': {}};
    }

    try {
      final productId = params['productId'] as String?;
      final branchId = params['branchId'] as String?;
      final includeZero = params['includeZero'] as bool? ?? false;
      final report = await _inventoryReportService.getInventoryReport(
        companyId: companyId,
        branchId: branchId,
        includeZeroStock: includeZero,
      );
      if (report['success'] != true) return report;

      final data = Map<String, dynamic>.from(report['data'] as Map);
      var items = (data['items'] as List).cast<Map<String, dynamic>>();
      if (productId != null && productId.isNotEmpty) {
        items = items.where((item) => item['product_id'] == productId).toList();
        if (items.isEmpty) {
          return {
            'success': false,
            'message': 'لم أعثر على مخزون لهذا المنتج ضمن نطاق الشركة والفرع المحددين.',
            'data': {'items': []},
          };
        }
      }

      final totalQuantity = items.fold<double>(
        0,
        (total, item) => total + ((item['quantity'] as num?)?.toDouble() ?? 0),
      );
      return {
        'success': true,
        'message': 'تم إعداد تقرير المخزون من أرصدة المخازن الفعلية.',
        'data': {
          'items': items,
          'count': items.length,
          'totalQuantity': totalQuantity,
          'summary': data['summary'],
          'branchId': branchId,
        },
        'command': 'get_stock_report',
      };
    } catch (error) {
      return {
        'success': false,
        'message': 'تعذر إعداد تقرير المخزون: $error',
        'data': {'items': []},
      };
    }
  }

  // ============================================================
  // 🔍 البحث السريع
  // ============================================================
  Future<Map<String, dynamic>> quickSearch(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'count': 0, 'products': []},
        };
      }

      final query = params['query'] as String?;
      if (query == null || query.isEmpty) {
        return {
          'success': true,
          'message': 'tr_local_9e6795'.tr(),
          'data': {'count': 0, 'products': []},
          'command': 'quick_search_products',
        };
      }

      final limit = params['limit'] as int? ?? 10;

      final products = await _productService.quickSearch(companyId, query);

      // تطبيق الحد
      final limitedProducts =
          products.length > limit ? products.take(limit).toList() : products;

      return {
        'success': true,
        'message': '✅ تم جلب ${limitedProducts.length} منتج',
        'data': {
          'count': limitedProducts.length,
          'products': limitedProducts
              .map((p) => ({
                    'id': p.id,
                    'name': p.displayName,
                    'code': p.code,
                    'salePrice': p.sellingPrice,
                    'stock': p.quantity,
                    'unit': p.unit,
                    'barcode': p.barcode,
                  }))
              .toList(),
        },
        'command': 'quick_search_products',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في البحث السريع: $e',
        'data': {'count': 0, 'products': []},
      };
    }
  }

  // ============================================================
  // 📊 المنتجات منخفضة المخزون
  // ============================================================
  Future<Map<String, dynamic>> getLowStockProducts(
    Map<String, dynamic> params,
  ) async {
    final companyId = params['companyId'] as String?;
    if (companyId == null || companyId.trim().isEmpty) {
      return {
        'success': false,
        'message': 'معرّف الشركة مطلوب.',
        'data': {'products': []},
      };
    }

    try {
      final branchId = params['branchId'] as String?;
      final report = await _inventoryReportService.getLowStockReport(
        companyId: companyId,
        branchId: branchId,
      );
      if (report['success'] != true) return report;

      final data = Map<String, dynamic>.from(report['data'] as Map);
      final items = (data['items'] as List).cast<Map<String, dynamic>>();
      final lowCount =
          items.where((item) => item['is_low_stock'] == true).length;
      final outCount =
          items.where((item) => item['is_out_of_stock'] == true).length;

      return {
        'success': true,
        'message': 'تم جلب المنتجات منخفضة أو منتهية المخزون حسب الفرع والمخزن.',
        'data': {
          'count': items.length,
          'lowCount': lowCount,
          'outOfStockCount': outCount,
          'products': items.map((item) => {
            'id': item['product_id'],
            'name': item['product_name'],
            'code': item['product_code'],
            'stock': item['quantity'],
            'minStock': item['min_quantity'],
            'unit': item['product_unit'],
            'warehouseId': item['warehouse_id'],
            'warehouseName': item['warehouse_name'],
            'needed': ((item['min_quantity'] as num?)?.toDouble() ?? 0) -
                ((item['quantity'] as num?)?.toDouble() ?? 0),
            'status': item['stock_status'],
            'isOutOfStock': item['is_out_of_stock'] == true,
          }).toList(),
          'summary': data['summary'],
          'branchId': branchId,
        },
        'command': 'get_low_stock_products',
      };
    } catch (error) {
      return {
        'success': false,
        'message': 'تعذر جلب المنتجات منخفضة المخزون: $error',
        'data': {'products': []},
      };
    }
  }

}
