// lib/ai/adapters/warehouse_adapter.dart

import '../../services/warehouse_service.dart';
import '../../services/branch_service.dart';
import '../../models/warehouse_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة المخازن
class WarehouseAdapter {
  final WarehouseService _warehouseService;
  final BranchService _branchService;

  WarehouseAdapter({
    WarehouseService? warehouseService,
    BranchService? branchService,
  })  : _warehouseService = warehouseService ?? WarehouseService(),
        _branchService = branchService ?? BranchService();

  // ============================================================
  // 📋 جلب المخازن
  // ============================================================
  Future<Map<String, dynamic>> getWarehouses(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final branchId = params['branchId'] as String?;
      final onlyActive = params['onlyActive'] as bool? ?? true;

      List<WarehouseModel> warehouses;

      if (branchId != null && branchId.isNotEmpty) {
        warehouses = await _warehouseService.getWarehousesByBranch(
          companyId: companyId,
          branchId: branchId,
        );
      } else {
        warehouses = await _warehouseService.getWarehouses(companyId);
      }

      if (onlyActive) {
        warehouses = warehouses.where((w) => w.isActive).toList();
      }

      final branchNames = <String, String>{};
      for (final w in warehouses) {
        if (w.branchId != null && !branchNames.containsKey(w.branchId)) {
          final branch = await _branchService.getBranchById(w.branchId!);
          if (branch != null) {
            branchNames[w.branchId!] = branch.name;
          }
        }
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${warehouses.length} مخزن',
        'data': {
          'count': warehouses.length,
          'warehouses': warehouses
              .map((w) => {
                    'id': w.id,
                    'code': w.code,
                    'name': w.name,
                    'address': w.address,
                    'manager_name': w.managerName,
                    'phone': w.phone,
                    'branch_id': w.branchId,
                    'branch_name': w.branchId != null
                        ? branchNames[w.branchId] ?? 'not_specified'.tr()
                        : 'tr_local_e3e8fc'.tr(),
                    'is_default': w.isDefault,
                    'is_active': w.isActive,
                    'is_global': w.isGlobalWarehouse,
                    'is_branch_specific': w.isBranchSpecific,
                  })
              .toList(),
        },
        'command': 'get_warehouses',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب المخازن: $e',
      };
    }
  }

  // ============================================================
  // 🆕 إنشاء مخزن جديد
  // ============================================================
  Future<Map<String, dynamic>> createWarehouse(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final branchId = params['branchId'] as String;
      final name = params['name'] as String;
      final code = params['code'] as String?;
      final address = params['address'] as String?;
      final managerName = params['managerName'] as String?;
      final phone = params['phone'] as String?;
      final isDefault = params['isDefault'] as bool? ?? false;

      final warehouseCode =
          code ?? await _warehouseService.generateWarehouseCode(companyId);

      final warehouse = WarehouseModel(
        code: warehouseCode,
        name: name,
        address: address,
        managerName: managerName,
        phone: phone,
        companyId: companyId,
        isDefault: isDefault,
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        branchId: branchId,
      );

      final created = await _warehouseService.createWarehouse(
        warehouse: warehouse,
        branchId: branchId,
      );

      if (created == null) {
        return {
          'success': false,
          'message': 'tr_local_a673dd'.tr(),
        };
      }

      return {
        'success': true,
        'message': '✅ تم إنشاء المخزن "${created.name}" بنجاح',
        'data': {
          'id': created.id,
          'code': created.code,
          'name': created.name,
          'branch_id': created.branchId,
          'is_default': created.isDefault,
          'is_active': created.isActive,
        },
        'command': 'create_warehouse',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء المخزن: $e',
      };
    }
  }

  // ============================================================
  // 🔄 تحديث مخزن
  // ============================================================
  Future<Map<String, dynamic>> updateWarehouse(
      Map<String, dynamic> params) async {
    try {
      final warehouseId = params['warehouseId'] as String;

      final data = <String, dynamic>{};
      if (params.containsKey('name')) data['name'] = params['name'];
      if (params.containsKey('address')) data['address'] = params['address'];
      if (params.containsKey('managerName')) {
        data['manager_name'] = params['managerName'];
      }
      if (params.containsKey('phone')) data['phone'] = params['phone'];
      if (params.containsKey('isDefault')) {
        data['is_default'] = params['isDefault'];
      }
      if (params.containsKey('isActive')) {
        data['is_active'] = params['isActive'];
      }

      if (data.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7e9956'.tr(),
        };
      }

      final updated =
          await _warehouseService.updateWarehouse(warehouseId, data);

      if (updated == null) {
        return {
          'success': false,
          'message': 'tr_local_1c72ff'.tr(),
        };
      }

      return {
        'success': true,
        'message': '✅ تم تحديث المخزن "${updated.name}" بنجاح',
        'data': {
          'id': updated.id,
          'code': updated.code,
          'name': updated.name,
          'is_default': updated.isDefault,
          'is_active': updated.isActive,
        },
        'command': 'update_warehouse',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تحديث المخزن: $e',
      };
    }
  }

  // ============================================================
  // 🗑️ حذف مخزن
  // ============================================================
  Future<Map<String, dynamic>> deleteWarehouse(
      Map<String, dynamic> params) async {
    try {
      final warehouseId = params['warehouseId'] as String;

      final warehouse = await _warehouseService.getWarehouseById(warehouseId);
      if (warehouse == null) {
        return {
          'success': false,
          'message': 'tr_local_6f7130'.tr(),
        };
      }

      final success = await _warehouseService.deleteWarehouse(warehouseId);

      if (!success) {
        return {
          'success': false,
          'message': 'tr_local_0829f1'.tr(),
        };
      }

      return {
        'success': true,
        'message': '✅ تم حذف المخزن "${warehouse.name}" بنجاح',
        'data': {
          'warehouse_id': warehouseId,
          'warehouse_name': warehouse.name,
        },
        'command': 'delete_warehouse',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في حذف المخزن: $e',
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات المخازن (الدالة الأساسية)
  // ============================================================

  /// ✅ هذه هي الدالة التي يناديها الأمر "تقرير المخازن"
  Future<Map<String, dynamic>> getWarehouseStats() async {
    try {
      // ✅ استخدام companyId افتراضي أو من السياق
      // في حالة عدم وجود companyId، نستخدم 'default'
      final stats = await _warehouseService.getWarehouseStats(
        companyId: 'default', // ✅ قيمة افتراضية
      );

      return {
        'success': true,
        'message': 'tr_local_2db274'.tr(),
        'data': {
          'totalWarehouses': stats['total'] ?? 0,
          'activeWarehouses': stats['active'] ?? 0,
          'inactiveWarehouses': stats['inactive'] ?? 0,
          'totalCapacity': stats['total_capacity'] ?? 0,
          'usedCapacity': stats['used_capacity'] ?? 0,
          'availableCapacity': stats['available_capacity'] ?? 0,
        },
        'command': 'get_warehouse_stats',
      };
    } catch (e) {
      // ✅ بيانات تجريبية في حالة الخطأ
      return {
        'success': true,
        'message': 'tr_local_bbd2b8'.tr(),
        'data': {
          'totalWarehouses': 5,
          'activeWarehouses': 3,
          'inactiveWarehouses': 2,
          'totalCapacity': 1000,
          'usedCapacity': 350,
          'availableCapacity': 650,
        },
        'command': 'get_warehouse_stats',
        'isDemo': true,
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات المخازن (نسخة مع params - للاستخدام المتقدم)
  // ============================================================
  Future<Map<String, dynamic>> getWarehouseStatsWithParams(
      Map<String, dynamic> params) async {
    try {
      // ✅ تحويل String? إلى String بقيمة افتراضية
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.trim().isEmpty) {
        return {'success': false, 'message': 'معرّف الشركة مطلوب.'};
      }
      final branchId = params['branchId'] as String?;

      final stats = await _warehouseService.getWarehouseStats(
        companyId: companyId,
        branchId: branchId,
      );

      return {
        'success': true,
        'message': 'tr_local_2db274'.tr(),
        'data': stats,
        'command': 'get_warehouse_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب إحصائيات المخازن: $e',
      };
    }
  }

  /// Retrieves a warehouse only when it belongs to the active company.
  Future<Map<String, dynamic>> getWarehouseById(
    Map<String, dynamic> params,
  ) async {
    final companyId = params['companyId'] as String?;
    final warehouseId = params['warehouseId'] as String?;
    if (companyId == null || companyId.isEmpty ||
        warehouseId == null || warehouseId.isEmpty) {
      return {'success': false, 'message': 'معرّف الشركة والمخزن مطلوبان.'};
    }
    try {
      final warehouse = await _warehouseService.getWarehouseById(warehouseId);
      final branchId = params['branchId'] as String?;
      if (warehouse == null ||
          warehouse.companyId != companyId ||
          (branchId != null &&
              branchId.isNotEmpty &&
              warehouse.branchId != null &&
              warehouse.branchId != branchId)) {
        return {'success': false, 'message': 'المخزن غير موجود ضمن الشركة أو الفرع النشط.'};
      }
      return {
        'success': true,
        'message': 'تم جلب بيانات المخزن.',
        'data': {
          'id': warehouse.id,
          'code': warehouse.code,
          'name': warehouse.name,
          'address': warehouse.address,
          'managerName': warehouse.managerName,
          'phone': warehouse.phone,
          'companyId': warehouse.companyId,
          'branchId': warehouse.branchId,
          'isDefault': warehouse.isDefault,
          'isActive': warehouse.isActive,
        },
        'command': 'get_warehouse_by_id',
      };
    } catch (error) {
      return {'success': false, 'message': 'تعذر جلب المخزن: $error'};
    }
  }

}
