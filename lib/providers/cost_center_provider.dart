// lib/providers/cost_center_provider.dart
// ============================================================
// 📊 مدير حالة مراكز التكلفة
// ============================================================

import 'package:material_ui/material_ui.dart';
import '../models/cost_center_model.dart';
import '../services/cost_center_service.dart';
import '../services/auth_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CostCenterProvider extends ChangeNotifier {
  final CostCenterService _costCenterService = CostCenterService();
  final AuthService _authService = AuthService();

  // ============================================================
  // 📦 المتغيرات
  // ============================================================

  List<CostCenterModel> _costCenters = [];
  List<CostCenterModel> _filteredCostCenters = [];
  CostCenterModel? _selectedCostCenter;
  List<CostCenterModel> _rootCostCenters = [];
  Map<String, List<CostCenterModel>> _childrenMap = {};

  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;
  String? _searchQuery;
  String? _selectedBranchId;
  String? _selectedPeriodId;
  String? _selectedType;

  // ============================================================
  // 🔓 Getters
  // ============================================================

  List<CostCenterModel> get costCenters => _filteredCostCenters;
  List<CostCenterModel> get allCostCenters => _costCenters;
  CostCenterModel? get selectedCostCenter => _selectedCostCenter;
  List<CostCenterModel> get rootCostCenters => _rootCostCenters;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get error => _error;
  int get totalCount => _costCenters.length;
  int get filteredCount => _filteredCostCenters.length;
  String? get searchQuery => _searchQuery;

  /// الحصول على المراكز النشطة فقط
  List<CostCenterModel> get activeCostCenters {
    return _costCenters.where((c) => c.isActive).toList();
  }

  /// الحصول على المراكز غير النشطة
  List<CostCenterModel> get inactiveCostCenters {
    return _costCenters.where((c) => !c.isActive).toList();
  }

  /// الحصول على المراكز التي لها ميزانية
  List<CostCenterModel> get costCentersWithBudget {
    return _costCenters.where((c) => c.budget > 0).toList();
  }

  /// الحصول على المراكز التي تجاوزت الميزانية
  List<CostCenterModel> get overBudgetCostCenters {
    return _costCenters.where((c) => c.isOverBudget).toList();
  }

  // ============================================================
  // 📊 إحصائيات محسوبة
  // ============================================================

  double get totalBudget {
    return _costCenters.fold(0.0, (sum, c) => sum + c.budget);
  }

  double get totalSpent {
    return _costCenters.fold(0.0, (sum, c) => sum + c.spentAmount);
  }

  double get totalRemaining {
    return _costCenters.fold(0.0, (sum, c) => sum + c.remainingBudget);
  }

  double get overallUtilization {
    if (totalBudget <= 0) return 0;
    return (totalSpent / totalBudget * 100).clamp(0, 100);
  }

  /// تجميع حسب النوع
  Map<String, List<CostCenterModel>> get groupedByType {
    final map = <String, List<CostCenterModel>>{};
    for (var center in _costCenters) {
      final type = center.costCenterType ?? 'unknown';
      map.putIfAbsent(type, () => []).add(center);
    }
    return map;
  }

  /// تجميع حسب الحالة
  Map<String, List<CostCenterModel>> get groupedByStatus {
    return {
      'active': _costCenters.where((c) => c.isActive).toList(),
      'inactive': _costCenters.where((c) => !c.isActive).toList(),
    };
  }

  /// تجميع حسب الفرع
  Map<String, List<CostCenterModel>> get groupedByBranch {
    final map = <String, List<CostCenterModel>>{};
    for (var center in _costCenters) {
      final branchId = center.branchId ?? 'unknown';
      map.putIfAbsent(branchId, () => []).add(center);
    }
    return map;
  }

  // ============================================================
  // 🚀 التهيئة
  // ============================================================

  Future<void> initialize({
    String? companyId,
    String? branchId,
    String? periodId,
    bool forceRefresh = false,
  }) async {
    if (_isInitialized && !forceRefresh) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final companyIdFinal =
          companyId ?? await _authService.getCurrentCompanyId();

      if (companyIdFinal == null || companyIdFinal.isEmpty) {
        throw Exception('company_logo_no_company'.tr());
      }

      _selectedBranchId = branchId;
      _selectedPeriodId = periodId;

      await _loadCostCenters(companyIdFinal);

      _isInitialized = true;
      debugPrint(
          '✅ CostCenterProvider initialized with ${_costCenters.length} centers');
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error initializing CostCenterProvider: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📥 تحميل البيانات
  // ============================================================

  Future<void> _loadCostCenters(String companyId) async {
    try {
      _costCenters = await _costCenterService.getCostCenters(
        companyId,
        branchId: _selectedBranchId,
        includeInactive: true,
      );

      // بناء الهيكل الهرمي
      _rootCostCenters = _costCenters.where((c) => !c.hasParent).toList();
      _childrenMap = {};
      for (var center in _costCenters) {
        if (center.hasParent) {
          _childrenMap
              .putIfAbsent(center.parentCostCenterId!, () => [])
              .add(center);
        }
      }

      // تطبيق الفلاتر
      _applyFilters();

      debugPrint('📊 Loaded ${_costCenters.length} cost centers');
    } catch (e) {
      debugPrint('❌ Error loading cost centers: $e');
      rethrow;
    }
  }

  // ============================================================
  // 🔄 تحديث البيانات
  // ============================================================

  Future<void> refresh({String? branchId, String? periodId}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final companyId = await _authService.getCurrentCompanyId();
      if (companyId == null) {
        throw Exception('company_logo_no_company'.tr());
      }

      _selectedBranchId = branchId ?? _selectedBranchId;
      _selectedPeriodId = periodId ?? _selectedPeriodId;

      await _loadCostCenters(companyId);
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error refreshing cost centers: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔍 البحث والتصفية
  // ============================================================

  /// تطبيق جميع الفلاتر
  void _applyFilters() {
    var filtered = List<CostCenterModel>.from(_costCenters);

    // فلتر البحث
    if (_searchQuery != null && _searchQuery!.isNotEmpty) {
      final query = _searchQuery!.toLowerCase();
      filtered = filtered.where((c) {
        return c.code.toLowerCase().contains(query) ||
            c.name.toLowerCase().contains(query) ||
            (c.nameAr?.toLowerCase().contains(query) ?? false) ||
            (c.description?.toLowerCase().contains(query) ?? false);
      }).toList();
    }

    // فلتر النوع
    if (_selectedType != null && _selectedType!.isNotEmpty) {
      filtered =
          filtered.where((c) => c.costCenterType == _selectedType).toList();
    }

    // فلتر الفترة
    if (_selectedPeriodId != null && _selectedPeriodId!.isNotEmpty) {
      filtered =
          filtered.where((c) => c.periodId == _selectedPeriodId).toList();
    }

    _filteredCostCenters = filtered;
  }

  /// البحث عن مراكز التكلفة
  void search(String? query) {
    _searchQuery = query?.trim();
    _applyFilters();
    notifyListeners();
  }

  /// فلتر حسب النوع
  void filterByType(String? type) {
    _selectedType = type;
    _applyFilters();
    notifyListeners();
  }

  /// فلتر حسب الفترة
  void filterByPeriod(String? periodId) {
    _selectedPeriodId = periodId;
    _applyFilters();
    notifyListeners();
  }

  /// فلتر حسب الفرع
  void filterByBranch(String? branchId) {
    _selectedBranchId = branchId;
    refresh(branchId: branchId);
  }

  /// إعادة تعيين جميع الفلاتر
  void resetFilters() {
    _searchQuery = null;
    _selectedType = null;
    _selectedPeriodId = null;
    _applyFilters();
    notifyListeners();
  }

  // ============================================================
  // 🎯 اختيار مركز التكلفة
  // ============================================================

  void selectCostCenter(CostCenterModel? costCenter) {
    _selectedCostCenter = costCenter;
    notifyListeners();
  }

  CostCenterModel? getCostCenterById(String id) {
    try {
      return _costCenters.firstWhere((c) => c.id == id);
    } catch (e) {
      return null;
    }
  }

  CostCenterModel? getCostCenterByCode(String code) {
    try {
      return _costCenters.firstWhere((c) => c.code == code);
    } catch (e) {
      return null;
    }
  }

  List<CostCenterModel> getChildren(String parentId) {
    return _childrenMap[parentId] ?? [];
  }

  /// الحصول على مسار المركز (من الجذر إلى المركز)
  List<CostCenterModel> getPath(String centerId) {
    final path = <CostCenterModel>[];
    String? currentId = centerId;

    while (currentId != null) {
      final center = getCostCenterById(currentId);
      if (center == null) break;
      path.insert(0, center);
      currentId = center.parentCostCenterId;
    }

    return path;
  }

  // ============================================================
  // ➕ عمليات CRUD
  // ============================================================

  /// إضافة مركز تكلفة جديد
  Future<bool> addCostCenter({
    required String code,
    required String name,
    String? nameAr,
    String? description,
    String? parentCostCenterId,
    String? branchId,
    String? managerId,
    String? costCenterType,
    double budget = 0,
    String? periodId,
    String? createdBy,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final companyId = await _authService.getCurrentCompanyId();
      if (companyId == null) {
        throw Exception('company_logo_no_company'.tr());
      }

      final newCenter = await _costCenterService.createCostCenter(
        companyId: companyId,
        code: code,
        name: name,
        nameAr: nameAr,
        description: description,
        parentCostCenterId: parentCostCenterId,
        branchId: branchId,
        managerId: managerId,
        costCenterType: costCenterType,
        budget: budget,
        periodId: periodId,
        createdBy: createdBy,
      );

      if (newCenter != null) {
        _costCenters.add(newCenter);
        _updateHierarchy();
        _applyFilters();
        notifyListeners();
        debugPrint('✅ Cost center added: ${newCenter.code}');
        return true;
      }

      return false;
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error adding cost center: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// تحديث مركز تكلفة
  Future<bool> updateCostCenter(String id, Map<String, dynamic> data) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final updated = await _costCenterService.updateCostCenter(id, data);

      if (updated != null) {
        final index = _costCenters.indexWhere((c) => c.id == id);
        if (index != -1) {
          _costCenters[index] = updated;
          _updateHierarchy();
          _applyFilters();

          // تحديث المركز المحدد إذا كان هو نفسه
          if (_selectedCostCenter?.id == id) {
            _selectedCostCenter = updated;
          }

          notifyListeners();
          debugPrint('✅ Cost center updated: ${updated.code}');
          return true;
        }
      }

      return false;
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error updating cost center: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// حذف مركز تكلفة
  Future<bool> deleteCostCenter(String id, {String? deletedBy}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success =
          await _costCenterService.deleteCostCenter(id, deletedBy: deletedBy);

      if (success) {
        _costCenters.removeWhere((c) => c.id == id);
        _updateHierarchy();
        _applyFilters();

        if (_selectedCostCenter?.id == id) {
          _selectedCostCenter = null;
        }

        notifyListeners();
        debugPrint('✅ Cost center deleted: $id');
        return true;
      }

      return false;
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error deleting cost center: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// تحديث المبلغ المنفق
  Future<bool> updateSpentAmount(String id, double additionalAmount) async {
    try {
      final success =
          await _costCenterService.updateSpentAmount(id, additionalAmount);

      if (success) {
        // تحديث البيانات محلياً
        final center = getCostCenterById(id);
        if (center != null) {
          final index = _costCenters.indexWhere((c) => c.id == id);
          if (index != -1) {
            final newSpent = center.spentAmount + additionalAmount;
            final newRemaining = center.budget - newSpent;
            _costCenters[index] = center.copyWith(
              spentAmount: newSpent,
              remainingBudget: newRemaining,
            );
            _applyFilters();
            notifyListeners();
          }
        }
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('❌ Error updating spent amount: $e');
      return false;
    }
  }

  // ============================================================
  // 🌳 تحديث الهيكل الهرمي
  // ============================================================

  void _updateHierarchy() {
    _rootCostCenters = _costCenters.where((c) => !c.hasParent).toList();
    _childrenMap = {};
    for (var center in _costCenters) {
      if (center.hasParent) {
        _childrenMap
            .putIfAbsent(center.parentCostCenterId!, () => [])
            .add(center);
      }
    }
  }

  // ============================================================
  // 📊 التقارير
  // ============================================================

  /// تقرير استخدام الميزانية
  List<Map<String, dynamic>> getBudgetUtilizationReport({
    double? minUtilization,
    double? maxUtilization,
  }) {
    final report = <Map<String, dynamic>>[];

    for (var center in _costCenters) {
      if (center.budget <= 0) continue;

      final utilization = center.budgetUtilization;

      if (minUtilization != null && utilization < minUtilization) continue;
      if (maxUtilization != null && utilization > maxUtilization) continue;

      report.add({
        'id': center.id,
        'code': center.code,
        'name': center.displayName,
        'branch': center.branchName ?? 'not_specified'.tr(),
        'budget': center.budget,
        'spent': center.spentAmount,
        'remaining': center.remainingBudget,
        'utilization': utilization,
        'status': center.budgetUtilizationStatus,
        'type': center.costCenterTypeName,
        'isOverBudget': center.isOverBudget,
      });
    }

    report.sort((a, b) =>
        (b['utilization'] as double).compareTo(a['utilization'] as double));

    return report;
  }

  /// إحصائيات حسب النوع
  Map<String, Map<String, dynamic>> getTypeStatistics() {
    final result = <String, Map<String, dynamic>>{};

    for (var center in _costCenters) {
      final type = center.costCenterType ?? 'unknown';
      if (!result.containsKey(type)) {
        result[type] = {
          'type': type,
          'name': center.costCenterTypeName,
          'count': 0,
          'totalBudget': 0.0,
          'totalSpent': 0.0,
          'totalRemaining': 0.0,
          'activeCount': 0,
          'inactiveCount': 0,
          'overBudgetCount': 0,
        };
      }

      final data = result[type]!;
      data['count'] = data['count'] + 1;
      data['totalBudget'] = data['totalBudget'] + center.budget;
      data['totalSpent'] = data['totalSpent'] + center.spentAmount;
      data['totalRemaining'] = data['totalRemaining'] + center.remainingBudget;
      if (center.isActive) {
        data['activeCount'] = data['activeCount'] + 1;
      } else {
        data['inactiveCount'] = data['inactiveCount'] + 1;
      }
      if (center.isOverBudget) {
        data['overBudgetCount'] = data['overBudgetCount'] + 1;
      }
    }

    return result;
  }

  // ============================================================
  // 🧹 تنظيف
  // ============================================================

  void clear() {
    _costCenters = [];
    _filteredCostCenters = [];
    _selectedCostCenter = null;
    _rootCostCenters = [];
    _childrenMap = {};
    _searchQuery = null;
    _selectedBranchId = null;
    _selectedPeriodId = null;
    _selectedType = null;
    _isInitialized = false;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }
}
