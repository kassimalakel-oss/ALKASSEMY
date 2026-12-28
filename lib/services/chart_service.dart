// lib/services/chart_service.dart
import 'package:material_ui/material_ui.dart';
import 'accounting_service.dart';
import '../config/supabase_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChartService extends ChangeNotifier {
  final AccountingService _accounting;
  final SupabaseClient _supabase = SupabaseConfig.client;

  Map<String, double> _weeklySales = {};
  Map<String, double> _weeklyExpenses = {};
  Map<String, double> _dailySales = {};
  Map<String, double> _dailyExpenses = {};
  Map<String, double> _monthlySales = {};
  Map<String, double> _monthlyExpenses = {};

  // ✅ بيانات المخزون
  int _totalProducts = 0;
  int _lowStockProducts = 0;
  int _outOfStockProducts = 0;

  bool _isLoading = false;
  String? _error;

  // ✅ الفلاتر المستخدمة حالياً
  String? _currentPeriodId;
  String? _currentCashBoxId;
  String? _currentBranchId;
  String? _currentCostCenterId;

  Map<String, double> get weeklySales => _weeklySales;
  Map<String, double> get weeklyExpenses => _weeklyExpenses;
  Map<String, double> get dailySales => _dailySales;
  Map<String, double> get dailyExpenses => _dailyExpenses;
  Map<String, double> get monthlySales => _monthlySales;
  Map<String, double> get monthlyExpenses => _monthlyExpenses;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // ✅ Getters للمخزون
  int get totalProducts => _totalProducts;
  int get lowStockProducts => _lowStockProducts;
  int get outOfStockProducts => _outOfStockProducts;

  // ✅ Getters للفلاتر الحالية
  String? get currentPeriodId => _currentPeriodId;
  String? get currentCashBoxId => _currentCashBoxId;
  String? get currentBranchId => _currentBranchId;
  String? get currentCostCenterId => _currentCostCenterId;

  ChartService(this._accounting);

  // ============================================================
  // 🛠️ مفاتيح الأيام - إنجليزية داخلياً (ثابتة لجميع اللغات)
  // ============================================================
  static const List<String> _dayKeys = [
    'saturday',
    'sunday',
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
  ];

  static const Map<int, String> _weekdayToKey = {
    1: 'monday',
    2: 'tuesday',
    3: 'wednesday',
    4: 'thursday',
    5: 'friday',
    6: 'saturday',
    7: 'sunday',
  };

  static const List<String> _monthKeys = [
    'january',
    'february',
    'march',
    'april',
    'may',
    'june',
    'july',
    'august',
    'september',
    'october',
    'november',
    'december',
  ];

  // ============================================================
  // 🆕 استعلام موحد لفترة زمنية مع دعم الفلاتر
  // ============================================================
  Future<List<Map<String, dynamic>>> _fetchJournalDetailsForPeriod(
    String companyId,
    DateTime start,
    DateTime end, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      // 1️⃣ جلب القيود في الفترة مع الفلاتر
      var query = _supabase
          .from(SupabaseConfig.tableJournalEntries)
          .select('id, date, period_id, cash_box_id, branch_id, cost_center_id')
          .eq('company_id', companyId)
          .eq('is_posted', true)
          .gte('date', start.toIso8601String().split('T').first)
          .lte('date', end.toIso8601String().split('T').first);

      // ✅ إضافة فلاتر إضافية
      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }

      final entriesResponse = await query;

      if (entriesResponse.isEmpty) return [];

      var entryIds = entriesResponse.map((e) => e['id'] as String).toList();

      // A cash-box filter scopes the journal entry by the presence of at least
      // one matching cash-box line, then keeps every line in that entry so
      // revenue/expense accounts are not accidentally discarded.
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        final cashBoxLines = await _supabase
            .from(SupabaseConfig.tableJournalDetails)
            .select('entry_id')
            .eq('cash_box_id', cashBoxId)
            .inFilter('entry_id', entryIds);
        final matchingEntryIds =
            cashBoxLines.map((row) => row['entry_id'] as String).toSet();
        entryIds =
            entryIds.where((entryId) => matchingEntryIds.contains(entryId)).toList();
        if (entryIds.isEmpty) return [];
      }

      // 2️⃣ جلب جميع تفاصيل القيود المطابقة دفعة واحدة.
      final details =
          await _supabase.from(SupabaseConfig.tableJournalDetails).select('''
            debit,
            credit,
            account_id,
            cash_box_id,
            journal_entries!inner(
              id,
              date,
              period_id,
              branch_id,
              cost_center_id,
              is_posted
            )
          ''').inFilter('entry_id', entryIds);
      return List<Map<String, dynamic>>.from(details);
    } catch (e) {
      debugPrint('❌ _fetchJournalDetailsForPeriod: $e');
      rethrow;
    }
  }

  // ============================================================
  // 🗂️ ذاكرة مؤقتة لأكواد الحسابات
  // ============================================================
  final Map<String, String> _accountCodeCache = {};

  Future<String?> _getAccountCodeCached(String accountId) async {
    if (_accountCodeCache.containsKey(accountId)) {
      return _accountCodeCache[accountId];
    }
    final code = await _accounting.getCodeByAccountId(accountId);
    if (code != null) {
      _accountCodeCache[accountId] = code;
    }
    return code;
  }

  // ============================================================
  // 📦 تحميل بيانات المخزون
  // ============================================================
  Future<void> loadInventoryData(String companyId) async {
    try {
      // جلب جميع المنتجات مع الكميات والحد الأدنى
      final products = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select('id, quantity, min_stock')
          .eq('company_id', companyId);

      _totalProducts = products.length;
      _lowStockProducts = 0;
      _outOfStockProducts = 0;

      for (var product in products) {
        final quantity = (product['quantity'] ?? 0).toDouble();
        final minStock = (product['min_stock'] ?? 0).toDouble();

        if (quantity <= 0) {
          _outOfStockProducts++;
        } else if (minStock > 0 && quantity <= minStock) {
          _lowStockProducts++;
        }
      }

      debugPrint('📦 Inventory data loaded: total=$_totalProducts, '
          'low=$_lowStockProducts, out=$_outOfStockProducts');
      notifyListeners();
    } catch (e) {
      debugPrint('❌ Error loading inventory data: $e');
      // Inventory KPIs have their own persisted read model. A failure here
      // must not suppress otherwise successful sales/expense chart data.
    }
  }

  // ============================================================
  // 📊 تحميل بيانات الرسم البياني الأسبوعي مع دعم الفلاتر
  // ============================================================
  Future<void> loadWeeklyChartData(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    _isLoading = true;
    _error = null;

    // ✅ تحديث الفلاتر الحالية
    _currentPeriodId = periodId;
    _currentCashBoxId = cashBoxId;
    _currentBranchId = branchId;
    _currentCostCenterId = costCenterId;

    notifyListeners();

    try {
      // تهيئة المفاتيح بالإنجليزية دائماً
      final sales = <String, double>{for (var d in _dayKeys) d: 0};
      final expenses = <String, double>{for (var d in _dayKeys) d: 0};

      final now = DateTime.now();
      final weekAgo = now.subtract(const Duration(days: 7));

      final details = await _fetchJournalDetailsForPeriod(
        companyId,
        weekAgo,
        now,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      for (var detail in details) {
        final accountId = detail['account_id'] as String;
        final code = await _getAccountCodeCached(accountId);
        if (code == null) continue;

        final journalEntry = detail['journal_entries'];
        if (journalEntry == null) continue;

        final date = DateTime.parse(journalEntry['date'] as String);
        final dayKey = _weekdayToKey[date.weekday];
        if (dayKey == null || !sales.containsKey(dayKey)) continue;

        final debit = (detail['debit'] ?? 0).toDouble();
        final credit = (detail['credit'] ?? 0).toDouble();

        // إيرادات: كود يبدأ بـ 4
        if (code.startsWith('4')) {
          final amount = credit - (code != '4000' ? debit : 0);
          sales[dayKey] = (sales[dayKey] ?? 0) + amount;
        }

        // مصروفات: كود يبدأ بـ 5
        if (code.startsWith('5')) {
          final amount = debit - (code != '5000' ? credit : 0);
          expenses[dayKey] = (expenses[dayKey] ?? 0) + amount;
        }
      }

      _weeklySales = sales;
      _weeklyExpenses = expenses;

      debugPrint('📊 Weekly data loaded with filters: '
          'period=$periodId, cashBox=$cashBoxId, branch=$branchId, costCenter=$costCenterId');
    } catch (e) {
      _error = 'فشل تحميل البيانات الأسبوعية: $e';
      debugPrint('❌ ChartService weekly: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 تحميل بيانات الرسم البياني اليومي مع دعم الفلاتر
  // ============================================================
  Future<void> loadDailyChartData(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    _isLoading = true;
    _error = null;

    // ✅ تحديث الفلاتر الحالية
    _currentPeriodId = periodId;
    _currentCashBoxId = cashBoxId;
    _currentBranchId = branchId;
    _currentCostCenterId = costCenterId;

    notifyListeners();

    try {
      final hours =
          List.generate(24, (i) => '${i.toString().padLeft(2, '0')}:00');
      final sales = <String, double>{for (var h in hours) h: 0};
      final expenses = <String, double>{for (var h in hours) h: 0};

      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(hours: 24));

      final details = await _fetchJournalDetailsForPeriod(
        companyId,
        yesterday,
        now,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      for (var detail in details) {
        final accountId = detail['account_id'] as String;
        final code = await _getAccountCodeCached(accountId);
        if (code == null) continue;

        final journalEntry = detail['journal_entries'];
        if (journalEntry == null) continue;

        final date = DateTime.parse(journalEntry['date'] as String);
        final hourKey = '${date.hour.toString().padLeft(2, '0')}:00';
        if (!sales.containsKey(hourKey)) continue;

        final debit = (detail['debit'] ?? 0).toDouble();
        final credit = (detail['credit'] ?? 0).toDouble();

        if (code.startsWith('4') && credit > 0) {
          sales[hourKey] = (sales[hourKey] ?? 0) + credit;
        }
        if (code.startsWith('5') && debit > 0) {
          expenses[hourKey] = (expenses[hourKey] ?? 0) + debit;
        }
      }

      _dailySales = sales;
      _dailyExpenses = expenses;
    } catch (e) {
      _error = 'فشل تحميل البيانات اليومية: $e';
      debugPrint('❌ ChartService daily: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 تحميل بيانات الرسم البياني الشهري مع دعم الفلاتر
  // ============================================================
  Future<void> loadMonthlyChartData(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    _isLoading = true;
    _error = null;

    // ✅ تحديث الفلاتر الحالية
    _currentPeriodId = periodId;
    _currentCashBoxId = cashBoxId;
    _currentBranchId = branchId;
    _currentCostCenterId = costCenterId;

    notifyListeners();

    try {
      final now = DateTime.now();
      final yearAgo = DateTime(now.year - 1, now.month, 1);

      final sales = <String, double>{};
      final expenses = <String, double>{};

      // تهيئة الشهور بالإنجليزية دائماً
      for (var i = 0; i < 12; i++) {
        final date = DateTime(now.year, now.month - i, 1);
        final key = '${_monthKeys[date.month - 1]} ${date.year}';
        sales[key] = 0;
        expenses[key] = 0;
      }

      final details = await _fetchJournalDetailsForPeriod(
        companyId,
        yearAgo,
        now,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      for (var detail in details) {
        final accountId = detail['account_id'] as String;
        final code = await _getAccountCodeCached(accountId);
        if (code == null) continue;

        final journalEntry = detail['journal_entries'];
        if (journalEntry == null) continue;

        final date = DateTime.parse(journalEntry['date'] as String);
        final monthKey = '${_monthKeys[date.month - 1]} ${date.year}';
        if (!sales.containsKey(monthKey)) continue;

        final debit = (detail['debit'] ?? 0).toDouble();
        final credit = (detail['credit'] ?? 0).toDouble();

        if (code.startsWith('4') && credit > 0) {
          sales[monthKey] = (sales[monthKey] ?? 0) + credit;
        }
        if (code.startsWith('5') && debit > 0) {
          expenses[monthKey] = (expenses[monthKey] ?? 0) + debit;
        }
      }

      _monthlySales = sales;
      _monthlyExpenses = expenses;
    } catch (e) {
      _error = 'فشل تحميل البيانات الشهرية: $e';
      debugPrint('❌ ChartService monthly: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 تحميل كل البيانات مع دعم الفلاتر (بما فيها المخزون)
  // ============================================================
  Future<void> loadAllChartData(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    await Future.wait([
      loadWeeklyChartData(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      ),
      loadMonthlyChartData(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      ),
      loadInventoryData(companyId), // ✅ إضافة تحميل بيانات المخزون
    ]);
  }

  // ============================================================
  // 🗑️ مسح الذاكرة المؤقتة
  // ============================================================
  void clearCache() {
    _weeklySales = {};
    _weeklyExpenses = {};
    _dailySales = {};
    _dailyExpenses = {};
    _monthlySales = {};
    _monthlyExpenses = {};
    _totalProducts = 0;
    _lowStockProducts = 0;
    _outOfStockProducts = 0;
    _accountCodeCache.clear();
    _error = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث البيانات مع الفلاتر الحالية
  // ============================================================
  Future<void> refresh(String companyId) async {
    clearCache();
    await loadAllChartData(
      companyId,
      periodId: _currentPeriodId,
      cashBoxId: _currentCashBoxId,
      branchId: _currentBranchId,
      costCenterId: _currentCostCenterId,
    );
  }

  // ============================================================
  // 🔄 تحديث البيانات بفلاتر جديدة
  // ============================================================
  Future<void> refreshWithFilters(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    clearCache();
    await loadAllChartData(
      companyId,
      periodId: periodId,
      cashBoxId: cashBoxId,
      branchId: branchId,
      costCenterId: costCenterId,
    );
  }

  // ============================================================
  // 📊 الحصول على ملخص الفلاتر الحالية
  // ============================================================
  Map<String, dynamic> getCurrentFilters() {
    return {
      'periodId': _currentPeriodId,
      'cashBoxId': _currentCashBoxId,
      'branchId': _currentBranchId,
      'costCenterId': _currentCostCenterId,
    };
  }

  // ============================================================
  // 📊 التحقق من وجود فلاتر نشطة
  // ============================================================
  bool get hasActiveFilters {
    return _currentPeriodId != null ||
        _currentCashBoxId != null ||
        _currentBranchId != null ||
        _currentCostCenterId != null;
  }
}
