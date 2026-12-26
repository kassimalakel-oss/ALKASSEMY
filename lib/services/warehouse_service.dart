// lib/services/warehouse_service.dart
// ============================================================
// 🔧 نسخة مُصحَّحة — إنهاء النظام الرابع (warehouse_inventory):
//    - setWarehouseStock: كانت تكتب في جدول منفصل لا يراه أحد —
//      الآن حركة تسوية عبر المحرك الموحد → التريغر يصون كل الجداول
//    - getWarehouseStock: كانت تقرأ warehouse_inventory (تعكس فقط
//      الأرصدة الافتتاحية القديمة) — الآن تقرأ item_warehouse_stock
//      (كل الأرصدة: افتتاحي + شراء + بيع + تسويات)
//    ⚠️ بعد اكتمال الترحيل: جدول warehouse_inventory يُسقط نهائياً
//      (مسجل في جولة تنظيف القاعدة)
// ============================================================
import 'package:flutter/foundation.dart';
import '../data/offline/offline_cache_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/warehouse_model.dart';
import '../models/product_inventory_model.dart';
import '../services/subscription_service.dart';
import 'notification_service.dart';
import 'auth_service.dart';
import 'stock_movement_service.dart';

import 'package:easy_localization/easy_localization.dart';
class WarehouseService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final NotificationService _notificationService = NotificationService();
  final SubscriptionService _subscriptionService = SubscriptionService();

  // 🆕 المحرك الموحد — المسار الوحيد لأي تغيير كمية
  final StockMovementService _stockMovementService = StockMovementService();

  AuthService? _authService;

  void setAuthService(AuthService authService) {
    _authService = authService;
  }

  // ============================================================
  // 🆕 فحص صلاحية الاشتراك قبل إنشاء مخزن
  // ============================================================
  Future<Map<String, dynamic>> _checkSubscriptionBeforeCreate(
      String companyId) async {
    try {
      final isValid = await _subscriptionService.isSubscriptionValid(companyId);
      if (!isValid) {
        final isTrial = await _subscriptionService.isTrialActive(companyId);
        if (!isTrial) {
          return {
            'can_create': false,
            'message':
                'tr_local_f4e761'.tr(),
            'reason': 'expired',
          };
        }
      }

      final limits = await _subscriptionService.getCurrentLimits(companyId);
      if (limits != null && limits.containsKey('max_branches')) {
        final maxBranches = (limits['max_branches'] ?? 1) as int;
        final warehousesResponse = await _supabase
            .from(SupabaseConfig.tableWarehouses)
            .select('id')
            .eq('company_id', companyId)
            .eq('is_active', true);
        final warehousesCount = warehousesResponse.length;

        if (warehousesCount >= maxBranches) {
          return {
            'can_create': false,
            'message':
                'وصلت للحد الأقصى للمخازن ($maxBranches مخزن). قم بترقية اشتراكك.',
            'reason': 'limit_reached',
            'current': warehousesCount,
            'max': maxBranches,
          };
        }
      }

      return {
        'can_create': true,
        'message': 'tr_local_f0bb72'.tr(),
        'reason': 'ok',
      };
    } catch (e) {
      return {
        'can_create': true,
        'message': 'tr_local_411091'.tr(),
        'reason': 'error_bypass',
      };
    }
  }

  // ============================================================
  // 🆕 فحص إمكانية إنشاء مخزن
  // ============================================================
  Future<bool> checkCanCreateWarehouse(String companyId) async {
    final check = await _checkSubscriptionBeforeCreate(companyId);
    return check['can_create'] == true;
  }

  // ============================================================
  // 🆕 جلب رسالة الخطأ
  // ============================================================
  Future<String?> getSubscriptionErrorMessage(String companyId) async {
    final check = await _checkSubscriptionBeforeCreate(companyId);
    return check['can_create'] == true ? null : check['message'] as String?;
  }

  // ============================================================
  // 📋 جلب جميع المخازن لشركة معينة
  // ============================================================
  Future<List<WarehouseModel>> getWarehouses(String companyId) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('name');
      final rows = List<Map<String, dynamic>>.from(response);
      await cache.replaceScope(
        companyId: companyId,
        entityType: 'warehouses',
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: 'warehouses',
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(WarehouseModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouses: $e');
      final cached = await cache.getAll(companyId: companyId, entityType: 'warehouses');
      return cached.map((record) => WarehouseModel.fromJson(record.payload)).toList();
    }
  }

  // ============================================================
  // جلب المخازن حسب الفرع
  // ============================================================
  Future<List<WarehouseModel>> getWarehousesByBranch({
    required String companyId,
    required String branchId,
  }) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select()
          .eq('company_id', companyId)
          .eq('branch_id', branchId)
          .eq('is_active', true)
          .order('name');

      return response.map((json) => WarehouseModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouses by branch: $e');
      return [];
    }
  }

  // ============================================================
  // جلب المخازن للفرع الحالي
  // ============================================================
  Future<List<WarehouseModel>> getWarehousesForCurrentBranch() async {
    try {
      if (_authService == null) return [];

      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;

      if (companyId == null || currentBranchId == null) return [];

      return await getWarehousesByBranch(
        companyId: companyId,
        branchId: currentBranchId,
      );
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouses for current branch: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب المخزن الافتراضي لفرع معين
  // 🔧 إصلاح: limit(1) قبل maybeSingle — لو وُجد أكثر من افتراضي
  //    (حتى تركيب الفهرس الفريد) لا يتعطل الاستعلام
  // ============================================================
  Future<WarehouseModel?> getDefaultWarehouseForBranch({
    required String companyId,
    required String branchId,
  }) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select()
          .eq('company_id', companyId)
          .eq('branch_id', branchId)
          .eq('is_default', true)
          .eq('is_active', true)
          .order('created_at')
          .limit(1)
          .maybeSingle();

      if (response == null) return null;
      return WarehouseModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching default warehouse for branch: $e');
      return null;
    }
  }

  // ============================================================
  // 📋 جلب المخزن الافتراضي العام (لجميع الفروع)
  // 🔧 نفس إصلاح تعدد الافتراضيات
  // ============================================================
  Future<WarehouseModel?> getDefaultWarehouse(String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select()
          .eq('company_id', companyId)
          .eq('is_default', true)
          .eq('is_active', true)
          .order('created_at')
          .limit(1)
          .maybeSingle();

      if (response == null) return null;
      return WarehouseModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching default warehouse: $e');
      return null;
    }
  }

  // ============================================================
  // 📋 جلب مخزن بالمعرف
  // ============================================================
  Future<WarehouseModel?> getWarehouseById(String id) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select()
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return WarehouseModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouse by id: $e');
      return null;
    }
  }

  // ============================================================
  // 📋 جلب مخزن بالكود
  // ============================================================
  Future<WarehouseModel?> getWarehouseByCode(
      String companyId, String code) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select()
          .eq('company_id', companyId)
          .eq('code', code)
          .maybeSingle();

      if (response == null) return null;
      return WarehouseModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouse by code: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ إنشاء مخزن جديد (مع فحص الاشتراك)
  // ============================================================
  Future<WarehouseModel?> createWarehouse({
    required WarehouseModel warehouse,
    required String branchId,
  }) async {
    try {
      final check = await _checkSubscriptionBeforeCreate(warehouse.companyId);
      if (!check['can_create']) {
        if (kDebugMode) print('🚫 ${check['message']}');
        throw Exception(check['message']);
      }

      final existing =
          await getWarehouseByCode(warehouse.companyId, warehouse.code);
      if (existing != null) {
        throw Exception('مخزن بنفس الرقم ${warehouse.code} موجود مسبقاً');
      }

      if (warehouse.isDefault) {
        await _supabase
            .from(SupabaseConfig.tableWarehouses)
            .update({'is_default': false})
            .eq('company_id', warehouse.companyId)
            .eq('branch_id', branchId);
      }

      final warehouseData = warehouse.toJson();
      warehouseData['branch_id'] = branchId;

      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .insert(warehouseData)
          .select()
          .single();

      final createdWarehouse = WarehouseModel.fromJson(response);

      if (createdWarehouse.id != null) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: warehouse.companyId,
          type: 'warehouse_created',
          title: 'lbl_مخزن_جديد'.tr(),
          message:
              'تم إنشاء مخزن "${createdWarehouse.name}"${createdWarehouse.isDefault ? ' (افتراضي)' : ''}',
          data: {'warehouse_id': createdWarehouse.id},
        );
      }

      return createdWarehouse;
    } catch (e) {
      if (kDebugMode) print('Error creating warehouse: $e');
      rethrow;
    }
  }

  // ============================================================
  // 🔄 تحديث مخزن
  // ============================================================
  Future<WarehouseModel?> updateWarehouse(
      String id, Map<String, dynamic> data) async {
    try {
      if (data['is_default'] == true) {
        final warehouse = await getWarehouseById(id);
        if (warehouse != null && warehouse.branchId != null) {
          await _supabase
              .from(SupabaseConfig.tableWarehouses)
              .update({'is_default': false})
              .eq('company_id', warehouse.companyId)
              .eq('branch_id', warehouse.branchId!);
        }
      }

      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .update(data)
          .eq('id', id)
          .select()
          .single();

      final updatedWarehouse = WarehouseModel.fromJson(response);

      if (data['is_default'] == true) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: updatedWarehouse.companyId,
          type: 'warehouse_updated',
          title: 'lbl_تحديث_مخزن'.tr(),
          message: 'تم تعيين مخزن "${updatedWarehouse.name}" كمخزن افتراضي',
          data: {'warehouse_id': updatedWarehouse.id},
        );
      }

      return updatedWarehouse;
    } catch (e) {
      if (kDebugMode) print('Error updating warehouse: $e');
      return null;
    }
  }

  // ============================================================
  // 🗑️ حذف مخزن (تعطيل فقط)
  // ============================================================
  Future<bool> deleteWarehouse(String id) async {
    try {
      final warehouse = await getWarehouseById(id);

      await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .update({'is_active': false}).eq('id', id);

      if (warehouse != null) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: warehouse.companyId,
          type: 'warehouse_deleted',
          title: 'lbl_تعطيل_مخزن'.tr(),
          message: 'تم تعطيل مخزن "${warehouse.name}"',
          data: {'warehouse_id': id},
        );
      }

      return true;
    } catch (e) {
      if (kDebugMode) print('Error deleting warehouse: $e');
      return false;
    }
  }

  // ============================================================
  // 🔍 البحث عن مخازن (مع دعم الفرع)
  // ============================================================
  Future<List<WarehouseModel>> searchWarehouses({
    required String companyId,
    required String query,
    String? branchId,
  }) async {
    try {
      var queryBuilder = _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .or('name.ilike.%$query%,code.ilike.%$query%');

      if (branchId != null) {
        queryBuilder = queryBuilder.eq('branch_id', branchId);
      }

      final response = await queryBuilder.limit(20);

      return response.map((json) => WarehouseModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error searching warehouses: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 إحصائيات المخازن (مع دعم الفرع)
  // ============================================================
  Future<Map<String, dynamic>> getWarehouseStats({
    required String companyId,
    String? branchId,
  }) async {
    try {
      List<WarehouseModel> warehouses;

      if (branchId != null) {
        warehouses = await getWarehousesByBranch(
          companyId: companyId,
          branchId: branchId,
        );
      } else {
        warehouses = await getWarehouses(companyId);
      }

      return {
        'total': warehouses.length,
        'active': warehouses.where((w) => w.isActive).length,
        'default': warehouses.where((w) => w.isDefault).length,
      };
    } catch (e) {
      return {'total': 0, 'active': 0, 'default': 0};
    }
  }

  // ============================================================
  // 🏢 جلب إحصائيات المخازن للفرع الحالي
  // ============================================================
  Future<Map<String, dynamic>> getCurrentBranchWarehouseStats() async {
    try {
      if (_authService == null) {
        return {'total': 0, 'active': 0, 'default': 0};
      }

      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;

      if (companyId == null || currentBranchId == null) {
        return {'total': 0, 'active': 0, 'default': 0};
      }

      return await getWarehouseStats(
        companyId: companyId,
        branchId: currentBranchId,
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching current branch warehouse stats: $e');
      }
      return {'total': 0, 'active': 0, 'default': 0};
    }
  }

  // ============================================================
  // 🆕 توليد كود مخزن تلقائي
  // 🔧 ترقيم ذرّي عبر RPC مع fallback للطريقة القديمة
  // ============================================================
  Future<String> generateWarehouseCode(String companyId) async {
    // 1) العداد الذرّي (الأولوية)
    try {
      final result = await _supabase.rpc('next_doc_number', params: {
        'p_company_id': companyId,
        'p_doc_type': 'warehouse',
      });
      if (result != null) {
        final n = result is num
            ? result.toInt()
            : int.tryParse(result.toString());
        if (n != null && n > 0) {
          return 'WH-${n.toString().padLeft(4, '0')}';
        }
      }
    } catch (_) {
      // الدالة غير منشأة → الطريقة القديمة
    }

    // 2) الطريقة القديمة (fallback)
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select('code')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(1);

      if (response.isEmpty) {
        return 'WH-0001';
      }

      final lastCode = response[0]['code'] as String;
      final match = RegExp(r'WH-(\d+)').firstMatch(lastCode);
      if (match != null) {
        final num = int.parse(match.group(1)!) + 1;
        return 'WH-${num.toString().padLeft(4, '0')}';
      }

      return 'WH-0001';
    } catch (e) {
      return 'WH-${DateTime.now().millisecondsSinceEpoch}';
    }
  }

  // ============================================================
  // ✅ إضافة/تحديث كمية منتج في مخزن
  // 🔧 الإصلاح الجوهري: كانت تكتب في warehouse_inventory (النظام
  //    الرابع — جدول لا يقرؤه أحد غير getWarehouseStock القديمة).
  //    الآن: حركة تسوية (adjustment) عبر المحرك الموحد → التريغر
  //    يحدّث products + item_warehouse_stock + branch_inventory.
  //    التوقيع كما هو — كل الشاشات المستدعية تعمل بلا تعديل.
  // ============================================================
  Future<void> setWarehouseStock({
    required String productId,
    required String warehouseId,
    required double quantity,
    required String companyId,
  }) async {
    try {
      if (quantity < 0) {
        throw ArgumentError('tr_local_968ea1'.tr());
      }

      // جلب فرع المخزن (ليُحدَّث branch_inventory أيضاً عند توفره)
      final warehouse = await getWarehouseById(warehouseId);
      final userId = Supabase.instance.client.auth.currentUser?.id ?? '';

      // 🔧 تسوية إلى الكمية المطلوبة — الفرق يُرحَّل حركة واحدة
      //    (لو الفرق صفر: لا شيء يُرحَّل — سلوك سليم)
      await _stockMovementService.createStockAdjustment(
        productId: productId,
        warehouseId: warehouseId,
        newQuantity: quantity,
        companyId: companyId,
        userId: userId,
        branchId: warehouse?.branchId,
        notes: 'tr_local_37794e'.tr(),
      );

      if (kDebugMode) {
        print(
            '✅ setWarehouseStock عبر المحرك الموحد: product=$productId, warehouse=$warehouseId, qty=$quantity');
      }
    } catch (e) {
      if (kDebugMode) print('❌ Error setting warehouse stock: $e');
      rethrow;
    }
  }

  // ============================================================
  // 🆕 دوال المخزون (ProductInventoryModel)
  // ============================================================

  /// جلب مخزون مخزن معين
  /// 🔧 الإصلاح الجوهري: كانت تقرأ warehouse_inventory (لا تعكس إلا
  ///    الأرصدة الافتتاحية القديمة — الشراء والبيع غير مرئيين فيها).
  ///    الآن تقرأ item_warehouse_stock — كاش المحرك الموحد الذي
  ///    يحمل كل الأرصدة. الشكل (shape) مطابق للقديم حتى يعمل
  ///    ProductInventoryModel دون تعديل.
  Future<List<ProductInventoryModel>> getWarehouseStock(
      String warehouseId) async {
    try {
      final response = await _supabase
          .from('item_warehouse_stock')
          .select('''
            *,
            products:product_id (id, name, name_ar, code, barcode, unit, purchase_price, selling_price, min_quantity, max_quantity, expiry_date)
          ''')
          .eq('warehouse_id', warehouseId)
          .gt('quantity', 0)
          .order('product_id');

      // 🔄 تحويل الشكل للتوافق مع ProductInventoryModel
      //    (ملء الحقول التي كانت تأتي من الجدول القديم)
      final adapted = response.map<Map<String, dynamic>>((json) {
        final product = (json['products'] as Map<String, dynamic>?) ?? {};
        return {
          ...json,
          'min_quantity': product['min_quantity'] ?? 0,
          'max_quantity': product['max_quantity'] ?? 0,
          'last_updated': json['updated_at'],
        };
      }).toList();

      return adapted
          .map((json) => ProductInventoryModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouse stock: $e');
      return [];
    }
  }

  /// جلب المخزون المنخفض في مخزن معين
  Future<List<ProductInventoryModel>> getWarehouseLowStock(
      String warehouseId) async {
    try {
      final allStock = await getWarehouseStock(warehouseId);
      return allStock.where((item) => item.isLowStock).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouse low stock: $e');
      return [];
    }
  }

  /// جلب المخزون النافذ في مخزن معين
  Future<List<ProductInventoryModel>> getWarehouseOutOfStock(
      String warehouseId) async {
    try {
      final allStock = await getWarehouseStock(warehouseId);
      return allStock.where((item) => item.isOutOfStock).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouse out of stock: $e');
      return [];
    }
  }

  /// جلب ملخص المخزون لمخزن معين
  Future<Map<String, dynamic>> getWarehouseStockSummary(
      String warehouseId) async {
    try {
      final allStock = await getWarehouseStock(warehouseId);

      double totalCost = 0;
      double totalSalesValue = 0;
      int totalProducts = allStock.length;
      int lowStock = 0;
      int outOfStock = 0;

      for (var item in allStock) {
        totalCost += item.costValue;
        totalSalesValue += item.salesValue;
        if (item.isOutOfStock) outOfStock++;
        if (item.isLowStock) lowStock++;
      }

      return {
        'total_products': totalProducts,
        'low_stock': lowStock,
        'out_of_stock': outOfStock,
        'total_cost': totalCost,
        'total_sales_value': totalSalesValue,
        'expected_profit': totalSalesValue - totalCost,
      };
    } catch (e) {
      if (kDebugMode) print('Error fetching warehouse stock summary: $e');
      return {
        'total_products': 0,
        'low_stock': 0,
        'out_of_stock': 0,
        'total_cost': 0,
        'total_sales_value': 0,
        'expected_profit': 0,
      };
    }
  }

  /// جلب إحصائيات المخزون لجميع المخازن في فرع
  Future<Map<String, dynamic>> getBranchStockSummary(String branchId) async {
    try {
      final warehouses = await _supabase
          .from(SupabaseConfig.tableWarehouses)
          .select('id, name')
          .eq('branch_id', branchId)
          .eq('is_active', true);

      final List<Map<String, dynamic>> warehouseSummaries = [];
      int totalProducts = 0;
      double totalCost = 0;
      double totalSalesValue = 0;

      for (var wh in warehouses) {
        final summary = await getWarehouseStockSummary(wh['id'] as String);
        warehouseSummaries.add({
          'warehouse_id': wh['id'],
          'warehouse_name': wh['name'],
          ...summary,
        });
        totalProducts += summary['total_products'] as int;
        totalCost += summary['total_cost'] as double;
        totalSalesValue += summary['total_sales_value'] as double;
      }

      return {
        'total_warehouses': warehouses.length,
        'total_products': totalProducts,
        'total_cost': totalCost,
        'total_sales_value': totalSalesValue,
        'expected_profit': totalSalesValue - totalCost,
        'warehouses': warehouseSummaries,
      };
    } catch (e) {
      if (kDebugMode) print('Error fetching branch stock summary: $e');
      return {
        'total_warehouses': 0,
        'total_products': 0,
        'total_cost': 0,
        'total_sales_value': 0,
        'expected_profit': 0,
        'warehouses': [],
      };
    }
  }
}