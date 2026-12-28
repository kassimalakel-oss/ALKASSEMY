import '../../models/warehouse_model.dart';
import '../../services/warehouse_service.dart';

class AIWarehouseResolution {
  final WarehouseModel? warehouse;
  final String? error;
  final List<Map<String, dynamic>> candidates;

  const AIWarehouseResolution({
    this.warehouse,
    this.error,
    this.candidates = const [],
  });

  bool get success => warehouse?.id != null && warehouse!.id!.isNotEmpty;
  String? get id => warehouse?.id;
}

class AIWarehouseResolver {
  static String _normalize(String value) => value.trim().toLowerCase();

  static Future<AIWarehouseResolution> resolve({
    required WarehouseService service,
    required String companyId,
    String? branchId,
    String? query,
    String? warehouseId,
  }) async {
    final warehouses = await service.getWarehouses(companyId);
    final scoped = warehouses
        .where((item) =>
            item.isActive &&
            (branchId == null ||
                branchId.isEmpty ||
                item.branchId == null ||
                item.branchId == branchId))
        .toList();

    if (warehouseId != null && warehouseId.isNotEmpty) {
      final matches = scoped.where((item) => item.id == warehouseId).toList();
      if (matches.length == 1) return AIWarehouseResolution(warehouse: matches.single);
      return const AIWarehouseResolution(
        error: 'المخزن المحدد غير موجود ضمن الشركة والفرع النشطين.',
      );
    }

    final normalizedQuery = _normalize(query ?? '');
    if (normalizedQuery.isNotEmpty) {
      final exact = scoped.where((item) =>
          _normalize(item.name) == normalizedQuery ||
          _normalize(item.code) == normalizedQuery).toList();
      if (exact.length == 1) {
        return AIWarehouseResolution(warehouse: exact.single);
      }
      if (exact.length > 1) {
        return AIWarehouseResolution(
          error: 'يوجد أكثر من مخزن بالاسم أو الرمز نفسه؛ حدّد المخزن.',
          candidates: exact.take(8).map((item) => {
            'id': item.id,
            'name': item.name,
            'code': item.code,
          }).toList(),
        );
      }
      final fuzzy = scoped.where((item) =>
          _normalize(item.name).contains(normalizedQuery) ||
          _normalize(item.code).contains(normalizedQuery)).toList();
      if (fuzzy.length == 1) return AIWarehouseResolution(warehouse: fuzzy.single);
      return AIWarehouseResolution(
        error: fuzzy.isEmpty
            ? 'لم أعثر على مخزن باسم "$query" ضمن الفرع النشط.'
            : 'يوجد أكثر من مخزن مطابق؛ حدّد الاسم الكامل أو الرمز.',
        candidates: fuzzy.take(8).map((item) => {
          'id': item.id,
          'name': item.name,
          'code': item.code,
        }).toList(),
      );
    }

    if (scoped.length == 1) return AIWarehouseResolution(warehouse: scoped.single);
    return AIWarehouseResolution(
      error: scoped.isEmpty
          ? 'لا يوجد مخزن متاح ضمن الفرع النشط.'
          : 'حدّد المخزن المطلوب لأن الفرع يحتوي على أكثر من مخزن.',
      candidates: scoped.take(8).map((item) => {
        'id': item.id,
        'name': item.name,
        'code': item.code,
      }).toList(),
    );
  }
}
