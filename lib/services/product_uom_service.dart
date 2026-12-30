import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../data/offline/offline_database.dart';
import '../data/offline/offline_document_repository.dart';
import '../data/offline/sync_outbox_repository.dart';
import '../models/product_uom_model.dart';
import 'offline_sync_service.dart';

/// Company-scoped product-unit and retail-packaging reference data.
///
/// Server reads refresh the encrypted local cache. Creates, edits and
/// deactivations are durably queued in the Outbox before sync is attempted.
class ProductUomService {
  ProductUomService({
    SupabaseClient? client,
    OfflineCacheRepository? cache,
  })  : _client = client ?? SupabaseConfig.client,
        _cache = cache ?? OfflineCacheRepository();

  final SupabaseClient _client;
  final OfflineCacheRepository _cache;

  static const _entityType = 'product_uoms';

  Future<List<ProductUomModel>> getProductUoms({
    required String companyId,
    required String productId,
    bool activeOnly = true,
  }) async {
    try {
      final rows = await _client
          .from(SupabaseConfig.tableProductUoms)
          .select()
          .eq('company_id', companyId)
          .order('factor_to_base');

      final cached = await _cache.getAll(
        companyId: companyId,
        entityType: _entityType,
      );
      final pendingById = <String, OfflineCacheRecord>{
        for (final record in cached)
          if (record.payload['_offline_pending_sync'] == true)
            record.entityId: record,
      };
      final rowsById = <String, Map<String, dynamic>>{
        for (final row in rows)
          row['id'].toString(): Map<String, dynamic>.from(row),
      };

      // Keep a local pending edit visible until the server confirms the exact
      // Outbox operation id that produced it. This prevents stale server data
      // from overwriting an offline edit to an existing unit.
      for (final entry in pendingById.entries) {
        final serverRow = rowsById[entry.key];
        final localOperationId =
            entry.value.payload['_offline_operation_id']?.toString();
        final serverOperationId =
            serverRow?['last_sync_operation_id']?.toString();
        if (serverRow == null || localOperationId != serverOperationId) {
          rowsById[entry.key] = Map<String, dynamic>.from(entry.value.payload);
        }
      }

      final now = DateTime.now().toUtc();
      final mergedRows = rowsById.values.toList(growable: false);
      await _cache.replaceScope(
        companyId: companyId,
        entityType: _entityType,
        records: mergedRows.map((row) => OfflineCacheRecord(
              companyId: companyId,
              entityType: _entityType,
              entityId: row['id'].toString(),
              payload: row,
              fetchedAt: now,
              serverVersion: row['updated_at']?.toString(),
            )),
      );

      return mergedRows
          .map(ProductUomModel.fromJson)
          .where((unit) =>
              unit.productId == productId && (!activeOnly || unit.isActive))
          .toList(growable: true)
        ..sort((a, b) => a.factorToBase.compareTo(b.factorToBase));
    } catch (_) {
      final records = await _cache.getAll(
        companyId: companyId,
        entityType: _entityType,
      );
      return records
          .where((record) => record.payload['product_id'] == productId)
          .map((record) => ProductUomModel.fromJson(record.payload))
          .where((unit) => !activeOnly || unit.isActive)
          .toList(growable: true)
        ..sort((a, b) => a.factorToBase.compareTo(b.factorToBase));
    }
  }

  Future<ProductUomModel?> findByBarcode({
    required String companyId,
    required String barcode,
  }) async {
    final normalized = barcode.trim();
    if (normalized.isEmpty) return null;

    final cached = await _cache.getAll(
      companyId: companyId,
      entityType: _entityType,
    );
    try {
      final row = await _client
          .from(SupabaseConfig.tableProductUoms)
          .select()
          .eq('company_id', companyId)
          .eq('barcode', normalized)
          .eq('is_active', true)
          .maybeSingle();

      if (row == null) {
        for (final record in cached) {
          if (record.payload['_offline_pending_sync'] == true) {
            final local = ProductUomModel.fromJson(record.payload);
            if (local.isActive && local.barcode == normalized) return local;
          }
        }
        return null;
      }

      final rowMap = Map<String, dynamic>.from(row);
      final rowId = rowMap['id'].toString();
      for (final record in cached) {
        if (record.entityId == rowId &&
            record.payload['_offline_pending_sync'] == true &&
            record.payload['_offline_operation_id']?.toString() !=
                rowMap['last_sync_operation_id']?.toString()) {
          final local = ProductUomModel.fromJson(record.payload);
          return local.isActive && local.barcode == normalized ? local : null;
        }
      }

      final model = ProductUomModel.fromJson(rowMap);
      await _cache.put(OfflineCacheRecord(
        companyId: companyId,
        entityType: _entityType,
        entityId: model.id!,
        payload: rowMap,
        fetchedAt: DateTime.now().toUtc(),
        serverVersion: rowMap['updated_at']?.toString(),
      ));
      return model;
    } catch (_) {
      for (final record in cached) {
        final unit = ProductUomModel.fromJson(record.payload);
        if (unit.isActive && unit.barcode == normalized) return unit;
      }
      return null;
    }
  }

  /// Queues a create/update locally first, then attempts immediate sync.
  /// The stable unit id is reused by all retries and subsequent edits.
  Future<ProductUomModel> saveProductUom(ProductUomModel unit) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw StateError('An authenticated user is required to save product units.');
    }

    final cachedCurrent = unit.id == null
        ? null
        : await _cache.getByEntityId(
            entityType: _entityType,
            entityId: unit.id!,
          );
    final expectedSyncOperationId =
        cachedCurrent?.payload['_offline_pending_sync'] == true
            ? cachedCurrent?.payload['_offline_operation_id']?.toString()
            : unit.lastSyncOperationId;
    final stableUnitId = unit.id ?? newOfflineOperationId();
    final queuedUnit = ProductUomModel(
      id: stableUnitId,
      companyId: unit.companyId,
      productId: unit.productId,
      name: unit.name,
      barcode: unit.barcode,
      kind: unit.kind,
      factorToBase: unit.factorToBase,
      purchasePrice: unit.purchasePrice,
      sellingPrice: unit.sellingPrice,
      isBase: unit.isBase,
      isActive: unit.isActive,
      isPendingSync: true,
      lastSyncOperationId: unit.lastSyncOperationId,
    );
    final deviceId = await OfflineDatabase.instance.getOrCreateDeviceId();
    final document = await OfflineDocumentRepository().saveQueuedDocument(
      documentType: 'product_uom',
      operationType: 'product_uom.upsert',
      companyId: queuedUnit.companyId,
      userId: userId,
      deviceId: deviceId,
      localNumber: queuedUnit.name,
      payload: {
        ...queuedUnit.toJson(),
        'expected_last_sync_operation_id': expectedSyncOperationId,
      },
    );

    final localPayload = <String, dynamic>{
      ...queuedUnit.toJson(),
      '_offline_pending_sync': true,
      '_offline_operation_id': document.operationId,
      'expected_last_sync_operation_id': expectedSyncOperationId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    await _cache.put(OfflineCacheRecord(
      companyId: queuedUnit.companyId,
      entityType: _entityType,
      entityId: stableUnitId,
      payload: localPayload,
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: localPayload['updated_at']?.toString(),
    ));

    // The Outbox is durable before network access. Failure to sync now does
    // not lose the unit; the normal connectivity/lifecycle worker retries it.
    try {
      await OfflineSyncService.instance.initialize();
      await OfflineSyncService.instance.syncPendingNow();
      final row = await _client
          .from(SupabaseConfig.tableProductUoms)
          .select()
          .eq('id', stableUnitId)
          .maybeSingle();
      if (row != null &&
          row['last_sync_operation_id']?.toString() == document.operationId) {
        final serverPayload = Map<String, dynamic>.from(row);
        await _cache.put(OfflineCacheRecord(
          companyId: queuedUnit.companyId,
          entityType: _entityType,
          entityId: stableUnitId,
          payload: serverPayload,
          fetchedAt: DateTime.now().toUtc(),
          serverVersion: serverPayload['updated_at']?.toString(),
        ));
        return ProductUomModel.fromJson(serverPayload);
      }
    } catch (_) {
      // Keep the local queued model; sync failures are recorded by the Outbox.
    }

    return ProductUomModel.fromJson(localPayload);
  }

  Future<ProductUomModel> deactivateProductUom({
    required String companyId,
    required String unitId,
  }) async {
    final cached = await _cache.getByEntityId(
      entityType: _entityType,
      entityId: unitId,
    );
    ProductUomModel? unit = cached == null
        ? null
        : ProductUomModel.fromJson(cached.payload);

    if (unit == null) {
      final row = await _client
          .from(SupabaseConfig.tableProductUoms)
          .select()
          .eq('company_id', companyId)
          .eq('id', unitId)
          .maybeSingle();
      if (row != null) unit = ProductUomModel.fromJson(row);
    }
    if (unit == null || unit.companyId != companyId) {
      throw StateError('The product unit was not found or is outside this company.');
    }
    if (unit.isBase) {
      throw StateError('The base stock unit cannot be deactivated.');
    }

    return saveProductUom(ProductUomModel(
      id: unit.id,
      companyId: unit.companyId,
      productId: unit.productId,
      name: unit.name,
      barcode: unit.barcode,
      kind: unit.kind,
      factorToBase: unit.factorToBase,
      purchasePrice: unit.purchasePrice,
      sellingPrice: unit.sellingPrice,
      isBase: unit.isBase,
      isActive: false,
      lastSyncOperationId: unit.lastSyncOperationId,
    ));
  }
}
