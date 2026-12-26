// lib/providers/filter_provider.dart
// ============================================================
// 🎯 مدير الفلاتر المشتركة للتطبيق
// ============================================================
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart'; // ✅ إضافة هذا الـ import
//import 'package:web/web.dart';
import '../models/cash_box_model.dart';
import '../models/branch_model.dart';
import '../models/cost_center_model.dart';
import '../models/fiscal_period_model.dart';
import '../services/auth_service.dart';
import '../services/period_service.dart';
import '../services/cash_box_service.dart';
import '../services/branch_service.dart';
import '../services/cost_center_service.dart';

import 'package:easy_localization/easy_localization.dart';
class FilterProvider extends ChangeNotifier {
  // ============================================================
  // 📦 المتغيرات
  // ============================================================

  // الفلاتر الحالية
  FiscalPeriodModel? _selectedPeriod;
  CashBoxModel? _selectedCashBox;
  BranchModel? _selectedBranch;
  CostCenterModel? _selectedCostCenter;

  // القوائم المتاحة
  List<FiscalPeriodModel> _availablePeriods = [];
  List<CashBoxModel> _availableCashBoxes = [];
  List<BranchModel> _availableBranches = [];
  List<CostCenterModel> _availableCostCenters = [];

  // حالة التحميل
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;

  // الشركة الحالية
  String? _companyId;

  // الخدمات
  final PeriodService _periodService = PeriodService();
  final CashBoxService _cashBoxService = CashBoxService();
  final BranchService _branchService = BranchService();
  final CostCenterService _costCenterService = CostCenterService();
  final AuthService _authService = AuthService();

  // ============================================================
  // 🔓 Getters
  // ============================================================

  FiscalPeriodModel? get selectedPeriod => _selectedPeriod;
  CashBoxModel? get selectedCashBox => _selectedCashBox;
  BranchModel? get selectedBranch => _selectedBranch;
  CostCenterModel? get selectedCostCenter => _selectedCostCenter;

  List<FiscalPeriodModel> get availablePeriods => _availablePeriods;
  List<CashBoxModel> get availableCashBoxes => _availableCashBoxes;
  List<BranchModel> get availableBranches => _availableBranches;
  List<CostCenterModel> get availableCostCenters => _availableCostCenters;

  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get error => _error;

  // ============================================================
  // 📊 Getters محسوبة
  // ============================================================

  /// هل يوجد فلاتر محددة؟
  bool get hasFilters =>
      _selectedPeriod != null ||
      _selectedCashBox != null ||
      _selectedBranch != null ||
      _selectedCostCenter != null;

  /// الفترة المفتوحة حالياً
  FiscalPeriodModel? get currentOpenPeriod {
    try {
      return _availablePeriods.firstWhere((p) => p.isOpen);
    } catch (e) {
      return null;
    }
  }

  /// الصندوق الافتراضي
  CashBoxModel? get defaultCashBox {
    try {
      return _availableCashBoxes.firstWhere((b) => b.isDefault);
    } catch (e) {
      return _availableCashBoxes.isNotEmpty ? _availableCashBoxes.first : null;
    }
  }

  /// الفرع الحالي للمستخدم
  BranchModel? get userCurrentBranch => _authService.currentBranch;

  /// هل الفلاتر جاهزة للاستخدام؟
  bool get isReady => _isInitialized && _companyId != null;

  // ============================================================
  // 🚀 التهيئة
  // ============================================================

  Future<void> initialize({String? companyId}) async {
    if (_isInitialized) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // 1. جلب معرف الشركة
      _companyId = companyId ?? await _authService.getCurrentCompanyId();

      if (_companyId == null || _companyId!.isEmpty) {
        throw Exception('company_logo_no_company'.tr());
      }

      // 2. تحميل الفلاتر من التخزين المحلي
      await _loadFiltersFromLocal();

      // 3. تحميل القوائم المتاحة
      await _loadAvailableData();

      // 4. تعيين الفلاتر الافتراضية إذا لم تكن محددة
      await _setDefaultFilters();

      _isInitialized = true;
      debugPrint('✅ FilterProvider initialized for company: $_companyId');
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error initializing FilterProvider: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📥 تحميل البيانات
  // ============================================================

  Future<void> _loadAvailableData() async {
    if (_companyId == null) return;

    try {
      // تحميل الفترات
      _availablePeriods = await _periodService.getOpenPeriods(_companyId!);

      // إذا لم توجد فترات مفتوحة، جلب جميع الفترات
      if (_availablePeriods.isEmpty) {
        _availablePeriods = await _periodService.getPeriods(_companyId!);
      }

      // تحميل الصناديق النشطة
      _availableCashBoxes = await _cashBoxService.getActiveCashBoxes(
        _companyId!,
        branchId: _selectedBranch?.id,
      );

      // تحميل الفروع
      _availableBranches = await _branchService.getActiveBranches(_companyId!);

      // تحميل مراكز التكلفة
      _availableCostCenters = await _costCenterService.getActiveCostCenters(
        _companyId!,
        branchId: _selectedBranch?.id,
      );

      debugPrint(
          '📊 Loaded: ${_availablePeriods.length} periods, ${_availableCashBoxes.length} cash boxes, ${_availableBranches.length} branches, ${_availableCostCenters.length} cost centers');
    } catch (e) {
      debugPrint('❌ Error loading available data: $e');
      rethrow;
    }
  }

  Future<void> _loadFiltersFromLocal() async {
    try {
      // ✅ استخدام التخزين المحلي الصحيح
      // استعادة الفلاتر من SharedPreferences عبر LocalStorageService
      final prefs = await SharedPreferences.getInstance();

      final periodId = prefs.getString('filter_period_id');
      final cashBoxId = prefs.getString('filter_cash_box_id');
      final branchId = prefs.getString('filter_branch_id');
      final costCenterId = prefs.getString('filter_cost_center_id');

      // سيتم تعيين الفلاتر بعد تحميل القوائم
      _savedPeriodId = periodId;
      _savedCashBoxId = cashBoxId;
      _savedBranchId = branchId;
      _savedCostCenterId = costCenterId;
    } catch (e) {
      debugPrint('⚠️ Error loading filters from local: $e');
    }
  }

  // ✅ متغيرات مساعدة لحفظ الفلاتر المؤقتة
  String? _savedPeriodId;
  String? _savedCashBoxId;
  String? _savedBranchId;
  String? _savedCostCenterId;

  Future<void> _setDefaultFilters() async {
    // تعيين الفترة الافتراضية (الفترة المفتوحة الحالية)
    if (_selectedPeriod == null) {
      // محاولة استعادة الفترة المحفوظة
      if (_savedPeriodId != null) {
        try {
          final period = _availablePeriods.firstWhere(
            (p) => p.id == _savedPeriodId,
            orElse: () => throw Exception(),
          );
          _selectedPeriod = period;
        } catch (e) {
          // إذا لم توجد الفترة المحفوظة، استخدم الفترة الحالية
          final currentPeriod =
              await _periodService.getCurrentPeriod(_companyId!);
          if (currentPeriod != null) {
            _selectedPeriod = currentPeriod;
          } else if (_availablePeriods.isNotEmpty) {
            _selectedPeriod = _availablePeriods.first;
          }
        }
      } else {
        final currentPeriod =
            await _periodService.getCurrentPeriod(_companyId!);
        if (currentPeriod != null) {
          _selectedPeriod = currentPeriod;
        } else if (_availablePeriods.isNotEmpty) {
          _selectedPeriod = _availablePeriods.first;
        }
      }
    }

    // تعيين الصندوق الافتراضي
    if (_selectedCashBox == null) {
      if (_savedCashBoxId != null) {
        try {
          final cashBox = _availableCashBoxes.firstWhere(
            (b) => b.id == _savedCashBoxId,
            orElse: () => throw Exception(),
          );
          _selectedCashBox = cashBox;
        } catch (e) {
          _selectedCashBox = defaultCashBox;
        }
      } else {
        _selectedCashBox = defaultCashBox;
      }
    }

    // تعيين الفرع الافتراضي (فرع المستخدم الحالي)
    if (_selectedBranch == null) {
      if (_savedBranchId != null) {
        try {
          final branch = _availableBranches.firstWhere(
            (b) => b.id == _savedBranchId,
            orElse: () => throw Exception(),
          );
          _selectedBranch = branch;
        } catch (e) {
          _selectedBranch = userCurrentBranch ??
              (_availableBranches.isNotEmpty ? _availableBranches.first : null);
        }
      } else {
        _selectedBranch = userCurrentBranch ??
            (_availableBranches.isNotEmpty ? _availableBranches.first : null);
      }
    }

    // تعيين مركز التكلفة الافتراضي (الأول)
    if (_selectedCostCenter == null) {
      if (_savedCostCenterId != null) {
        try {
          final costCenter = _availableCostCenters.firstWhere(
            (c) => c.id == _savedCostCenterId,
            orElse: () => throw Exception(),
          );
          _selectedCostCenter = costCenter;
        } catch (e) {
          if (_availableCostCenters.isNotEmpty) {
            _selectedCostCenter = _availableCostCenters.first;
          }
        }
      } else {
        if (_availableCostCenters.isNotEmpty) {
          _selectedCostCenter = _availableCostCenters.first;
        }
      }
    }

    // حفظ الفلاتر الافتراضية
    await _saveFiltersToLocal();

    debugPrint('✅ Default filters set: Period=${_selectedPeriod?.periodName}, '
        'CashBox=${_selectedCashBox?.displayName}, '
        'Branch=${_selectedBranch?.displayName}, '
        'CostCenter=${_selectedCostCenter?.displayName}');
  }

  // ============================================================
  // 💾 حفظ الفلاتر
  // ============================================================

  Future<void> _saveFiltersToLocal() async {
    try {
      // ✅ استخدام SharedPreferences مباشرة
      final prefs = await SharedPreferences.getInstance();

      if (_selectedPeriod?.id != null) {
        await prefs.setString('filter_period_id', _selectedPeriod!.id!);
      } else {
        await prefs.remove('filter_period_id');
      }

      if (_selectedCashBox?.id != null) {
        await prefs.setString('filter_cash_box_id', _selectedCashBox!.id!);
      } else {
        await prefs.remove('filter_cash_box_id');
      }

      if (_selectedBranch?.id != null) {
        await prefs.setString('filter_branch_id', _selectedBranch!.id!);
      } else {
        await prefs.remove('filter_branch_id');
      }

      if (_selectedCostCenter?.id != null) {
        await prefs.setString(
            'filter_cost_center_id', _selectedCostCenter!.id!);
      } else {
        await prefs.remove('filter_cost_center_id');
      }
    } catch (e) {
      debugPrint('⚠️ Error saving filters to local: $e');
    }
  }

  // ============================================================
  // 🎯 تعيين الفلاتر
  // ============================================================

  /// تعيين الفترة
  Future<void> setPeriod(FiscalPeriodModel? period) async {
    if (_selectedPeriod?.id == period?.id) return;

    _selectedPeriod = period;
    await _saveFiltersToLocal();
    notifyListeners();
    debugPrint('📅 Period set: ${period?.periodName ?? 'None'}');
  }

  /// تعيين الصندوق
  Future<void> setCashBox(CashBoxModel? cashBox) async {
    if (_selectedCashBox?.id == cashBox?.id) return;

    _selectedCashBox = cashBox;
    await _saveFiltersToLocal();
    notifyListeners();
    debugPrint('💰 CashBox set: ${cashBox?.displayName ?? 'None'}');
  }

  /// تعيين الفرع
  Future<void> setBranch(BranchModel? branch) async {
    if (_selectedBranch?.id == branch?.id) return;

    _selectedBranch = branch;
    await _saveFiltersToLocal();

    // تحديث الصناديق ومراكز التكلفة بناءً على الفرع الجديد
    if (branch != null) {
      await _loadDataForBranch(branch.id!);
    }

    notifyListeners();
    debugPrint('🏢 Branch set: ${branch?.displayName ?? 'None'}');
  }

  /// تعيين مركز التكلفة
  Future<void> setCostCenter(CostCenterModel? costCenter) async {
    if (_selectedCostCenter?.id == costCenter?.id) return;

    _selectedCostCenter = costCenter;
    await _saveFiltersToLocal();
    notifyListeners();
    debugPrint('📊 CostCenter set: ${costCenter?.displayName ?? 'None'}');
  }

  /// تحديث البيانات بناءً على الفرع المحدد
  Future<void> _loadDataForBranch(String branchId) async {
    if (_companyId == null) return;

    try {
      // تحميل الصناديق التابعة للفرع
      _availableCashBoxes = await _cashBoxService.getActiveCashBoxes(
        _companyId!,
        branchId: branchId,
      );

      // إذا كان الصندوق المحدد لا ينتمي للفرع الجديد
      if (_selectedCashBox != null &&
          _selectedCashBox!.branchId != branchId &&
          _selectedCashBox!.branchId != null) {
        _selectedCashBox =
            _availableCashBoxes.isNotEmpty ? _availableCashBoxes.first : null;
      }

      // تحميل مراكز التكلفة التابعة للفرع
      _availableCostCenters = await _costCenterService.getActiveCostCenters(
        _companyId!,
        branchId: branchId,
      );

      // إذا كان مركز التكلفة المحدد لا ينتمي للفرع الجديد
      if (_selectedCostCenter != null &&
          _selectedCostCenter!.branchId != branchId &&
          _selectedCostCenter!.branchId != null) {
        _selectedCostCenter = _availableCostCenters.isNotEmpty
            ? _availableCostCenters.first
            : null;
      }

      await _saveFiltersToLocal();
    } catch (e) {
      debugPrint('❌ Error loading data for branch: $e');
    }
  }

  // ============================================================
  // 🔄 تحديث البيانات
  // ============================================================

  /// تحديث جميع القوائم
  Future<void> refreshData() async {
    if (_companyId == null) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _loadAvailableData();

      // التأكد من صحة الفلاتر الحالية
      _validateSelectedFilters();

      await _saveFiltersToLocal();
      debugPrint('🔄 FilterProvider data refreshed');
    } catch (e) {
      _error = e.toString();
      debugPrint('❌ Error refreshing data: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// تحديث القوائم بعد تغيير الفرع
  Future<void> refreshForBranch(String branchId) async {
    await _loadDataForBranch(branchId);
    notifyListeners();
  }

  /// التحقق من صحة الفلاتر المحددة
  void _validateSelectedFilters() {
    // التحقق من الفترة
    if (_selectedPeriod != null &&
        !_availablePeriods.any((p) => p.id == _selectedPeriod!.id)) {
      _selectedPeriod =
          _availablePeriods.isNotEmpty ? _availablePeriods.first : null;
    }

    // التحقق من الصندوق
    if (_selectedCashBox != null &&
        !_availableCashBoxes.any((b) => b.id == _selectedCashBox!.id)) {
      _selectedCashBox =
          _availableCashBoxes.isNotEmpty ? _availableCashBoxes.first : null;
    }

    // التحقق من الفرع
    if (_selectedBranch != null &&
        !_availableBranches.any((b) => b.id == _selectedBranch!.id)) {
      _selectedBranch =
          _availableBranches.isNotEmpty ? _availableBranches.first : null;
    }

    // التحقق من مركز التكلفة
    if (_selectedCostCenter != null &&
        !_availableCostCenters.any((c) => c.id == _selectedCostCenter!.id)) {
      _selectedCostCenter =
          _availableCostCenters.isNotEmpty ? _availableCostCenters.first : null;
    }
  }

  // ============================================================
  // 🧹 إعادة تعيين الفلاتر
  // ============================================================

  /// إعادة تعيين جميع الفلاتر
  Future<void> resetFilters() async {
    _selectedPeriod = null;
    _selectedCashBox = null;
    _selectedBranch = null;
    _selectedCostCenter = null;

    await _setDefaultFilters();
    await _saveFiltersToLocal();
    notifyListeners();
    debugPrint('🔄 Filters reset to defaults');
  }

  /// إعادة تعيين الفترة فقط
  Future<void> resetPeriod() async {
    final currentPeriod = await _periodService.getCurrentPeriod(_companyId!);
    _selectedPeriod = currentPeriod ??
        (_availablePeriods.isNotEmpty ? _availablePeriods.first : null);
    await _saveFiltersToLocal();
    notifyListeners();
  }

  /// إعادة تعيين الصندوق فقط
  void resetCashBox() {
    _selectedCashBox = defaultCashBox;
    _saveFiltersToLocal();
    notifyListeners();
  }

  /// إعادة تعيين الفرع فقط
  Future<void> resetBranch() async {
    _selectedBranch = userCurrentBranch ??
        (_availableBranches.isNotEmpty ? _availableBranches.first : null);
    if (_selectedBranch != null) {
      await _loadDataForBranch(_selectedBranch!.id!);
    }
    await _saveFiltersToLocal();
    notifyListeners();
  }

  /// إعادة تعيين مركز التكلفة فقط
  void resetCostCenter() {
    _selectedCostCenter =
        _availableCostCenters.isNotEmpty ? _availableCostCenters.first : null;
    _saveFiltersToLocal();
    notifyListeners();
  }

  // ============================================================
  // 📊 الحصول على الفلاتر كخريطة
  // ============================================================

  Map<String, dynamic> getFilterMap() {
    return {
      'periodId': _selectedPeriod?.id,
      'periodNumber': _selectedPeriod?.periodNumber,
      'periodName': _selectedPeriod?.periodName,
      'cashBoxId': _selectedCashBox?.id,
      'cashBoxCode': _selectedCashBox?.code,
      'branchId': _selectedBranch?.id,
      'branchCode': _selectedBranch?.code,
      'costCenterId': _selectedCostCenter?.id,
      'costCenterCode': _selectedCostCenter?.code,
      'companyId': _companyId,
      'year': _selectedPeriod?.year,
      'startDate': _selectedPeriod?.startDate.toIso8601String(),
      'endDate': _selectedPeriod?.endDate.toIso8601String(),
    };
  }

  /// الحصول على الفلاتر للتطبيق في استعلامات قاعدة البيانات
  Map<String, dynamic> getFilterQuery() {
    final query = <String, dynamic>{};

    if (_selectedPeriod != null) {
      query['period_id'] = _selectedPeriod!.id;
      query['period_number'] = _selectedPeriod!.periodNumber;
      query['year'] = _selectedPeriod!.year;
    }

    if (_selectedCashBox != null) {
      query['cash_box_id'] = _selectedCashBox!.id;
    }

    if (_selectedBranch != null) {
      query['branch_id'] = _selectedBranch!.id;
    }

    if (_selectedCostCenter != null) {
      query['cost_center_id'] = _selectedCostCenter!.id;
    }

    if (_companyId != null) {
      query['company_id'] = _companyId;
    }

    return query;
  }

  // ============================================================
  // 📈 إحصائيات الفلاتر
  // ============================================================

  Map<String, dynamic> getFilterStats() {
    return {
      'hasPeriod': _selectedPeriod != null,
      'hasCashBox': _selectedCashBox != null,
      'hasBranch': _selectedBranch != null,
      'hasCostCenter': _selectedCostCenter != null,
      'periodCount': _availablePeriods.length,
      'cashBoxCount': _availableCashBoxes.length,
      'branchCount': _availableBranches.length,
      'costCenterCount': _availableCostCenters.length,
      'isReady': isReady,
      'companyId': _companyId,
    };
  }

  // ============================================================
  // 🏗️ دوال مساعدة للـ UI
  // ============================================================

  /// الحصول على اسم الفترة المحددة
  String get selectedPeriodName => _selectedPeriod?.periodName ?? 'filter_choose_period'.tr();

  /// الحصول على اسم الصندوق المحدد
  String get selectedCashBoxName =>
      _selectedCashBox?.displayName ?? 'filter_choose_cash_box'.tr();

  /// الحصول على اسم الفرع المحدد
  String get selectedBranchName => _selectedBranch?.displayName ?? 'filter_choose_branch'.tr();

  /// الحصول على اسم مركز التكلفة المحدد
  String get selectedCostCenterName =>
      _selectedCostCenter?.displayName ?? 'lbl_اختر_المركز'.tr();

  /// هل الفترة محددة؟
  bool get hasSelectedPeriod => _selectedPeriod != null;

  /// هل الصندوق محدد؟
  bool get hasSelectedCashBox => _selectedCashBox != null;

  /// هل الفرع محدد؟
  bool get hasSelectedBranch => _selectedBranch != null;

  /// هل مركز التكلفة محدد؟
  bool get hasSelectedCostCenter => _selectedCostCenter != null;

  // ============================================================
  // 🧹 تنظيف
  // ============================================================

  void clear() {
    _selectedPeriod = null;
    _selectedCashBox = null;
    _selectedBranch = null;
    _selectedCostCenter = null;
    _availablePeriods = [];
    _availableCashBoxes = [];
    _availableBranches = [];
    _availableCostCenters = [];
    _companyId = null;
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

// ============================================================
// ✅ Extension لتسهيل استخدام الـ Provider في الشاشات
// ============================================================

extension FilterProviderExtension on BuildContext {
  FilterProvider get filterProvider {
    return Provider.of<FilterProvider>(this, listen: true);
  }

  FilterProvider get filterProviderRead {
    return Provider.of<FilterProvider>(this, listen: false);
  }

  // دوال مساعدة للفلاتر
  FiscalPeriodModel? get currentPeriod => filterProvider.selectedPeriod;
  CashBoxModel? get currentCashBox => filterProvider.selectedCashBox;
  BranchModel? get currentBranch => filterProvider.selectedBranch;
  CostCenterModel? get currentCostCenter => filterProvider.selectedCostCenter;

  // التحقق من وجود فلاتر
  bool get hasFilters => filterProvider.hasFilters;

  // الحصول على خريطة الفلاتر
  Map<String, dynamic> get filterMap => filterProvider.getFilterMap();

  // الحصول على استعلام الفلاتر
  Map<String, dynamic> get filterQuery => filterProvider.getFilterQuery();

  // تغيير الفلاتر بسهولة
  Future<void> setFilterPeriod(FiscalPeriodModel? period) async {
    await filterProvider.setPeriod(period);
  }

  Future<void> setFilterCashBox(CashBoxModel? cashBox) async {
    await filterProvider.setCashBox(cashBox);
  }

  Future<void> setFilterBranch(BranchModel? branch) async {
    await filterProvider.setBranch(branch);
  }

  Future<void> setFilterCostCenter(CostCenterModel? costCenter) async {
    await filterProvider.setCostCenter(costCenter);
  }
}
