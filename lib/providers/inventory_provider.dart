// lib/providers/inventory_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/inventory_report_service.dart';
import '../data/offline/dashboard_snapshot_cache.dart';

class InventoryProvider extends ChangeNotifier {
  final InventoryReportService _inventoryService = InventoryReportService();
  final DashboardSnapshotCache _snapshotCache = DashboardSnapshotCache();

  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _quickSummary;
  String? _loadedCompanyId;

  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, dynamic>? get quickSummary => _quickSummary;

  // ✅ جلب ملخص المخزون السريع
  Future<void> loadQuickSummary({
    required String companyId,
    String? warehouseId,
    String? periodId,
  }) async {
    if (companyId.isEmpty) return;
    if (_loadedCompanyId != companyId) {
      _loadedCompanyId = companyId;
      _quickSummary = null;
    }

    Map<String, dynamic>? cached;
    try {
      cached = await _snapshotCache.read(
        entityType: 'dashboard_inventory_v1',
        companyId: companyId,
        periodId: periodId,
        warehouseId: warehouseId,
      );
    } catch (e) {
      debugPrint('Dashboard inventory snapshot unavailable: $e');
    }

    if (cached != null) {
      _quickSummary = cached;
      _isLoading = false;
      _error = null;
      notifyListeners();
    } else {
      _isLoading = true;
      _error = null;
      notifyListeners();
    }

    try {
      final result = await _inventoryService.getInventoryQuickSummary(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
      );

      if (result['success'] == true && result['data'] is Map) {
        final data = Map<String, dynamic>.from(result['data'] as Map);
        try {
          await _snapshotCache.write(
            entityType: 'dashboard_inventory_v1',
            companyId: companyId,
            periodId: periodId,
            warehouseId: warehouseId,
            payload: data,
          );
        } catch (cacheError) {
          debugPrint('Dashboard inventory snapshot write failed: $cacheError');
        }
        _quickSummary = data;
        _error = null;
      } else {
        _error = result['message'] ?? 'فشل تحميل بيانات المخزون';
        // Never replace a usable local snapshot with a failed/empty response.
      }
    } catch (e) {
      _error = e.toString();
      // Keep the last successful snapshot available while offline.
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clear() {
    _quickSummary = null;
    _error = null;
    _isLoading = false;
    notifyListeners();
  }
}
