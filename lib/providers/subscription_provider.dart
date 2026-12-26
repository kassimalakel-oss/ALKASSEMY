// lib/providers/subscription_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/subscription_service.dart';
import '../services/wallet_subscription_service.dart';
import '../models/subscription_plan_model.dart';
import '../middleware/subscription_middleware.dart';

class SubscriptionProvider extends ChangeNotifier {
  final SubscriptionService _service = SubscriptionService();
  final WalletSubscriptionService _walletService = WalletSubscriptionService();
  final SubscriptionMiddleware _middleware = SubscriptionMiddleware();

  List<SubscriptionPlanModel> _plans = [];
  Map<String, dynamic>? _currentSubscription;
  List<Map<String, dynamic>> _walletPayments = [];
  bool _isLoading = false;
  String? _error;

  // 🆕 متغيرات المراقبة
  SubscriptionCheckResult? _subscriptionCheck;
  LimitsCheckResult? _limitsCheck;

  // ============================================================
  // Getters
  // ============================================================
  List<SubscriptionPlanModel> get plans => _plans;
  Map<String, dynamic>? get currentSubscription => _currentSubscription;
  List<Map<String, dynamic>> get walletPayments => _walletPayments;

  // 🆕 الدفعات المعلقة
  List<Map<String, dynamic>> get pendingPayments =>
      _walletPayments.where((p) => p['status'] == 'pending').toList();

  // 🆕 الدفعات المقبولة
  List<Map<String, dynamic>> get approvedPayments =>
      _walletPayments.where((p) => p['status'] == 'approved').toList();

  // 🆕 الدفعات المرفوضة
  List<Map<String, dynamic>> get rejectedPayments =>
      _walletPayments.where((p) => p['status'] == 'rejected').toList();

  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasActiveSubscription => _currentSubscription != null;

  // 🆕 Getters للمراقبة
  SubscriptionCheckResult? get subscriptionCheck => _subscriptionCheck;
  LimitsCheckResult? get limitsCheck => _limitsCheck;

  // 🆕 التحقق من إمكانية الوصول
  bool get canAccessSystem {
    if (_subscriptionCheck == null) return true;
    return !_subscriptionCheck!.needsAttention;
  }

  // ============================================================
  // 📋 تحميل الخطط
  // ============================================================
  Future<void> loadPlans() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _plans = await _service.getPlans();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 تحميل الاشتراك الحالي
  // ============================================================
  Future<void> loadCurrentSubscription(String companyId) async {
    try {
      _currentSubscription = await _service.getCurrentSubscription(companyId);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
    }
  }

  // ============================================================
  // 🆕 تحميل طلبات الدفع عبر المحفظة
  // ============================================================
  Future<void> loadWalletPayments(String companyId) async {
    try {
      _walletPayments =
          await _walletService.getCompanyWalletPayments(companyId);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
    }
  }

  // ============================================================
  // 🆕 طلب اشتراك عبر المحفظة (بدلاً من الدفع المباشر)
  // ============================================================
  Future<bool> requestWalletSubscription({
    required String companyId,
    required String planId,
    required String userId,
    required String walletAccountId,
    required String senderName,
    required String senderPhone,
    required String transactionReference,
    String? notes,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _walletService.createWalletSubscriptionRequest(
        companyId: companyId,
        planId: planId,
        userId: userId,
        walletAccountId: walletAccountId,
        amount: await _getPlanPrice(planId),
        senderName: senderName,
        senderPhone: senderPhone,
        transactionReference: transactionReference,
        notes: notes,
      );

      _isLoading = false;
      notifyListeners();

      if (result.success) {
        // تحديث البيانات
        await loadWalletPayments(companyId);
        await loadCurrentSubscription(companyId);
        await checkSubscriptionAndLimits(companyId);
        return true;
      } else {
        _error = result.message;
        return false;
      }
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🆕 بدء الفترة التجريبية
  // ============================================================
  Future<bool> startTrial({
    required String companyId,
    required String planId,
    required String userId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _service.startTrial(
        companyId: companyId,
        planId: planId,
        userId: userId,
      );

      _isLoading = false;
      notifyListeners();

      if (result.success) {
        await loadCurrentSubscription(companyId);
        await checkSubscriptionAndLimits(companyId);
        return true;
      } else {
        _error = result.message;
        return false;
      }
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🆕 تحويل التجربة إلى اشتراك مدفوع
  // ============================================================
  Future<bool> convertTrialToPaid({
    required String companyId,
    required String userId,
    required String walletAccountId,
    required String senderName,
    required String senderPhone,
    required String transactionReference,
    String? notes,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _walletService.convertTrialToPaid(
        companyId: companyId,
        userId: userId,
        walletAccountId: walletAccountId,
        senderName: senderName,
        senderPhone: senderPhone,
        transactionReference: transactionReference,
        notes: notes,
      );

      _isLoading = false;
      notifyListeners();

      if (result.success) {
        await loadWalletPayments(companyId);
        await loadCurrentSubscription(companyId);
        await checkSubscriptionAndLimits(companyId);
        return true;
      } else {
        _error = result.message;
        return false;
      }
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 👑 دوال المشرف
  // ============================================================

  /// جلب جميع طلبات الدفع (للمشرف)
  Future<List<Map<String, dynamic>>> getAllWalletPayments() async {
    try {
      return await _walletService.getAllWalletPayments();
    } catch (e) {
      _error = e.toString();
      return [];
    }
  }

  /// اعتماد طلب دفع (للمشرف)
  Future<WalletActivationResult> approveWalletPayment({
    required String paymentId,
    required String adminId,
    String? notes,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _walletService.approveWalletPayment(
        paymentId: paymentId,
        adminId: adminId,
        notes: notes,
      );

      _isLoading = false;
      notifyListeners();

      if (result.success) {
        // تحديث البيانات
        final companyId = await _getCompanyIdFromPayment(paymentId);
        if (companyId != null) {
          await loadCurrentSubscription(companyId);
          await checkSubscriptionAndLimits(companyId);
          await loadWalletPayments(companyId);
        }
      }

      return WalletActivationResult(
        success: result.success,
        message: result.message,
        subscriptionId: result.subscriptionId,
        paymentId: result.paymentId,
        endDate: result.endDate,
        plan: result.plan,
      );
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return WalletActivationResult(
        success: false,
        message: e.toString(),
      );
    }
  }

  /// رفض طلب دفع (للمشرف)
  Future<bool> rejectWalletPayment({
    required String paymentId,
    required String adminId,
    required String reason,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _walletService.rejectWalletPayment(
        paymentId: paymentId,
        adminId: adminId,
        reason: reason,
      );

      _isLoading = false;
      notifyListeners();

      // تحديث قائمة الدفعات
      final payment = _walletPayments.firstWhere(
        (p) => p['id'] == paymentId,
        orElse: () => {},
      );
      if (payment.isNotEmpty) {
        final companyId = payment['company_id'] as String?;
        if (companyId != null) {
          await loadWalletPayments(companyId);
        }
      }

      return result;
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🔍 فحص الاشتراك والحدود
  // ============================================================
  Future<void> checkSubscriptionAndLimits(String companyId) async {
    if (companyId.isEmpty) return;

    _isLoading = true;
    notifyListeners();

    try {
      _subscriptionCheck = await _middleware.checkSubscription(companyId);
      _limitsCheck = await _middleware.checkLimits(companyId);
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📊 إحصائيات سريعة (للمشرف)
  // ============================================================
  Future<Map<String, dynamic>> getSubscriptionStats() async {
    try {
      return await _service.getSubscriptionStats();
    } catch (e) {
      _error = e.toString();
      return {
        'active_companies': 0,
        'trial_companies': 0,
        'pending_companies': 0,
        'monthly_revenue': 0,
        'total_payments': 0,
      };
    }
  }

  Future<Map<String, dynamic>> getWalletPaymentStats() async {
    try {
      return await _walletService.getWalletPaymentStats();
    } catch (e) {
      _error = e.toString();
      return {
        'total_revenue': 0,
        'pending': 0,
        'approved': 0,
        'rejected': 0,
      };
    }
  }

  // ============================================================
  // 🔍 دوال مساعدة
  // ============================================================

  Future<double> _getPlanPrice(String planId) async {
    try {
      final plan = await _service.getPlanById(planId);
      return (plan?['price'] as num?)?.toDouble() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<String?> _getCompanyIdFromPayment(String paymentId) async {
    try {
      final payment = _walletPayments.firstWhere(
        (p) => p['id'] == paymentId,
        orElse: () => {},
      );
      return payment['company_id'] as String?;
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 🧹 تنظيف
  // ============================================================
  void clear() {
    _plans = [];
    _currentSubscription = null;
    _walletPayments = [];
    _subscriptionCheck = null;
    _limitsCheck = null;
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  // ============================================================
  // 📋 التحقق من صلاحية الاشتراك (للاستخدام السريع)
  // ============================================================
  Future<bool> isSubscriptionValid(String companyId) async {
    try {
      return await _service.isSubscriptionValid(companyId);
    } catch (e) {
      return false;
    }
  }

  Future<bool> isTrialActive(String companyId) async {
    try {
      return await _service.isTrialActive(companyId);
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> getCurrentLimits(String companyId) async {
    try {
      return await _service.getCurrentLimits(companyId);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // ✅ إضافة الدوال المفقودة في SubscriptionService
  // ============================================================

  /// جلب خطة بواسطة المعرف (للاستخدام الداخلي)
  Future<Map<String, dynamic>?> getPlanById(String planId) async {
    try {
      return await _service.getPlanById(planId);
    } catch (e) {
      return null;
    }
  }
}

// ============================================================
// 📦 نماذج النتائج
// ============================================================

class SubscriptionActivationResult {
  final bool success;
  final String message;
  final String? subscriptionId;
  final String? paymentId;
  final DateTime? endDate;
  final SubscriptionPlanModel? plan;

  SubscriptionActivationResult({
    required this.success,
    required this.message,
    this.subscriptionId,
    this.paymentId,
    this.endDate,
    this.plan,
  });
}

/// نتيجة اعتماد الدفع من WalletSubscriptionService
class WalletActivationResult {
  final bool success;
  final String message;
  final String? subscriptionId;
  final String? paymentId;
  final DateTime? endDate;
  final SubscriptionPlanModel? plan;

  WalletActivationResult({
    required this.success,
    required this.message,
    this.subscriptionId,
    this.paymentId,
    this.endDate,
    this.plan,
  });
}
