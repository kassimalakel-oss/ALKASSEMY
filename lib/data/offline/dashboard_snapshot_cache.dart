import 'offline_cache_repository.dart';

/// Encrypted, user/company-scoped snapshots for dashboard read models.
class DashboardSnapshotCache {
  DashboardSnapshotCache({OfflineCacheRepository? repository})
      : _repository = repository ?? OfflineCacheRepository();

  final OfflineCacheRepository _repository;

  String _scopeId({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    String? warehouseId,
  }) =>
      [
        'v1',
        companyId,
        periodId ?? '',
        cashBoxId ?? '',
        branchId ?? '',
        costCenterId ?? '',
        warehouseId ?? '',
      ].join('::');

  Future<Map<String, dynamic>?> read({
    required String entityType,
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    String? warehouseId,
  }) async {
    final record = await _repository.getByEntityId(
      entityType: entityType,
      entityId: _scopeId(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        warehouseId: warehouseId,
      ),
    );
    if (record == null || record.companyId != companyId) return null;
    return Map<String, dynamic>.from(record.payload);
  }

  Future<void> write({
    required String entityType,
    required String companyId,
    required Map<String, dynamic> payload,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    String? warehouseId,
  }) async {
    final scopeId = _scopeId(
      companyId: companyId,
      periodId: periodId,
      cashBoxId: cashBoxId,
      branchId: branchId,
      costCenterId: costCenterId,
      warehouseId: warehouseId,
    );
    await _repository.put(
      OfflineCacheRecord(
        companyId: companyId,
        branchId: branchId ?? '',
        entityType: entityType,
        entityId: scopeId,
        payload: payload,
        fetchedAt: DateTime.now().toUtc(),
      ),
    );
  }
}
