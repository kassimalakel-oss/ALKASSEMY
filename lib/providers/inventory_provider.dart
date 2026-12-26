// lib/providers/inventory_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/inventory_report_service.dart';

class InventoryProvider extends ChangeNotifier {
  final InventoryReportService _inventoryService = InventoryReportService();

  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _quickSummary;

  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, dynamic>? get quickSummary => _quickSummary;

  // ✅ جلب ملخص المخزون السريع
  Future<void> loadQuickSummary({
    required String companyId,
    String? warehouseId,
    String? periodId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _inventoryService.getInventoryQuickSummary(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
      );

      if (result['success'] == true) {
        _quickSummary = result['data'];
      } else {
        _error = result['message'] ?? 'فشل تحميل بيانات المخزون';
        _quickSummary = null;
      }
    } catch (e) {
      _error = e.toString();
      _quickSummary = null;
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
