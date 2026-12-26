// lib/providers/reports_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/reports_service.dart';

class ReportsProvider extends ChangeNotifier {
  final ReportsService _service = ReportsService();

  // ✅ بيانات التقارير
  Map<String, dynamic>? _trialBalance;
  Map<String, dynamic>? _incomeStatement;
  Map<String, dynamic>? _balanceSheet;
  Map<String, dynamic>? _cashFlow;
  Map<String, dynamic>? _fullReports;

  // ✅ حالات التحميل
  bool _isLoadingTrialBalance = false;
  bool _isLoadingIncomeStatement = false;
  bool _isLoadingBalanceSheet = false;
  bool _isLoadingCashFlow = false;
  bool _isLoadingFullReports = false;

  // ✅ الأخطاء
  String? _trialBalanceError;
  String? _incomeStatementError;
  String? _balanceSheetError;
  String? _cashFlowError;
  String? _fullReportsError;

  // ✅ Getters
  Map<String, dynamic>? get trialBalance => _trialBalance;
  Map<String, dynamic>? get incomeStatement => _incomeStatement;
  Map<String, dynamic>? get balanceSheet => _balanceSheet;
  Map<String, dynamic>? get cashFlow => _cashFlow;
  Map<String, dynamic>? get fullReports => _fullReports;

  bool get isLoadingTrialBalance => _isLoadingTrialBalance;
  bool get isLoadingIncomeStatement => _isLoadingIncomeStatement;
  bool get isLoadingBalanceSheet => _isLoadingBalanceSheet;
  bool get isLoadingCashFlow => _isLoadingCashFlow;
  bool get isLoadingFullReports => _isLoadingFullReports;

  String? get trialBalanceError => _trialBalanceError;
  String? get incomeStatementError => _incomeStatementError;
  String? get balanceSheetError => _balanceSheetError;
  String? get cashFlowError => _cashFlowError;
  String? get fullReportsError => _fullReportsError;

  bool get hasTrialBalance => _trialBalance != null;
  bool get hasIncomeStatement => _incomeStatement != null;
  bool get hasBalanceSheet => _balanceSheet != null;
  bool get hasCashFlow => _cashFlow != null;
  bool get hasFullReports => _fullReports != null;

  // ============================================================
  // 📊 ميزان المراجعة
  // ============================================================
  Future<void> loadTrialBalance({
    required String companyId,
    DateTime? asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasTrialBalance) {
      debugPrint('📊 Using cached trial balance');
      return;
    }

    _isLoadingTrialBalance = true;
    _trialBalanceError = null;
    notifyListeners();

    try {
      final result = await _service.getTrialBalance(
        companyId: companyId,
        asOfDate: asOfDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        excludedEntryTypes: excludedEntryTypes,
      );

      if (result['success'] == true) {
        _trialBalance = result;
        _trialBalanceError = null;
      } else {
        _trialBalanceError = result['error'] ?? 'فشل تحميل ميزان المراجعة';
        _trialBalance = null;
      }
    } catch (e) {
      _trialBalanceError = e.toString();
      _trialBalance = null;
    } finally {
      _isLoadingTrialBalance = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 قائمة الدخل
  // ============================================================
  Future<void> loadIncomeStatement({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasIncomeStatement) {
      debugPrint('📊 Using cached income statement');
      return;
    }

    _isLoadingIncomeStatement = true;
    _incomeStatementError = null;
    notifyListeners();

    try {
      final result = await _service.getIncomeStatement(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        excludedEntryTypes: excludedEntryTypes,
      );

      if (result['success'] == true) {
        _incomeStatement = result;
        _incomeStatementError = null;
      } else {
        _incomeStatementError = result['error'] ?? 'فشل تحميل قائمة الدخل';
        _incomeStatement = null;
      }
    } catch (e) {
      _incomeStatementError = e.toString();
      _incomeStatement = null;
    } finally {
      _isLoadingIncomeStatement = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 الميزانية العمومية
  // ============================================================
  Future<void> loadBalanceSheet({
    required String companyId,
    required DateTime asOfDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasBalanceSheet) {
      debugPrint('📊 Using cached balance sheet');
      return;
    }

    _isLoadingBalanceSheet = true;
    _balanceSheetError = null;
    notifyListeners();

    try {
      final result = await _service.getBalanceSheet(
        companyId: companyId,
        asOfDate: asOfDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        excludedEntryTypes: excludedEntryTypes,
      );

      if (result['success'] == true) {
        _balanceSheet = result;
        _balanceSheetError = null;
      } else {
        _balanceSheetError = result['error'] ?? 'فشل تحميل الميزانية العمومية';
        _balanceSheet = null;
      }
    } catch (e) {
      _balanceSheetError = e.toString();
      _balanceSheet = null;
    } finally {
      _isLoadingBalanceSheet = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 التدفقات النقدية
  // ============================================================
  Future<void> loadCashFlow({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    List<String>? excludedEntryTypes,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasCashFlow) {
      debugPrint('📊 Using cached cash flow');
      return;
    }

    _isLoadingCashFlow = true;
    _cashFlowError = null;
    notifyListeners();

    try {
      final result = await _service.getCashFlow(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        excludedEntryTypes: excludedEntryTypes,
      );

      if (result['success'] == true) {
        _cashFlow = result;
        _cashFlowError = null;
      } else {
        _cashFlowError = result['error'] ?? 'فشل تحميل التدفقات النقدية';
        _cashFlow = null;
      }
    } catch (e) {
      _cashFlowError = e.toString();
      _cashFlow = null;
    } finally {
      _isLoadingCashFlow = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 جميع التقارير دفعة واحدة
  // ============================================================
  Future<void> loadFullReports({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasFullReports) {
      debugPrint('📊 Using cached full reports');
      return;
    }

    _isLoadingFullReports = true;
    _fullReportsError = null;
    notifyListeners();

    try {
      final result = await _service.getFullFinancialReports(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      if (result['success'] == true) {
        _fullReports = result;
        _fullReportsError = null;
      } else {
        _fullReportsError = result['error'] ?? 'فشل تحميل التقارير الكاملة';
        _fullReports = null;
      }
    } catch (e) {
      _fullReportsError = e.toString();
      _fullReports = null;
    } finally {
      _isLoadingFullReports = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================
  void clearCache() {
    _trialBalance = null;
    _incomeStatement = null;
    _balanceSheet = null;
    _cashFlow = null;
    _fullReports = null;
    _trialBalanceError = null;
    _incomeStatementError = null;
    _balanceSheetError = null;
    _cashFlowError = null;
    _fullReportsError = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث جميع التقارير
  // ============================================================
  Future<void> refreshAll({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    await Future.wait([
      loadTrialBalance(
        companyId: companyId,
        asOfDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
      loadIncomeStatement(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
      loadBalanceSheet(
        companyId: companyId,
        asOfDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
      loadCashFlow(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
      loadFullReports(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
    ]);
  }
}