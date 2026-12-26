// lib/providers/inventory_report_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/inventory_report_service.dart';

class InventoryReportProvider extends ChangeNotifier {
  final InventoryReportService _service = InventoryReportService();

  // ✅ بيانات التقارير
  Map<String, dynamic>? _inventoryReport;
  Map<String, dynamic>? _categoryReport;
  Map<String, dynamic>? _movementsReport;
  Map<String, dynamic>? _lowStockReport;
  Map<String, dynamic>? _valuationReport;
  Map<String, dynamic>? _quickSummary;

  // ✅ حالات التحميل
  bool _isLoadingInventory = false;
  bool _isLoadingCategory = false;
  bool _isLoadingMovements = false;
  bool _isLoadingLowStock = false;
  bool _isLoadingValuation = false;
  bool _isLoadingSummary = false;

  // ✅ الأخطاء
  String? _inventoryError;
  String? _categoryError;
  String? _movementsError;
  String? _lowStockError;
  String? _valuationError;
  String? _summaryError;

  // ✅ Getters
  Map<String, dynamic>? get inventoryReport => _inventoryReport;
  Map<String, dynamic>? get categoryReport => _categoryReport;
  Map<String, dynamic>? get movementsReport => _movementsReport;
  Map<String, dynamic>? get lowStockReport => _lowStockReport;
  Map<String, dynamic>? get valuationReport => _valuationReport;
  Map<String, dynamic>? get quickSummary => _quickSummary;

  bool get isLoadingInventory => _isLoadingInventory;
  bool get isLoadingCategory => _isLoadingCategory;
  bool get isLoadingMovements => _isLoadingMovements;
  bool get isLoadingLowStock => _isLoadingLowStock;
  bool get isLoadingValuation => _isLoadingValuation;
  bool get isLoadingSummary => _isLoadingSummary;

  String? get inventoryError => _inventoryError;
  String? get categoryError => _categoryError;
  String? get movementsError => _movementsError;
  String? get lowStockError => _lowStockError;
  String? get valuationError => _valuationError;
  String? get summaryError => _summaryError;

  bool get hasInventoryData => _inventoryReport != null;
  bool get hasCategoryData => _categoryReport != null;
  bool get hasMovementsData => _movementsReport != null;
  bool get hasLowStockData => _lowStockReport != null;
  bool get hasValuationData => _valuationReport != null;
  bool get hasSummaryData => _quickSummary != null;

  // ============================================================
  // 📊 تقرير المخزون العام
  // ============================================================
  Future<void> loadInventoryReport({
    required String companyId,
    String? warehouseId,
    String? category,
    bool includeZeroStock = false,
    String? periodId,
    String? targetCurrencyCode,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasInventoryData) {
      debugPrint('📊 Using cached inventory report');
      return;
    }

    _isLoadingInventory = true;
    _inventoryError = null;
    notifyListeners();

    try {
      final result = await _service.getInventoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        category: category,
        includeZeroStock: includeZeroStock,
        periodId: periodId,
        targetCurrencyCode: targetCurrencyCode,
      );

      if (result['success'] == true) {
        _inventoryReport = result['data'];
        _inventoryError = null;
      } else {
        _inventoryError = result['message'] ?? 'فشل تحميل تقرير المخزون';
        _inventoryReport = null;
      }
    } catch (e) {
      _inventoryError = e.toString();
      _inventoryReport = null;
    } finally {
      _isLoadingInventory = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 تقرير المخزون حسب الفئة
  // ============================================================
  Future<void> loadCategoryReport({
    required String companyId,
    String? warehouseId,
    String? periodId,
    String? targetCurrencyCode,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasCategoryData) {
      debugPrint('📊 Using cached category report');
      return;
    }

    _isLoadingCategory = true;
    _categoryError = null;
    notifyListeners();

    try {
      final result = await _service.getInventoryByCategory(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        targetCurrencyCode: targetCurrencyCode,
      );

      if (result['success'] == true) {
        _categoryReport = result['data'];
        _categoryError = null;
      } else {
        _categoryError = result['message'] ?? 'فشل تحميل تقرير الفئات';
        _categoryReport = null;
      }
    } catch (e) {
      _categoryError = e.toString();
      _categoryReport = null;
    } finally {
      _isLoadingCategory = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 تقرير حركات المخزون
  // ============================================================
  Future<void> loadMovementsReport({
    required String companyId,
    String? productId,
    String? warehouseId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    int limit = 100,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasMovementsData) {
      debugPrint('📊 Using cached movements report');
      return;
    }

    _isLoadingMovements = true;
    _movementsError = null;
    notifyListeners();

    try {
      final result = await _service.getInventoryMovementsReport(
        companyId: companyId,
        productId: productId,
        warehouseId: warehouseId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        limit: limit,
      );

      if (result['success'] == true) {
        _movementsReport = result['data'];
        _movementsError = null;
      } else {
        _movementsError = result['message'] ?? 'فشل تحميل حركات المخزون';
        _movementsReport = null;
      }
    } catch (e) {
      _movementsError = e.toString();
      _movementsReport = null;
    } finally {
      _isLoadingMovements = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 تقرير المنتجات منخفضة المخزون
  // ============================================================
  Future<void> loadLowStockReport({
    required String companyId,
    String? warehouseId,
    String? periodId,
    String? targetCurrencyCode,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasLowStockData) {
      debugPrint('📊 Using cached low stock report');
      return;
    }

    _isLoadingLowStock = true;
    _lowStockError = null;
    notifyListeners();

    try {
      final result = await _service.getLowStockReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        targetCurrencyCode: targetCurrencyCode,
      );

      if (result['success'] == true) {
        _lowStockReport = result['data'];
        _lowStockError = null;
      } else {
        _lowStockError = result['message'] ?? 'فشل تحميل تقرير المخزون المنخفض';
        _lowStockReport = null;
      }
    } catch (e) {
      _lowStockError = e.toString();
      _lowStockReport = null;
    } finally {
      _isLoadingLowStock = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 تقييم المخزون
  // ============================================================
  Future<void> loadValuationReport({
    required String companyId,
    String? warehouseId,
    String? category,
    String? periodId,
    String? targetCurrencyCode,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasValuationData) {
      debugPrint('📊 Using cached valuation report');
      return;
    }

    _isLoadingValuation = true;
    _valuationError = null;
    notifyListeners();

    try {
      final result = await _service.getInventoryValuation(
        companyId: companyId,
        warehouseId: warehouseId,
        category: category,
        periodId: periodId,
        targetCurrencyCode: targetCurrencyCode,
      );

      if (result['success'] == true) {
        _valuationReport = result['data'];
        _valuationError = null;
      } else {
        _valuationError = result['message'] ?? 'فشل تحميل تقييم المخزون';
        _valuationReport = null;
      }
    } catch (e) {
      _valuationError = e.toString();
      _valuationReport = null;
    } finally {
      _isLoadingValuation = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 ملخص المخزون السريع
  // ============================================================
  Future<void> loadQuickSummary({
    required String companyId,
    String? warehouseId,
    String? periodId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasSummaryData) {
      debugPrint('📊 Using cached quick summary');
      return;
    }

    _isLoadingSummary = true;
    _summaryError = null;
    notifyListeners();

    try {
      final result = await _service.getInventoryQuickSummary(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
      );

      if (result['success'] == true) {
        _quickSummary = result['data'];
        _summaryError = null;
      } else {
        _summaryError = result['message'] ?? 'فشل تحميل ملخص المخزون';
        _quickSummary = null;
      }
    } catch (e) {
      _summaryError = e.toString();
      _quickSummary = null;
    } finally {
      _isLoadingSummary = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================
  void clearCache() {
    _inventoryReport = null;
    _categoryReport = null;
    _movementsReport = null;
    _lowStockReport = null;
    _valuationReport = null;
    _quickSummary = null;
    _inventoryError = null;
    _categoryError = null;
    _movementsError = null;
    _lowStockError = null;
    _valuationError = null;
    _summaryError = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث جميع التقارير
  // ============================================================
  Future<void> refreshAll({
    required String companyId,
    String? warehouseId,
    String? periodId,
  }) async {
    await Future.wait([
      loadInventoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        forceRefresh: true,
      ),
      loadCategoryReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        forceRefresh: true,
      ),
      loadLowStockReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        forceRefresh: true,
      ),
      loadValuationReport(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        forceRefresh: true,
      ),
      loadQuickSummary(
        companyId: companyId,
        warehouseId: warehouseId,
        periodId: periodId,
        forceRefresh: true,
      ),
    ]);
  }
}