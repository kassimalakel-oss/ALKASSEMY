// lib/providers/chart_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/chart_service.dart';
import '../services/accounting_service.dart';

class ChartProvider extends ChangeNotifier {
  ChartService? _chartService;
  bool _isInitialized = false;
  bool _isLoading = false;
  String? _error;

  // ✅ بيانات مخزنة مؤقتاً
  Map<String, double> _weeklySales = {};
  Map<String, double> _weeklyExpenses = {};
  Map<String, double> _monthlySales = {};
  Map<String, double> _monthlyExpenses = {};
  int _totalProducts = 0;
  int _lowStockProducts = 0;
  int _outOfStockProducts = 0;

  // ✅ Getters
  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, double> get weeklySales => _weeklySales;
  Map<String, double> get weeklyExpenses => _weeklyExpenses;
  Map<String, double> get monthlySales => _monthlySales;
  Map<String, double> get monthlyExpenses => _monthlyExpenses;
  int get totalProducts => _totalProducts;
  int get lowStockProducts => _lowStockProducts;
  int get outOfStockProducts => _outOfStockProducts;
  bool get hasData => _weeklySales.isNotEmpty || _weeklyExpenses.isNotEmpty;

  /// ✅ تهيئة ChartService
  void initialize(AccountingService accounting) {
    if (_isInitialized) return;
    _chartService = ChartService(accounting);
    _isInitialized = true;
    debugPrint('📊 ChartProvider initialized');
  }

  /// ✅ تحميل بيانات الرسوم البيانية
  Future<void> loadChartData({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    // إذا كان هناك بيانات مخزنة وليس forceRefresh، لا نعيد التحميل
    if (!forceRefresh &&
        _weeklySales.isNotEmpty &&
        _weeklyExpenses.isNotEmpty) {
      debugPrint('📊 Using cached chart data');
      return;
    }

    if (_chartService == null) {
      _error = 'ChartService not initialized';
      debugPrint('❌ $_error');
      return;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // ✅ تحميل البيانات من ChartService
      await _chartService!.loadAllChartData(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      // ✅ تخزين البيانات مؤقتاً
      _weeklySales = Map.from(_chartService!.weeklySales);
      _weeklyExpenses = Map.from(_chartService!.weeklyExpenses);
      _monthlySales = Map.from(_chartService!.monthlySales);
      _monthlyExpenses = Map.from(_chartService!.monthlyExpenses);
      _totalProducts = _chartService!.totalProducts;
      _lowStockProducts = _chartService!.lowStockProducts;
      _outOfStockProducts = _chartService!.outOfStockProducts;

      debugPrint('📊 Chart data loaded: '
          'sales=${_weeklySales.values.fold(0.0, (a, b) => a + b)}, '
          'expenses=${_weeklyExpenses.values.fold(0.0, (a, b) => a + b)}');
    } catch (e) {
      _error = 'فشل تحميل بيانات الرسم البياني: $e';
      debugPrint('❌ ChartProvider error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// ✅ تحديث البيانات (إعادة تحميل كامل)
  Future<void> refresh({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    await loadChartData(
      companyId: companyId,
      periodId: periodId,
      cashBoxId: cashBoxId,
      branchId: branchId,
      costCenterId: costCenterId,
      forceRefresh: true,
    );
  }

  /// ✅ مسح البيانات المؤقتة
  void clearCache() {
    _weeklySales = {};
    _weeklyExpenses = {};
    _monthlySales = {};
    _monthlyExpenses = {};
    _totalProducts = 0;
    _lowStockProducts = 0;
    _outOfStockProducts = 0;
    _error = null;
    _chartService?.clearCache();
    notifyListeners();
  }

  /// ✅ الحصول على ChartService (للوصول المباشر إذا لزم الأمر)
  ChartService? get chartService => _chartService;
}
