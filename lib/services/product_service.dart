// lib/services/product_service.dart
// ============================================================
// 🔧 نسخة مُصحَّحة — الصنف تعريف فقط، الكمية من الحركات فقط
// المبدأ: لا كتابة مباشرة لأي كمية (products.quantity /
// branch_inventory) من هذا الملف. كل تغيير كمية يمر عبر
// StockMovementService → التريغر يصون كل جداول الرصيد ذرّياً.
// ⚠️ يتطلب: SQL الترحيل + stock_movement_service.dart الجديد
// ============================================================
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../config/supabase_config.dart';
import '../models/product_model.dart';
import '../data/offline/offline_cache_repository.dart';
import '../data/offline/offline_device_identity.dart';
import '../data/offline/offline_document_repository.dart';
import '../data/offline/offline_operation_id.dart';
import 'offline_sync_service.dart';
import '../models/product_inventory_model.dart';
import '../services/subscription_service.dart';
import 'auth_service.dart';
import 'stock_movement_service.dart';
import 'period_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class ProductService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final SubscriptionService _subscriptionService = SubscriptionService();
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();
  final PeriodService _periodService = PeriodService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // 🆕 محرك المخزون الموحد — المسار الوحيد لأي تغيير كمية
  final StockMovementService _stockMovementService = StockMovementService();

  AuthService? _authService;

  void setAuthService(AuthService authService) {
    _authService = authService;
  }

  // ============================================================
  // 🆕 مساعدات داخلية (إصلاح مشكلة NULL مقابل '' وتحديد المخزن)
  // ============================================================

  /// جلب company_id و warehouse_id الافتراضي للصنف
  Future<Map<String, dynamic>?> _getProductInfo(String productId) async {
    try {
      final r = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select('company_id, branch_id, warehouse_id, name, purchase_price, purchase_price_currency_code')
          .eq('id', productId)
          .maybeSingle();
      if (r == null) {
        return null;
      }
      return {
        'company_id': r['company_id'] as String?,
        'branch_id': r['branch_id'] as String?,
        'warehouse_id': r['warehouse_id'] as String?,
        'name': r['name'] as String?,
        'purchase_price': r['purchase_price'],
        'purchase_price_currency_code': r['purchase_price_currency_code'],
      };
    } catch (e) {
      if (kDebugMode) {
        print('Error getting product info: $e');
      }
      return null;
    }
  }

  /// Resolves the default warehouse from the online source or the scoped offline snapshot.
  Future<String?> _resolveWarehouseId({
    required String companyId,
    String? preferredWarehouseId,
    String? productWarehouseId,
    String? branchId,
  }) async {
    if (preferredWarehouseId != null && preferredWarehouseId.isNotEmpty) {
      return preferredWarehouseId;
    }
    if (productWarehouseId != null && productWarehouseId.isNotEmpty) {
      return productWarehouseId;
    }
    final requestedBranchId = branchId ?? _authService?.currentBranchId;
    final cached = await _offlineCache.getAll(
      companyId: companyId,
      entityType: 'warehouses',
    );
    List<Map<String, dynamic>> chooseWarehouseRows(
        Iterable<Map<String, dynamic>> source) {
      final rows = source.where((row) =>
        row['is_active'] != false &&
        (requestedBranchId == null || requestedBranchId.isEmpty ||
         row['branch_id'] == null ||
         row['branch_id'].toString() == requestedBranchId)
      ).toList();
      rows.sort((a, b) {
        final aBranch = a['branch_id']?.toString() == requestedBranchId ? 1 : 0;
        final bBranch = b['branch_id']?.toString() == requestedBranchId ? 1 : 0;
        if (aBranch != bBranch) {
          return bBranch.compareTo(aBranch);
        }
        final aDefault = a['is_default'] == true ? 1 : 0;
        final bDefault = b['is_default'] == true ? 1 : 0;
        return bDefault.compareTo(aDefault);
      });
      return rows;
    }
    try {
      final response = await _supabase
          .from('warehouses')
          .select('id,company_id,branch_id,is_active,is_default,created_at')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('created_at');
      final rows = List<Map<String, dynamic>>.from(response);
      await _offlineCache.replaceScope(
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
      final selected = chooseWarehouseRows(rows);
      return selected.isEmpty ? null : selected.first['id']?.toString();
    } catch (error) {
      if (kDebugMode) {
        print('Using cached warehouses for offline product opening: $error');
      }
      final selected = chooseWarehouseRows(cached.map((record) => record.payload));
      return selected.isEmpty ? null : selected.first['id']?.toString();
    }
  }

  Future<String?> _getCompanyBaseCurrency(String companyId) async {
    try {
      final settings = await _supabase
          .from('company_settings')
          .select('company_id,base_currency_code,updated_at')
          .eq('company_id', companyId)
          .maybeSingle();
      if (settings != null) {
        final row = Map<String, dynamic>.from(settings);
        await _offlineCache.put(OfflineCacheRecord(
          companyId: companyId,
          entityType: 'company_settings',
          entityId: companyId,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
          serverVersion: row['updated_at']?.toString(),
        ));
        final code = row['base_currency_code']?.toString().trim();
        if (code != null && code.isNotEmpty) {
          return code.toUpperCase();
        }
      }
    } catch (error) {
      if (kDebugMode) {
        print('Using cached company currency for offline product creation: $error');
      }
    }
    final cached = await _offlineCache.getByEntityId(
      entityType: 'company_settings',
      entityId: companyId,
    );
    final code = cached?.payload['base_currency_code']?.toString().trim();
    return code == null || code.isEmpty ? null : code.toUpperCase();
  }

  /// Call while online to prime the small set of reference data needed for
  /// offline product creation with opening stock.
  Future<void> warmOfflineProductContext({required String companyId}) async {
    try {
      await Future.wait([
        _getCompanyBaseCurrency(companyId),
        _periodService.getOpenPeriods(companyId),
        _resolveWarehouseId(
          companyId: companyId,
          branchId: _authService?.currentBranchId,
        ),
        _exchangeRateService.getCompanyExchangeRates(companyId),
      ]);
    } catch (error) {
      if (kDebugMode) {
        print('Offline product reference warm-up incomplete: $error');
      }
    }
  }

  Future<OfflineCacheRecord?> _getProductRecordForMutation(String productId) async {
    final companyId = await _authService?.getCurrentCompanyId();
    if (companyId != null && companyId.isNotEmpty) {
      final branchIds = <String>{
        _authService?.currentBranchId ?? '',
        '',
      };
      for (final branchId in branchIds) {
        final scopedRows = await _offlineCache.getAll(
          companyId: companyId,
          branchId: branchId,
          entityType: 'products',
          includeDeleted: true,
        );
        for (final row in scopedRows) {
          if (row.entityId == productId) {
            return row;
          }
        }
      }
    }
    final cached = await _offlineCache.getByEntityId(
      entityType: 'products',
      entityId: productId,
    );
    if (cached != null) {
      return cached;
    }
    try {
      final row = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('id', productId)
          .maybeSingle();
      if (row == null) {
        return null;
      }
      final payload = Map<String, dynamic>.from(row);
      final record = OfflineCacheRecord(
        companyId: payload['company_id'].toString(),
        branchId: payload['branch_id']?.toString() ?? '',
        entityType: 'products',
        entityId: productId,
        payload: payload,
        fetchedAt: DateTime.now().toUtc(),
        serverVersion: payload['updated_at']?.toString(),
      );
      await _offlineCache.put(record);
      return record;
    } catch (error) {
      if (kDebugMode) {
        print('Product mutation requires a cached product snapshot: $error');
      }
      return null;
    }
  }

  // ============================================================
  // 🆕 فحص صلاحية الاشتراك قبل إضافة منتج
  // ============================================================
  Future<Map<String, dynamic>> _checkSubscriptionBeforeAdd(
      String companyId) async {
    try {
      final isValid = await _subscriptionService.isSubscriptionValid(companyId);
      if (!isValid) {
        final isTrial = await _subscriptionService.isTrialActive(companyId);
        if (!isTrial) {
          return {
            'can_add': false,
            'message':
                'tr_local_f4e761'.tr(),
            'reason': 'expired',
          };
        }
      }

      final limits = await _subscriptionService.getCurrentLimits(companyId);
      if (limits != null) {
        final maxProducts = (limits['max_products'] ?? 100) as int;
        final productsUsed = (limits['products_used'] ?? 0) as int;

        if (productsUsed >= maxProducts) {
          return {
            'can_add': false,
            'message':
                'وصلت للحد الأقصى للمنتجات ($maxProducts منتج). قم بترقية اشتراكك.',
            'reason': 'limit_reached',
            'current': productsUsed,
            'max': maxProducts,
          };
        }
        if (productsUsed >= maxProducts * 0.8) {
          return {
            'can_add': true,
            'warning': true,
            'message':
                'اقتربت من الحد الأقصى للمنتجات ($productsUsed/$maxProducts)',
            'reason': 'warning',
            'current': productsUsed,
            'max': maxProducts,
          };
        }
      }

      return {'can_add': true, 'message': 'tr_local_b34a86'.tr(), 'reason': 'ok'};
    } catch (e) {
      return {
        'can_add': true,
        'message': 'tr_local_411091'.tr(),
        'reason': 'error_bypass'
      };
    }
  }

  Future<bool> checkCanAddProduct(String companyId) async {
    final check = await _checkSubscriptionBeforeAdd(companyId);
    return check['can_add'] == true;
  }

  Future<String?> getSubscriptionErrorMessage(String companyId) async {
    final check = await _checkSubscriptionBeforeAdd(companyId);
    return check['can_add'] == true ? null : check['message'] as String?;
  }

  Future<Map<String, dynamic>?> getLimitsWarning(String companyId) async {
    final check = await _checkSubscriptionBeforeAdd(companyId);
    if (check['warning'] == true) {
      return {
        'message': check['message'],
        'current': check['current'],
        'max': check['max']
      };
    }
    return null;
  }

  // ============================================================
  // الدوال الأساسية
  // ============================================================

  /// Reads the local snapshot first; the provider can render it immediately.
  Future<List<ProductModel>> getCachedProducts(
    String companyId, {
    String? branchId,
  }) async {
    final records = await _offlineCache.getAll(
      companyId: companyId,
      branchId: branchId ?? '',
      entityType: 'products',
    );
    return records
        .map((record) => ProductModel.fromJson(record.payload))
        .toList(growable: false);
  }

  /// Refreshes products while preserving newer local revisions and tombstones.
  Future<List<ProductModel>> getProducts(String companyId,
      {String? branchId, String? warehouseId}) async {
    final localRows = await _offlineCache.getAll(
      companyId: companyId,
      branchId: branchId ?? '',
      entityType: 'products',
      includeDeleted: true,
    );
    final localById = <String, OfflineCacheRecord>{
      for (final row in localRows) row.entityId: row,
    };
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('name');

      await warmOfflineProductContext(companyId: companyId);
      final now = DateTime.now().toUtc();
      final serverIds = <String>{};
      final mergedRows = <Map<String, dynamic>>[];
      final records = <OfflineCacheRecord>[];
      for (final raw in response) {
        final server = Map<String, dynamic>.from(raw);
        final id = server['id']?.toString();
        if (id == null || id.isEmpty) {
          continue;
        }
        serverIds.add(id);
        final local = localById[id];
        if (local?.isDeleted == true) {
          records.add(local!);
          continue;
        }
        final localVersion = (local?.payload['document_version'] as num?)?.toInt() ?? 0;
        final serverVersion = (server['document_version'] as num?)?.toInt() ?? 1;
        final keepLocal = local != null &&
            (local.payload['_offline_sync_conflict'] == true ||
                (local.payload['_offline_pending_sync'] == true &&
                    localVersion > serverVersion));
        if (keepLocal) {
          mergedRows.add(Map<String, dynamic>.from(local.payload));
          records.add(local);
        } else {
          mergedRows.add(server);
          records.add(OfflineCacheRecord(
            companyId: companyId,
            branchId: branchId ?? '',
            entityType: 'products',
            entityId: id,
            payload: server,
            fetchedAt: now,
            serverVersion: server['updated_at']?.toString(),
          ));
        }
      }

      for (final local in localRows) {
        if (local.isDeleted) {
          if (!records.any((row) => row.entityId == local.entityId)) {
            records.add(local);
          }
          continue;
        }
        if (serverIds.contains(local.entityId)) {
          continue;
        }
        if (local.payload['_offline_pending_sync'] == true ||
            local.payload['_offline_sync_conflict'] == true) {
          mergedRows.add(Map<String, dynamic>.from(local.payload));
          records.add(local);
        }
      }

      await _offlineCache.replaceScope(
        companyId: companyId,
        branchId: branchId ?? '',
        entityType: 'products',
        records: records,
      );
      return mergedRows
          .where((row) => row['is_active'] != false)
          .map(ProductModel.fromJson)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching products; using local snapshot: $e');
      }
      try {
        return await getCachedProducts(companyId, branchId: branchId);
      } catch (cacheError) {
        if (kDebugMode) {
          print('Error reading local products: $cacheError');
        }
        return [];
      }
    }
  }

  Future<List<ProductModel>> getCachedProductsForCurrentBranch() async {
    if (_authService == null) {
      return [];
    }
    final companyId = await _authService!.getCurrentCompanyId();
    final currentBranchId = _authService!.currentBranchId;
    if (companyId == null || currentBranchId == null) {
      return [];
    }
    return getCachedProducts(companyId, branchId: currentBranchId);
  }

  Future<List<ProductModel>> getProductsForCurrentBranch() async {
    try {
      if (_authService == null) {
        return [];
      }
      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;
      if (companyId == null || currentBranchId == null) {
        return [];
      }
      return await getProducts(companyId, branchId: currentBranchId);
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching products for current branch: $e');
      }
      return [];
    }
  }

  /// Returns only products with a positive balance in the selected warehouse.
  /// The quantity comes from item_warehouse_stock, never products.quantity.
  Future<List<ProductModel>> getProductsInWarehouse({
    required String companyId,
    required String warehouseId,
  }) async {
    try {
      final rows = await _supabase
          .from('item_warehouse_stock')
          .select('quantity, products:product_id!inner(*)')
          .eq('warehouse_id', warehouseId)
          .gt('quantity', 0);
      return rows
          .map((row) {
            final raw = row['products'];
            final product = raw is Map<String, dynamic>
                ? Map<String, dynamic>.from(raw)
                : <String, dynamic>{};
            product['quantity'] = row['quantity'];
            return ProductModel.fromJson(product);
          })
          .where((product) => product.companyId == companyId && product.isActive)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching products in warehouse: $e');
      }
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getProductsWithStock(
      {required String branchId}) async {
    try {
      // Read the canonical per-warehouse balance and filter through the
      // warehouse's branch. Do not depend on the legacy branch aggregate.
      final response = await _supabase.from('item_warehouse_stock').select('''
            quantity,
            warehouse_id,
            products:product_id (
              id, code, name, name_ar, selling_price, barcode, unit
            ),
            warehouses:warehouse_id!inner (id, branch_id)
          ''').eq('warehouses.branch_id', branchId).gt('quantity', 0);
      return response;
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching products with stock: $e');
      }
      return [];
    }
  }

  Future<List<ProductModel>> getLowStockProducts(String companyId,
      {String? branchId}) async {
    try {
      final allProducts = await getProducts(companyId, branchId: branchId);
      if (branchId == null) {
        return allProducts.where((p) => p.isLowStock).toList();
      }
      final inventory = await getLowStockInventory(branchId: branchId);
      final lowProductIds = inventory
          .where((row) => row.minQuantity > 0 && row.quantity <= row.minQuantity)
          .map((row) => row.productId)
          .toSet();
      return allProducts.where((p) => lowProductIds.contains(p.id)).toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching low stock products: $e');
      }
      return [];
    }
  }

  Future<ProductModel?> _resolveProductSnapshot({
    required String companyId,
    required String productId,
    String? branchId,
    Map<String, dynamic>? serverRow,
  }) async {
    final cachedRows = await _offlineCache.getAll(
      companyId: companyId,
      branchId: branchId ?? _authService?.currentBranchId ?? '',
      entityType: 'products',
      includeDeleted: true,
    );
    OfflineCacheRecord? local;
    for (final row in cachedRows) {
      if (row.entityId == productId) {
        local = row;
        break;
      }
    }
    if (local?.isDeleted == true || local?.payload['is_active'] == false) {
      return null;
    }
    if (serverRow == null) {
      if (local != null && local.payload['_offline_pending_sync'] == true) {
        return ProductModel.fromJson(local.payload);
      }
      return null;
    }
    if (local != null && local.payload['_offline_pending_sync'] == true) {
      final localVersion =
          (local.payload['document_version'] as num?)?.toInt() ?? 0;
      final serverVersion =
          (serverRow['document_version'] as num?)?.toInt() ?? 1;
      if (localVersion > serverVersion) {
        return ProductModel.fromJson(local.payload);
      }
    }
    return ProductModel.fromJson(serverRow);
  }

  Future<ProductModel?> getProductById(String id, {String? branchId}) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('id', id)
          .maybeSingle();
      if (response == null) {
        final companyId = await _authService?.getCurrentCompanyId();
        if (companyId != null) {
          return await _resolveProductSnapshot(companyId: companyId, productId: id, branchId: branchId);
        }
        final local = await _getProductRecordForMutation(id);
        return local == null ? null : ProductModel.fromJson(local.payload);
      }
      final row = Map<String, dynamic>.from(response);
      return await _resolveProductSnapshot(
        companyId: row['company_id'].toString(),
        productId: id,
        branchId: branchId,
        serverRow: row,
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching product by id: $e');
      }
      final companyId = await _authService?.getCurrentCompanyId();
      if (companyId != null) {
        return await _resolveProductSnapshot(companyId: companyId, productId: id, branchId: branchId);
      }
      final local = await _offlineCache.getByEntityId(
        entityType: 'products', entityId: id,
      );
      return local == null ? null : ProductModel.fromJson(local.payload);
    }
  }

  Future<ProductModel?> getProductByCode(String companyId, String code,
      {String? branchId}) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('company_id', companyId)
          .eq('code', code)
          .maybeSingle();
      if (response == null) {
        final cached = await getCachedProducts(companyId, branchId: branchId);
        for (final item in cached) {
          if (item.code == code) {
            return item;
          }
        }
        return null;
      }
      final row = Map<String, dynamic>.from(response);
      return await _resolveProductSnapshot(
        companyId: companyId,
        productId: row['id'].toString(),
        branchId: branchId,
        serverRow: row,
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching product by code: $e');
      }
      final cached = await getCachedProducts(companyId, branchId: branchId);
      for (final item in cached) {
        if (item.code == code) {
          return item;
        }
      }
      return null;
    }
  }

  Future<ProductModel?> getProductByBarcode(String companyId, String barcode,
      {String? branchId}) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('company_id', companyId)
          .eq('barcode', barcode)
          .eq('is_active', true)
          .maybeSingle();
      if (response == null) {
        final cached = await getCachedProducts(companyId, branchId: branchId);
        for (final item in cached) {
          if (item.barcode == barcode) {
            return item;
          }
        }
        return null;
      }
      final row = Map<String, dynamic>.from(response);
      return await _resolveProductSnapshot(
        companyId: companyId,
        productId: row['id'].toString(),
        serverRow: row,
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching product by barcode: $e');
      }
      final cached = await getCachedProducts(companyId, branchId: branchId);
      for (final item in cached) {
        if (item.barcode == barcode) {
          return item;
        }
      }
      return null;
    }
  }

  // 🔧 إصلاح: جمع كل صفوف المستودعات للفرع بدل maybeSingle
  //    (كان يفشل أو يقرأ صفاً واحداً عند وجود عدة مستودعات،
  //    وخطأ NULL مقابل '' كان يفقد الرصيد)
  Future<Map<String, dynamic>?> getProductByBarcodeWithBranchStock({
    required String companyId,
    required String barcode,
    required String branchId,
  }) async {
    try {
      final product =
          await getProductByBarcode(companyId, barcode, branchId: branchId);
      if (product == null) {
        return null;
      }

      final quantity =
          await getProductStockInBranch(
              productId: product.id!, branchId: branchId);

      return {
        'product': product,
        'branch_stock': quantity,
        'is_available': quantity > 0,
      };
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching product by barcode with stock: $e');
      }
      return null;
    }
  }

  // 🔧 ترقيم ذرّي عبر next_doc_number (RPC) لإنهاء سباق الأكواد
  //    المكررة عند إضافة منتجين بنفس اللحظة — مع fallback للطريقة القديمة
  Future<String> generateProductCode(String companyId) async {
    // 1) العداد الذرّي في قاعدة البيانات (الأولوية)
    try {
      final result = await _supabase.rpc('next_doc_number', params: {
        'p_company_id': companyId,
        'p_doc_type': 'product',
      });
      if (result != null) {
        final n = result is num
            ? result.toInt()
            : int.tryParse(result.toString());
        if (n != null && n > 0) {
          return 'PRD-${n.toString().padLeft(4, '0')}';
        }
      }
    } catch (_) {
      // الدالة غير منشأة بعد → نكمل بالطريقة القديمة
    }

    // 2) الطريقة القديمة (fallback)
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select('code')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(1);

      if (response.isEmpty) {
        return 'PRD-0001';
      }

      final lastCode = response[0]['code'] as String;
      final match = RegExp(r'PRD-(\d+)').firstMatch(lastCode);
      if (match != null) {
        final num = int.parse(match.group(1)!) + 1;
        return 'PRD-${num.toString().padLeft(4, '0')}';
      }
      return 'PRD-0001';
    } catch (e) {
      return 'PRD-${DateTime.now().millisecondsSinceEpoch}';
    }
  }

  // ============================================================
  // ✅ إنشاء صنف
  // 🔧 الإصلاح الجوهري: الكمية تُضبط صفراً دائماً عند التعريف —
  //    الرصيد يأتي فقط من حركات المخزون (المعيار العالمي).
  //    سابقاً: toJson كان يكتب الكمية مباشرة → مع التريغر
  //    الجديد كان الرصيد الافتتاحي سيتضاعف.
  //    للرصيد الافتتاحي استخدم createProductWithOpeningStock 👇
  // ============================================================
  Future<ProductModel?> createProduct(ProductModel product) async {
    final check = await _checkSubscriptionBeforeAdd(product.companyId);
    if (!check['can_add']) {
      throw Exception(check['message']);
    }
    var prepared = product.copyWith(id: product.id ?? const Uuid().v4());
    if (prepared.code.isEmpty || prepared.code == 'GLOBAL') {
      try { prepared = prepared.copyWith(code: await generateProductCode(prepared.companyId)); }
      catch (_) { prepared = prepared.copyWith(code: 'PRD-${DateTime.now().millisecondsSinceEpoch}'); }
    }
    if (prepared.purchasePriceCurrencyCode == null ||
        prepared.purchasePriceCurrencyCode!.trim().isEmpty) {
      final currency = await _getCompanyBaseCurrency(prepared.companyId);
      if (currency != null && currency.isNotEmpty) {
        prepared = prepared.copyWith(purchasePriceCurrencyCode: currency);
      }
    }
    if (prepared.purchasePriceCurrencyCode == null || prepared.purchasePriceCurrencyCode!.trim().isEmpty) {
      throw StateError('العملة الأساسية غير متاحة محلياً؛ لم يُحفظ الصنف بعملة مجهولة.');
    }
    final data = prepared.toJson()
      ..['id'] = prepared.id
      ..['quantity'] = 0
      ..['document_version'] = 1
      ..['created_at'] = prepared.createdAt.toUtc().toIso8601String()
      ..['updated_at'] = DateTime.now().toUtc().toIso8601String();
    return _queueProductCreate(prepared, data, const [], null);
  }

  /// Persists product data and its outbox event in the same local transaction.
  /// Stock and accounting effects are still committed only by the atomic RPC.
  Future<ProductModel?> _queueProductCreate(
    ProductModel product, Map<String, dynamic> productPayload,
    List<Map<String, dynamic>> openings, Map<String, dynamic>? batch,
  ) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw StateError('يجب تسجيل الدخول لحفظ الصنف محلياً.');
    }
    final deviceId = await OfflineDeviceIdentity.id;
    final documentId = product.id ?? newOfflineOperationId();
    productPayload['id'] = documentId;
    final openingTotal = openings.fold<double>(
      0,
      (total, row) => total + ((row['quantity'] as num?)?.toDouble() ?? 0),
    );
    // Product.quantity is a read-only projection; this local value only
    // reflects the queued opening balance until the server confirms it.
    productPayload['quantity'] = openingTotal;
    final payload = <String, dynamic>{'product': productPayload, 'openings': openings, 'batch': batch};
    final document = await OfflineDocumentRepository().saveQueuedDocument(
      documentType: 'product', operationType: 'product.create',
      companyId: product.companyId, branchId: product.branchId,
      userId: userId, deviceId: deviceId,
      documentId: documentId, localNumber: product.code, payload: payload,
    );
    await _offlineCache.put(OfflineCacheRecord(
      companyId: product.companyId, branchId: '',
      entityType: 'products', entityId: documentId,
      payload: {...productPayload, '_offline_pending_sync': true, '_offline_operation_id': document.operationId},
      fetchedAt: DateTime.now().toUtc(),
    ));
    for (final opening in openings) {
      final warehouseId = opening['warehouse_id']?.toString();
      final quantity = (opening['quantity'] as num?)?.toDouble() ?? 0;
      if (warehouseId == null || warehouseId.isEmpty || quantity <= 0) {
        continue;
      }
      final stockCacheId = '$documentId::$warehouseId';
      await _offlineCache.put(OfflineCacheRecord(
        companyId: product.companyId,
        branchId: '',
        entityType: 'product_stock',
        entityId: stockCacheId,
        payload: {
          'id': stockCacheId,
          'company_id': product.companyId,
          'product_id': documentId,
          'warehouse_id': warehouseId,
          'quantity': quantity,
          '_offline_pending_sync': true,
          '_offline_operation_id': document.operationId,
        },
        fetchedAt: DateTime.now().toUtc(),
      ));
    }
    try {
      await OfflineSyncService.instance.initialize();
      await OfflineSyncService.instance.syncPendingNow();
    } catch (error) {
      if (kDebugMode) {
        print('Product queued for later synchronization: $error');
      }
    }
    final confirmed = await _offlineCache.getByEntityId(
      entityType: 'products',
      entityId: documentId,
    );
    return ProductModel.fromJson(
      confirmed?.payload ??
          {
            ...productPayload,
            '_offline_pending_sync': true,
            '_offline_operation_id': document.operationId,
          },
    );
  }

  // ============================================================
  // 🆕 إنشاء صنف + رصيد افتتاحي (المسار الصحيح لشاشة إضافة صنف)
  //    الكمية تُرحَّل كحركة initial_balance واحدة عبر المحرك،
  //    ومعها الدفعة (تواريخ الإنتاج/الصلاحية) إن وُجدت.
  //    ⚠️ استبدل بها الاستدعاء المباشر لـ createProduct في شاشة
  //       الإنشاء عندما تريد تسجيل رصيد افتتاحي.
  // ============================================================
  Future<ProductModel?> createProductWithOpeningStocks({
    required ProductModel product,
    required List<Map<String, dynamic>> openings,
    String? batchNo,
    DateTime? productionDate,
    DateTime? expiryDate,
    String? userId,
  }) async {
    try {
      final check = await _checkSubscriptionBeforeAdd(product.companyId);
      if (!check['can_add']) {
        throw Exception(check['message']);
      }

      var prepared = product.copyWith(id: product.id ?? const Uuid().v4());
      if (prepared.code.isEmpty || prepared.code == 'GLOBAL') {
        prepared = prepared.copyWith(code: await generateProductCode(prepared.companyId));
      }
      final existing = await getProductByCode(
        prepared.companyId,
        prepared.code,
        branchId: prepared.branchId ?? _authService?.currentBranchId,
      );
      if (existing != null && existing.id != prepared.id) {
        throw Exception('منتج بنفس الرقم ${prepared.code} موجود مسبقاً');
      }

      final openingDate = DateTime.now();
      final baseCurrency = await _getCompanyBaseCurrency(prepared.companyId);
      final hasOpeningRows = openings.any((row) {
        final quantity = (row['quantity'] as num?)?.toDouble() ?? 0;
        return quantity > 0;
      });
      if ((baseCurrency == null || baseCurrency.isEmpty) && hasOpeningRows) {
        throw StateError('العملة الأساسية غير متاحة محلياً؛ لا يمكن حفظ رصيد افتتاحي غير محدد العملة.');
      }
      final resolvedBaseCurrency = baseCurrency ?? prepared.purchasePriceCurrencyCode?.trim().toUpperCase();
      if (resolvedBaseCurrency == null || resolvedBaseCurrency.isEmpty) {
        throw StateError('تعذر تحديد العملة الأساسية للشركة؛ لم يتم إنشاء الصنف.');
      }
      if (prepared.purchasePriceCurrencyCode == null ||
          prepared.purchasePriceCurrencyCode!.trim().isEmpty) {
        prepared = prepared.copyWith(purchasePriceCurrencyCode: resolvedBaseCurrency);
      }
      for (final row in openings) {
        final quantity = (row['quantity'] as num?)?.toDouble() ?? 0;
        if (!quantity.isFinite || quantity < 0) {
          throw StateError('كمية الرصيد الافتتاحي يجب أن تكون صفراً أو أكثر.');
        }
      }
      final openingRows = openings.where((row) {
        final quantity = (row['quantity'] as num?)?.toDouble() ?? 0;
        return quantity > 0;
      }).toList();
      final warehouseIds = <String>{};
      for (final row in openingRows) {
        final warehouseId = row['warehouse_id']?.toString() ?? '';
        final quantity = (row['quantity'] as num?)?.toDouble();
        final cost = (row['unit_cost'] as num?)?.toDouble() ?? prepared.purchasePrice;
        if (warehouseId.isEmpty || !warehouseIds.add(warehouseId)) {
          throw StateError('يجب تحديد مخزن صالح ومختلف لكل رصيد افتتاحي.');
        }
        if (quantity == null || !quantity.isFinite || quantity <= 0 ||
            !cost.isFinite || cost < 0) {
          throw StateError('كمية أو تكلفة الرصيد الافتتاحي غير صالحة.');
        }
      }

      double openingCostRate = 1.0;
      final sourceCostCurrency = prepared.purchasePriceCurrencyCode!.trim().toUpperCase();
      DateTime fxSnapshotAt = DateTime.now().toUtc();
      if (openingRows.isNotEmpty && sourceCostCurrency != resolvedBaseCurrency) {
        final rate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: sourceCostCurrency,
          toCurrencyCode: resolvedBaseCurrency,
          companyId: prepared.companyId,
          allowStaleCache: true,
        );
        if (rate == null || !rate.isFinite || rate <= 0) {
          throw StateError(
            'لا يوجد سعر صرف حديث محفوظ للعملة $sourceCostCurrency → $resolvedBaseCurrency؛ اتصل بالإنترنت لتحديث السعر قبل إنشاء الرصيد الافتتاحي.',
          );
        }
        openingCostRate = rate;
        final cachedRates = await _offlineCache.getAll(
          companyId: prepared.companyId,
          entityType: 'exchange_rates',
        );
        final rateId = '${sourceCostCurrency}_${resolvedBaseCurrency}_SPOT';
        for (final cachedRate in cachedRates) {
          if (cachedRate.entityId == rateId) {
            fxSnapshotAt = cachedRate.fetchedAt.toUtc();
            break;
          }
        }
      }

      final openingPeriod = openingRows.isEmpty
          ? null
          : await _periodService.getOrCreatePeriod(
              companyId: prepared.companyId,
              date: openingDate,
              autoCreate: true,
              autoOpenClosed: false,
            );
      if (openingRows.isNotEmpty && openingPeriod?.id == null) {
        throw StateError(
          'لا توجد فترة مالية مفتوحة محفوظة محلياً تغطي تاريخ الرصيد الافتتاحي؛ حدّث الفترات المالية قبل العمل دون اتصال.',
        );
      }

      final payload = prepared.toJson()
        ..['id'] = prepared.id
        ..['document_version'] = 1
        ..['created_at'] = prepared.createdAt.toUtc().toIso8601String()
        ..['opening_period_id'] = openingPeriod?.id
        ..['opening_date'] = openingRows.isEmpty
            ? null
            : openingDate.toIso8601String().split('T').first;
      final normalizedOpenings = openingRows
          .map((row) {
            final sourceUnitCost =
                (row['unit_cost'] as num?)?.toDouble() ?? prepared.purchasePrice;
            return {
              'warehouse_id': row['warehouse_id'],
              'quantity': row['quantity'],
              'unit_cost': sourceUnitCost * openingCostRate,
              'source_unit_cost': sourceUnitCost,
              'source_currency_code': sourceCostCurrency,
              'fx_rate': openingCostRate,
              'fx_snapshot_at': fxSnapshotAt.toIso8601String(),
            };
          })
          .toList();
      final batch = (batchNo != null || productionDate != null || expiryDate != null)
          ? {
              'batch_no': batchNo,
              'production_date': productionDate?.toIso8601String().split('T').first,
              'expiry_date': expiryDate?.toIso8601String().split('T').first,
            }
          : null;

      return await _queueProductCreate(prepared, payload, normalizedOpenings, batch);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw Exception('رقم الصنف أو الباركود مستخدم مسبقاً داخل الشركة');
      }
      if (kDebugMode) {
        print('Error creating product and opening stocks: $e');
      }
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        print('Error creating product and opening stocks: $e');
      }
      rethrow;
    }
  }

  Future<ProductModel?> createProductWithOpeningStock({
    required ProductModel product,
    double openingQuantity = 0,
    double? openingUnitCost,
    String? warehouseId,
    String? branchId,
    String? batchNo,
    DateTime? productionDate,
    DateTime? expiryDate,
    String? userId,
  }) async {
    String? resolvedWarehouse = warehouseId;
    if (openingQuantity > 0 && (resolvedWarehouse == null || resolvedWarehouse.isEmpty)) {
      resolvedWarehouse = await _resolveWarehouseId(
        companyId: product.companyId,
        preferredWarehouseId: warehouseId,
        productWarehouseId: product.warehouseId,
        branchId: branchId ?? product.branchId,
      );
    }
    if (openingQuantity > 0 && resolvedWarehouse == null) {
      throw StateError('يجب تحديد مخزن صالح لتسجيل الرصيد الافتتاحي');
    }
    return createProductWithOpeningStocks(
      product: product,
      openings: openingQuantity > 0
          ? [
              {
                'warehouse_id': resolvedWarehouse,
                'quantity': openingQuantity,
                'unit_cost': openingUnitCost ?? product.purchasePrice,
              }
            ]
          : const [],
      batchNo: batchNo,
      productionDate: productionDate,
      expiryDate: expiryDate,
      userId: userId,
    );
  }

  /// Queues a versioned product master-data revision locally, then syncs it
  /// through the shared Outbox. Stock quantity is never part of this payload.
  Future<ProductModel?> updateProduct(
      String id, Map<String, dynamic> data) async {
    try {
      final record = await _getProductRecordForMutation(id);
      if (record == null || record.isDeleted) {
        return null;
      }
      final current = Map<String, dynamic>.from(record.payload);
      if (current['is_active'] == false) {
        return null;
      }
      if (data.containsKey('quantity')) {
        throw ArgumentError('تغيير كمية الصنف يجب أن يمر عبر حركات المخزون.');
      }
      final allowed = <String>{
        'code','barcode','name','name_ar','unit','purchase_price',
        'purchase_price_currency_code','selling_price','min_quantity',
        'max_quantity','category','category_id','brand','branch_id',
        'warehouse_id','branch_specific_price','production_date','expiry_date',
      };
      final changes = <String, dynamic>{
        for (final entry in data.entries)
          if (allowed.contains(entry.key)) entry.key: entry.value,
      };
      if (changes.isEmpty) {
        return ProductModel.fromJson(current);
      }
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null || userId.isEmpty) {
        throw StateError('يجب تسجيل الدخول لحفظ تعديل الصنف محلياً.');
      }
      final expectedVersion =
          (current['document_version'] as num?)?.toInt() ?? 1;
      final nextVersion = expectedVersion + 1;
      final operationDocumentId = newOfflineOperationId();
      final deviceId = await OfflineDeviceIdentity.id;
      final payload = <String, dynamic>{
        'product_id': id,
        'company_id': record.companyId,
        'expected_version': expectedVersion,
        'changes': changes,
      };
      final document = await OfflineDocumentRepository().saveQueuedDocument(
        documentType: 'product_update',
        operationType: 'product.update',
        companyId: record.companyId,
        branchId: record.branchId,
        userId: userId,
        deviceId: deviceId,
        documentId: operationDocumentId,
        localNumber: current['code']?.toString(),
        payload: payload,
      );
      final updated = <String, dynamic>{
        ...current,
        ...changes,
        'document_version': nextVersion,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        '_offline_pending_sync': true,
        '_offline_operation_id': document.operationId,
      };
      await _offlineCache.put(OfflineCacheRecord(
        companyId: record.companyId,
        branchId: record.branchId,
        entityType: 'products',
        entityId: id,
        payload: updated,
        fetchedAt: DateTime.now().toUtc(),
        serverVersion: record.serverVersion,
      ));
      try {
        await OfflineSyncService.instance.initialize();
        await OfflineSyncService.instance.syncPendingNow();
      } catch (error) {
        if (kDebugMode) {
          print('Product update queued for later synchronization: $error');
        }
      }
      final confirmed = await _getProductRecordForMutation(id);
      return ProductModel.fromJson(confirmed?.payload ?? updated);
    } catch (e) {
      if (kDebugMode) {
        print('Error queuing product update: $e');
      }
      return null;
    }
  }

  // ============================================================
  // ✅ دوال المخزون (branch_inventory)
  // 🔧 جميع عمليات الكتابة تمر الآن عبر StockMovementService:
  //    الحركة تُدرج مرة واحدة → التريغر يحدّث
  //    products + item_warehouse_stock + branch_inventory ذرّياً.
  //    (لا كتابة مباشرة لأي كمية — إنهاء التضاعف والسباقات)
  // ============================================================

  /// تعيين كمية (تسوية) — تُنفَّذ كحركة جرد، ليست كتابة مباشرة
  Future<bool> updateProductQuantity({
    required String productId,
    required double newQuantity,
    required String branchId,
    String? warehouseId,
  }) async {
    try {
      if (newQuantity < 0) {
        return false;
      }

      final info = await _getProductInfo(productId);
      if (info == null || info['company_id'] == null) {
        return false;
      }

      final wh = await _resolveWarehouseId(
        companyId: info['company_id']!,
        preferredWarehouseId: warehouseId,
        productWarehouseId: info['warehouse_id'],
        branchId: branchId,
      );
      if (wh == null) {
        if (kDebugMode) {
          print('⚠️ updateProductQuantity: لا يوجد مخزن محدد');
        }
        return false;
      }

      // 🔧 تسوية عبر الحركات — الفرق يحسب مقابل رصيد المخزن
      //    (createStockAdjustment لا يفعل شيئاً إذا الفرق = 0)
      final userId = _authService?.currentUserId;
      if (userId == null || userId.isEmpty) {
        throw StateError('يجب تسجيل الدخول لتنفيذ تسوية المخزون');
      }
      final currentQuantity = await _stockMovementService.getWarehouseBalance(
        productId: productId,
        warehouseId: wh,
      );
      double? fallbackUnitCost;
      if (newQuantity > currentQuantity && currentQuantity <= 0) {
        final purchasePrice =
            (info['purchase_price'] as num?)?.toDouble();
        if (purchasePrice == null || !purchasePrice.isFinite || purchasePrice < 0) {
          throw StateError('أدخل تكلفة شراء معتمدة قبل إنشاء رصيد افتتاحي للمخزن');
        }
        final settings = await _supabase
            .from('company_settings')
            .select('base_currency_code')
            .eq('company_id', info['company_id']!)
            .maybeSingle();
        final baseCurrency =
            settings?['base_currency_code']?.toString().trim();
        final purchaseCurrency =
            info['purchase_price_currency_code']?.toString().trim();
        if (baseCurrency == null || baseCurrency.isEmpty) {
          throw StateError('العملة الأساسية للشركة غير محددة');
        }
        final sourceCurrency =
            purchaseCurrency == null || purchaseCurrency.isEmpty
                ? baseCurrency
                : purchaseCurrency;
        double rate = 1;
        if (sourceCurrency != baseCurrency) {
          final exchangeRate = await _exchangeRateService.getExchangeRateValue(
            fromCurrencyCode: sourceCurrency,
            toCurrencyCode: baseCurrency,
            companyId: info['company_id']!,
          );
          if (exchangeRate == null ||
              !exchangeRate.isFinite ||
              exchangeRate <= 0) {
            throw StateError('سعر صرف تكلفة الصنف غير متاح');
          }
          rate = exchangeRate;
        }
        fallbackUnitCost = purchasePrice * rate;
      }

      await _stockMovementService.createStockAdjustment(
        productId: productId,
        warehouseId: wh,
        newQuantity: newQuantity,
        companyId: info['company_id']!,
        userId: userId,
        branchId: branchId,
        unitCost: fallbackUnitCost,
        notes: 'تعيين كمية من شاشة المخزون (فرع: $branchId)',
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        print('Error updating product quantity: $e');
      }
      return false;
    }
  }

  /// الحصول على مخزون منتج في فرع معين
  /// 🔧 إصلاح: جمع كل صفوف المستودعات في الفرع (بدل maybeSingle
  ///    الذي كان يفشل مع تعدد المستودعات، وشرط '' الذي كان يخفي
  ///    صفوف warehouse_id=NULL — أحد أسباب التضاعف سابقاً)
  Future<double> getProductStockInBranch({
    required String productId,
    required String branchId,
  }) async {
    try {
      final rows = await _supabase
          .from('item_warehouse_stock')
          .select('quantity, warehouses:warehouse_id!inner(branch_id)')
          .eq('product_id', productId)
          .eq('warehouses.branch_id', branchId);

      return rows.fold<double>(
        0.0,
        (sum, row) => sum + ((row['quantity'] as num?) ?? 0).toDouble(),
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error getting product stock in branch: $e');
      }
      return 0.0;
    }
  }

  /// التحقق من توفر المنتج في الفرع
  Future<bool> isProductAvailableInBranch({
    required String productId,
    required String branchId,
    required double requiredQuantity,
  }) async {
    final stock =
        await getProductStockInBranch(productId: productId, branchId: branchId);
    return stock >= requiredQuantity;
  }

  // ============================================================
  // 🆕 دوال ProductInventoryModel الجديدة
  // ============================================================

  /// جلب كل المخزون لمنتج معين (في جميع الفروع والمخازن)
  Future<List<Map<String, dynamic>>> _fetchWarehouseStockRows({
    String? branchId,
    String? warehouseId,
    String? productId,
  }) async {
    dynamic query = _supabase.from('item_warehouse_stock').select('''
      quantity, updated_at, product_id, warehouse_id,
      products:product_id!inner(
        id, company_id, code, name, name_ar, barcode, unit,
        purchase_price, selling_price, min_quantity, max_quantity
      ),
      warehouses:warehouse_id!inner(
        id, name, branch_id, company_branches:branch_id(name)
      )
    ''');
    if (branchId != null) {
      query = query.eq('warehouses.branch_id', branchId);
    }
    if (warehouseId != null) {
      query = query.eq('warehouse_id', warehouseId);
    }
    if (productId != null) {
      query = query.eq('product_id', productId);
    }
    final rows = await query.order('product_id');
    return rows.map<Map<String, dynamic>>((raw) {
      final row = Map<String, dynamic>.from(raw);
      final warehouse = row['warehouses'] is Map
          ? Map<String, dynamic>.from(row['warehouses'] as Map)
          : <String, dynamic>{};
      row['branch_id'] = warehouse['branch_id'];
      row['branches'] = warehouse['company_branches'];
      return row;
    }).toList();
  }

  List<Map<String, dynamic>> _aggregateBranchStockRows(
    List<Map<String, dynamic>> rows,
    String branchId,
  ) {
    final grouped = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final productId = row['product_id']?.toString();
      if (productId == null || productId.isEmpty) {
        continue;
      }
      final existing = grouped[productId];
      if (existing == null) {
        grouped[productId] = {
          ...row,
          'branch_id': branchId,
          'warehouse_id': null,
          'warehouses': null,
        };
      } else {
        final previous = (existing['quantity'] as num?)?.toDouble() ?? 0;
        final next = (row['quantity'] as num?)?.toDouble() ?? 0;
        existing['quantity'] = previous + next;
        final oldDate = DateTime.tryParse(existing['updated_at']?.toString() ?? '');
        final newDate = DateTime.tryParse(row['updated_at']?.toString() ?? '');
        if (newDate != null && (oldDate == null || newDate.isAfter(oldDate))) {
          existing['updated_at'] = row['updated_at'];
        }
      }
    }
    return grouped.values.toList();
  }

  Future<List<ProductInventoryModel>> getProductInventories(
      String productId) async {
    try {
      final rows = await _fetchWarehouseStockRows(productId: productId);
      return rows
          .where((row) => ((row['quantity'] as num?)?.toDouble() ?? 0) != 0)
          .map(ProductInventoryModel.fromJson)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching product inventories: $e');
      }
      return [];
    }
  }

  /// مخزون الفرع يُجمع من أرصدة مخازنه؛ لا يُنسب إلى warehouse_id واحد.
  Future<List<ProductInventoryModel>> getBranchInventory({
    required String branchId,
    String? warehouseId,
  }) async {
    try {
      final rows = await _fetchWarehouseStockRows(
        branchId: branchId,
        warehouseId: warehouseId,
      );
      final resultRows = warehouseId == null
          ? _aggregateBranchStockRows(rows, branchId)
          : rows;
      return resultRows
          .where((row) => ((row['quantity'] as num?)?.toDouble() ?? 0) != 0)
          .map(ProductInventoryModel.fromJson)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching branch inventory: $e');
      }
      return [];
    }
  }

  Future<List<ProductInventoryModel>> getWarehouseInventory({
    required String warehouseId,
  }) async {
    try {
      final rows = await _fetchWarehouseStockRows(warehouseId: warehouseId);
      return rows
          .where((row) => ((row['quantity'] as num?)?.toDouble() ?? 0) != 0)
          .map(ProductInventoryModel.fromJson)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching warehouse inventory: $e');
      }
      return [];
    }
  }

  /// جلب مخزون جميع الفروع لشركة
  Future<List<ProductInventoryModel>> getCompanyInventory({
    required String companyId,
    String? branchId,
  }) async {
    try {
      final branchesResponse = await _supabase
          .from(SupabaseConfig.tableBranches)
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true);
      final branchIds =
          branchesResponse.map((b) => b['id'] as String).toList();
      final targetBranchIds = branchId == null
          ? branchIds
          : branchIds.where((id) => id == branchId).toList();
      if (targetBranchIds.isEmpty) {
        return [];
      }

      final branchRows = await Future.wait(
        targetBranchIds.map((id) async {
          final rows = await _fetchWarehouseStockRows(branchId: id);
          return _aggregateBranchStockRows(rows, id);
        }),
      );
      return branchRows
          .expand((rows) => rows)
          .where((row) => ((row['quantity'] as num?)?.toDouble() ?? 0) > 0)
          .map(ProductInventoryModel.fromJson)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching company inventory: $e');
      }
      return [];
    }
  }

  /// جلب المنتجات منخفضة المخزون من أرصدة مخازن الفرع
  Future<List<ProductInventoryModel>> getLowStockInventory({
    required String branchId,
  }) async {
    try {
      final rows = _aggregateBranchStockRows(
        await _fetchWarehouseStockRows(branchId: branchId),
        branchId,
      );
      return rows.map(ProductInventoryModel.fromJson)
          .where((item) => item.minQuantity > 0 && item.quantity <= item.minQuantity)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching low stock inventory: $e');
      }
      return [];
    }
  }

  /// جلب المنتجات النافدة من أرصدة مخازن الفرع
  Future<List<ProductInventoryModel>> getOutOfStockInventory({
    required String branchId,
  }) async {
    try {
      final rows = await _fetchWarehouseStockRows(branchId: branchId);
      return _aggregateBranchStockRows(rows, branchId)
          .where((row) => ((row['quantity'] as num?)?.toDouble() ?? 0) <= 0)
          .map(ProductInventoryModel.fromJson)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching out of stock inventory: $e');
      }
      return [];
    }
  }

  // ============================================================
  // 🔧 إضافة مخزون (وارد) — الآن عبر حركة المخزون الموحدة
  ///    ❌ (محذوف) الكتابة المباشرة في branch_inventory بشرط
  ///       warehouse_id='' (كانت تسبب صفوفاً مكررة → تضاعف الكميات)
  ///    ✅ حركة adjustment_in واحدة → التريغر يحدّث كل الجداول
  // ============================================================
  Future<bool> addStock({
    required String productId,
    required String branchId,
    required double quantity,
    String? warehouseId,
    String? updatedBy,
  }) async {
    try {
      if (!quantity.isFinite || quantity <= 0) {
        return false;
      }
      final info = await _getProductInfo(productId);
      if (info == null || info['company_id'] == null) {
        return false;
      }
      final wh = await _resolveWarehouseId(
        companyId: info['company_id']!,
        preferredWarehouseId: warehouseId,
        productWarehouseId: info['warehouse_id'],
        branchId: branchId,
      );
      if (wh == null) {
        return false;
      }

      final userId = _authService?.currentUserId;
      if (userId == null || userId.isEmpty ||
          (updatedBy != null && updatedBy != userId)) {
        throw StateError('هوية المستخدم غير صالحة لإضافة المخزون');
      }
      final current = await _stockMovementService.getWarehouseBalance(
        productId: productId,
        warehouseId: wh,
      );
      double? fallbackCost;
      if (current <= 0) {
        final purchasePrice = (info['purchase_price'] as num?)?.toDouble();
        if (purchasePrice == null || !purchasePrice.isFinite || purchasePrice < 0) {
          throw StateError('أدخل تكلفة شراء معتمدة قبل إضافة المخزون');
        }
        final settings = await _supabase
            .from('company_settings')
            .select('base_currency_code')
            .eq('company_id', info['company_id']!)
            .maybeSingle();
        final baseCurrency = settings?['base_currency_code']?.toString().trim();
        final sourceCurrency =
            info['purchase_price_currency_code']?.toString().trim();
        if (baseCurrency == null || baseCurrency.isEmpty) {
          throw StateError('العملة الأساسية للشركة غير محددة');
        }
        final costCurrency =
            sourceCurrency == null || sourceCurrency.isEmpty
                ? baseCurrency
                : sourceCurrency;
        double rate = 1;
        if (costCurrency != baseCurrency) {
          final exchangeRate = await _exchangeRateService.getExchangeRateValue(
            fromCurrencyCode: costCurrency,
            toCurrencyCode: baseCurrency,
            companyId: info['company_id']!,
          );
          if (exchangeRate == null ||
              !exchangeRate.isFinite ||
              exchangeRate <= 0) {
            throw StateError('سعر صرف تكلفة الصنف غير متاح');
          }
          rate = exchangeRate;
        }
        fallbackCost = purchasePrice * rate;
      }

      await _stockMovementService.createStockAdjustmentDelta(
        productId: productId,
        warehouseId: wh,
        quantityDelta: quantity,
        companyId: info['company_id']!,
        userId: userId,
        branchId: branchId,
        fallbackUnitCost: fallbackCost,
        notes: 'إضافة مخزون يدوية ${info['name'] ?? ''}',
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        print('Error adding stock: $e');
      }
      return false;
    }
  }

  Future<bool> deductStock({
    required String productId,
    required String branchId,
    required double quantity,
    String? warehouseId,
    String? updatedBy,
  }) async {
    try {
      if (!quantity.isFinite || quantity <= 0) {
        return false;
      }
      final info = await _getProductInfo(productId);
      if (info == null || info['company_id'] == null) {
        return false;
      }
      final wh = await _resolveWarehouseId(
        companyId: info['company_id']!,
        preferredWarehouseId: warehouseId,
        productWarehouseId: info['warehouse_id'],
      );
      if (wh == null) {
        return false;
      }

      final userId = _authService?.currentUserId;
      if (userId == null || userId.isEmpty ||
          (updatedBy != null && updatedBy != userId)) {
        throw StateError('هوية المستخدم غير صالحة لصرف المخزون');
      }
      await _stockMovementService.createStockAdjustmentDelta(
        productId: productId,
        warehouseId: wh,
        quantityDelta: -quantity,
        companyId: info['company_id']!,
        userId: userId,
        branchId: branchId,
        notes: 'صرف مخزون يدوي ${info['name'] ?? ''}',
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        print('Error deducting stock: $e');
      }
      return false;
    }
  }

  /// Soft-deletes a product through the same durable Outbox used by create/update.
  /// The server keeps all historical stock and document references intact.
  Future<bool> deleteProduct(String id) async {
    try {
      final record = await _getProductRecordForMutation(id);
      if (record == null || record.isDeleted) {
        return false;
      }
      final current = Map<String, dynamic>.from(record.payload);
      if (current['is_active'] == false) {
        return true;
      }
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null || userId.isEmpty) {
        throw StateError('يجب تسجيل الدخول لحفظ حذف الصنف محلياً.');
      }
      final expectedVersion =
          (current['document_version'] as num?)?.toInt() ?? 1;
      final operationDocumentId = newOfflineOperationId();
      final deviceId = await OfflineDeviceIdentity.id;
      final document = await OfflineDocumentRepository().saveQueuedDocument(
        documentType: 'product_delete',
        operationType: 'product.delete',
        companyId: record.companyId,
        branchId: record.branchId,
        userId: userId,
        deviceId: deviceId,
        documentId: operationDocumentId,
        localNumber: current['code']?.toString(),
        payload: {
          'product_id': id,
          'company_id': record.companyId,
          'expected_version': expectedVersion,
        },
      );
      final deleted = <String, dynamic>{
        ...current,
        'is_active': false,
        'document_version': expectedVersion + 1,
        '_offline_pending_sync': true,
        '_offline_operation_id': document.operationId,
      };
      await _offlineCache.put(OfflineCacheRecord(
        companyId: record.companyId,
        branchId: record.branchId,
        entityType: 'products',
        entityId: id,
        payload: deleted,
        fetchedAt: DateTime.now().toUtc(),
        serverVersion: record.serverVersion,
        isDeleted: true,
      ));
      try {
        await OfflineSyncService.instance.initialize();
        await OfflineSyncService.instance.syncPendingNow();
      } catch (error) {
        if (kDebugMode) {
          print('Product deletion queued for later synchronization: $error');
        }
      }
      return true;
    } catch (e) {
      if (kDebugMode) {
        print('Error queuing product deletion: $e');
      }
      return false;
    }
  }

  /// Counts product sync work from the local cache, including hidden delete
  /// tombstones so pending deletions remain visible after the product row hides.
  Future<Map<String, int>> getProductSyncSummary(
    String companyId, {
    String? branchId,
  }) async {
    try {
      final records = await _offlineCache.getAll(
        companyId: companyId,
        branchId: branchId ?? '',
        entityType: 'products',
        includeDeleted: true,
      );
      var pending = 0;
      var pendingDeletes = 0;
      var conflicts = 0;
      for (final record in records) {
        final payload = record.payload;
        final isConflict = payload['_offline_sync_conflict'] == true;
        final isPending = payload['_offline_pending_sync'] == true;
        final isDeleted = record.isDeleted || payload['is_active'] == false;
        if (isConflict) {
          conflicts++;
        } else if (isPending && isDeleted) {
          pendingDeletes++;
        } else if (isPending) {
          pending++;
        }
      }
      return {
        'pending': pending,
        'pending_deletes': pendingDeletes,
        'conflicts': conflicts,
      };
    } catch (error) {
      if (kDebugMode) {
        print('Could not read product sync summary: $error');
      }
      return const {'pending': 0, 'pending_deletes': 0, 'conflicts': 0};
    }
  }

  /// Reads the durable Outbox markers for a product, including delete tombstones.
  /// This lookup is cache-only so checking a queued deletion never triggers a
  /// network read that could replace its local tombstone with an old server row.
  Future<Map<String, bool>> getProductSyncState(
    String productId, {
    required String companyId,
  }) async {
    final record = await _offlineCache.getByEntityId(
      entityType: 'products',
      entityId: productId,
      companyId: companyId,
      includeDeleted: true,
    );
    final payload = record?.payload ?? const <String, dynamic>{};
    return {
      'pending': payload['_offline_pending_sync'] == true,
      'conflict': payload['_offline_sync_conflict'] == true,
      'deleted': record?.isDeleted == true || payload['is_active'] == false,
    };
  }

  Future<List<ProductModel>> searchProducts(String companyId, String query,
      {String? branchId}) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .or('name.ilike.%$query%,code.ilike.%$query%,barcode.ilike.%$query%')
          .limit(20);
      return response.map((json) => ProductModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error searching products: $e');
      }
      final cached = await getCachedProducts(companyId, branchId: branchId);
      final needle = query.toLowerCase();
      return cached.where((product) =>
        product.name.toLowerCase().contains(needle) ||
        product.code.toLowerCase().contains(needle) ||
        (product.barcode ?? '').toLowerCase().contains(needle)
      ).take(20).toList();
    }
  }

  Future<List<ProductModel>> quickSearch(String companyId, String query,
      {String? branchId}) async {
    if (query.isEmpty) {
      return [];
    }
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .or('name.ilike.%$query%,name_ar.ilike.%$query%,code.ilike.%$query%,barcode.ilike.%$query%')
          .order('name')
          .limit(10);
      return response.map((json) => ProductModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error in quick search: $e');
      }
      final cached = await getCachedProducts(companyId, branchId: branchId);
      final needle = query.toLowerCase();
      return cached.where((product) =>
        product.name.toLowerCase().contains(needle) ||
        (product.nameAr ?? '').toLowerCase().contains(needle) ||
        product.code.toLowerCase().contains(needle) ||
        (product.barcode ?? '').toLowerCase().contains(needle)
      ).take(10).toList();
    }
  }
}