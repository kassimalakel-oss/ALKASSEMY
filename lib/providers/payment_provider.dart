// lib/providers/payment_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/payment_service.dart';
import '../models/payment_model.dart';

class PaymentProvider extends ChangeNotifier {
  final PaymentService _service = PaymentService();

  // ✅ بيانات المدفوعات
  List<PaymentModel> _payments = [];
  List<PaymentModel> _filteredPayments = [];
  List<PaymentModel> _partyReceipts = [];
  List<PaymentModel> _partyPayments = [];
  PaymentModel? _selectedPayment;
  Map<String, dynamic> _paymentStats = {};
  Map<String, dynamic> _dailySummary = {};
  Map<String, dynamic> _statsByCashBox = {};

  // ✅ قوائم الفواتير غير المسددة
  List<Map<String, dynamic>> _unpaidInvoices = [];
  List<Map<String, dynamic>> _unpaidPurchases = [];

  // ✅ حالات التحميل
  bool _isLoadingPayments = false;
  bool _isLoadingPaymentDetails = false;
  bool _isLoadingStats = false;
  bool _isLoadingUnpaid = false;

  // ✅ الأخطاء
  String? _paymentsError;
  String? _paymentDetailsError;
  String? _statsError;
  String? _unpaidError;

  // ============================================================
  // Getters - المدفوعات
  // ============================================================

  List<PaymentModel> get payments => _payments;
  List<PaymentModel> get filteredPayments => _filteredPayments;
  List<PaymentModel> get partyReceipts => _partyReceipts;
  List<PaymentModel> get partyPayments => _partyPayments;
  PaymentModel? get selectedPayment => _selectedPayment;

  bool get isLoadingPayments => _isLoadingPayments;
  bool get isLoadingPaymentDetails => _isLoadingPaymentDetails;
  String? get paymentsError => _paymentsError;
  String? get paymentDetailsError => _paymentDetailsError;

  bool get hasPayments => _payments.isNotEmpty;

  // ============================================================
  // Getters - الإحصائيات
  // ============================================================

  Map<String, dynamic> get paymentStats => _paymentStats;
  Map<String, dynamic> get dailySummary => _dailySummary;
  Map<String, dynamic> get statsByCashBox => _statsByCashBox;

  bool get isLoadingStats => _isLoadingStats;
  String? get statsError => _statsError;

  // ============================================================
  // Getters - الفواتير غير المسددة
  // ============================================================

  List<Map<String, dynamic>> get unpaidInvoices => _unpaidInvoices;
  List<Map<String, dynamic>> get unpaidPurchases => _unpaidPurchases;

  bool get isLoadingUnpaid => _isLoadingUnpaid;
  String? get unpaidError => _unpaidError;

  // ============================================================
  // 📋 جلب المدفوعات
  // ============================================================

  /// جلب جميع المدفوعات
  Future<void> loadPayments({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPayments) {
      debugPrint('📦 Using cached payments (${_payments.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _payments = await _service.getPayments(companyId);
      _filteredPayments = _payments;
      _paymentsError = null;
      debugPrint('✅ Loaded ${_payments.length} payments');
    } catch (e) {
      _paymentsError = e.toString();
      _payments = [];
      _filteredPayments = [];
      debugPrint('❌ Error loading payments: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  /// جلب المدفوعات حسب الفرع
  Future<void> loadPaymentsByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPayments) {
      debugPrint('📦 Using cached payments (${_payments.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _payments = await _service.getPaymentsByBranch(
        companyId: companyId,
        branchId: branchId,
        cashBoxId: cashBoxId,
      );
      _filteredPayments = _payments;
      _paymentsError = null;
      debugPrint('✅ Loaded ${_payments.length} payments by branch');
    } catch (e) {
      _paymentsError = e.toString();
      _payments = [];
      _filteredPayments = [];
      debugPrint('❌ Error loading payments by branch: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  /// جلب المدفوعات حسب الصندوق
  Future<void> loadPaymentsByCashBox({
    required String companyId,
    required String cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPayments) {
      debugPrint('📦 Using cached payments (${_payments.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _payments = await _service.getPaymentsByCashBox(
        companyId: companyId,
        cashBoxId: cashBoxId,
      );
      _filteredPayments = _payments;
      _paymentsError = null;
      debugPrint('✅ Loaded ${_payments.length} payments by cash box');
    } catch (e) {
      _paymentsError = e.toString();
      _payments = [];
      _filteredPayments = [];
      debugPrint('❌ Error loading payments by cash box: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  /// جلب المدفوعات حسب نطاق تاريخي
  Future<void> loadPaymentsByDateRange({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPayments) {
      debugPrint('📦 Using cached payments (${_payments.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _payments = await _service.getPaymentsByDateRange(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        cashBoxId: cashBoxId,
      );
      _filteredPayments = _payments;
      _paymentsError = null;
      debugPrint('✅ Loaded ${_payments.length} payments by date range');
    } catch (e) {
      _paymentsError = e.toString();
      _payments = [];
      _filteredPayments = [];
      debugPrint('❌ Error loading payments by date range: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب مدفوعات الجهة
  // ============================================================

  /// جلب سندات قبض الجهة
  Future<void> loadPartyReceipts({
    required String partyId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _partyReceipts.isNotEmpty) {
      debugPrint('📦 Using cached party receipts (${_partyReceipts.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _partyReceipts = await _service.getPartyReceipts(
        partyId,
        cashBoxId: cashBoxId,
      );
      _paymentsError = null;
      debugPrint('✅ Loaded ${_partyReceipts.length} party receipts');
    } catch (e) {
      _paymentsError = e.toString();
      _partyReceipts = [];
      debugPrint('❌ Error loading party receipts: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  /// جلب سندات صرف الجهة
  Future<void> loadPartyPayments({
    required String partyId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _partyPayments.isNotEmpty) {
      debugPrint('📦 Using cached party payments (${_partyPayments.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _partyPayments = await _service.getPartyPayments(
        partyId,
        cashBoxId: cashBoxId,
      );
      _paymentsError = null;
      debugPrint('✅ Loaded ${_partyPayments.length} party payments');
    } catch (e) {
      _paymentsError = e.toString();
      _partyPayments = [];
      debugPrint('❌ Error loading party payments: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب تفاصيل دفعة
  // ============================================================

  /// جلب تفاصيل دفعة بالمعرف
  Future<void> loadPaymentDetails({
    required String paymentId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _selectedPayment != null &&
        _selectedPayment?.id == paymentId) {
      debugPrint('📦 Using cached payment details');
      return;
    }

    _isLoadingPaymentDetails = true;
    _paymentDetailsError = null;
    notifyListeners();

    try {
      _selectedPayment = await _service.getPaymentById(paymentId);
      _paymentDetailsError = null;
      debugPrint(
          '✅ Loaded payment details: ${_selectedPayment?.paymentNumber}');
    } catch (e) {
      _paymentDetailsError = e.toString();
      _selectedPayment = null;
      debugPrint('❌ Error loading payment details: $e');
    } finally {
      _isLoadingPaymentDetails = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 إحصائيات المدفوعات
  // ============================================================

  /// جلب إحصائيات المدفوعات
  Future<void> loadPaymentStats({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _paymentStats.isNotEmpty) {
      debugPrint('📦 Using cached payment stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _paymentStats = await _service.getPaymentStats(companyId);
      _statsError = null;
      debugPrint('✅ Loaded payment stats');
    } catch (e) {
      _statsError = e.toString();
      _paymentStats = {};
      debugPrint('❌ Error loading payment stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب إحصائيات المدفوعات حسب الصندوق
  Future<void> loadPaymentStatsByCashBox({
    required String companyId,
    required String cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _statsByCashBox.isNotEmpty) {
      debugPrint('📦 Using cached stats by cash box');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _statsByCashBox = await _service.getPaymentStatsByCashBox(
        companyId: companyId,
        cashBoxId: cashBoxId,
      );
      _statsError = null;
      debugPrint('✅ Loaded payment stats by cash box');
    } catch (e) {
      _statsError = e.toString();
      _statsByCashBox = {};
      debugPrint('❌ Error loading payment stats by cash box: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب ملخص المدفوعات اليومية
  Future<void> loadDailySummary({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _dailySummary.isNotEmpty) {
      debugPrint('📦 Using cached daily summary');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _dailySummary = await _service.getDailyPaymentSummary(companyId);
      _statsError = null;
      debugPrint('✅ Loaded daily summary');
    } catch (e) {
      _statsError = e.toString();
      _dailySummary = {};
      debugPrint('❌ Error loading daily summary: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 الفواتير غير المسددة
  // ============================================================

  /// جلب فواتير الجهة غير المسددة
  Future<void> loadUnpaidInvoices({
    required String partyId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _unpaidInvoices.isNotEmpty) {
      debugPrint('📦 Using cached unpaid invoices (${_unpaidInvoices.length})');
      return;
    }

    _isLoadingUnpaid = true;
    _unpaidError = null;
    notifyListeners();

    try {
      _unpaidInvoices = await _service.getPartyUnpaidInvoices(
        partyId,
        cashBoxId: cashBoxId,
      );
      _unpaidError = null;
      debugPrint('✅ Loaded ${_unpaidInvoices.length} unpaid invoices');
    } catch (e) {
      _unpaidError = e.toString();
      _unpaidInvoices = [];
      debugPrint('❌ Error loading unpaid invoices: $e');
    } finally {
      _isLoadingUnpaid = false;
      notifyListeners();
    }
  }

  /// جلب فواتير شراء الجهة غير المسددة
  Future<void> loadUnpaidPurchases({
    required String partyId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _unpaidPurchases.isNotEmpty) {
      debugPrint(
          '📦 Using cached unpaid purchases (${_unpaidPurchases.length})');
      return;
    }

    _isLoadingUnpaid = true;
    _unpaidError = null;
    notifyListeners();

    try {
      _unpaidPurchases = await _service.getPartyUnpaidPurchases(
        partyId,
        cashBoxId: cashBoxId,
      );
      _unpaidError = null;
      debugPrint('✅ Loaded ${_unpaidPurchases.length} unpaid purchases');
    } catch (e) {
      _unpaidError = e.toString();
      _unpaidPurchases = [];
      debugPrint('❌ Error loading unpaid purchases: $e');
    } finally {
      _isLoadingUnpaid = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔍 البحث والفلترة
  // ============================================================

  /// البحث في المدفوعات
  List<PaymentModel> searchPayments(String query) {
    if (query.isEmpty) return _payments;
    final q = query.toLowerCase();
    return _payments
        .where((p) =>
            p.paymentNumber.toLowerCase().contains(q) ||
            p.displayPartyName.toLowerCase().contains(q) ||
            (p.referenceNumber?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  /// فلترة المدفوعات حسب النوع
  List<PaymentModel> filterByType(String type) {
    if (type.isEmpty) return _payments;
    return _payments.where((p) => p.paymentType == type).toList();
  }

  /// فلترة المدفوعات حسب طريقة الدفع
  List<PaymentModel> filterByPaymentMethod(String method) {
    if (method.isEmpty) return _payments;
    return _payments.where((p) => p.paymentMethod == method).toList();
  }

  // ============================================================
  // 📋 جلب دفعة من الذاكرة المؤقتة
  // ============================================================

  PaymentModel? getPaymentById(String id) {
    try {
      return _payments.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  PaymentModel? getPaymentByNumber(String number) {
    try {
      return _payments.firstWhere((p) => p.paymentNumber == number);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات سريعة (من الذاكرة المؤقتة)
  // ============================================================

  Map<String, dynamic> getQuickStats() {
    int total = _payments.length;
    int receipts = _payments.where((p) => p.isReceipt).length;
    int payments = _payments.where((p) => p.isPayment).length;

    double totalReceipts = 0;
    double totalPayments = 0;

    for (var p in _payments) {
      if (p.isReceipt) {
        totalReceipts += p.amount;
      } else {
        totalPayments += p.amount;
      }
    }

    return {
      'total': total,
      'receipts': receipts,
      'payments': payments,
      'totalReceipts': totalReceipts,
      'totalPayments': totalPayments,
      'netCashFlow': totalReceipts - totalPayments,
    };
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================

  void clearCache() {
    _payments = [];
    _filteredPayments = [];
    _partyReceipts = [];
    _partyPayments = [];
    _selectedPayment = null;
    _paymentStats = {};
    _dailySummary = {};
    _statsByCashBox = {};
    _unpaidInvoices = [];
    _unpaidPurchases = [];
    _paymentsError = null;
    _paymentDetailsError = null;
    _statsError = null;
    _unpaidError = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث جميع البيانات
  // ============================================================

  Future<void> refreshAll({
    required String companyId,
    String? cashBoxId,
  }) async {
    await Future.wait([
      loadPayments(
        companyId: companyId,
        forceRefresh: true,
      ),
      loadPaymentStats(
        companyId: companyId,
        forceRefresh: true,
      ),
      loadDailySummary(
        companyId: companyId,
        forceRefresh: true,
      ),
      if (cashBoxId != null)
        loadPaymentsByCashBox(
          companyId: companyId,
          cashBoxId: cashBoxId,
          forceRefresh: true,
        ),
    ]);
  }

  // ============================================================
  // ✅ التحقق من وجود بيانات
  // ============================================================

  bool hasDataForCompany(String companyId) {
    return _payments.isNotEmpty && _payments.first.companyId == companyId;
  }
}
