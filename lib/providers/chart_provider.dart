// lib/providers/chart_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/chart_service.dart';
import '../services/accounting_service.dart';
import '../data/offline/dashboard_snapshot_cache.dart';

class ChartProvider extends ChangeNotifier {
  ChartService? _chartService;
  bool _isInitialized = false;
  bool _isLoading = false;
  String? _error;
  final DashboardSnapshotCache _snapshotCache = DashboardSnapshotCache();
  String? _loadedScopeKey;

  Map<String, double> _weeklySales = {};
  Map<String, double> _weeklyExpenses = {};
  Map<String, double> _monthlySales = {};
  Map<String, double> _monthlyExpenses = {};
  int _totalProducts = 0;
  int _lowStockProducts = 0;
  int _outOfStockProducts = 0;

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

  void initialize(AccountingService accounting) {
    if (_isInitialized) return;
    _chartService = ChartService(accounting);
    _isInitialized = true;
    debugPrint('📊 ChartProvider initialized');
  }

  String _scopeKey({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) =>
      [
        companyId,
        periodId ?? '',
        cashBoxId ?? '',
        branchId ?? '',
        costCenterId ?? '',
      ].join('::');

  Map<String, double> _doubleMap(dynamic value) {
    if (value is! Map) return {};
    return value.map<String, double>((key, amount) => MapEntry(
          key.toString(),
          amount is num ? amount.toDouble() : double.tryParse('$amount') ?? 0,
        ));
  }

  void _applySnapshot(Map<String, dynamic> payload) {
    _weeklySales = _doubleMap(payload['weekly_sales']);
    _weeklyExpenses = _doubleMap(payload['weekly_expenses']);
    _monthlySales = _doubleMap(payload['monthly_sales']);
    _monthlyExpenses = _doubleMap(payload['monthly_expenses']);
    _totalProducts = (payload['total_products'] as num?)?.toInt() ?? 0;
    _lowStockProducts = (payload['low_stock_products'] as num?)?.toInt() ?? 0;
    _outOfStockProducts =
        (payload['out_of_stock_products'] as num?)?.toInt() ?? 0;
  }

  Map<String, dynamic> _snapshotPayload() => {
        'weekly_sales': _weeklySales,
        'weekly_expenses': _weeklyExpenses,
        'monthly_sales': _monthlySales,
        'monthly_expenses': _monthlyExpenses,
        'total_products': _totalProducts,
        'low_stock_products': _lowStockProducts,
        'out_of_stock_products': _outOfStockProducts,
      };

  Future<void> loadChartData({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (companyId.isEmpty) return;
    final scopeKey = _scopeKey(
      companyId: companyId,
      periodId: periodId,
      cashBoxId: cashBoxId,
      branchId: branchId,
      costCenterId: costCenterId,
    );

    if (!forceRefresh && _loadedScopeKey == scopeKey) return;
    if (_chartService == null) {
      _error = 'ChartService not initialized';
      notifyListeners();
      return;
    }

    // Hydrate the UI from encrypted SQLite before attempting any network read.
    // The snapshot key includes the complete company/filter scope.
    if (_loadedScopeKey != scopeKey) {
      _weeklySales = {};
      _weeklyExpenses = {};
      _monthlySales = {};
      _monthlyExpenses = {};
      _totalProducts = 0;
      _lowStockProducts = 0;
      _outOfStockProducts = 0;
      try {
        final cached = await _snapshotCache.read(
          entityType: 'dashboard_charts_v1',
          companyId: companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        );
        if (cached != null) {
          _applySnapshot(cached);
        } else {
          _weeklySales = {};
          _weeklyExpenses = {};
          _monthlySales = {};
          _monthlyExpenses = {};
          _totalProducts = 0;
          _lowStockProducts = 0;
          _outOfStockProducts = 0;
        }
      } catch (e) {
        debugPrint('Dashboard chart snapshot unavailable: $e');
      }
      _loadedScopeKey = scopeKey;
      _isLoading = false;
      notifyListeners();
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _chartService!.loadAllChartData(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      if (_chartService!.error != null) {
        throw StateError(_chartService!.error!);
      }

      _weeklySales = Map.from(_chartService!.weeklySales);
      _weeklyExpenses = Map.from(_chartService!.weeklyExpenses);
      _monthlySales = Map.from(_chartService!.monthlySales);
      _monthlyExpenses = Map.from(_chartService!.monthlyExpenses);
      _totalProducts = _chartService!.totalProducts;
      _lowStockProducts = _chartService!.lowStockProducts;
      _outOfStockProducts = _chartService!.outOfStockProducts;

      try {
        await _snapshotCache.write(
          entityType: 'dashboard_charts_v1',
          companyId: companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
          payload: _snapshotPayload(),
        );
      } catch (cacheError) {
        debugPrint('Dashboard chart snapshot write failed: $cacheError');
      }

      debugPrint('📊 Dashboard chart snapshot refreshed: '
          'sales=${_weeklySales.values.fold(0.0, (a, b) => a + b)}, '
          'expenses=${_weeklyExpenses.values.fold(0.0, (a, b) => a + b)}');
    } catch (e) {
      _error = 'تعذر تحديث بيانات لوحة التحكم: $e';
      debugPrint('❌ ChartProvider refresh failed; keeping local snapshot: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) =>
      loadChartData(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      );

  void clearCache() {
    _weeklySales = {};
    _weeklyExpenses = {};
    _monthlySales = {};
    _monthlyExpenses = {};
    _totalProducts = 0;
    _lowStockProducts = 0;
    _outOfStockProducts = 0;
    _loadedScopeKey = null;
    _error = null;
    _chartService?.clearCache();
    notifyListeners();
  }

  ChartService? get chartService => _chartService;
}
