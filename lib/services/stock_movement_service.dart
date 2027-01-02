// lib/services/stock_movement_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/stock_movement_model.dart';
import 'period_service.dart';

import 'package:easy_localization/easy_localization.dart';

/// ⚙️ محرك المخزون بمصدر حقيقة واحد:
/// كل تغيير كمية يسجل في stock_movements؛ والعمليات متعددة المخازن تتم عبر RPC ذرية واحدة.
/// التريغر في قاعدة البيانات يحدّث: products.quantity +
/// item_warehouse_stock + branch_inventory بشكل ذرّي.
/// لا قراءة-ثم-كتابة، لا تحديث يدوي للكميات من الدارت إطلاقاً.
class StockMovementService {
  StockMovementService({
    SupabaseClient? client,
    OfflineCacheRepository? cache,
  })  : _supabase = client ?? SupabaseConfig.client,
        _cache = cache ?? OfflineCacheRepository();

  final SupabaseClient _supabase;
  final OfflineCacheRepository _cache;

  Future<void> _cacheMovementRows(
    String companyId,
    String entityType,
    List<Map<String, dynamic>> rows, {
    String? branchId,
  }) async {
    await _cache.replaceScope(
      companyId: companyId,
      branchId: branchId ?? '',
      entityType: entityType,
      records: rows.map((row) => OfflineCacheRecord(
            companyId: companyId,
            branchId: branchId ?? '',
            entityType: entityType,
            entityId: row['id'].toString(),
            payload: row,
            fetchedAt: DateTime.now().toUtc(),
          )),
    );
  }

  Future<List<StockMovementModel>> _readCachedMovements(
    String companyId,
    String entityType, {
    String? branchId,
  }) async {
    final rows = await _cache.getAll(
      companyId: companyId,
      branchId: branchId ?? '',
      entityType: entityType,
    );
    return rows
        .map((record) => StockMovementModel.fromJson(record.payload))
        .toList();
  }

  // Most stock reads do not need fiscal-period services; defer Supabase access
  // until a movement operation actually resolves a period.
  late final PeriodService _periodService = PeriodService();

  static const String _table = 'stock_movements';

  // Invoice and return stock effects are part of the document transaction.
  // They must be emitted only by sync_*_v1 RPCs, never by client-side inserts.
  static const Set<String> _documentManagedReferenceTypes = {
    'purchase',
    'purchases',
    'sale',
    'sales',
    'purchase_invoice',
    'sales_invoice',
    'purchase_return',
    'sales_return',
    'return',
  };

  static const Set<String> _documentManagedMovementTypes = {
    StockMovementModel.typePurchaseIn,
    StockMovementModel.typeSaleOut,
    StockMovementModel.typeReturnIn,
    StockMovementModel.typeReturnOut,
  };

  static bool isDocumentManagedMovement(StockMovementModel movement) {
    final referenceType = movement.referenceType?.trim().toLowerCase();
    return _documentManagedMovementTypes.contains(movement.movementType) ||
        (referenceType != null &&
            _documentManagedReferenceTypes.contains(referenceType));
  }

  /// علاقات مدمجة في استعلام واحد (إنهاء مشكلة N+1)
  static const String _relations = '''
    *,
    product:product_id(*),
    warehouse:warehouse_id(*),
    period:period_id(id, period_name)
  ''';

  String _generateNumber() => 'MV-${DateTime.now().millisecondsSinceEpoch}';

  // ============================================================
  // 🔐 إدارة الفترة المالية
  // ============================================================
  Future<String?> _resolvePeriodId(
      String companyId, DateTime date, String? periodId) async {
    if (periodId != null && periodId.isNotEmpty) return periodId;
    try {
      final period = await _periodService.getPeriodByDate(companyId, date);
      if (period != null && !period.isClosed) return period.id;
    } catch (_) {}
    return null;
  }

  Future<StockMovementModel> _resolveMovementCost(
      StockMovementModel movement) async {
    if (movement.unitCost != null) {
      if (!movement.unitCost!.isFinite || movement.unitCost! < 0) {
        throw ArgumentError('تكلفة حركة المخزون غير صالحة');
      }
      return movement;
    }

    if (movement.movementType == StockMovementModel.typeReversalIn ||
        movement.movementType == StockMovementModel.typeReversalOut) {
      if (movement.reversesMovementId == null) {
        throw StateError('حركة العكس يجب أن تشير إلى الحركة الأصلية');
      }
      final original = await _supabase
          .from(_table)
          .select('unit_cost')
          .eq('id', movement.reversesMovementId!)
          .maybeSingle();
      if (original?['unit_cost'] == null) {
        throw StateError('تكلفة الحركة الأصلية غير متاحة لعكسها');
      }
      return movement.copyWith(
        unitCost: (original!['unit_cost'] as num).toDouble(),
      );
    }

    const movingAverageTypes = {
      StockMovementModel.typeSaleOut,
      StockMovementModel.typeAdjustmentIn,
      StockMovementModel.typeAdjustmentOut,
      'out',
      'in',
    };
    if (movingAverageTypes.contains(movement.movementType)) {
      final result = await _supabase.rpc(
        'get_product_warehouse_average_cost',
        params: {
          'p_company_id': movement.companyId,
          'p_product_id': movement.productId,
          'p_warehouse_id': movement.warehouseId,
        },
      );
      if (result is num && result.isFinite && result >= 0) {
        return movement.copyWith(unitCost: result.toDouble());
      }
      throw StateError(
        'لا توجد تكلفة مخزنية موثوقة للصنف في هذا المخزن؛ أدخل تكلفة تسوية معتمدة أو عالج سجل الحركات أولاً.',
      );
    }

    throw StateError('يجب تحديد تكلفة الوحدة قبل إدخال حركة واردة أو صادرة');
  }

  // ============================================================
  // ⚙️ المحرك الأساسي: إدراج حركة واحدة
  // ============================================================
  Future<StockMovementModel?> createStockMovement(
    StockMovementModel movement, {
    String? periodId,
  }) async {
    try {
      if (movement.productId == null || movement.warehouseId == null) {
        throw ArgumentError('tr_local_8bec4a'.tr());
      }
      if (movement.companyId == null) {
        throw ArgumentError('tr_local_ee9ac3'.tr());
      }
      if ({
            StockMovementModel.typeTransferOut,
            StockMovementModel.typeTransferIn,
          }.contains(movement.movementType) ||
          movement.referenceType == 'transfer') {
        throw StateError(
          'تحويل المخزون لا يُرحّل كحركة منفردة؛ استخدم transferStock لإنشاء الصرف والاستلام والدفعات ذرياً.',
        );
      }
      if (isDocumentManagedMovement(movement)) {
        throw StateError(
          'حركات فواتير البيع والشراء والمرتجعات تُنشأ داخل RPC الذري للمستند فقط.',
        );
      }
      if ({
        StockMovementModel.typeAdjustmentIn,
        StockMovementModel.typeAdjustmentOut,
        'adjustment',
      }.contains(movement.movementType)) {
        throw StateError(
          'تسويات المخزون يجب أن تمر عبر createStockAdjustment لترحيل الحركة والقيد معاً.',
        );
      }
      if (movement.movementType == StockMovementModel.typeInitialBalance &&
          movement.referenceType != 'opening_stock') {
        throw StateError(
          'الأرصدة الافتتاحية يجب أن تمر عبر مسار مستند الرصيد الافتتاحي المحاسبي.',
        );
      }

      final resolvedMovement = await _resolveMovementCost(movement);
      final resolvedPeriod = await _resolvePeriodId(resolvedMovement.companyId!,
          resolvedMovement.createdAt, periodId ?? resolvedMovement.periodId);

      final data = resolvedMovement.toJson();
      data['movement_number'] = movement.movementNumber.isNotEmpty
          ? movement.movementNumber
          : _generateNumber();
      if (resolvedPeriod != null) data['period_id'] = resolvedPeriod;

      final response =
          await _supabase.from(_table).insert(data).select(_relations).single();

      return StockMovementModel.fromJson(response);
    } on PostgrestException catch (e) {
      // ✅ Idempotency: نفس سطر المستند مُرحّل مسبقاً — نجاح وليس خطأ
      if (e.code == '23505') {
        if (kDebugMode) {
          print('♻️ حركة مُرحّلة مسبقاً لنفس سطر المستند — تم التجاهل بأمان');
        }
        return _findExisting(movement);
      }
      rethrow;
    } catch (e) {
      if (kDebugMode) print('❌ Error creating stock movement: $e');
      rethrow;
    }
  }

  Future<StockMovementModel?> _findExisting(StockMovementModel m) async {
    try {
      var q = _supabase.from(_table).select(_relations);
      if (m.referenceType != null) q = q.eq('reference_type', m.referenceType!);
      if (m.referenceId != null) q = q.eq('reference_id', m.referenceId!);
      if (m.referenceLineId != null) {
        q = q.eq('reference_line_id', m.referenceLineId!);
      }
      final r = await q.maybeSingle();
      return r != null ? StockMovementModel.fromJson(r) : null;
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 📦 ترحيل دفعة حركات دفعة واحدة (كلها أو لا شيء)
  // تُستخدم لترحيل فاتورة كاملة بطلب شبكة واحد
  // ============================================================
  Future<List<StockMovementModel>> postMovementsBatch(
    List<StockMovementModel> movements, {
    String? companyId,
  }) async {
    if (movements.isEmpty) return [];
    final cid = companyId ?? movements.first.companyId;
    if (cid == null) throw ArgumentError('tr_local_ee9ac3'.tr());
    if (movements.any((m) =>
        m.movementType == StockMovementModel.typeTransferOut ||
        m.movementType == StockMovementModel.typeTransferIn ||
        m.referenceType == 'transfer')) {
      throw StateError(
        'تحويل المخزون لا يُرحّل كحركات مجمعة؛ استخدم transferStock للعملية الذرية الموحدة.',
      );
    }
    if (movements.any(isDocumentManagedMovement)) {
      throw StateError(
        'حركات فواتير البيع والشراء والمرتجعات تُنشأ داخل RPC الذري للمستند فقط.',
      );
    }
    if (movements.any((m) =>
        m.movementType == StockMovementModel.typeAdjustmentIn ||
        m.movementType == StockMovementModel.typeAdjustmentOut ||
        m.movementType == 'adjustment' ||
        (m.movementType == StockMovementModel.typeInitialBalance &&
            m.referenceType != 'opening_stock'))) {
      throw StateError(
        'التسويات والأرصدة الافتتاحية لا تُرحّل إلا عبر مساراتها الذرية ذات القيد المحاسبي.',
      );
    }

    final periodId = await _resolvePeriodId(cid, DateTime.now(), null);

    final rows = movements.map((m) {
      final d = m.toJson();
      d['movement_number'] =
          m.movementNumber.isNotEmpty ? m.movementNumber : _generateNumber();
      if (periodId != null) d['period_id'] = periodId;
      return d;
    }).toList();

    final response =
        await _supabase.from(_table).insert(rows).select(_relations);
    return response.map((j) => StockMovementModel.fromJson(j)).toList();
  }

  // ============================================================
  // 🧾 حركات المستندات (نفس التواقيع القديمة + حقول جديدة اختيارية)
  // ============================================================

  Future<StockMovementModel?> createPurchaseIn({
    required String productId,
    required String warehouseId,
    required double quantity,
    required double unitCost,
    String? referenceId,
    String? referenceLineId,
    String? branchId,
    String? batchId,
    required String companyId,
    required String userId,
    String? notes,
    String? periodId,
  }) =>
      createStockMovement(
        StockMovementModel(
          movementNumber: '',
          movementType: StockMovementModel.typePurchaseIn,
          productId: productId,
          warehouseId: warehouseId,
          branchId: branchId,
          quantity: quantity,
          unitCost: unitCost, // ✅ يُحفظ فعلياً الآن
          referenceType: 'purchase',
          referenceId: referenceId,
          referenceLineId: referenceLineId,
          batchId: batchId,
          notes: notes,
          createdBy: userId,
          companyId: companyId,
          periodId: periodId,
          createdAt: DateTime.now(),
        ),
        periodId: periodId,
      );

  Future<StockMovementModel?> createSaleOut({
    required String productId,
    required String warehouseId,
    required double quantity,
    required double unitPrice,
    double? unitCost,
    String? referenceId,
    String? referenceLineId,
    String? branchId,
    required String companyId,
    required String userId,
    String? notes,
    String? periodId,
  }) =>
      createStockMovement(
        StockMovementModel(
          movementNumber: '',
          movementType: StockMovementModel.typeSaleOut,
          productId: productId,
          warehouseId: warehouseId,
          branchId: branchId,
          quantity: quantity,
          unitCost:
              unitCost, // Resolved from warehouse moving-average when omitted.
          referenceType: 'sale',
          referenceId: referenceId,
          referenceLineId: referenceLineId,
          notes: notes,
          createdBy: userId,
          companyId: companyId,
          periodId: periodId,
          createdAt: DateTime.now(),
        ),
        periodId: periodId,
      );

  Future<StockMovementModel?> createSalesReturn({
    required String productId,
    required String warehouseId,
    required double quantity,
    required double unitCost,
    String? referenceId,
    String? referenceLineId,
    String? branchId,
    required String companyId,
    required String userId,
    String? notes,
    String? periodId,
  }) =>
      createStockMovement(
        StockMovementModel(
          movementNumber: '',
          movementType: StockMovementModel.typeReturnIn,
          productId: productId,
          warehouseId: warehouseId,
          branchId: branchId,
          quantity: quantity,
          unitCost: unitCost,
          referenceType: 'sales_return',
          referenceId: referenceId,
          referenceLineId: referenceLineId,
          notes: notes,
          createdBy: userId,
          companyId: companyId,
          periodId: periodId,
          createdAt: DateTime.now(),
        ),
        periodId: periodId,
      );

  Future<StockMovementModel?> createPurchaseReturn({
    required String productId,
    required String warehouseId,
    required double quantity,
    required double unitCost,
    String? referenceId,
    String? referenceLineId,
    String? branchId,
    required String companyId,
    required String userId,
    String? notes,
    String? periodId,
  }) =>
      createStockMovement(
        StockMovementModel(
          movementNumber: '',
          movementType: StockMovementModel.typeReturnOut,
          productId: productId,
          warehouseId: warehouseId,
          branchId: branchId,
          quantity: quantity,
          unitCost: unitCost,
          referenceType: 'purchase_return',
          referenceId: referenceId,
          referenceLineId: referenceLineId,
          notes: notes,
          createdBy: userId,
          companyId: companyId,
          periodId: periodId,
          createdAt: DateTime.now(),
        ),
        periodId: periodId,
      );

  @Deprecated('Use transferStock; split transfer movements are disabled.')
  Future<StockMovementModel?> createTransferOut({
    required String productId,
    required String fromWarehouseId,
    required double quantity,
    String? referenceId,
    String? referenceLineId,
    double? unitCost,
    String? branchId,
    required String companyId,
    required String userId,
    String? notes,
    String? periodId,
  }) async {
    throw StateError(
      'تم إيقاف الصرف المنفرد للتحويلات. استخدم transferStock لتنفيذ التحويل كاملاً في معاملة واحدة.',
    );
  }

  @Deprecated('Use transferStock; split transfer movements are disabled.')
  Future<StockMovementModel?> createTransferIn({
    required String productId,
    required String toWarehouseId,
    required double quantity,
    String? referenceId,
    String? referenceLineId,
    double? unitCost,
    String? branchId,
    required String companyId,
    required String userId,
    String? notes,
    String? periodId,
  }) async {
    throw StateError(
      'تم إيقاف الاستلام المنفرد للتحويلات. استخدم transferStock لتنفيذ التحويل كاملاً في معاملة واحدة.',
    );
  }

  /// Resolves and exposes the fiscal period so the UI can persist it with
  /// the transfer idempotency key. Retries must send the exact same payload.
  Future<String?> resolveTransferPeriodId(String companyId) =>
      _resolvePeriodId(companyId, DateTime.now(), null);

  // ============================================================
  // ⚖️ الرصيد الافتتاحي — مُصلَح: يحدّث الكمية فعلياً (عبر التريغر)
  //    ويدعم الدفعة بتواريخ الإنتاج/الصلاحية
  // ============================================================
  Future<StockMovementModel?> createStockAdjustmentDelta({
    required String productId,
    required String warehouseId,
    required double quantityDelta,
    required String companyId,
    required String userId,
    String? branchId,
    double? fallbackUnitCost,
    String? notes,
    String? periodId,
  }) async {
    if (!quantityDelta.isFinite || quantityDelta == 0) {
      throw ArgumentError('فرق كمية التسوية غير صالح');
    }
    if (userId.isEmpty) {
      throw StateError('يجب تسجيل الدخول لتنفيذ تسوية المخزون');
    }
    final period = periodId == null
        ? await _periodService.getOrCreatePeriod(
            companyId: companyId,
            date: DateTime.now(),
            autoCreate: true,
            autoOpenClosed: false,
          )
        : null;
    final resolvedPeriodId = periodId ?? period?.id;
    if (resolvedPeriodId == null || resolvedPeriodId.isEmpty) {
      throw StateError('لا توجد فترة مالية مفتوحة لترحيل تسوية المخزون');
    }
    final response = await _supabase.rpc(
      'apply_stock_adjustment_delta_atomic_v1',
      params: {
        'p_company_id': companyId,
        'p_product_id': productId,
        'p_warehouse_id': warehouseId,
        'p_quantity_delta': quantityDelta,
        'p_user_id': userId,
        'p_period_id': resolvedPeriodId,
        'p_notes': notes,
        'p_fallback_unit_cost': fallbackUnitCost,
      },
    );
    final result = Map<String, dynamic>.from(response as Map);
    if (result['success'] != true) {
      throw StateError(
          result['error']?.toString() ?? 'فشل ترحيل تسوية المخزون');
    }
    if (result['no_change'] == true) return null;
    final movementId = result['movement_id']?.toString();
    if (movementId == null || movementId.isEmpty) {
      throw StateError('لم تُرجع قاعدة البيانات معرف حركة التسوية');
    }
    final movement = await getStockMovementById(movementId);
    if (movement == null) {
      throw StateError('حركة التسوية لم تُحفظ رغم نجاح طلب قاعدة البيانات');
    }
    return movement;
  }

  Future<StockMovementModel?> createOpeningStock({
    required String productId,
    required String warehouseId,
    required double quantity,
    required double unitCost,
    required String companyId,
    required String userId,
    String? branchId,
    String? batchId,
    String? batchNo,
    DateTime? productionDate,
    DateTime? expiryDate,
    String? periodId,
    String? notes,
  }) async {
    if (!quantity.isFinite ||
        quantity < 0 ||
        !unitCost.isFinite ||
        unitCost < 0) {
      throw ArgumentError('كمية أو تكلفة الرصيد الافتتاحي غير صالحة');
    }
    if (quantity == 0) return null;
    if (userId.isEmpty) {
      throw StateError('يجب تسجيل الدخول لإنشاء الرصيد الافتتاحي');
    }

    final period = periodId == null
        ? await _periodService.getOrCreatePeriod(
            companyId: companyId,
            date: DateTime.now(),
            autoCreate: true,
            autoOpenClosed: false,
          )
        : null;
    final resolvedPeriodId = periodId ?? period?.id;
    if (resolvedPeriodId == null || resolvedPeriodId.isEmpty) {
      throw StateError('لا توجد فترة مالية مفتوحة للرصيد الافتتاحي');
    }

    final response = await _supabase.rpc(
      'add_product_opening_stock_atomic_v1',
      params: {
        'p_company_id': companyId,
        'p_product_id': productId,
        'p_warehouse_id': warehouseId,
        'p_quantity': quantity,
        'p_unit_cost_base': unitCost,
        'p_user_id': userId,
        'p_period_id': resolvedPeriodId,
        'p_batch_id': batchId,
        'p_batch_no': batchNo,
        'p_production_date': productionDate?.toIso8601String().split('T').first,
        'p_expiry_date': expiryDate?.toIso8601String().split('T').first,
        'p_notes': notes ?? 'Opening stock',
      },
    );
    final result = Map<String, dynamic>.from(response as Map);
    if (result['success'] != true) {
      throw StateError(
          result['error']?.toString() ?? 'فشل إنشاء الرصيد الافتتاحي');
    }
    final movementId = result['movement_id']?.toString();
    if (movementId == null || movementId.isEmpty) {
      throw StateError('لم تُرجع قاعدة البيانات معرف حركة الرصيد الافتتاحي');
    }
    final movement = await getStockMovementById(movementId);
    if (movement == null) {
      throw StateError('لم يتم العثور على حركة الرصيد الافتتاحي بعد ترحيلها');
    }
    return movement;
  }

  /// توافق قديم — نفس الرصيد الافتتاحي.
  Future<StockMovementModel?> setInitialBalance({
    required String productId,
    required String warehouseId,
    required double quantity,
    required double unitCost,
    required String companyId,
    required String userId,
    String? notes,
    String? periodId,
  }) =>
      createOpeningStock(
        productId: productId,
        warehouseId: warehouseId,
        quantity: quantity,
        unitCost: unitCost,
        companyId: companyId,
        userId: userId,
        periodId: periodId,
        notes: notes,
      );

  // ============================================================
  // 📊 الجرد (تسوية) — الآن على رصيد المخزن وليس رصيد الشركة
  // ============================================================
  Future<StockMovementModel?> createStockAdjustment({
    required String productId,
    required String warehouseId,
    required double newQuantity,
    required String companyId,
    required String userId,
    String? branchId,
    double? unitCost,
    String? notes,
    String? periodId,
  }) async {
    if (!newQuantity.isFinite || newQuantity < 0) {
      throw ArgumentError('الكمية المستهدفة غير صالحة');
    }
    if (userId.isEmpty) {
      throw StateError('يجب تسجيل الدخول لتنفيذ تسوية المخزون');
    }
    // The database recomputes the target difference under row locks.
    final period = periodId == null
        ? await _periodService.getOrCreatePeriod(
            companyId: companyId,
            date: DateTime.now(),
            autoCreate: true,
            autoOpenClosed: false,
          )
        : null;
    final resolvedPeriodId = periodId ?? period?.id;
    if (resolvedPeriodId == null || resolvedPeriodId.isEmpty) {
      throw StateError('لا توجد فترة مالية مفتوحة لترحيل تسوية المخزون');
    }

    final response = await _supabase.rpc(
      'create_stock_adjustment_atomic_v1',
      params: {
        'p_company_id': companyId,
        'p_product_id': productId,
        'p_warehouse_id': warehouseId,
        'p_new_quantity': newQuantity,
        'p_user_id': userId,
        'p_period_id': resolvedPeriodId,
        'p_notes': notes ?? 'تسوية جرد إلى ${newQuantity.toStringAsFixed(2)}',
        'p_fallback_unit_cost': unitCost,
      },
    );
    final result = Map<String, dynamic>.from(response as Map);
    if (result['success'] != true) {
      throw StateError(
          result['error']?.toString() ?? 'فشل ترحيل تسوية المخزون');
    }
    if (result['no_change'] == true) return null;
    final movementId = result['movement_id']?.toString();
    if (movementId == null || movementId.isEmpty) {
      throw StateError('لم تُرجع قاعدة البيانات معرف حركة التسوية');
    }
    final movement = await getStockMovementById(movementId);
    if (movement == null) {
      throw StateError('حركة التسوية لم تُحفظ رغم نجاح طلب قاعدة البيانات');
    }
    return movement;
  }

  // ============================================================
  // 🔄 عكس الحركات (بديل الحذف — معيار ERP)
  // ============================================================
  Future<StockMovementModel?> reverseMovement({
    required String movementId,
    required String userId,
    String? reason,
  }) async {
    final original = await getStockMovementById(movementId);
    if (original == null) return null;
    if (isDocumentManagedMovement(original) ||
        original.referenceType == 'adjustment' ||
        original.referenceType == 'opening_stock' ||
        original.referenceType == 'product_opening' ||
        original.movementType == StockMovementModel.typeAdjustmentIn ||
        original.movementType == StockMovementModel.typeAdjustmentOut ||
        original.movementType == 'adjustment' ||
        original.movementType == StockMovementModel.typeInitialBalance) {
      throw StateError(
        'لا يجوز عكس حركة مخزون مالية مباشرة؛ استخدم مسار إلغاء المستند أو قيد العكس الذري.',
      );
    }

    // منع عكس حركة معكوسة أصلاً
    final existingReversal = await _supabase
        .from(_table)
        .select('id')
        .eq('reverses_movement_id', movementId)
        .maybeSingle();
    if (existingReversal != null) {
      throw Exception('tr_local_1205fe'.tr());
    }

    final reversedType = original.isIncoming
        ? StockMovementModel.typeReversalOut
        : StockMovementModel.typeReversalIn;

    return createStockMovement(
      StockMovementModel(
        movementNumber: '',
        movementType: reversedType,
        productId: original.productId,
        warehouseId: original.warehouseId,
        branchId: original.branchId,
        quantity: original.quantity,
        unitCost: original.unitCost,
        referenceType: 'reversal',
        referenceId: original.id,
        reversesMovementId: original.id,
        notes: reason ?? 'عكس الحركة رقم ${original.movementNumber}',
        createdBy: userId,
        companyId: original.companyId,
        periodId: null, // تُحل للفترة الحالية
        createdAt: DateTime.now(),
      ),
    );
  }

  /// عكس كل حركات مستند (فاتورة شراء/بيع...) — يُستخدم بدل حذف الحركات
  Future<int> reverseMovementsForReference({
    required String referenceType,
    required String referenceId,
    required String userId,
    String? reason,
  }) async {
    final movements = await _supabase
        .from(_table)
        .select('id')
        .eq('reference_type', referenceType)
        .eq('reference_id', referenceId);

    int count = 0;
    for (final m in movements) {
      final done = await reverseMovement(
        movementId: m['id'] as String,
        userId: userId,
        reason: reason,
      );
      if (done != null) count++;
    }
    return count;
  }

  // ============================================================
  // ❌ الحذف — محدود الآن بالكامل (الحركات المرحّلة تُعكس ولا تُحذف)
  // ============================================================
  Future<bool> deleteStockMovement(String id) async {
    if (kDebugMode) {
      print('⚠️ حذف الحركات مرحّلة ممنوع — استخدم reverseMovement');
    }
    return false;
  }

  // ============================================================
  // 📖 القراءة — استعلام واحد مع العلاقات (لا N+1)
  // ============================================================
  Future<List<StockMovementModel>> getStockMovements(
    String companyId, {
    int page = 0,
    int pageSize = 50,
    String? branchId,
  }) async {
    try {
      var query = _supabase
          .from(_table)
          .select(_relations)
          .eq('company_id', companyId);
      if (branchId != null) query = query.eq('branch_id', branchId);
      final response = await query
          .order('created_at', ascending: false)
          .range(page * pageSize, (page + 1) * pageSize - 1);
      final rows = List<Map<String, dynamic>>.from(response);
      final cacheKey = 'stock_movements_page_${page}_${pageSize}_${branchId ?? 'all'}';
      await _cacheMovementRows(companyId, cacheKey, rows, branchId: branchId);
      return rows.map((row) => StockMovementModel.fromJson(row)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching movements: $e');
      final cacheKey = 'stock_movements_page_${page}_${pageSize}_${branchId ?? 'all'}';
      return _readCachedMovements(companyId, cacheKey, branchId: branchId);
    }
  }

  Future<List<StockMovementModel>> getProductMovements(
    String productId, {
    String? periodId,
    int limit = 500,
  }) async {
    try {
      var q =
          _supabase.from(_table).select(_relations).eq('product_id', productId);
      if (periodId != null) q = q.eq('period_id', periodId);
      final response =
          await q.order('created_at', ascending: false).limit(limit);
      return response.map((j) => StockMovementModel.fromJson(j)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching product movements: $e');
      return [];
    }
  }

  Future<StockMovementModel?> getStockMovementById(String id) async {
    try {
      final r = await _supabase
          .from(_table)
          .select(_relations)
          .eq('id', id)
          .maybeSingle();
      if (r == null) return null;
      final row = Map<String, dynamic>.from(r);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await _cache.put(OfflineCacheRecord(
          companyId: companyId,
          branchId: '',
          entityType: 'stock_movement_by_id',
          entityId: id,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return StockMovementModel.fromJson(row);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching movement: $e');
      final cached = await _cache.getByEntityId(
        entityType: 'stock_movement_by_id',
        entityId: id,
      );
      return cached == null
          ? null
          : StockMovementModel.fromJson(cached.payload);
    }
  }

  Future<List<StockMovementModel>> getMovementsByPeriod({
    required String companyId,
    required String periodId,
  }) async {
    final cacheKey = 'stock_period_$periodId';
    try {
      final response = await _supabase
          .from(_table)
          .select(_relations)
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .order('created_at', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _cacheMovementRows(companyId, cacheKey, rows);
      return rows.map((row) => StockMovementModel.fromJson(row)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching period movements: $e');
      return _readCachedMovements(companyId, cacheKey);
    }
  }

  Future<List<StockMovementModel>> getRecentMovements({
    required String companyId,
    int limit = 10,
    String? periodId,
  }) async {
    try {
      var q =
          _supabase.from(_table).select(_relations).eq('company_id', companyId);
      if (periodId != null) q = q.eq('period_id', periodId);
      final response =
          await q.order('created_at', ascending: false).limit(limit);
      final rows = List<Map<String, dynamic>>.from(response);
      final cacheKey = 'stock_recent_${limit}_${periodId ?? 'all'}';
      await _cacheMovementRows(companyId, cacheKey, rows);
      return rows.map((row) => StockMovementModel.fromJson(row)).toList();
    } catch (e) {
      final cacheKey = 'stock_recent_${limit}_${periodId ?? 'all'}';
      return _readCachedMovements(companyId, cacheKey);
    }
  }

  Future<List<StockMovementModel>> getMovementsByType({
    required String companyId,
    required String movementType,
    String? periodId,
  }) async {
    final cacheKey = 'stock_type_${movementType}_${periodId ?? 'all'}';
    try {
      var q = _supabase
          .from(_table)
          .select(_relations)
          .eq('company_id', companyId)
          .eq('type', movementType);
      if (periodId != null) q = q.eq('period_id', periodId);
      final response = await q.order('created_at', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _cacheMovementRows(companyId, cacheKey, rows);
      return rows.map((row) => StockMovementModel.fromJson(row)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching movements by type: $e');
      return _readCachedMovements(companyId, cacheKey);
    }
  }

  Future<List<StockMovementModel>> getMovementsByDateRange({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
  }) async {
    final cacheKey =
        'stock_range_${startDate.toUtc().toIso8601String()}_${endDate.toUtc().toIso8601String()}_${periodId ?? 'all'}';
    try {
      var q = _supabase
          .from(_table)
          .select(_relations)
          .eq('company_id', companyId)
          .gte('created_at', startDate.toIso8601String())
          .lte('created_at', endDate.toIso8601String());
      if (periodId != null) q = q.eq('period_id', periodId);
      final response = await q.order('created_at', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _cacheMovementRows(companyId, cacheKey, rows);
      return rows.map((row) => StockMovementModel.fromJson(row)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching movements by date range: $e');
      return _readCachedMovements(companyId, cacheKey);
    }
  }

  Future<List<StockMovementModel>> getWarehouseMovements({
    required String warehouseId,
    String? companyId,
    String? periodId,
  }) async {
    try {
      var q = _supabase
          .from(_table)
          .select(_relations)
          .eq('warehouse_id', warehouseId);
      if (companyId != null && companyId.isNotEmpty) {
        q = q.eq('company_id', companyId);
      }
      if (periodId != null) q = q.eq('period_id', periodId);
      final response = await q.order('created_at', ascending: false);
      return response.map((j) => StockMovementModel.fromJson(j)).toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 💰 الأرصدة — حساب الرصيد الحقيقي من الحركات (المصدر الموثوق)
  // ============================================================
  Future<double> getWarehouseBalance({
    required String productId,
    required String warehouseId,
    String? companyId,
  }) async {
    final cacheId = '$productId::$warehouseId';
    try {
      var query = _supabase
          .from('product_stock')
          .select('quantity,company_id,product_id,warehouse_id')
          .eq('product_id', productId)
          .eq('warehouse_id', warehouseId);
      if (companyId != null && companyId.isNotEmpty) {
        query = query.eq('company_id', companyId);
      }
      final row = await query.maybeSingle();
      if (row == null) {
        final cached = await _cache.getByEntityId(
          entityType: 'product_stock',
          entityId: cacheId,
          companyId: companyId,
        );
        if (cached != null && cached.payload['_offline_pending_sync'] == true) {
          return (cached.payload['quantity'] as num?)?.toDouble() ?? 0.0;
        }
        if (companyId != null && companyId.isNotEmpty) {
          await _cache.put(OfflineCacheRecord(
            companyId: companyId,
            entityType: 'product_stock',
            entityId: cacheId,
            payload: {
              'company_id': companyId,
              'product_id': productId,
              'warehouse_id': warehouseId,
              'quantity': 0,
            },
            fetchedAt: DateTime.now().toUtc(),
          ));
        }
        return 0.0;
      }
      final value = row['quantity'];
      final quantity = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
      if (quantity == null || !quantity.isFinite) {
        throw StateError('Invalid company-scoped warehouse stock quantity for product $productId');
      }
      final resolvedCompanyId = row['company_id']?.toString() ?? companyId;
      if (resolvedCompanyId != null && resolvedCompanyId.isNotEmpty) {
        await _cache.put(OfflineCacheRecord(
          companyId: resolvedCompanyId,
          entityType: 'product_stock',
          entityId: cacheId,
          payload: Map<String, dynamic>.from(row)..['quantity'] = quantity,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return quantity;
    } catch (error) {
      if (kDebugMode) print('Using cached product stock projection offline: $error');
      final cached = await _cache.getByEntityId(
        entityType: 'product_stock',
        entityId: cacheId,
        companyId: companyId,
      );
      final value = cached?.payload['quantity'];
      final quantity = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
      if (quantity != null && quantity.isFinite) return quantity;
      rethrow;
    }
  }

  Future<double> getProductTotalBalance(String productId) async {
    var onlineQueryFailed = false;
    try {
      final rows = await _supabase
          .from(_table)
          .select('type, quantity')
          .eq('product_id', productId);

      double balance = 0.0;
      for (final row in rows) {
        final qty = ((row['quantity'] ?? 0) as num).toDouble();
        if (StockMovementModel.isIncomingMovementType(row['type']?.toString())) {
          balance += qty;
        } else {
          balance -= qty;
        }
      }
      if (rows.isNotEmpty) return balance;
    } catch (error) {
      onlineQueryFailed = true;
      if (kDebugMode) print('Using cached product total balance offline: $error');
    }

    final product = await _cache.getByEntityId(
      entityType: 'products',
      entityId: productId,
    );
    if (product == null) return 0.0;
    final cachedRows = await _cache.getAll(
      companyId: product.companyId,
      entityType: 'product_stock',
    );
    if (!onlineQueryFailed &&
        !cachedRows.any((row) =>
            row.payload['product_id']?.toString() == productId &&
            row.payload['_offline_pending_sync'] == true)) {
      return 0.0;
    }
    double cachedBalance = 0;
    for (final row in cachedRows) {
      if (row.payload['product_id']?.toString() != productId) continue;
      final value = row.payload['quantity'];
      final quantity = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
      if (quantity != null && quantity.isFinite) cachedBalance += quantity;
    }
    return cachedBalance;
  }

  Future<bool> isStockAvailable({
    required String productId,
    required String warehouseId,
    required double requiredQuantity,
  }) async {
    return await getWarehouseBalance(
          productId: productId,
          warehouseId: warehouseId,
        ) >=
        requiredQuantity;
  }

  // ============================================================
  // 📊 الإحصائيات — استعلام خفيف بدون العلاقات
  // ============================================================
  Future<Map<String, dynamic>> getProductMovementStats(
    String productId, {
    String? periodId,
  }) async {
    try {
      var q = _supabase
          .from(_table)
          .select('type, quantity, unit_cost')
          .eq('product_id', productId);
      if (periodId != null) q = q.eq('period_id', periodId);
      final rows = await q;

      double totalIn = 0, totalOut = 0;
      for (final r in rows) {
        final qty = ((r['quantity'] ?? 0) as num).toDouble();
        if (StockMovementModel.isIncomingMovementType(r['type']?.toString())) {
          totalIn += qty;
        } else {
          totalOut += qty;
        }
      }
      final product = await _supabase
          .from('products')
          .select('company_id')
          .eq('id', productId)
          .maybeSingle();
      final valuation = product == null
          ? null
          : await _supabase.rpc('get_inventory_valuation', params: {
              'p_company_id': product['company_id'],
              'p_product_id': productId,
              'p_warehouse_id': null,
            });
      final valuationMap = valuation is Map
          ? Map<String, dynamic>.from(valuation)
          : <String, dynamic>{};
      final value = periodId == null
          ? (valuationMap['inventory_value'] as num?)?.toDouble()
          : null;
      final valuedQuantity =
          (valuationMap['valued_quantity'] as num?)?.toDouble() ?? 0;
      return {
        'total': rows.length,
        'totalIn': totalIn,
        'totalOut': totalOut,
        'netChange': totalIn - totalOut,
        'totalValue': value ?? 0.0,
        'averageCost':
            value != null && valuedQuantity > 0 ? value / valuedQuantity : 0.0,
        'valuationAsOfCurrent': periodId == null,
        'valuationComplete':
            periodId == null && valuationMap['valuation_complete'] == true,
        'unresolvedCostPositions': valuationMap['unresolved_positions'] ?? 0,
        'periodId': periodId,
      };
    } catch (e) {
      return {
        'total': 0,
        'totalIn': 0.0,
        'totalOut': 0.0,
        'netChange': 0.0,
        'totalValue': 0.0,
        'averageCost': 0.0,
        'valuationAsOfCurrent': false,
        'valuationComplete': false,
        'unresolvedCostPositions': 0,
        'periodId': periodId,
      };
    }
  }

  Future<Map<String, dynamic>> getStockMovementStats(
    String companyId, {
    String? periodId,
  }) async {
    try {
      var q = _supabase
          .from(_table)
          .select('type, quantity, unit_cost')
          .eq('company_id', companyId);
      if (periodId != null) q = q.eq('period_id', periodId);
      final rows = await q;

      double totalIn = 0, totalOut = 0;
      for (final r in rows) {
        final qty = ((r['quantity'] ?? 0) as num).toDouble();
        if (StockMovementModel.isIncomingMovementType(r['type']?.toString())) {
          totalIn += qty;
        } else {
          totalOut += qty;
        }
      }
      final valuation = periodId == null
          ? await _supabase.rpc('get_inventory_valuation', params: {
              'p_company_id': companyId,
              'p_product_id': null,
              'p_warehouse_id': null,
            })
          : null;
      final valuationMap = valuation is Map
          ? Map<String, dynamic>.from(valuation)
          : <String, dynamic>{};
      return {
        'total': rows.length,
        'totalIn': totalIn,
        'totalOut': totalOut,
        'netChange': totalIn - totalOut,
        'totalValue':
            (valuationMap['inventory_value'] as num?)?.toDouble() ?? 0.0,
        'valuationAsOfCurrent': periodId == null,
        'valuationComplete':
            periodId == null && valuationMap['valuation_complete'] == true,
        'unresolvedCostPositions': valuationMap['unresolved_positions'] ?? 0,
        'periodId': periodId,
      };
    } catch (e) {
      return {
        'total': 0,
        'totalIn': 0.0,
        'totalOut': 0.0,
        'netChange': 0.0,
        'totalValue': 0.0,
        'valuationAsOfCurrent': false,
        'valuationComplete': false,
        'unresolvedCostPositions': 0,
        'periodId': periodId,
      };
    }
  }
}
