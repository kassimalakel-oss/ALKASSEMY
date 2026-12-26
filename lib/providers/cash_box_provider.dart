// lib/providers/cash_box_provider.dart
import 'package:material_ui/material_ui.dart';
import '../models/cash_box_model.dart';
import '../models/cash_box_transaction_model.dart'; // ✅ إضافة هذا الاستيراد
import '../services/cash_box_service.dart';
import '../services/cash_box_transaction_service.dart';
import '../services/auth_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CashBoxProvider extends ChangeNotifier {
  final CashBoxService _cashBoxService = CashBoxService();
  final CashBoxTransactionService _transactionService =
      CashBoxTransactionService();

  List<CashBoxModel> _cashBoxes = [];
  List<CashBoxModel> _activeCashBoxes = [];
  CashBoxModel? _selectedCashBox;
  List<CashBoxTransactionModel> _transactions = []; // ✅ الآن يعمل
  bool _isLoading = false;
  String? _error;
  String? _companyId;

  // ============================================================
  // 🔓 Getters
  // ============================================================

  List<CashBoxModel> get cashBoxes => _cashBoxes;
  List<CashBoxModel> get activeCashBoxes => _activeCashBoxes;
  CashBoxModel? get selectedCashBox => _selectedCashBox;
  List<CashBoxTransactionModel> get transactions => _transactions;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasCashBoxes => _cashBoxes.isNotEmpty;
  bool get hasActiveCashBoxes => _activeCashBoxes.isNotEmpty;

  // ============================================================
  // 📥 تحميل البيانات
  // ============================================================

  Future<void> loadCashBoxes({String? branchId}) async {
    if (_companyId == null) {
      await _loadCompanyId();
    }

    if (_companyId == null) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _cashBoxes =
          await _cashBoxService.getCashBoxes(_companyId!, branchId: branchId);
      _activeCashBoxes = await _cashBoxService.getActiveCashBoxes(_companyId!,
          branchId: branchId);

      // تحديد الصندوق الأساسي
      if (_selectedCashBox == null && _activeCashBoxes.isNotEmpty) {
        final defaultBox = _activeCashBoxes.firstWhere(
          (b) => b.isDefault,
          orElse: () => _activeCashBoxes.first,
        );
        _selectedCashBox = defaultBox;
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadTransactions({
    String? cashBoxId,
    DateTime? startDate,
    DateTime? endDate,
    String? transactionSource,
    bool? isReconciled,
  }) async {
    if (_companyId == null) {
      await _loadCompanyId();
    }

    if (_companyId == null) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _transactions = await _transactionService.getTransactions(
        companyId: _companyId!,
        cashBoxId: cashBoxId ?? _selectedCashBox?.id,
        startDate: startDate,
        endDate: endDate,
        transactionSource: transactionSource,
        isReconciled: isReconciled,
      );
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🆕 إنشاء صندوق
  // ============================================================

  Future<bool> createCashBox({
    required String code,
    required String name,
    required String nameAr,
    String boxType = 'main',
    double openingBalance = 0,
    String currencyCode = 'YER',
    String? branchId,
    String? periodId,
    bool isDefault = false,
    String? description,
  }) async {
    if (_companyId == null) {
      await _loadCompanyId();
    }

    if (_companyId == null) return false;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final userId = await _getUserId();
      final result = await _cashBoxService.createCashBox(
        companyId: _companyId!,
        code: code,
        name: name,
        nameAr: nameAr,
        boxType: boxType,
        openingBalance: openingBalance,
        currencyCode: currencyCode,
        branchId: branchId,
        periodId: periodId,
        isDefault: isDefault,
        description: description,
        createdBy: userId,
      );

      if (result != null) {
        await loadCashBoxes(branchId: branchId);
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🔄 تحديث صندوق
  // ============================================================

  Future<bool> updateCashBox(String id, Map<String, dynamic> data) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _cashBoxService.updateCashBox(id, data);
      if (result != null) {
        await loadCashBoxes();
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🗑️ حذف صندوق
  // ============================================================

  Future<bool> deleteCashBox(String id) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final userId = await _getUserId();
      final result = await _cashBoxService.deleteCashBox(id, deletedBy: userId);

      if (result) {
        await loadCashBoxes();
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 💰 إضافة حركة
  // ============================================================

  Future<CashBoxTransactionModel?> addTransaction({
    required String cashBoxId,
    required String transactionType,
    required double amount,
    String? referenceType,
    String? referenceId,
    String? referenceNumber,
    String? description,
    String? periodId,
    String? transactionSource,
    String? journalEntryId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final userId = await _getUserId();
      CashBoxTransactionModel? result;

      switch (transactionType) {
        case 'receipt':
          result = await _transactionService.addReceipt(
            cashBoxId: cashBoxId,
            amount: amount,
            referenceType: referenceType,
            referenceId: referenceId,
            referenceNumber: referenceNumber,
            description: description,
            createdBy: userId,
            periodId: periodId,
            transactionSource: transactionSource,
            journalEntryId: journalEntryId,
          );
          break;
        case 'payment':
          result = await _transactionService.addPayment(
            cashBoxId: cashBoxId,
            amount: amount,
            referenceType: referenceType,
            referenceId: referenceId,
            referenceNumber: referenceNumber,
            description: description,
            createdBy: userId,
            periodId: periodId,
            transactionSource: transactionSource,
            journalEntryId: journalEntryId,
          );
          break;
        default:
          throw Exception('tr_local_d98564'.tr());
      }

      if (result != null) {
        await loadTransactions(cashBoxId: cashBoxId);
        await loadCashBoxes();
        _isLoading = false;
        notifyListeners();
        return result;
      }

      _isLoading = false;
      notifyListeners();
      return null;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  // ============================================================
  // 🔄 تحويل بين صناديق
  // ============================================================

  Future<Map<String, dynamic>> transferBetweenBoxes({
    required String fromBoxId,
    required String toBoxId,
    required double amount,
    String? description,
    String? periodId,
    String? transactionSource,
    String? journalEntryId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final userId = await _getUserId();
      final result = await _transactionService.transferBetweenBoxes(
        fromBoxId: fromBoxId,
        toBoxId: toBoxId,
        amount: amount,
        description: description,
        createdBy: userId,
        periodId: periodId,
        transactionSource: transactionSource,
        journalEntryId: journalEntryId,
      );

      if (result['success'] == true) {
        await loadCashBoxes();
        await loadTransactions(cashBoxId: fromBoxId);
        _isLoading = false;
        notifyListeners();
        return result;
      }

      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // ✅ تسوية حركة
  // ============================================================

  Future<bool> reconcileTransaction({
    required String transactionId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final userId = await _getUserId();
      final result = await _transactionService.reconcileTransaction(
        transactionId: transactionId,
        reconciledBy: userId!,
      );

      if (result) {
        await loadTransactions(cashBoxId: _selectedCashBox?.id);
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🔄 عكس تسوية حركة
  // ============================================================

  Future<bool> unreconcileTransaction(String transactionId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _transactionService.unreconcileTransaction(
        transactionId,
      );

      if (result) {
        await loadTransactions(cashBoxId: _selectedCashBox?.id);
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🗑️ حذف حركة
  // ============================================================

  Future<bool> deleteTransaction(String transactionId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _transactionService.deleteTransaction(
        transactionId,
      );

      if (result) {
        await loadTransactions(cashBoxId: _selectedCashBox?.id);
        await loadCashBoxes();
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🔒 إغلاق صندوق
  // ============================================================

  Future<bool> closeCashBox(String id) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final userId = await _getUserId();
      final result = await _cashBoxService.closeCashBox(id, closedBy: userId);

      if (result) {
        await loadCashBoxes();
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🔓 فتح صندوق
  // ============================================================

  Future<bool> reopenCashBox(String id) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _cashBoxService.reopenCashBox(id);

      if (result) {
        await loadCashBoxes();
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 📊 إحصائيات
  // ============================================================

  Future<Map<String, dynamic>> getStats() async {
    if (_companyId == null) {
      await _loadCompanyId();
    }

    if (_companyId == null) return {};

    return await _cashBoxService.getCashBoxStats(_companyId!);
  }

  // ============================================================
  // 🔧 دوال مساعدة
  // ============================================================

  Future<void> _loadCompanyId() async {
    try {
      final authService = AuthService();
      _companyId = await authService.getCurrentCompanyId();
    } catch (e) {
      debugPrint('❌ Error loading company id: $e');
    }
  }

  Future<String?> _getUserId() async {
    try {
      final authService = AuthService();
      return authService.currentUser?.id;
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 🧹 تنظيف
  // ============================================================

  void clear() {
    _cashBoxes = [];
    _activeCashBoxes = [];
    _selectedCashBox = null;
    _transactions = [];
    _isLoading = false;
    _error = null;
    _companyId = null;
    notifyListeners();
  }
}
