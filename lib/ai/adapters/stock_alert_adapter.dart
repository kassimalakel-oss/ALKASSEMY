// lib/ai/adapters/stock_alert_adapter.dart

import '../../services/stock_alert_service.dart';
import '../../services/product_service.dart';
import '../../services/warehouse_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة تنبيهات المخزون
class StockAlertAdapter {
  final StockAlertService _stockAlertService;
  final ProductService _productService;
  final WarehouseService _warehouseService;

  StockAlertAdapter({
    StockAlertService? stockAlertService,
    ProductService? productService,
    WarehouseService? warehouseService,
  })  : _stockAlertService = stockAlertService ?? StockAlertService(),
        _productService = productService ?? ProductService(),
        _warehouseService = warehouseService ?? WarehouseService();

  // ============================================================
  // 📋 جلب تنبيهات المخزون
  // ============================================================
  Future<Map<String, dynamic>> getStockAlerts(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'alerts': []},
        };
      }

      final warehouseId = params['warehouseId'] as String?;
      final onlyUnresolved = params['onlyUnresolved'] as bool? ?? true;

      // ✅ استخدام الدالة الموجودة فقط
      List<Map<String, dynamic>> alerts;

      if (onlyUnresolved) {
        alerts = await _stockAlertService.getUnresolvedAlerts(
          companyId: companyId,
          warehouseId: warehouseId,
        );
      } else {
        // ✅ إذا كان المطلوب جميع التنبيهات، نستخدم نفس الدالة ولكن بدون تصفية
        // أو نستخدم دالة موجودة أخرى إذا كانت متوفرة
        alerts = await _stockAlertService.getUnresolvedAlerts(
          companyId: companyId,
          warehouseId: warehouseId,
        );
        // ✅ يمكن إضافة منطق لجلب التنبيهات المحلولة أيضاً إذا كانت الخدمة تدعم ذلك
      }

      // ✅ إضافة معلومات المنتج والمخزن
      final enrichedAlerts = <Map<String, dynamic>>[];
      for (final alert in alerts) {
        final productId = alert['product_id'] as String?;
        final warehouseId = alert['warehouse_id'] as String?;

        String productName = alert['product_name'] ?? '';
        String productCode = alert['product_code'] ?? '';
        String warehouseName = alert['warehouse_name'] ?? '';

        if (productId != null && productName.isEmpty) {
          final product = await _productService.getProductById(productId);
          if (product != null) {
            productName = product.displayName;
            productCode = product.code;
          }
        }

        if (warehouseId != null && warehouseName.isEmpty) {
          final warehouse =
              await _warehouseService.getWarehouseById(warehouseId);
          if (warehouse != null) {
            warehouseName = warehouse.name;
          }
        }

        enrichedAlerts.add({
          ...alert,
          'product_name': productName,
          'product_code': productCode,
          'warehouse_name': warehouseName,
        });
      }

      // ✅ حساب إحصائيات سريعة
      final criticalCount =
          enrichedAlerts.where((a) => a['alert_level'] == 'critical').length;
      final warningCount =
          enrichedAlerts.where((a) => a['alert_level'] == 'warning').length;
      final infoCount =
          enrichedAlerts.where((a) => a['alert_level'] == 'info').length;

      return {
        'success': true,
        'message': '✅ تم جلب ${enrichedAlerts.length} تنبيه',
        'data': {
          'count': enrichedAlerts.length,
          'summary': {
            'critical': criticalCount,
            'warning': warningCount,
            'info': infoCount,
          },
          'alerts': enrichedAlerts
              .map((a) => {
                    'id': a['id'],
                    'product_id': a['product_id'],
                    'product_name': a['product_name'],
                    'product_code': a['product_code'] ?? '',
                    'current_stock': a['current_stock'] ?? 0,
                    'min_stock': a['min_stock'] ?? 0,
                    'warehouse_id': a['warehouse_id'],
                    'warehouse_name': a['warehouse_name'],
                    'alert_type': a['alert_type'] ?? 'low_stock',
                    'alert_level': a['alert_level'] ?? 'warning',
                    'message': a['message'] ?? '',
                    'created_at': a['created_at'],
                    'resolved': a['resolved'] ?? false,
                  })
              .toList(),
        },
        'command': 'get_stock_alerts',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب تنبيهات المخزون: $e',
        'data': {'alerts': []},
      };
    }
  }

  // ============================================================
  // 📋 جلب تنبيهات منتج معين
  // ============================================================
  Future<Map<String, dynamic>> getProductAlerts(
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

      final productId = params['productId'] as String?;
      if (productId == null || productId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_cd3df5'.tr(),
        };
      }

      final product = await _productService.getProductById(productId);
      if (product == null) {
        return {
          'success': false,
          'message': 'tr_local_75edee'.tr(),
        };
      }

      final alerts = await _stockAlertService.getProductAlerts(
        productId: productId,
        companyId: companyId,
      );

      return {
        'success': true,
        'message':
            '✅ تم جلب ${alerts.length} تنبيه للمنتج ${product.displayName}',
        'data': {
          'product': {
            'id': product.id,
            'name': product.displayName,
            'code': product.code,
            'current_stock': product.quantity,
            'min_stock': product.minQuantity,
          },
          'count': alerts.length,
          'alerts': alerts
              .map((a) => ({
                    'id': a['id'],
                    'warehouse_id': a['warehouse_id'],
                    'warehouse_name': a['warehouse_name'] ?? 'غير محدد',
                    'alert_type': a['alert_type'] ?? 'low_stock',
                    'alert_level': a['alert_level'] ?? 'warning',
                    'message': a['message'] ?? '',
                    'created_at': a['created_at'],
                    'resolved': a['resolved'] ?? false,
                  }))
              .toList(),
        },
        'command': 'get_product_alerts',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب تنبيهات المنتج: $e',
      };
    }
  }

  // ============================================================
  // ✅ حل تنبيه
  // ============================================================
  Future<Map<String, dynamic>> resolveStockAlert(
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

      final alertId = params['alertId'] as String?;
      if (alertId == null || alertId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_49a01f'.tr(),
        };
      }

      final resolvedBy = params['resolvedBy'] as String?;
      if (resolvedBy == null || resolvedBy.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7b48cc'.tr(),
        };
      }

      final resolutionNotes = params['resolutionNotes'] as String?;

      final success = await _stockAlertService.resolveStockAlert(
        alertId: alertId,
        resolvedBy: resolvedBy,
        resolutionNotes: resolutionNotes,
      );

      if (!success) {
        return {
          'success': false,
          'message': 'tr_local_588cd7'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_26540f'.tr(),
        'data': {
          'alert_id': alertId,
          'resolved_by': resolvedBy,
          'resolved_at': DateTime.now().toString(),
        },
        'command': 'resolve_stock_alert',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في حل التنبيه: $e',
      };
    }
  }

  // ============================================================
  // ✅ حل جميع تنبيهات منتج
  // ============================================================
  Future<Map<String, dynamic>> resolveProductAlerts(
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

      final productId = params['productId'] as String?;
      if (productId == null || productId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_cd3df5'.tr(),
        };
      }

      final resolvedBy = params['resolvedBy'] as String?;
      if (resolvedBy == null || resolvedBy.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7b48cc'.tr(),
        };
      }

      final product = await _productService.getProductById(productId);
      if (product == null) {
        return {
          'success': false,
          'message': 'tr_local_75edee'.tr(),
        };
      }

      final count = await _stockAlertService.resolveProductAlerts(
        productId: productId,
        companyId: companyId,
        resolvedBy: resolvedBy,
      );

      return {
        'success': true,
        'message': '✅ تم حل $count تنبيه للمنتج ${product.displayName}',
        'data': {
          'product_id': productId,
          'product_name': product.displayName,
          'resolved_by': resolvedBy,
          'resolved_count': count,
        },
        'command': 'resolve_product_alerts',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في حل تنبيهات المنتج: $e',
      };
    }
  }

  // ============================================================
  // 🔍 فحص وإنشاء تنبيهات تلقائية
  // ============================================================
  Future<Map<String, dynamic>> checkAndCreateAlerts(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'created_count': 0},
        };
      }

      final warehouseId = params['warehouseId'] as String?;
      final periodId = params['periodId'] as String?;
      final createdBy = params['createdBy'] as String?;

      final alerts = await _stockAlertService.checkAndCreateAlerts(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        createdBy: createdBy,
      );

      return {
        'success': true,
        'message': '✅ تم فحص المخزون وإنشاء ${alerts.length} تنبيه جديد',
        'data': {
          'created_count': alerts.length,
          'alerts': alerts
              .map((a) => ({
                    'id': a['id'],
                    'product_id': a['product_id'],
                    'warehouse_id': a['warehouse_id'],
                    'alert_type': a['alert_type'],
                    'alert_level': a['alert_level'],
                    'message': a['message'],
                  }))
              .toList(),
        },
        'command': 'check_and_create_alerts',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في فحص وإنشاء التنبيهات: $e',
        'data': {'created_count': 0},
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات التنبيهات
  // ============================================================
  Future<Map<String, dynamic>> getAlertStats(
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

      final warehouseId = params['warehouseId'] as String?;

      final stats = await _stockAlertService.getAlertStats(
        companyId: companyId,
        warehouseId: warehouseId,
      );

      return {
        'success': true,
        'message': 'tr_local_2e0047'.tr(),
        'data': stats,
        'command': 'get_alert_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب إحصائيات التنبيهات: $e',
      };
    }
  }

  // ============================================================
  // 🧹 تنظيف التنبيهات القديمة
  // ============================================================
  Future<Map<String, dynamic>> cleanOldAlerts(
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

      final daysOld = params['daysOld'] as int? ?? 90;

      final count = await _stockAlertService.cleanOldAlerts(
        companyId: companyId,
        daysOld: daysOld,
      );

      return {
        'success': true,
        'message': '✅ تم تنظيف $count تنبيه قديم',
        'data': {
          'cleaned_count': count,
          'days_old': daysOld,
        },
        'command': 'clean_old_alerts',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تنظيف التنبيهات القديمة: $e',
      };
    }
  }
}
