import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/product_uom_model.dart';

/// Company-scoped product-unit and retail-packaging reference data.
///
/// Reads use the encrypted offline cache when the network is unavailable.
/// Master-data writes are intentionally online-only until the corresponding
/// idempotent offline outbox operation is implemented; a failed write is never
/// reported as saved locally.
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
      var query = _client
          .from(SupabaseConfig.tableProductUoms)
          .select()
          .eq('company_id', companyId);
      if (activeOnly) query = query.eq('is_active', true);
      final rows = await query.order('factor_to_base');
      final companyUnits = rows
          .map((row) => ProductUomModel.fromJson(row))
          .toList(growable: false);
      final models = companyUnits
          .where((unit) => unit.productId == productId && (!activeOnly || unit.isActive))
          .toList(growable: false);
      final now = DateTime.now().toUtc();
      await _cache.replaceScope(
        companyId: companyId,
        entityType: _entityType,
        records: rows.map((row) => OfflineCacheRecord(
              companyId: companyId,
              entityType: _entityType,
              entityId: row['id'].toString(),
              payload: Map<String, dynamic>.from(row),
              fetchedAt: now,
              serverVersion: row['updated_at']?.toString(),
            )),
      );
      return models;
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
    try {
      final row = await _client
          .from(SupabaseConfig.tableProductUoms)
          .select()
          .eq('company_id', companyId)
          .eq('barcode', normalized)
          .eq('is_active', true)
          .maybeSingle();
      if (row == null) return null;
      final model = ProductUomModel.fromJson(row);
      await _cache.put(OfflineCacheRecord(
        companyId: companyId,
        entityType: _entityType,
        entityId: model.id!,
        payload: Map<String, dynamic>.from(row),
        fetchedAt: DateTime.now().toUtc(),
        serverVersion: row['updated_at']?.toString(),
      ));
      return model;
    } catch (_) {
      final records = await _cache.getAll(
        companyId: companyId,
        entityType: _entityType,
      );
      for (final record in records) {
        final unit = ProductUomModel.fromJson(record.payload);
        if (unit.isActive && unit.barcode == normalized) return unit;
      }
      return null;
    }
  }

  /// Saves a unit/packaging definition on the server and refreshes its cache.
  /// Supabase RLS remains the authority for company membership.
  Future<ProductUomModel> saveProductUom(ProductUomModel unit) async {
    final payload = unit.toJson()..remove('id');
    payload['updated_at'] = DateTime.now().toUtc().toIso8601String();
    final row = await _client
        .from(SupabaseConfig.tableProductUoms)
        .upsert(
          {...payload, if (unit.id != null) 'id': unit.id},
          onConflict: 'company_id,product_id,name',
        )
        .select()
        .single();
    final saved = ProductUomModel.fromJson(row);
    await _cache.put(OfflineCacheRecord(
      companyId: saved.companyId,
      entityType: _entityType,
      entityId: saved.id!,
      payload: Map<String, dynamic>.from(row),
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: row['updated_at']?.toString(),
    ));
    return saved;
  }

  Future<void> deactivateProductUom({
    required String companyId,
    required String unitId,
  }) async {
    final cached = await _cache.getByEntityId(
      entityType: _entityType,
      entityId: unitId,
    );
    if (cached != null && cached.payload['is_base'] == true) {
      throw StateError('The base stock unit cannot be deactivated.');
    }
    final row = await _client
        .from(SupabaseConfig.tableProductUoms)
        .update({'is_active': false, 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('company_id', companyId)
        .eq('id', unitId)
        .select()
        .maybeSingle();
    if (row == null) {
      throw StateError('The product unit was not found or is outside this company.');
    }
    await _cache.put(OfflineCacheRecord(
      companyId: companyId,
      entityType: _entityType,
      entityId: unitId,
      payload: Map<String, dynamic>.from(row),
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: row['updated_at']?.toString(),
    ));
  }
}
