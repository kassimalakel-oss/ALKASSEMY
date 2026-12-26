// lib/providers/warehouse_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/warehouse_service.dart';
import '../models/warehouse_model.dart';
import '../models/product_inventory_model.dart';

class WarehouseProvider extends ChangeNotifier {
  final WarehouseService _service = WarehouseService();

  // ✅ بيانات المخازن
  List<WarehouseModel> _warehouses = [];
  List<WarehouseModel> _branchWarehouses = [];
  List<ProductInventoryModel> _warehouseStock = [];
  Map<String, dynamic> _warehouseSummary = {};
  Map<String, dynamic> _branchSummary = {};
  WarehouseModel? _defaultWarehouse;

  // ✅ حالات التحميل
  bool _isLoadingWarehouses = false;
  bool _isLoadingBranchWarehouses = false;
  bool _isLoadingStock = false;
  bool _isLoadingSummary = false;
  bool _isLoadingBranchSummary = false;
  bool _isLoadingDefault = false;

  // ✅ الأخطاء
  String? _warehousesError;
  String? _branchWarehousesError;
  String? _stockError;
  String? _summaryError;
  String? _branchSummaryError;
  String? _defaultError;

  // ✅ Getters
  List<WarehouseModel> get warehouses => _warehouses;
  List<WarehouseModel> get branchWarehouses => _branchWarehouses;
  List<ProductInventoryModel> get warehouseStock => _warehouseStock;
  Map<String, dynamic> get warehouseSummary => _warehouseSummary;
  Map<String, dynamic> get branchSummary => _branchSummary;
  WarehouseModel? get defaultWarehouse => _defaultWarehouse;

  bool get isLoadingWarehouses => _isLoadingWarehouses;
  bool get isLoadingBranchWarehouses => _isLoadingBranchWarehouses;
  bool get isLoadingStock => _isLoadingStock;
  bool get isLoadingSummary => _isLoadingSummary;
  bool get isLoadingBranchSummary => _isLoadingBranchSummary;
  bool get isLoadingDefault => _isLoadingDefault;

  String? get warehousesError => _warehousesError;
  String? get branchWarehousesError => _branchWarehousesError;
  String? get stockError => _stockError;
  String? get summaryError => _summaryError;
  String? get branchSummaryError => _branchSummaryError;
  String? get defaultError => _defaultError;

  bool get hasWarehouses => _warehouses.isNotEmpty;
  bool get hasBranchWarehouses => _branchWarehouses.isNotEmpty;
  bool get hasStock => _warehouseStock.isNotEmpty;
  bool get hasDefaultWarehouse => _defaultWarehouse != null;

  // ============================================================
  // 📋 جلب جميع المخازن
  // ============================================================

  Future<void> loadWarehouses({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasWarehouses) {
      debugPrint('📦 Using cached warehouses (${_warehouses.length})');
      return;
    }

    _isLoadingWarehouses = true;
    _warehousesError = null;
    notifyListeners();

    try {
      _warehouses = await _service.getWarehouses(companyId);
      _warehousesError = null;
      debugPrint('✅ Loaded ${_warehouses.length} warehouses');
    } catch (e) {
      _warehousesError = e.toString();
      _warehouses = [];
      debugPrint('❌ Error loading warehouses: $e');
    } finally {
      _isLoadingWarehouses = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب المخازن حسب الفرع
  // ============================================================

  Future<void> loadBranchWarehouses({
    required String companyId,
    required String branchId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasBranchWarehouses) {
      debugPrint(
          '📦 Using cached branch warehouses (${_branchWarehouses.length})');
      return;
    }

    _isLoadingBranchWarehouses = true;
    _branchWarehousesError = null;
    notifyListeners();

    try {
      _branchWarehouses = await _service.getWarehousesByBranch(
        companyId: companyId,
        branchId: branchId,
      );
      _branchWarehousesError = null;
      debugPrint('✅ Loaded ${_branchWarehouses.length} branch warehouses');
    } catch (e) {
      _branchWarehousesError = e.toString();
      _branchWarehouses = [];
      debugPrint('❌ Error loading branch warehouses: $e');
    } finally {
      _isLoadingBranchWarehouses = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب المخزون لمخزن معين
  // ============================================================

  Future<void> loadWarehouseStock({
    required String warehouseId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasStock) {
      debugPrint('📦 Using cached stock (${_warehouseStock.length} items)');
      return;
    }

    _isLoadingStock = true;
    _stockError = null;
    notifyListeners();

    try {
      _warehouseStock = await _service.getWarehouseStock(warehouseId);
      _stockError = null;
      debugPrint('✅ Loaded ${_warehouseStock.length} stock items');
    } catch (e) {
      _stockError = e.toString();
      _warehouseStock = [];
      debugPrint('❌ Error loading warehouse stock: $e');
    } finally {
      _isLoadingStock = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 ملخص مخزن معين
  // ============================================================

  Future<void> loadWarehouseSummary({
    required String warehouseId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _warehouseSummary.isNotEmpty) {
      debugPrint('📦 Using cached warehouse summary');
      return;
    }

    _isLoadingSummary = true;
    _summaryError = null;
    notifyListeners();

    try {
      _warehouseSummary = await _service.getWarehouseStockSummary(warehouseId);
      _summaryError = null;
      debugPrint('✅ Loaded warehouse summary');
    } catch (e) {
      _summaryError = e.toString();
      _warehouseSummary = {};
      debugPrint('❌ Error loading warehouse summary: $e');
    } finally {
      _isLoadingSummary = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 ملخص مخازن الفرع
  // ============================================================

  Future<void> loadBranchSummary({
    required String branchId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _branchSummary.isNotEmpty) {
      debugPrint('📦 Using cached branch summary');
      return;
    }

    _isLoadingBranchSummary = true;
    _branchSummaryError = null;
    notifyListeners();

    try {
      _branchSummary = await _service.getBranchStockSummary(branchId);
      _branchSummaryError = null;
      debugPrint('✅ Loaded branch summary');
    } catch (e) {
      _branchSummaryError = e.toString();
      _branchSummary = {};
      debugPrint('❌ Error loading branch summary: $e');
    } finally {
      _isLoadingBranchSummary = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب المخزن الافتراضي
  // ============================================================

  Future<void> loadDefaultWarehouse({
    required String companyId,
    String? branchId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasDefaultWarehouse) {
      debugPrint('📦 Using cached default warehouse');
      return;
    }

    _isLoadingDefault = true;
    _defaultError = null;
    notifyListeners();

    try {
      if (branchId != null && branchId.isNotEmpty) {
        _defaultWarehouse = await _service.getDefaultWarehouseForBranch(
          companyId: companyId,
          branchId: branchId,
        );
      } else {
        _defaultWarehouse = await _service.getDefaultWarehouse(companyId);
      }
      _defaultError = null;
      debugPrint('✅ Loaded default warehouse: ${_defaultWarehouse?.name}');
    } catch (e) {
      _defaultError = e.toString();
      _defaultWarehouse = null;
      debugPrint('❌ Error loading default warehouse: $e');
    } finally {
      _isLoadingDefault = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب المخزن بالمعرف (من الذاكرة المؤقتة)
  // ============================================================

  WarehouseModel? getWarehouseById(String id) {
    try {
      return _warehouses.firstWhere((w) => w.id == id);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 📋 جلب المخزن بالكود (من الذاكرة المؤقتة)
  // ============================================================

  WarehouseModel? getWarehouseByCode(String code) {
    try {
      return _warehouses.firstWhere((w) => w.code == code);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 🔍 البحث في المخازن (من الذاكرة المؤقتة)
  // ============================================================

  List<WarehouseModel> searchWarehouses(String query) {
    if (query.isEmpty) return _warehouses;
    final q = query.toLowerCase();
    return _warehouses
        .where((w) =>
                w.name.toLowerCase().contains(q) ||
                w.code.toLowerCase().contains(q) ||
                (w.address?.toLowerCase().contains(q) ??
                    false) // ✅ إصلاح: استخدام address بدلاً من nameAr
            )
        .toList();
  }

  // ============================================================
  // 🔄 تحديث مخزن (إعادة تحميل)
  // ============================================================

  Future<void> refreshWarehouse({
    required String companyId,
    String? branchId,
    String? warehouseId,
  }) async {
    await Future.wait([
      loadWarehouses(companyId: companyId, forceRefresh: true),
      if (branchId != null)
        loadBranchWarehouses(
          companyId: companyId,
          branchId: branchId,
          forceRefresh: true,
        ),
      if (warehouseId != null) ...[
        loadWarehouseStock(warehouseId: warehouseId, forceRefresh: true),
        loadWarehouseSummary(warehouseId: warehouseId, forceRefresh: true),
      ],
      loadDefaultWarehouse(
        companyId: companyId,
        branchId: branchId,
        forceRefresh: true,
      ),
    ]);
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================

  void clearCache() {
    _warehouses = [];
    _branchWarehouses = [];
    _warehouseStock = [];
    _warehouseSummary = {};
    _branchSummary = {};
    _defaultWarehouse = null;
    _warehousesError = null;
    _branchWarehousesError = null;
    _stockError = null;
    _summaryError = null;
    _branchSummaryError = null;
    _defaultError = null;
    notifyListeners();
  }

  // ============================================================
  // ✅ التحقق من وجود بيانات
  // ============================================================

  bool hasDataForCompany(String companyId) {
    return _warehouses.isNotEmpty && _warehouses.first.companyId == companyId;
  }
}
