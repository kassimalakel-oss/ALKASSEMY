// lib/providers/voucher_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/voucher_service.dart';
import '../models/receipt_voucher_model.dart';
import '../models/payment_voucher_model.dart';

class VoucherProvider extends ChangeNotifier {
  final VoucherService _service = VoucherService();

  // ✅ بيانات سندات القبض
  List<ReceiptVoucherModel> _receiptVouchers = [];
  List<ReceiptVoucherModel> _filteredReceiptVouchers = [];
  Map<String, dynamic>? _selectedReceiptVoucher;
  Map<String, dynamic> _receiptStats = {};

  // ✅ بيانات سندات الصرف
  List<PaymentVoucherModel> _paymentVouchers = [];
  List<PaymentVoucherModel> _filteredPaymentVouchers = [];
  Map<String, dynamic>? _selectedPaymentVoucher;
  Map<String, dynamic> _paymentStats = {};

  // ✅ حالات التحميل
  bool _isLoadingReceipts = false;
  bool _isLoadingPayments = false;
  bool _isLoadingReceiptDetails = false;
  bool _isLoadingPaymentDetails = false;
  bool _isLoadingStats = false;

  // ✅ الأخطاء
  String? _receiptsError;
  String? _paymentsError;
  String? _receiptDetailsError;
  String? _paymentDetailsError;
  String? _statsError;

  // ============================================================
  // Getters - سندات القبض
  // ============================================================

  List<ReceiptVoucherModel> get receiptVouchers => _receiptVouchers;
  List<ReceiptVoucherModel> get filteredReceiptVouchers =>
      _filteredReceiptVouchers;
  Map<String, dynamic>? get selectedReceiptVoucher => _selectedReceiptVoucher;
  Map<String, dynamic> get receiptStats => _receiptStats;

  bool get isLoadingReceipts => _isLoadingReceipts;
  bool get isLoadingReceiptDetails => _isLoadingReceiptDetails;
  String? get receiptsError => _receiptsError;
  String? get receiptDetailsError => _receiptDetailsError;

  bool get hasReceipts => _receiptVouchers.isNotEmpty;

  // ============================================================
  // Getters - سندات الصرف
  // ============================================================

  List<PaymentVoucherModel> get paymentVouchers => _paymentVouchers;
  List<PaymentVoucherModel> get filteredPaymentVouchers =>
      _filteredPaymentVouchers;
  Map<String, dynamic>? get selectedPaymentVoucher => _selectedPaymentVoucher;
  Map<String, dynamic> get paymentStats => _paymentStats;

  bool get isLoadingPayments => _isLoadingPayments;
  bool get isLoadingPaymentDetails => _isLoadingPaymentDetails;
  String? get paymentsError => _paymentsError;
  String? get paymentDetailsError => _paymentDetailsError;

  bool get hasPayments => _paymentVouchers.isNotEmpty;

  // ============================================================
  // Getters - مشتركة
  // ============================================================

  bool get isLoadingStats => _isLoadingStats;
  String? get statsError => _statsError;

  // ============================================================
  // 📋 جلب سندات القبض
  // ============================================================

  /// جلب جميع سندات القبض
  Future<void> loadReceiptVouchers({
    required String companyId,
    String? cashBoxId,
    String? periodId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasReceipts) {
      debugPrint(
          '📦 Using cached receipt vouchers (${_receiptVouchers.length})');
      return;
    }

    _isLoadingReceipts = true;
    _receiptsError = null;
    notifyListeners();

    try {
      _receiptVouchers = await _service.getReceiptVouchers(
        companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      _filteredReceiptVouchers = _receiptVouchers;
      _receiptsError = null;
      debugPrint('✅ Loaded ${_receiptVouchers.length} receipt vouchers');
    } catch (e) {
      _receiptsError = e.toString();
      _receiptVouchers = [];
      _filteredReceiptVouchers = [];
      debugPrint('❌ Error loading receipt vouchers: $e');
    } finally {
      _isLoadingReceipts = false;
      notifyListeners();
    }
  }

  /// جلب سندات القبض حسب الفرع
  Future<void> loadReceiptVouchersByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
    String? periodId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasReceipts) {
      debugPrint(
          '📦 Using cached receipt vouchers (${_receiptVouchers.length})');
      return;
    }

    _isLoadingReceipts = true;
    _receiptsError = null;
    notifyListeners();

    try {
      _receiptVouchers = await _service.getReceiptVouchersByBranch(
        companyId: companyId,
        branchId: branchId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      _filteredReceiptVouchers = _receiptVouchers;
      _receiptsError = null;
      debugPrint(
          '✅ Loaded ${_receiptVouchers.length} receipt vouchers by branch');
    } catch (e) {
      _receiptsError = e.toString();
      _receiptVouchers = [];
      _filteredReceiptVouchers = [];
      debugPrint('❌ Error loading receipt vouchers by branch: $e');
    } finally {
      _isLoadingReceipts = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب سندات الصرف
  // ============================================================

  /// جلب جميع سندات الصرف
  Future<void> loadPaymentVouchers({
    required String companyId,
    String? cashBoxId,
    String? periodId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPayments) {
      debugPrint(
          '📦 Using cached payment vouchers (${_paymentVouchers.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _paymentVouchers = await _service.getPaymentVouchers(
        companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      _filteredPaymentVouchers = _paymentVouchers;
      _paymentsError = null;
      debugPrint('✅ Loaded ${_paymentVouchers.length} payment vouchers');
    } catch (e) {
      _paymentsError = e.toString();
      _paymentVouchers = [];
      _filteredPaymentVouchers = [];
      debugPrint('❌ Error loading payment vouchers: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  /// جلب سندات الصرف حسب الفرع
  Future<void> loadPaymentVouchersByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
    String? periodId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasPayments) {
      debugPrint(
          '📦 Using cached payment vouchers (${_paymentVouchers.length})');
      return;
    }

    _isLoadingPayments = true;
    _paymentsError = null;
    notifyListeners();

    try {
      _paymentVouchers = await _service.getPaymentVouchersByBranch(
        companyId: companyId,
        branchId: branchId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      _filteredPaymentVouchers = _paymentVouchers;
      _paymentsError = null;
      debugPrint(
          '✅ Loaded ${_paymentVouchers.length} payment vouchers by branch');
    } catch (e) {
      _paymentsError = e.toString();
      _paymentVouchers = [];
      _filteredPaymentVouchers = [];
      debugPrint('❌ Error loading payment vouchers by branch: $e');
    } finally {
      _isLoadingPayments = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب تفاصيل السندات
  // ============================================================

  /// جلب تفاصيل سند قبض مع رصيد الجهة
  Future<void> loadReceiptVoucherDetails({
    required String voucherId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _selectedReceiptVoucher != null &&
        _selectedReceiptVoucher?['voucher']?.id == voucherId) {
      debugPrint('📦 Using cached receipt voucher details');
      return;
    }

    _isLoadingReceiptDetails = true;
    _receiptDetailsError = null;
    notifyListeners();

    try {
      _selectedReceiptVoucher =
          await _service.getReceiptVoucherWithBalance(voucherId);
      _receiptDetailsError = null;
      debugPrint(
          '✅ Loaded receipt voucher details: ${_selectedReceiptVoucher?['voucher']?.voucherNumber}');
    } catch (e) {
      _receiptDetailsError = e.toString();
      _selectedReceiptVoucher = null;
      debugPrint('❌ Error loading receipt voucher details: $e');
    } finally {
      _isLoadingReceiptDetails = false;
      notifyListeners();
    }
  }

  /// جلب تفاصيل سند صرف مع رصيد الجهة
  Future<void> loadPaymentVoucherDetails({
    required String voucherId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _selectedPaymentVoucher != null &&
        _selectedPaymentVoucher?['voucher']?.id == voucherId) {
      debugPrint('📦 Using cached payment voucher details');
      return;
    }

    _isLoadingPaymentDetails = true;
    _paymentDetailsError = null;
    notifyListeners();

    try {
      _selectedPaymentVoucher =
          await _service.getPaymentVoucherWithBalance(voucherId);
      _paymentDetailsError = null;
      debugPrint(
          '✅ Loaded payment voucher details: ${_selectedPaymentVoucher?['voucher']?.voucherNumber}');
    } catch (e) {
      _paymentDetailsError = e.toString();
      _selectedPaymentVoucher = null;
      debugPrint('❌ Error loading payment voucher details: $e');
    } finally {
      _isLoadingPaymentDetails = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 إحصائيات السندات
  // ============================================================

  /// جلب إحصائيات سندات القبض
  Future<void> loadReceiptStats({
    required String companyId,
    String? cashBoxId,
    String? periodId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _receiptStats.isNotEmpty) {
      debugPrint('📦 Using cached receipt stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _receiptStats = await _service.getReceiptVouchersStats(
        companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      _statsError = null;
      debugPrint('✅ Loaded receipt stats');
    } catch (e) {
      _statsError = e.toString();
      _receiptStats = {};
      debugPrint('❌ Error loading receipt stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب إحصائيات سندات الصرف
  Future<void> loadPaymentStats({
    required String companyId,
    String? cashBoxId,
    String? periodId,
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
      _paymentStats = await _service.getPaymentVouchersStats(
        companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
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

  // ============================================================
  // 🔍 البحث والفلترة
  // ============================================================

  /// البحث في سندات القبض
  List<ReceiptVoucherModel> searchReceiptVouchers(String query) {
    if (query.isEmpty) return _receiptVouchers;
    final q = query.toLowerCase();
    return _receiptVouchers
        .where((v) =>
            v.voucherNumber.toLowerCase().contains(q) ||
            (v.partyName?.toLowerCase().contains(q) ?? false) ||
            (v.referenceNumber?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  /// البحث في سندات الصرف
  List<PaymentVoucherModel> searchPaymentVouchers(String query) {
    if (query.isEmpty) return _paymentVouchers;
    final q = query.toLowerCase();
    return _paymentVouchers
        .where((v) =>
            v.voucherNumber.toLowerCase().contains(q) ||
            (v.partyName?.toLowerCase().contains(q) ?? false) ||
            (v.referenceNumber?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  /// فلترة سندات القبض حسب الحالة
  List<ReceiptVoucherModel> filterReceiptsByStatus(String status) {
    if (status.isEmpty) return _receiptVouchers;
    return _receiptVouchers.where((v) => v.status == status).toList();
  }

  /// فلترة سندات الصرف حسب الحالة
  List<PaymentVoucherModel> filterPaymentsByStatus(String status) {
    if (status.isEmpty) return _paymentVouchers;
    return _paymentVouchers.where((v) => v.status == status).toList();
  }

  // ============================================================
  // 📋 جلب سند من الذاكرة المؤقتة
  // ============================================================

  ReceiptVoucherModel? getReceiptVoucherById(String id) {
    try {
      return _receiptVouchers.firstWhere((v) => v.id == id);
    } catch (_) {
      return null;
    }
  }

  PaymentVoucherModel? getPaymentVoucherById(String id) {
    try {
      return _paymentVouchers.firstWhere((v) => v.id == id);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات سريعة (من الذاكرة المؤقتة)
  // ============================================================

  Map<String, dynamic> getReceiptQuickStats() {
    int total = _receiptVouchers.length;
    int posted = _receiptVouchers.where((v) => v.isPosted).length;
    int draft = _receiptVouchers.where((v) => v.isDraft).length;
    int cancelled = _receiptVouchers.where((v) => v.isCancelled).length;

    double totalAmount = 0;
    for (var v in _receiptVouchers) {
      totalAmount += v.amount;
    }

    return {
      'total': total,
      'posted': posted,
      'draft': draft,
      'cancelled': cancelled,
      'totalAmount': totalAmount,
    };
  }

  Map<String, dynamic> getPaymentQuickStats() {
    int total = _paymentVouchers.length;
    int posted = _paymentVouchers.where((v) => v.isPosted).length;
    int draft = _paymentVouchers.where((v) => v.isDraft).length;
    int cancelled = _paymentVouchers.where((v) => v.isCancelled).length;

    double totalAmount = 0;
    for (var v in _paymentVouchers) {
      totalAmount += v.amount;
    }

    return {
      'total': total,
      'posted': posted,
      'draft': draft,
      'cancelled': cancelled,
      'totalAmount': totalAmount,
    };
  }

  // ============================================================
  // ✨ إنشاء سندات جديدة (إضافة)
  // ============================================================

  /// إنشاء سند قبض جديد
  Future<ReceiptVoucherModel?> createReceiptVoucher({
    required DateTime date,
    required String branchId,
    required String? partyId,
    required String? partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    required String companyId,
    required String userId,
    String currency = 'YER',
    double exchangeRate = 1.0,
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      final voucher = await _service.createReceiptVoucher(
        date: date,
        branchId: branchId,
        partyId: partyId,
        partyName: partyName,
        amount: amount,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currency: currency,
        exchangeRate: exchangeRate,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );

      if (voucher != null) {
        // ✅ تحديث القائمة المحلية بعد الإضافة
        _receiptVouchers.insert(0, voucher);
        _filteredReceiptVouchers = _receiptVouchers;
        notifyListeners();
        debugPrint('✅ Receipt voucher created: ${voucher.voucherNumber}');
      }

      return voucher;
    } catch (e) {
      debugPrint('❌ Error creating receipt voucher: $e');
      return null;
    }
  }

  /// إنشاء سند صرف جديد
  Future<PaymentVoucherModel?> createPaymentVoucher({
    required DateTime date,
    required String branchId,
    required String? partyId,
    required String? partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    required String companyId,
    required String userId,
    String currency = 'YER',
    double exchangeRate = 1.0,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
  }) async {
    try {
      final voucher = await _service.createPaymentVoucher(
        date: date,
        branchId: branchId,
        partyId: partyId,
        partyName: partyName,
        amount: amount,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currency: currency,
        exchangeRate: exchangeRate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        costCenterId: costCenterId,
      );

      if (voucher != null) {
        // ✅ تحديث القائمة المحلية بعد الإضافة
        _paymentVouchers.insert(0, voucher);
        _filteredPaymentVouchers = _paymentVouchers;
        notifyListeners();
        debugPrint('✅ Payment voucher created: ${voucher.voucherNumber}');
      }

      return voucher;
    } catch (e) {
      debugPrint('❌ Error creating payment voucher: $e');
      return null;
    }
  }

  // ============================================================
  // ✏️ تحديث سندات (تعديل)
  // ============================================================

  /// تحديث سند قبض
  Future<bool> updateReceiptVoucher({
    required String id,
    required DateTime date,
    required String branchId,
    required String partyId,
    required String partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    String? currency,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
  }) async {
    try {
      final currentIndex = _receiptVouchers.indexWhere((voucher) => voucher.id == id);
      if (currentIndex < 0) {
        debugPrint('❌ Cannot update receipt voucher without its loaded revision: $id');
        return false;
      }
      final expectedVersion = _receiptVouchers[currentIndex].documentVersion;
      final success = await _service.updateReceiptVoucher(
        expectedVersion: expectedVersion,
        id: id,
        date: date,
        branchId: branchId,
        partyId: partyId,
        partyName: partyName,
        amount: amount,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        currency: currency,
        periodId: periodId,
        cashBoxId: cashBoxId,
        costCenterId: costCenterId,
      );

      if (success) {
        // ✅ تحديث السند في القائمة المحلية
        final index = _receiptVouchers.indexWhere((v) => v.id == id);
        if (index != -1) {
          final updatedVoucher = _receiptVouchers[index].copyWith(
            date: date,
            amount: amount,
            paymentMethod: paymentMethod,
            referenceNumber: referenceNumber,
            bankName: bankName,
            notes: notes,
            currency: currency,
            periodId: periodId,
            cashBoxId: cashBoxId,
            costCenterId: costCenterId,
            updatedAt: DateTime.now(),
          );
          _receiptVouchers[index] = updatedVoucher;
          _filteredReceiptVouchers = _receiptVouchers;
          notifyListeners();
        }
        debugPrint('✅ Receipt voucher updated: $id');
      }

      return success;
    } catch (e) {
      debugPrint('❌ Error updating receipt voucher: $e');
      return false;
    }
  }

  /// تحديث سند صرف
  Future<bool> updatePaymentVoucher({
    required String id,
    required DateTime date,
    required String branchId,
    required String partyId,
    required String partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    String? currency,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
  }) async {
    try {
      final currentIndex = _paymentVouchers.indexWhere((voucher) => voucher.id == id);
      if (currentIndex < 0) {
        debugPrint('❌ Cannot update payment voucher without its loaded revision: $id');
        return false;
      }
      final expectedVersion = _paymentVouchers[currentIndex].documentVersion;
      final success = await _service.updatePaymentVoucher(
        expectedVersion: expectedVersion,
        id: id,
        date: date,
        branchId: branchId,
        partyId: partyId,
        partyName: partyName,
        amount: amount,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        currency: currency,
        periodId: periodId,
        cashBoxId: cashBoxId,
        costCenterId: costCenterId,
      );

      if (success) {
        // ✅ تحديث السند في القائمة المحلية
        final index = _paymentVouchers.indexWhere((v) => v.id == id);
        if (index != -1) {
          final updatedVoucher = _paymentVouchers[index].copyWith(
            date: date,
            amount: amount,
            paymentMethod: paymentMethod,
            referenceNumber: referenceNumber,
            bankName: bankName,
            notes: notes,
            currency: currency,
            periodId: periodId,
            cashBoxId: cashBoxId,
            costCenterId: costCenterId,
            updatedAt: DateTime.now(),
          );
          _paymentVouchers[index] = updatedVoucher;
          _filteredPaymentVouchers = _paymentVouchers;
          notifyListeners();
        }
        debugPrint('✅ Payment voucher updated: $id');
      }

      return success;
    } catch (e) {
      debugPrint('❌ Error updating payment voucher: $e');
      return false;
    }
  }

  // ============================================================
  // 🗑️ حذف السندات
  // ============================================================

  /// حذف سند قبض
  Future<bool> deleteReceiptVoucher(String voucherId) async {
    try {
      final success = await _service.deleteReceiptVoucher(voucherId);
      if (success) {
        _receiptVouchers.removeWhere((v) => v.id == voucherId);
        _filteredReceiptVouchers = _receiptVouchers;
        notifyListeners();
        debugPrint('✅ Receipt voucher deleted: $voucherId');
      }
      return success;
    } catch (e) {
      debugPrint('❌ Error deleting receipt voucher: $e');
      return false;
    }
  }

  /// حذف سند صرف
  Future<bool> deletePaymentVoucher(String voucherId) async {
    try {
      final success = await _service.deletePaymentVoucher(voucherId);
      if (success) {
        _paymentVouchers.removeWhere((v) => v.id == voucherId);
        _filteredPaymentVouchers = _paymentVouchers;
        notifyListeners();
        debugPrint('✅ Payment voucher deleted: $voucherId');
      }
      return success;
    } catch (e) {
      debugPrint('❌ Error deleting payment voucher: $e');
      return false;
    }
  }

  // ============================================================
  // ❌ إلغاء السندات
  // ============================================================

  /// إلغاء سند قبض
  Future<bool> cancelReceiptVoucher(String voucherId) async {
    try {
      final success = await _service.cancelReceiptVoucher(voucherId);
      if (success) {
        // تحديث حالة السند في القائمة المحلية
        final index = _receiptVouchers.indexWhere((v) => v.id == voucherId);
        if (index != -1) {
          _receiptVouchers[index] =
              _receiptVouchers[index].copyWith(status: 'cancelled');
          _filteredReceiptVouchers = _receiptVouchers;
          notifyListeners();
        }
        debugPrint('✅ Receipt voucher cancelled: $voucherId');
      }
      return success;
    } catch (e) {
      debugPrint('❌ Error cancelling receipt voucher: $e');
      return false;
    }
  }

  /// إلغاء سند صرف
  Future<bool> cancelPaymentVoucher(String voucherId) async {
    try {
      final success = await _service.cancelPaymentVoucher(voucherId);
      if (success) {
        final index = _paymentVouchers.indexWhere((v) => v.id == voucherId);
        if (index != -1) {
          _paymentVouchers[index] =
              _paymentVouchers[index].copyWith(status: 'cancelled');
          _filteredPaymentVouchers = _paymentVouchers;
          notifyListeners();
        }
        debugPrint('✅ Payment voucher cancelled: $voucherId');
      }
      return success;
    } catch (e) {
      debugPrint('❌ Error cancelling payment voucher: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ ترحيل السندات (Post)
  // ============================================================

  /// ترحيل سند قبض
  Future<bool> postReceiptVoucher({
    required String voucherId,
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      final success = await _service.postReceiptVoucher(
        voucherId: voucherId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      if (success) {
        final index = _receiptVouchers.indexWhere((v) => v.id == voucherId);
        if (index != -1) {
          _receiptVouchers[index] =
              _receiptVouchers[index].copyWith(status: 'posted');
          _filteredReceiptVouchers = _receiptVouchers;
          notifyListeners();
        }
        debugPrint('✅ Receipt voucher posted: $voucherId');
      }
      return success;
    } catch (e) {
      debugPrint('❌ Error posting receipt voucher: $e');
      return false;
    }
  }

  /// ترحيل سند صرف
  Future<bool> postPaymentVoucher({
    required String voucherId,
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      final success = await _service.postPaymentVoucher(
        voucherId: voucherId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      if (success) {
        final index = _paymentVouchers.indexWhere((v) => v.id == voucherId);
        if (index != -1) {
          _paymentVouchers[index] =
              _paymentVouchers[index].copyWith(status: 'posted');
          _filteredPaymentVouchers = _paymentVouchers;
          notifyListeners();
        }
        debugPrint('✅ Payment voucher posted: $voucherId');
      }
      return success;
    } catch (e) {
      debugPrint('❌ Error posting payment voucher: $e');
      return false;
    }
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================

  void clearCache() {
    _receiptVouchers = [];
    _filteredReceiptVouchers = [];
    _paymentVouchers = [];
    _filteredPaymentVouchers = [];
    _selectedReceiptVoucher = null;
    _selectedPaymentVoucher = null;
    _receiptStats = {};
    _paymentStats = {};
    _receiptsError = null;
    _paymentsError = null;
    _receiptDetailsError = null;
    _paymentDetailsError = null;
    _statsError = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث جميع البيانات
  // ============================================================

  Future<void> refreshAll({
    required String companyId,
    String? cashBoxId,
    String? periodId,
  }) async {
    await Future.wait([
      loadReceiptVouchers(
        companyId: companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
        forceRefresh: true,
      ),
      loadPaymentVouchers(
        companyId: companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
        forceRefresh: true,
      ),
      loadReceiptStats(
        companyId: companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
        forceRefresh: true,
      ),
      loadPaymentStats(
        companyId: companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
        forceRefresh: true,
      ),
    ]);
  }

  // ============================================================
  // ✅ التحقق من وجود بيانات
  // ============================================================

  bool hasDataForCompany(String companyId) {
    return (_receiptVouchers.isNotEmpty &&
            _receiptVouchers.first.companyId == companyId) ||
        (_paymentVouchers.isNotEmpty &&
            _paymentVouchers.first.companyId == companyId);
  }
}
