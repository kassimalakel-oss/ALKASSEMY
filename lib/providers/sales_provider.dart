// lib/providers/sales_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/sales_service.dart';
import '../models/sales_invoice_model.dart';
import '../models/sales_invoice_item_model.dart';

import 'package:easy_localization/easy_localization.dart';
class SalesProvider extends ChangeNotifier {
  final SalesService _service = SalesService();

  // ✅ بيانات الفواتير
  List<SalesInvoiceModel> _invoices = [];
  List<SalesInvoiceModel> _filteredInvoices = [];
  List<SalesInvoiceItemModel> _invoiceItems = [];
  SalesInvoiceModel? _selectedInvoice;
  Map<String, dynamic> _salesStats = {};
  Map<String, dynamic> _taxReport = {};

  // ✅ حالات التحميل
  bool _isLoadingInvoices = false;
  bool _isLoadingInvoiceDetails = false;
  bool _isLoadingStats = false;
  bool _isLoadingTaxReport = false;

  // ✅ الأخطاء
  String? _invoicesError;
  String? _invoiceDetailsError;
  String? _statsError;
  String? _taxReportError;

  // ============================================================
  // Getters - الفواتير
  // ============================================================

  List<SalesInvoiceModel> get invoices => _invoices;
  List<SalesInvoiceModel> get filteredInvoices => _filteredInvoices;
  SalesInvoiceModel? get selectedInvoice => _selectedInvoice;
  List<SalesInvoiceItemModel> get invoiceItems => _invoiceItems;

  bool get isLoadingInvoices => _isLoadingInvoices;
  bool get isLoadingInvoiceDetails => _isLoadingInvoiceDetails;
  String? get invoicesError => _invoicesError;
  String? get invoiceDetailsError => _invoiceDetailsError;

  bool get hasInvoices => _invoices.isNotEmpty;
  bool get hasInvoiceItems => _invoiceItems.isNotEmpty;

  // ============================================================
  // Getters - الإحصائيات والتقارير
  // ============================================================

  Map<String, dynamic> get salesStats => _salesStats;
  Map<String, dynamic> get taxReport => _taxReport;

  bool get isLoadingStats => _isLoadingStats;
  bool get isLoadingTaxReport => _isLoadingTaxReport;
  String? get statsError => _statsError;
  String? get taxReportError => _taxReportError;

  // ============================================================
  // 📋 جلب فواتير المبيعات
  // ============================================================

  /// جلب جميع فواتير المبيعات
  Future<void> loadSalesInvoices({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasInvoices) {
      debugPrint('📦 Using cached sales invoices (${_invoices.length})');
      return;
    }

    _isLoadingInvoices = true;
    _invoicesError = null;
    notifyListeners();

    try {
      _invoices = await _service.getSalesInvoices(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredInvoices = _invoices;
      _invoicesError = null;
      debugPrint('✅ Loaded ${_invoices.length} sales invoices');
    } catch (e) {
      _invoicesError = e.toString();
      _invoices = [];
      _filteredInvoices = [];
      debugPrint('❌ Error loading sales invoices: $e');
    } finally {
      _isLoadingInvoices = false;
      notifyListeners();
    }
  }

  /// جلب فواتير المبيعات حسب الفترة
  Future<void> loadSalesInvoicesByPeriod({
    required String companyId,
    required String periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasInvoices) {
      debugPrint('📦 Using cached sales invoices (${_invoices.length})');
      return;
    }

    _isLoadingInvoices = true;
    _invoicesError = null;
    notifyListeners();

    try {
      _invoices = await _service.getSalesInvoicesByPeriod(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredInvoices = _invoices;
      _invoicesError = null;
      debugPrint('✅ Loaded ${_invoices.length} sales invoices by period');
    } catch (e) {
      _invoicesError = e.toString();
      _invoices = [];
      _filteredInvoices = [];
      debugPrint('❌ Error loading sales invoices by period: $e');
    } finally {
      _isLoadingInvoices = false;
      notifyListeners();
    }
  }

  /// جلب فواتير المبيعات غير المسددة
  Future<void> loadUnpaidSalesInvoices({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasInvoices) {
      debugPrint('📦 Using cached unpaid invoices (${_invoices.length})');
      return;
    }

    _isLoadingInvoices = true;
    _invoicesError = null;
    notifyListeners();

    try {
      _invoices = await _service.getUnpaidSalesInvoices(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredInvoices = _invoices;
      _invoicesError = null;
      debugPrint('✅ Loaded ${_invoices.length} unpaid sales invoices');
    } catch (e) {
      _invoicesError = e.toString();
      _invoices = [];
      _filteredInvoices = [];
      debugPrint('❌ Error loading unpaid sales invoices: $e');
    } finally {
      _isLoadingInvoices = false;
      notifyListeners();
    }
  }

  /// جلب فواتير المبيعات حسب الفرع
  Future<void> loadSalesInvoicesByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasInvoices) {
      debugPrint('📦 Using cached branch invoices (${_invoices.length})');
      return;
    }

    _isLoadingInvoices = true;
    _invoicesError = null;
    notifyListeners();

    try {
      _invoices = await _service.getSalesInvoicesByBranch(
        companyId: companyId,
        branchId: branchId,
        cashBoxId: cashBoxId,
      );
      _filteredInvoices = _invoices;
      _invoicesError = null;
      debugPrint('✅ Loaded ${_invoices.length} branch sales invoices');
    } catch (e) {
      _invoicesError = e.toString();
      _invoices = [];
      _filteredInvoices = [];
      debugPrint('❌ Error loading branch sales invoices: $e');
    } finally {
      _isLoadingInvoices = false;
      notifyListeners();
    }
  }

  /// جلب فواتير المبيعات حسب الجهة
  Future<void> loadInvoicesByParty({
    required String companyId,
    required String partyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasInvoices) {
      debugPrint('📦 Using cached party invoices (${_invoices.length})');
      return;
    }

    _isLoadingInvoices = true;
    _invoicesError = null;
    notifyListeners();

    try {
      _invoices = await _service.getInvoicesByParty(
        companyId: companyId,
        partyId: partyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredInvoices = _invoices;
      _invoicesError = null;
      debugPrint('✅ Loaded ${_invoices.length} party sales invoices');
    } catch (e) {
      _invoicesError = e.toString();
      _invoices = [];
      _filteredInvoices = [];
      debugPrint('❌ Error loading party sales invoices: $e');
    } finally {
      _isLoadingInvoices = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب تفاصيل فاتورة
  // ============================================================

  /// جلب فاتورة مع تفاصيلها
  Future<void> loadInvoiceDetails({
    required String invoiceId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _selectedInvoice != null &&
        _selectedInvoice?.id == invoiceId) {
      debugPrint('📦 Using cached invoice details');
      return;
    }

    _isLoadingInvoiceDetails = true;
    _invoiceDetailsError = null;
    notifyListeners();

    try {
      _selectedInvoice = await _service.getSalesInvoiceWithDetails(
        invoiceId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      if (_selectedInvoice != null) {
        _invoiceItems = await _service.getSalesInvoiceItems(invoiceId);
        _invoiceDetailsError = null;
        debugPrint(
            '✅ Loaded invoice details for: ${_selectedInvoice?.invoiceNumber}');
      } else {
        _invoiceDetailsError = 'invoice_not_found'.tr();
        _invoiceItems = [];
      }
    } catch (e) {
      _invoiceDetailsError = e.toString();
      _selectedInvoice = null;
      _invoiceItems = [];
      debugPrint('❌ Error loading invoice details: $e');
    } finally {
      _isLoadingInvoiceDetails = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 إحصائيات المبيعات
  // ============================================================

  /// جلب إحصائيات المبيعات
  Future<void> loadSalesStats({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _salesStats.isNotEmpty) {
      debugPrint('📦 Using cached sales stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _salesStats = await _service.getSalesStats(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _statsError = null;
      debugPrint('✅ Loaded sales stats');
    } catch (e) {
      _statsError = e.toString();
      _salesStats = {};
      debugPrint('❌ Error loading sales stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب إحصائيات المبيعات حسب الفرع
  Future<void> loadSalesStatsByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _salesStats.isNotEmpty) {
      debugPrint('📦 Using cached branch sales stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _salesStats = await _service.getSalesStatsByBranch(
        companyId: companyId,
        branchId: branchId,
        cashBoxId: cashBoxId,
      );
      _statsError = null;
      debugPrint('✅ Loaded branch sales stats');
    } catch (e) {
      _statsError = e.toString();
      _salesStats = {};
      debugPrint('❌ Error loading branch sales stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب إحصائيات المبيعات حسب الصندوق
  Future<void> loadSalesStatsByCashBox({
    required String companyId,
    required String cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _salesStats.isNotEmpty) {
      debugPrint('📦 Using cached cash box sales stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _salesStats = await _service.getSalesStatsByCashBox(
        companyId: companyId,
        cashBoxId: cashBoxId,
      );
      _statsError = null;
      debugPrint('✅ Loaded cash box sales stats');
    } catch (e) {
      _statsError = e.toString();
      _salesStats = {};
      debugPrint('❌ Error loading cash box sales stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 تقرير الضرائب
  // ============================================================

  /// جلب تقرير الضرائب
  Future<void> loadTaxReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _taxReport.isNotEmpty) {
      debugPrint('📦 Using cached tax report');
      return;
    }

    _isLoadingTaxReport = true;
    _taxReportError = null;
    notifyListeners();

    try {
      _taxReport = await _service.getTaxReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _taxReportError = null;
      debugPrint('✅ Loaded tax report');
    } catch (e) {
      _taxReportError = e.toString();
      _taxReport = {};
      debugPrint('❌ Error loading tax report: $e');
    } finally {
      _isLoadingTaxReport = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔍 البحث والفلترة
  // ============================================================

  /// البحث في الفواتير (من الذاكرة المؤقتة)
  List<SalesInvoiceModel> searchInvoices(String query) {
    if (query.isEmpty) return _invoices;
    final q = query.toLowerCase();
    return _invoices
        .where((inv) =>
            inv.invoiceNumber.toLowerCase().contains(q) ||
            (inv.party?.displayName.toLowerCase().contains(q) ?? false) ||
            (inv.notes?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  /// فلترة الفواتير حسب الحالة
  List<SalesInvoiceModel> filterByStatus(String status) {
    if (status.isEmpty) return _invoices;
    return _invoices.where((inv) => inv.status == status).toList();
  }

  /// فلترة الفواتير حسب حالة الدفع
  List<SalesInvoiceModel> filterByPaymentStatus(String paymentStatus) {
    if (paymentStatus.isEmpty) return _invoices;
    return _invoices
        .where((inv) => inv.paymentStatus == paymentStatus)
        .toList();
  }

  // ============================================================
  // 📋 جلب فاتورة من الذاكرة المؤقتة
  // ============================================================

  SalesInvoiceModel? getInvoiceById(String id) {
    try {
      return _invoices.firstWhere((inv) => inv.id == id);
    } catch (_) {
      return null;
    }
  }

  SalesInvoiceModel? getInvoiceByNumber(String number) {
    try {
      return _invoices.firstWhere((inv) => inv.invoiceNumber == number);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات سريعة (من الذاكرة المؤقتة)
  // ============================================================

  Map<String, dynamic> getQuickStats() {
    int total = _invoices.length;
    int paid = _invoices
        .where((inv) => inv.paymentStatus == SalesInvoiceModel.paymentPaid)
        .length;
    int unpaid = _invoices
        .where((inv) => inv.paymentStatus == SalesInvoiceModel.paymentUnpaid)
        .length;
    int partial = _invoices
        .where((inv) => inv.paymentStatus == SalesInvoiceModel.paymentPartial)
        .length;

    double totalAmount = 0;
    double totalPaid = 0;
    double totalRemaining = 0;

    for (var inv in _invoices) {
      totalAmount += inv.totalAmount;
      totalPaid += inv.paidAmount;
      totalRemaining += inv.remainingAmount;
    }

    return {
      'total': total,
      'paid': paid,
      'unpaid': unpaid,
      'partial': partial,
      'totalAmount': totalAmount,
      'totalPaid': totalPaid,
      'totalRemaining': totalRemaining,
    };
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================

  void clearCache() {
    _invoices = [];
    _filteredInvoices = [];
    _invoiceItems = [];
    _selectedInvoice = null;
    _salesStats = {};
    _taxReport = {};
    _invoicesError = null;
    _invoiceDetailsError = null;
    _statsError = null;
    _taxReportError = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث جميع البيانات
  // ============================================================

  Future<void> refreshAll({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    await Future.wait([
      loadSalesInvoices(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
      loadSalesStats(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
    ]);
  }

  // ============================================================
  // ✅ التحقق من وجود بيانات
  // ============================================================

  bool hasDataForCompany(String companyId) {
    return _invoices.isNotEmpty && _invoices.first.companyId == companyId;
  }
}
