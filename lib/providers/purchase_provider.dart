// lib/providers/purchase_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/purchase_service.dart';
import '../models/purchase_model.dart';
import '../models/purchase_item_model.dart';

import 'package:easy_localization/easy_localization.dart';
class PurchaseProvider extends ChangeNotifier {
  final PurchaseService _service = PurchaseService();

  // ✅ بيانات فواتير الشراء
  List<PurchaseModel> _purchases = [];
  List<PurchaseModel> _filteredPurchases = [];
  List<PurchaseItemModel> _purchaseItems = [];
  PurchaseModel? _selectedPurchase;
  Map<String, dynamic> _purchasesStats = {};

  // ✅ حالات التحميل
  bool _isLoadingPurchases = false;
  bool _isLoadingPurchaseDetails = false;
  bool _isLoadingStats = false;

  // ✅ الأخطاء
  String? _purchasesError;
  String? _purchaseDetailsError;
  String? _statsError;

  // ============================================================
  // Getters - فواتير الشراء
  // ============================================================

  List<PurchaseModel> get purchases => _purchases;
  List<PurchaseModel> get filteredPurchases => _filteredPurchases;
  PurchaseModel? get selectedPurchase => _selectedPurchase;
  List<PurchaseItemModel> get purchaseItems => _purchaseItems;

  bool get isLoadingPurchases => _isLoadingPurchases;
  bool get isLoadingPurchaseDetails => _isLoadingPurchaseDetails;
  String? get purchasesError => _purchasesError;
  String? get purchaseDetailsError => _purchaseDetailsError;

  bool get hasPurchases => _purchases.isNotEmpty;
  bool get hasPurchaseItems => _purchaseItems.isNotEmpty;

  // ============================================================
  // Getters - الإحصائيات
  // ============================================================

  Map<String, dynamic> get purchasesStats => _purchasesStats;
  bool get isLoadingStats => _isLoadingStats;
  String? get statsError => _statsError;

  // ============================================================
  // 📋 جلب فواتير الشراء
  // ============================================================

  /// جلب جميع فواتير الشراء
  Future<void> loadPurchases({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPurchases) {
      debugPrint('📦 Using cached purchases (${_purchases.length})');
      return;
    }

    _isLoadingPurchases = true;
    _purchasesError = null;
    notifyListeners();

    try {
      _purchases = await _service.getPurchases(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredPurchases = _purchases;
      _purchasesError = null;
      debugPrint('✅ Loaded ${_purchases.length} purchases');
    } catch (e) {
      _purchasesError = e.toString();
      _purchases = [];
      _filteredPurchases = [];
      debugPrint('❌ Error loading purchases: $e');
    } finally {
      _isLoadingPurchases = false;
      notifyListeners();
    }
  }

  /// جلب فواتير الشراء حسب الفترة
  Future<void> loadPurchasesByPeriod({
    required String companyId,
    required String periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPurchases) {
      debugPrint('📦 Using cached purchases (${_purchases.length})');
      return;
    }

    _isLoadingPurchases = true;
    _purchasesError = null;
    notifyListeners();

    try {
      _purchases = await _service.getPurchasesByPeriod(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredPurchases = _purchases;
      _purchasesError = null;
      debugPrint('✅ Loaded ${_purchases.length} purchases by period');
    } catch (e) {
      _purchasesError = e.toString();
      _purchases = [];
      _filteredPurchases = [];
      debugPrint('❌ Error loading purchases by period: $e');
    } finally {
      _isLoadingPurchases = false;
      notifyListeners();
    }
  }

  /// جلب فواتير الشراء غير المسددة
  Future<void> loadUnpaidPurchases({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPurchases) {
      debugPrint('📦 Using cached unpaid purchases (${_purchases.length})');
      return;
    }

    _isLoadingPurchases = true;
    _purchasesError = null;
    notifyListeners();

    try {
      _purchases = await _service.getUnpaidPurchases(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredPurchases = _purchases;
      _purchasesError = null;
      debugPrint('✅ Loaded ${_purchases.length} unpaid purchases');
    } catch (e) {
      _purchasesError = e.toString();
      _purchases = [];
      _filteredPurchases = [];
      debugPrint('❌ Error loading unpaid purchases: $e');
    } finally {
      _isLoadingPurchases = false;
      notifyListeners();
    }
  }

  /// جلب فواتير الشراء حسب الفرع
  Future<void> loadPurchasesByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPurchases) {
      debugPrint('📦 Using cached branch purchases (${_purchases.length})');
      return;
    }

    _isLoadingPurchases = true;
    _purchasesError = null;
    notifyListeners();

    try {
      _purchases = await _service.getPurchasesByBranch(
        companyId: companyId,
        branchId: branchId,
        cashBoxId: cashBoxId,
      );
      _filteredPurchases = _purchases;
      _purchasesError = null;
      debugPrint('✅ Loaded ${_purchases.length} branch purchases');
    } catch (e) {
      _purchasesError = e.toString();
      _purchases = [];
      _filteredPurchases = [];
      debugPrint('❌ Error loading branch purchases: $e');
    } finally {
      _isLoadingPurchases = false;
      notifyListeners();
    }
  }

  /// جلب فواتير الشراء حسب الجهة
  Future<void> loadPurchasesByParty({
    required String companyId,
    required String partyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPurchases) {
      debugPrint('📦 Using cached party purchases (${_purchases.length})');
      return;
    }

    _isLoadingPurchases = true;
    _purchasesError = null;
    notifyListeners();

    try {
      _purchases = await _service.getPurchasesByParty(
        companyId: companyId,
        partyId: partyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredPurchases = _purchases;
      _purchasesError = null;
      debugPrint('✅ Loaded ${_purchases.length} party purchases');
    } catch (e) {
      _purchasesError = e.toString();
      _purchases = [];
      _filteredPurchases = [];
      debugPrint('❌ Error loading party purchases: $e');
    } finally {
      _isLoadingPurchases = false;
      notifyListeners();
    }
  }

  /// جلب فواتير الشراء حسب نطاق تاريخي
  Future<void> loadPurchasesByDateRange({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPurchases) {
      debugPrint('📦 Using cached date range purchases (${_purchases.length})');
      return;
    }

    _isLoadingPurchases = true;
    _purchasesError = null;
    notifyListeners();

    try {
      _purchases = await _service.getPurchasesByDateRange(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _filteredPurchases = _purchases;
      _purchasesError = null;
      debugPrint('✅ Loaded ${_purchases.length} purchases by date range');
    } catch (e) {
      _purchasesError = e.toString();
      _purchases = [];
      _filteredPurchases = [];
      debugPrint('❌ Error loading purchases by date range: $e');
    } finally {
      _isLoadingPurchases = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب تفاصيل فاتورة شراء
  // ============================================================

  /// جلب فاتورة شراء مع تفاصيلها
  Future<void> loadPurchaseDetails({
    required String purchaseId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _selectedPurchase != null &&
        _selectedPurchase?.id == purchaseId) {
      debugPrint('📦 Using cached purchase details');
      return;
    }

    _isLoadingPurchaseDetails = true;
    _purchaseDetailsError = null;
    notifyListeners();

    try {
      _selectedPurchase = await _service.getPurchaseWithDetails(
        purchaseId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      if (_selectedPurchase != null) {
        _purchaseItems = await _service.getPurchaseItems(purchaseId);
        _purchaseDetailsError = null;
        debugPrint(
            '✅ Loaded purchase details for: ${_selectedPurchase?.purchaseNumber}');
      } else {
        _purchaseDetailsError = 'invoice_not_found'.tr();
        _purchaseItems = [];
      }
    } catch (e) {
      _purchaseDetailsError = e.toString();
      _selectedPurchase = null;
      _purchaseItems = [];
      debugPrint('❌ Error loading purchase details: $e');
    } finally {
      _isLoadingPurchaseDetails = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 إحصائيات المشتريات
  // ============================================================

  /// جلب إحصائيات المشتريات
  Future<void> loadPurchasesStats({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _purchasesStats.isNotEmpty) {
      debugPrint('📦 Using cached purchases stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _purchasesStats = await _service.getPurchasesStats(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      _statsError = null;
      debugPrint('✅ Loaded purchases stats');
    } catch (e) {
      _statsError = e.toString();
      _purchasesStats = {};
      debugPrint('❌ Error loading purchases stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب إحصائيات المشتريات حسب الصندوق
  Future<void> loadPurchasesStatsByCashBox({
    required String companyId,
    required String cashBoxId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _purchasesStats.isNotEmpty) {
      debugPrint('📦 Using cached cash box purchases stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _purchasesStats = await _service.getPurchasesStatsByCashBox(
        companyId: companyId,
        cashBoxId: cashBoxId,
      );
      _statsError = null;
      debugPrint('✅ Loaded cash box purchases stats');
    } catch (e) {
      _statsError = e.toString();
      _purchasesStats = {};
      debugPrint('❌ Error loading cash box purchases stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔍 البحث والفلترة
  // ============================================================

  /// البحث في فواتير الشراء (من الذاكرة المؤقتة)
  List<PurchaseModel> searchPurchases(String query) {
    if (query.isEmpty) return _purchases;
    final q = query.toLowerCase();
    return _purchases
        .where((p) =>
            p.purchaseNumber.toLowerCase().contains(q) ||
            (p.party?.displayName.toLowerCase().contains(q) ?? false) ||
            (p.notes?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  /// فلترة فواتير الشراء حسب الحالة
  List<PurchaseModel> filterByStatus(String status) {
    if (status.isEmpty) return _purchases;
    return _purchases.where((p) => p.status == status).toList();
  }

  /// فلترة فواتير الشراء حسب حالة الدفع
  List<PurchaseModel> filterByPaymentStatus(String paymentStatus) {
    if (paymentStatus.isEmpty) return _purchases;
    return _purchases.where((p) => p.paymentStatus == paymentStatus).toList();
  }

  /// فلترة فواتير الشراء حسب المورد
  List<PurchaseModel> filterBySupplier(String supplierId) {
    if (supplierId.isEmpty) return _purchases;
    return _purchases.where((p) => p.partyId == supplierId).toList();
  }

  // ============================================================
  // 📋 جلب فاتورة شراء من الذاكرة المؤقتة
  // ============================================================

  PurchaseModel? getPurchaseById(String id) {
    try {
      return _purchases.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  PurchaseModel? getPurchaseByNumber(String number) {
    try {
      return _purchases.firstWhere((p) => p.purchaseNumber == number);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات سريعة (من الذاكرة المؤقتة)
  // ============================================================

  Map<String, dynamic> getQuickStats() {
    int total = _purchases.length;
    int paid = _purchases
        .where((p) => p.paymentStatus == PurchaseModel.paymentPaid)
        .length;
    int unpaid = _purchases
        .where((p) => p.paymentStatus == PurchaseModel.paymentUnpaid)
        .length;
    int partial = _purchases
        .where((p) => p.paymentStatus == PurchaseModel.paymentPartial)
        .length;

    double totalAmount = 0;
    double totalPaid = 0;
    double totalRemaining = 0;

    for (var p in _purchases) {
      totalAmount += p.totalAmount;
      totalPaid += p.paidAmount;
      totalRemaining += p.remainingAmount;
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
    _purchases = [];
    _filteredPurchases = [];
    _purchaseItems = [];
    _selectedPurchase = null;
    _purchasesStats = {};
    _purchasesError = null;
    _purchaseDetailsError = null;
    _statsError = null;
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
      loadPurchases(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
      loadPurchasesStats(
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
    return _purchases.isNotEmpty && _purchases.first.companyId == companyId;
  }
}
