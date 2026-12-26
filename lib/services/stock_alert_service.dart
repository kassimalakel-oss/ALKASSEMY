// lib/services/stock_alert_service.dart

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/product_model.dart';
import 'product_service.dart';
import 'warehouse_service.dart';
import 'notification_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// خدمة تنبيهات المخزون
class StockAlertService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final ProductService _productService = ProductService();
  final WarehouseService _warehouseService = WarehouseService();
  final NotificationService _notificationService = NotificationService();

  // ============================================================
  // 📋 جلب جميع تنبيهات المخزون
  // ============================================================
  Future<List<Map<String, dynamic>>> getAllStockAlerts({
    required String companyId,
    String? warehouseId,
    String? periodId,
  }) async {
    try {
      // ✅ استخدام query builder بالترتيب الصحيح
      var query = _supabase.from('stock_alerts').select('''
            *,
            products:product_id(id, name, name_ar, code, unit, quantity, min_quantity),
            warehouses:warehouse_id(id, name, code)
          ''').eq('company_id', companyId).eq('is_resolved', false);

      // ✅ تطبيق الفلاتر الإضافية باستخدام eq
      if (warehouseId != null) {
        query = query.eq('warehouse_id', warehouseId);
      }

      if (periodId != null) {
        query = query.eq('period_id', periodId);
      }

      // ✅ order يأتي في النهاية
      final response = await query.order('created_at', ascending: false);

      return response.map((json) {
        final productData = json['products'] as Map<String, dynamic>?;
        final warehouseData = json['warehouses'] as Map<String, dynamic>?;

        return {
          'id': json['id'],
          'company_id': json['company_id'],
          'period_id': json['period_id'],
          'product_id': json['product_id'],
          'product_name': productData?['name_ar'] ?? productData?['name'] ?? '',
          'product_code': productData?['code'] ?? '',
          'current_stock': productData?['quantity'] ?? 0,
          'min_stock': productData?['min_quantity'] ?? 0,
          'warehouse_id': json['warehouse_id'],
          'warehouse_name': warehouseData?['name'] ?? '',
          'alert_type': json['alert_type'] ?? 'low_stock',
          'alert_level': json['alert_level'] ?? 'warning',
          'message': json['message'] ?? '',
          'is_resolved': json['is_resolved'] ?? false,
          'resolved_at': json['resolved_at'],
          'resolved_by': json['resolved_by'],
          'created_at': json['created_at'],
        };
      }).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting stock alerts: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب تنبيهات المخزون غير المحلولة
  // ============================================================
  Future<List<Map<String, dynamic>>> getUnresolvedAlerts({
    required String companyId,
    String? warehouseId,
  }) async {
    try {
      var query = _supabase.from('stock_alerts').select('''
            *,
            products:product_id(id, name, name_ar, code, unit, quantity, min_quantity),
            warehouses:warehouse_id(id, name, code)
          ''').eq('company_id', companyId).eq('is_resolved', false);

      if (warehouseId != null) {
        query = query.eq('warehouse_id', warehouseId);
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((json) {
        final productData = json['products'] as Map<String, dynamic>?;
        final warehouseData = json['warehouses'] as Map<String, dynamic>?;

        return {
          'id': json['id'],
          'company_id': json['company_id'],
          'product_id': json['product_id'],
          'product_name': productData?['name_ar'] ?? productData?['name'] ?? '',
          'product_code': productData?['code'] ?? '',
          'current_stock': productData?['quantity'] ?? 0,
          'min_stock': productData?['min_quantity'] ?? 0,
          'warehouse_id': json['warehouse_id'],
          'warehouse_name': warehouseData?['name'] ?? '',
          'alert_type': json['alert_type'] ?? 'low_stock',
          'alert_level': json['alert_level'] ?? 'warning',
          'message': json['message'] ?? '',
          'created_at': json['created_at'],
        };
      }).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting unresolved alerts: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب تنبيهات منتج معين
  // ============================================================
  Future<List<Map<String, dynamic>>> getProductAlerts({
    required String productId,
    required String companyId,
  }) async {
    try {
      final response = await _supabase
          .from('stock_alerts')
          .select('''
            *,
            warehouses:warehouse_id(id, name, code)
          ''')
          .eq('company_id', companyId)
          .eq('product_id', productId)
          .eq('is_resolved', false)
          .order('created_at', ascending: false);

      return response.map((json) {
        final warehouseData = json['warehouses'] as Map<String, dynamic>?;

        return {
          'id': json['id'],
          'company_id': json['company_id'],
          'product_id': json['product_id'],
          'warehouse_id': json['warehouse_id'],
          'warehouse_name': warehouseData?['name'] ?? '',
          'alert_type': json['alert_type'] ?? 'low_stock',
          'alert_level': json['alert_level'] ?? 'warning',
          'message': json['message'] ?? '',
          'created_at': json['created_at'],
        };
      }).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting product alerts: $e');
      return [];
    }
  }

  // ============================================================
  // ✅ إنشاء تنبيه مخزون جديد
  // ============================================================
  Future<Map<String, dynamic>?> createStockAlert({
    required String companyId,
    required String productId,
    required String warehouseId,
    String? periodId,
    String alertType = 'low_stock',
    String alertLevel = 'warning',
    String? message,
    String? createdBy,
  }) async {
    try {
      // التحقق من وجود تنبيه مماثل غير محلول
      final existing = await _supabase
          .from('stock_alerts')
          .select('id')
          .eq('company_id', companyId)
          .eq('product_id', productId)
          .eq('warehouse_id', warehouseId)
          .eq('alert_type', alertType)
          .eq('is_resolved', false)
          .maybeSingle();

      if (existing != null) {
        if (kDebugMode) print('⚠️ Alert already exists for this product');
        return null;
      }

      // جلب معلومات المنتج
      final product = await _productService.getProductById(productId);
      if (product == null) {
        if (kDebugMode) print('❌ Product not found');
        return null;
      }

      // جلب معلومات المخزن
      final warehouse = await _warehouseService.getWarehouseById(warehouseId);
      if (warehouse == null) {
        if (kDebugMode) print('❌ Warehouse not found');
        return null;
      }

      // تحديد مستوى التنبيه تلقائياً إذا لم يتم تحديده
      String finalAlertLevel = alertLevel;
      String finalMessage = message ?? '';

      if (alertType == 'low_stock') {
        if (product.quantity <= 0) {
          finalAlertLevel = 'critical';
          finalMessage =
              '⚠️ المنتج "${product.displayName}" نفذ من المخزون بالكامل';
        } else if (product.quantity <= product.minQuantity / 2) {
          finalAlertLevel = 'critical';
          finalMessage =
              '⚠️ المنتج "${product.displayName}" وصل إلى مستوى خطير (${product.quantity}/${product.minQuantity})';
        } else if (product.quantity <= product.minQuantity) {
          finalAlertLevel = 'warning';
          finalMessage =
              '⚠️ المنتج "${product.displayName}" وصل إلى الحد الأدنى للمخزون (${product.quantity}/${product.minQuantity})';
        }
      }

      // إنشاء التنبيه
      final insertData = {
        'company_id': companyId,
        'period_id': periodId,
        'product_id': productId,
        'warehouse_id': warehouseId,
        'alert_type': alertType,
        'alert_level': finalAlertLevel,
        'message': finalMessage,
        'created_by': createdBy,
        'is_resolved': false,
        'created_at': DateTime.now().toIso8601String(),
      };

      final response = await _supabase
          .from('stock_alerts')
          .insert(insertData)
          .select()
          .single();

      // إرسال إشعار
      await _notificationService.notifyAllCompanyUsers(
        companyId: companyId,
        type: 'stock_alert',
        title: 'lbl_تنبيه_مخزون'.tr(),
        message: finalMessage,
        data: {
          'alert_id': response['id'],
          'product_id': productId,
          'product_name': product.displayName,
          'warehouse_name': warehouse.name,
          'current_stock': product.quantity,
          'min_stock': product.minQuantity,
          'alert_level': finalAlertLevel,
        },
      );

      if (kDebugMode) {
        print('✅ Stock alert created for product: ${product.displayName}');
      }

      return {
        'id': response['id'],
        'company_id': response['company_id'],
        'period_id': response['period_id'],
        'product_id': response['product_id'],
        'warehouse_id': response['warehouse_id'],
        'alert_type': response['alert_type'],
        'alert_level': response['alert_level'],
        'message': response['message'],
        'is_resolved': response['is_resolved'],
        'created_at': response['created_at'],
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error creating stock alert: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ حل تنبيه مخزون
  // ============================================================
  Future<bool> resolveStockAlert({
    required String alertId,
    required String resolvedBy,
    String? resolutionNotes,
  }) async {
    try {
      await _supabase.from('stock_alerts').update({
        'is_resolved': true,
        'resolved_at': DateTime.now().toIso8601String(),
        'resolved_by': resolvedBy,
        'resolution_notes': resolutionNotes,
      }).eq('id', alertId);

      if (kDebugMode) {
        print('✅ Stock alert resolved: $alertId');
      }

      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error resolving stock alert: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ حل جميع تنبيهات منتج معين
  // ============================================================
  Future<bool> resolveProductAlerts({
    required String productId,
    required String companyId,
    required String resolvedBy,
  }) async {
    try {
      await _supabase
          .from('stock_alerts')
          .update({
            'is_resolved': true,
            'resolved_at': DateTime.now().toIso8601String(),
            'resolved_by': resolvedBy,
          })
          .eq('company_id', companyId)
          .eq('product_id', productId)
          .eq('is_resolved', false);

      if (kDebugMode) {
        print('✅ All alerts resolved for product: $productId');
      }

      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error resolving product alerts: $e');
      return false;
    }
  }

  // ============================================================
  // 🔍 فحص المخزون وإنشاء تنبيهات تلقائية
  // ============================================================
  Future<List<Map<String, dynamic>>> checkAndCreateAlerts({
    required String companyId,
    String? warehouseId,
    String? periodId,
    String? createdBy,
  }) async {
    try {
      final alerts = <Map<String, dynamic>>[];
      final products = await _productService.getProducts(companyId);

      // إذا تم تحديد مخزن معين، نأخذ فقط المنتجات الموجودة في هذا المخزن
      List<ProductModel> filteredProducts = products;
      if (warehouseId != null) {
        // نأخذ المنتجات التي لها مخزون في هذا المخزن
        final warehouseStock =
            await _warehouseService.getWarehouseStock(warehouseId);
        final productIdsInWarehouse =
            warehouseStock.map((item) => item.productId).toSet();
        filteredProducts = products
            .where((p) => productIdsInWarehouse.contains(p.id))
            .toList();
      }

      for (final product in filteredProducts) {
        // التحقق من المخزون المنخفض
        if (product.quantity <= product.minQuantity) {
          final alert = await createStockAlert(
            companyId: companyId,
            productId: product.id!,
            warehouseId: warehouseId ?? 'default',
            periodId: periodId,
            alertType: 'low_stock',
            createdBy: createdBy,
          );

          if (alert != null) {
            alerts.add(alert);
          }
        }

        // التحقق من تاريخ الانتهاء (إذا كان موجوداً)
        if (product.expiryDate != null &&
            product.expiryDate!
                .isBefore(DateTime.now().add(const Duration(days: 30)))) {
          final alert = await createStockAlert(
            companyId: companyId,
            productId: product.id!,
            warehouseId: warehouseId ?? 'default',
            periodId: periodId,
            alertType: 'expiry_approaching',
            alertLevel: 'warning',
            message:
                '⚠️ المنتج "${product.displayName}" يقترب من تاريخ الانتهاء (${product.expiryDate!.toString().split(' ').first})',
            createdBy: createdBy,
          );

          if (alert != null) {
            alerts.add(alert);
          }
        }
      }

      return alerts;
    } catch (e) {
      if (kDebugMode) print('❌ Error checking and creating alerts: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 إحصائيات التنبيهات
  // ============================================================
  Future<Map<String, dynamic>> getAlertStats({
    required String companyId,
    String? warehouseId,
  }) async {
    try {
      var query = _supabase
          .from('stock_alerts')
          .select('*')
          .eq('company_id', companyId);

      if (warehouseId != null) {
        query = query.eq('warehouse_id', warehouseId);
      }

      final response = await query;

      int total = response.length;
      int resolved = response.where((a) => a['is_resolved'] == true).length;
      int unresolved = total - resolved;

      // إحصائيات حسب المستوى
      final levelStats = <String, int>{};
      final typeStats = <String, int>{};

      for (final alert in response) {
        final level = alert['alert_level'] ?? 'warning';
        final type = alert['alert_type'] ?? 'low_stock';
        levelStats[level] = (levelStats[level] ?? 0) + 1;
        typeStats[type] = (typeStats[type] ?? 0) + 1;
      }

      return {
        'total': total,
        'resolved': resolved,
        'unresolved': unresolved,
        'resolution_rate': total > 0 ? (resolved / total * 100) : 0,
        'by_level': levelStats,
        'by_type': typeStats,
        'recent_alerts': await getUnresolvedAlerts(
          companyId: companyId,
          warehouseId: warehouseId,
        ),
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting alert stats: $e');
      return {
        'total': 0,
        'resolved': 0,
        'unresolved': 0,
        'resolution_rate': 0,
        'by_level': {},
        'by_type': {},
        'recent_alerts': [],
      };
    }
  }

  // ============================================================
  // 🗑️ حذف تنبيه
  // ============================================================
  Future<bool> deleteStockAlert(String alertId) async {
    try {
      await _supabase.from('stock_alerts').delete().eq('id', alertId);

      if (kDebugMode) {
        print('✅ Stock alert deleted: $alertId');
      }

      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error deleting stock alert: $e');
      return false;
    }
  }

  // ============================================================
  // 🧹 تنظيف التنبيهات القديمة
  // ============================================================
  Future<int> cleanOldAlerts({
    required String companyId,
    int daysOld = 90,
  }) async {
    try {
      final cutoffDate = DateTime.now().subtract(Duration(days: daysOld));

      final response = await _supabase
          .from('stock_alerts')
          .delete()
          .eq('company_id', companyId)
          .eq('is_resolved', true)
          .lt('created_at', cutoffDate.toIso8601String())
          .select();

      final count = response.length;

      if (kDebugMode) {
        print('✅ Cleaned $count old alerts');
      }

      return count;
    } catch (e) {
      if (kDebugMode) print('❌ Error cleaning old alerts: $e');
      return 0;
    }
  }

  // ============================================================
  // 🔍 جلب تنبيهات المنتجات منخفضة المخزون (للأجهزة المحمولة)
  // ============================================================
  Future<List<Map<String, dynamic>>> getMobileStockAlerts({
    required String companyId,
    required String userId,
    String? warehouseId,
  }) async {
    try {
      final alerts = await getUnresolvedAlerts(
        companyId: companyId,
        warehouseId: warehouseId,
      );

      // إضافة معلومات إضافية للتطبيق المحمول
      return alerts.map((alert) {
        return {
          ...alert,
          'can_resolve': true,
          'priority': alert['alert_level'] == 'critical' ? 'high' : 'normal',
          'action_required': true,
        };
      }).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting mobile stock alerts: $e');
      return [];
    }
  }
}
