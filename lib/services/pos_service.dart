// lib/services/pos_service.dart
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/pos_session_model.dart';
import '../models/pos_transaction_model.dart';
import '../models/pos_transaction_item_model.dart';
import '../models/fiscal_period_model.dart';
import '../screens/pos/result.dart';
import '../services/subscription_service.dart';
import 'notification_service.dart';
import 'period_service.dart';
import 'package:flutter/foundation.dart';

import 'package:easy_localization/easy_localization.dart';

enum POSErrorType {
  insufficientStock,
  sessionClosed,
  sessionNotFound,
  sessionAlreadyClosed,
  accountNotFound,
  databaseError,
  invalidData,
  unauthorized,
  duplicate,
  paymentMethodInvalid,
  returnExceedsOriginal,
  costPriceMissing,
  subscriptionExpired,
  accountingError,
  periodClosed,
  periodNotFound,
  unknown,
}

class POSError {
  final POSErrorType type;
  final String message;
  final dynamic details;
  POSError(this.type, this.message, {this.details});
  @override
  String toString() => 'POSError($type): $message';
}

const List<String> allowedPaymentMethods = [
  'cash',
  'bank',
  'card',
  'transfer',
  'wallet'
];

class PosService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();
  final NotificationService _notificationService = NotificationService();
  final SubscriptionService _subscriptionService = SubscriptionService();
  final PeriodService _periodService = PeriodService();

  bool _isLoading = false;
  String? _error;
  PosSessionModel? _currentSession;

  bool get isLoading => _isLoading;
  String? get error => _error;
  PosSessionModel? get currentSession => _currentSession;
  bool get hasOpenSession => _currentSession != null && _currentSession!.isOpen;

  // ============================================================
  // ✅ دالة مساعدة للحصول على رصيد الصندوق
  // ============================================================
  Future<double> getCashBoxBalance(String cashBoxId) async {
    try {
      final result = await _supabase
          .from('cash_box_summary')
          .select('current_balance')
          .eq('id', cashBoxId)
          .maybeSingle();
      return (result?['current_balance'] ?? 0).toDouble();
    } catch (e) {
      debugPrint('❌ Error getting cash box balance: $e');
      return 0;
    }
  }

  // ============================================================
  // 🏦 تسجيل حركة الصندوق (للإبلاغ فقط)
  // ============================================================
  Future<bool> _validateCashBox(String cashBoxId, String companyId) async {
    try {
      final response = await _supabase
          .from('cash_boxes')
          .select('id, is_active, is_closed')
          .eq('id', cashBoxId)
          .eq('company_id', companyId)
          .eq('is_deleted', false)
          .maybeSingle();
      if (response == null) return false;
      if (response['is_active'] != true) return false;
      if (response['is_closed'] == true) return false;
      return true;
    } catch (e) {
      return false;
    }
  }

  bool _isValidUuid(String? value) {
    if (value == null || value.isEmpty) return false;
    final regex = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    return regex.hasMatch(value);
  }

  void _setLoading(bool value) => _isLoading = value;
  void _setError(String? error) => _error = error;
  void _clearError() => _setError(null);

  void _logEvent({
    required String level,
    required String action,
    required String message,
  }) {
    if (kDebugMode) debugPrint('📋 POS [$level] $action: $message');
  }

  Future<Result<bool, POSError>> _checkSubscriptionForPOS(
      String companyId) async {
    try {
      final isValid = await _subscriptionService.isSubscriptionValid(companyId);
      if (!isValid) {
        final isTrial = await _subscriptionService.isTrialActive(companyId);
        if (!isTrial) {
          return Result.failure(POSError(
              POSErrorType.subscriptionExpired, 'tr_local_49140e'.tr()));
        }
      }
      return Result.success(true);
    } catch (e) {
      return Result.success(true);
    }
  }

  Future<double?> getWarehouseAverageCost({
    required String companyId,
    required String productId,
    required String warehouseId,
  }) async {
    try {
      final result = await _supabase.rpc(
        'get_product_warehouse_average_cost',
        params: {
          'p_company_id': companyId,
          'p_product_id': productId,
          'p_warehouse_id': warehouseId,
        },
      );
      if (result is num) return result.toDouble();
      return null;
    } catch (e) {
      debugPrint('Unable to resolve warehouse moving-average cost: $e');
      return null;
    }
  }

  // ============================================================
  // 🔓 فتح جلسة جديدة
  // ============================================================
  Future<Result<PosSessionModel, POSError>> openSession({
    required String companyId,
    required String branchId,
    required String warehouseId,
    required String cashierId,
    double openingBalance = 0,
    String? notes,
    String? cashBoxId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      if (cashBoxId != null) {
        final isValidBox = await _validateCashBox(cashBoxId, companyId);
        if (!isValidBox) {
          _setLoading(false);
          return Result.failure(
              POSError(POSErrorType.invalidData, 'tr_local_826757'.tr()));
        }
      }

      final subCheck = await _checkSubscriptionForPOS(companyId);
      if (subCheck.isFailure) {
        _setLoading(false);
        return Result.failure(subCheck.failureOrThrow);
      }

      final existing = await _supabase
          .from('pos_sessions')
          .select('id')
          .eq('cashier_id', cashierId)
          .eq('company_id', companyId)
          .eq('status', 'open')
          .maybeSingle();
      if (existing != null) {
        _setLoading(false);
        return Result.failure(
            POSError(POSErrorType.duplicate, 'tr_local_ed4afe'.tr()));
      }

      final insertData = <String, dynamic>{
        'company_id': companyId,
        'branch_id': branchId,
        'warehouse_id': warehouseId,
        'cashier_id': cashierId,
        'opening_balance': openingBalance,
        'status': 'open',
        'opened_at': DateTime.now().toIso8601String(),
      };
      if (cashBoxId != null) insertData['cash_box_id'] = cashBoxId;
      if (notes != null && notes.trim().isNotEmpty) {
        insertData['open_notes'] = notes.trim();
      }

      final response = await _supabase
          .from('pos_sessions')
          .insert(insertData)
          .select()
          .single();

      _currentSession = PosSessionModel.fromJson(response);

      _logEvent(
          level: 'info',
          action: 'open_session',
          message: 'تم فتح جلسة ${_currentSession!.sessionNumber}');

      await _notificationService.notifyAllCompanyUsers(
        companyId: companyId,
        type: 'pos_session',
        title: 'lbl_فتح_جلسة_نقطة_بيع'.tr(),
        message: 'تم فتح جلسة رقم ${_currentSession!.sessionNumber}',
        data: {'session_id': _currentSession!.id},
      );

      _setLoading(false);
      return Result.success(_currentSession!);
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return Result.failure(
          POSError(POSErrorType.databaseError, 'فشل فتح الجلسة: $e'));
    }
  }

  // ============================================================
  // 🔒 إغلاق الجلسة
  // ============================================================
  Future<Result<PosSessionModel, POSError>> closeSession({
    required String sessionId,
    required double actualCash,
    required String userId,
    String? notes,
  }) async {
    try {
      _setLoading(true);
      _clearError();
      if (!actualCash.isFinite ||
          actualCash < 0 ||
          _supabase.auth.currentUser?.id != userId) {
        throw StateError('قيمة النقد الفعلي أو هوية منفذ الإغلاق غير صالحة');
      }

      final response = await _supabase.rpc('close_pos_session_v1', params: {
        'p_session_id': sessionId,
        'p_actual_cash': actualCash,
        'p_user_id': userId,
        'p_notes': notes,
      });
      if (response is! Map || response['success'] != true) {
        throw StateError('لم يُعتمد إغلاق جلسة نقاط البيع ذرياً');
      }

      final sessionData = response['session'];
      if (sessionData is! Map) {
        throw StateError('أُغلق الخادم الجلسة دون إعادة لقطة الجلسة المحفوظة');
      }
      final row = Map<String, dynamic>.from(sessionData);
      _currentSession = null;
      final closedSession = PosSessionModel.fromJson(row);
      try {
        await _notificationService.notifyAllCompanyUsers(
          companyId: row['company_id'] as String,
          type: 'pos_session',
          title: 'lbl_إغلاق_جلسة_نقطة_بيع'.tr(),
          message:
              'تم إغلاق جلسة ${row['session_number']} - إجمالي المبيعات: ${(row['total_sales'] ?? 0).toString()} - الفروقات: ${(row['cash_difference'] ?? 0).toString()}',
          data: {
            'session_id': sessionId,
            'session_number': row['session_number'],
            'total_sales': row['total_sales'],
            'cash_difference': row['cash_difference'],
            'closing_journal_entry_id': response['closing_journal_entry_id'],
          },
        );
      } catch (notificationError) {
        debugPrint(
            'POS session closed; notification failed: $notificationError');
      }
      _setLoading(false);
      return Result.success(closedSession);
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return Result.failure(
        POSError(POSErrorType.databaseError, 'فشل إغلاق جلسة POS: $e'),
      );
    }
  }

  Future<Result<Map<String, dynamic>, POSError>> _validateSession({
    required String sessionId,
    required String companyId,
    required String userId,
  }) async {
    final s = await _supabase
        .from('pos_sessions')
        .select('status, company_id, cashier_id')
        .eq('id', sessionId)
        .maybeSingle();
    if (s == null) {
      return Result.failure(
          POSError(POSErrorType.sessionNotFound, 'tr_local_254704'.tr()));
    }
    if (s['status'] != 'open') {
      return Result.failure(
          POSError(POSErrorType.sessionClosed, 'tr_local_07a3ea'.tr()));
    }
    if (s['company_id'] != companyId) {
      return Result.failure(
          POSError(POSErrorType.unauthorized, 'tr_local_834332'.tr()));
    }
    if (s['cashier_id'] != userId) {
      return Result.failure(
          POSError(POSErrorType.unauthorized, 'tr_local_8646d0'.tr()));
    }
    return Result.success(
        {'company_id': s['company_id'], 'cashier_id': s['cashier_id']});
  }

  // ============================================================
  // 🛒 إنشاء حركة بيع
  // ============================================================
  Future<Result<Map<String, dynamic>, POSError>> createTransaction({
    required String sessionId,
    required String companyId,
    required String branchId,
    required String warehouseId,
    required String userId,
    required List<PosTransactionItemModel> items,
    String paymentMethod = 'cash',
    double discountPercent = 0,
    double taxRate = 0,
    String? customerId,
    String? customerName,
    String? periodId,
    String currency = 'YER',
    double exchangeRate = 1.0,
    String? cashBoxId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      if (!_isValidUuid(sessionId) ||
          !_isValidUuid(companyId) ||
          !_isValidUuid(userId)) {
        _setLoading(false);
        return Result.failure(
            POSError(POSErrorType.invalidData, 'tr_local_a1047d'.tr()));
      }

      if (cashBoxId != null) {
        final isValidBox = await _validateCashBox(cashBoxId, companyId);
        if (!isValidBox) {
          _setLoading(false);
          return Result.failure(
              POSError(POSErrorType.invalidData, 'tr_local_826757'.tr()));
        }
      }

      String? finalPeriodId = periodId;
      FiscalPeriodModel? period;

      if (periodId != null) {
        period = await _periodService.getPeriodById(periodId);
        if (period == null || period.isClosed) {
          _setLoading(false);
          return Result.failure(
              POSError(POSErrorType.periodClosed, 'tr_local_a60b62'.tr()));
        }
      } else {
        period =
            await _periodService.getPeriodByDate(companyId, DateTime.now());
        if (period == null || period.isClosed) {
          _setLoading(false);
          return Result.failure(
              POSError(POSErrorType.periodClosed, 'tr_local_c45974'.tr()));
        }
        finalPeriodId = period.id;
      }

      final subCheck = await _checkSubscriptionForPOS(companyId);
      if (subCheck.isFailure) {
        _setLoading(false);
        return Result.failure(subCheck.failureOrThrow);
      }

      if (items.isEmpty) {
        _setLoading(false);
        return Result.failure(
            POSError(POSErrorType.invalidData, 'tr_local_f8b181'.tr()));
      }
      if (!allowedPaymentMethods.contains(paymentMethod)) {
        _setLoading(false);
        return Result.failure(POSError(
            POSErrorType.paymentMethodInvalid, 'tr_local_4f239a'.tr()));
      }

      final v = await _validateSession(
          sessionId: sessionId, companyId: companyId, userId: userId);
      if (v.isFailure) {
        _setLoading(false);
        return Result.failure(v.failureOrThrow);
      }

      double subtotal = items.fold(0, (s, i) => s + (i.unitPrice * i.quantity));
      double discountAmount = subtotal * (discountPercent / 100);
      double taxAmount = (subtotal - discountAmount) * (taxRate / 100);
      double totalAmount = subtotal - discountAmount + taxAmount;

      final txnNumber = 'TXN-${DateTime.now().millisecondsSinceEpoch}';
      final txnResponse =
          await _supabase.rpc('create_pos_transaction_full_v2', params: {
        'p_session_id': sessionId,
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_warehouse_id': warehouseId,
        'p_user_id': userId,
        'p_transaction_number': txnNumber,
        'p_items': items
            .map((item) => {
                  'product_id': item.productId,
                  'product_name': item.productName,
                  'barcode': item.barcode,
                  'quantity': item.quantity,
                  'unit_price': item.unitPrice,
                  'cost_per_unit_base': item.costPerUnit,
                  'discount_percent': item.discountPercent,
                  'discount_amount': item.discountAmount,
                  'tax_rate': item.taxRate,
                  'tax_amount': item.taxAmount,
                  'total': item.total,
                  if (item.selectedUnitId != null) 'selected_unit_id': item.selectedUnitId,
                  if (item.selectedUnitName != null) 'selected_unit_name': item.selectedUnitName,
                  if (item.selectedQuantity != null) 'selected_quantity': item.selectedQuantity,
                  if (item.unitFactorToBase != null) 'unit_factor_to_base': item.unitFactorToBase,
                })
            .toList(),
        'p_payment_method': paymentMethod,
        'p_discount_percent': discountPercent,
        'p_tax_rate': taxRate,
        'p_customer_id': customerId,
        'p_customer_name': customerName,
        'p_period_id': finalPeriodId,
        'p_currency': currency,
        'p_exchange_rate': exchangeRate,
        'p_cash_box_id': cashBoxId,
      }) as Map<String, dynamic>;
      if (txnResponse['success'] != true ||
          txnResponse['transaction_id'] == null) {
        throw StateError(
            'تعذر إنشاء معاملة نقاط البيع ومزامنة المخزون: ${txnResponse['error'] ?? 'unknown'}');
      }
      final txnId = txnResponse['transaction_id'] as String;
      final savedTxnNumber =
          txnResponse['transaction_number'] as String? ?? txnNumber;
      subtotal = (txnResponse['subtotal'] as num).toDouble();
      discountAmount = (txnResponse['discount_amount'] as num).toDouble();
      taxAmount = (txnResponse['tax_amount'] as num).toDouble();
      totalAmount = (txnResponse['total_amount'] as num).toDouble();

      final journalEntryId = txnResponse['journal_entry_id'] as String?;
      if (txnResponse['is_posted'] != true ||
          journalEntryId == null ||
          !_isValidUuid(journalEntryId)) {
        throw StateError(
          'لم تُرجع قاعدة البيانات قيداً محاسبياً معتمداً لمعاملة نقاط البيع',
        );
      }

      if (_currentSession?.id == sessionId) await refreshCurrentSession();

      _setLoading(false);
      return Result.success({
        'transaction_id': txnId,
        'transaction_number': savedTxnNumber,
        'total_amount': totalAmount,
        'is_posted': true,
        'journal_entry_id': journalEntryId,
        'period_id': finalPeriodId,
        'currency': currency,
        'exchange_rate': exchangeRate,
      });
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return Result.failure(POSError(POSErrorType.databaseError, 'فشل: $e'));
    }
  }

  // ============================================================
  // 🔄 المرتجعات
  // ============================================================
  Future<Result<Map<String, dynamic>, POSError>> createReturnTransaction({
    required String originalTransactionId,
    required String sessionId,
    required String companyId,
    required String branchId,
    required String warehouseId,
    required String userId,
    required List<PosTransactionItemModel> items,
    String? customerId,
    String? reason,
    String? periodId,
    String currency = 'YER',
    double exchangeRate = 1.0,
    String? cashBoxId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      if (cashBoxId != null) {
        final isValidBox = await _validateCashBox(cashBoxId, companyId);
        if (!isValidBox) {
          _setLoading(false);
          return Result.failure(
              POSError(POSErrorType.invalidData, 'tr_local_826757'.tr()));
        }
      }

      String? finalPeriodId = periodId;
      if (periodId != null) {
        final period = await _periodService.getPeriodById(periodId);
        if (period == null || period.isClosed) {
          _setLoading(false);
          return Result.failure(
              POSError(POSErrorType.periodClosed, 'tr_local_2e0080'.tr()));
        }
      } else {
        final period =
            await _periodService.getPeriodByDate(companyId, DateTime.now());
        if (period == null || period.isClosed) {
          _setLoading(false);
          return Result.failure(
              POSError(POSErrorType.periodClosed, 'tr_local_d03010'.tr()));
        }
        finalPeriodId = period.id;
      }

      if (items.isEmpty) {
        _setLoading(false);
        return Result.failure(
            POSError(POSErrorType.invalidData, 'tr_local_f8b181'.tr()));
      }

      final v = await _validateSession(
          sessionId: sessionId, companyId: companyId, userId: userId);
      if (v.isFailure) {
        _setLoading(false);
        return Result.failure(v.failureOrThrow);
      }

      if (items.any((item) =>
          (item.sourceItemId ?? item.id) == null ||
          (item.sourceItemId ?? item.id)!.isEmpty)) {
        _setLoading(false);
        return Result.failure(POSError(
          POSErrorType.returnExceedsOriginal,
          'يجب ربط كل صنف مرتجع بسطر البيع الأصلي للتحقق من الكمية والتكلفة.',
        ));
      }
      final retNumber = 'RET-${DateTime.now().millisecondsSinceEpoch}';
      final returnResponse =
          await _supabase.rpc('create_pos_return_full_v1', params: {
        'p_original_transaction_id': originalTransactionId,
        'p_session_id': sessionId,
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_warehouse_id': warehouseId,
        'p_user_id': userId,
        'p_return_number': retNumber,
        'p_items': items
            .map((item) => {
                  'source_item_id': item.sourceItemId ?? item.id,
                  'product_id': item.productId,
                  'product_name': item.productName,
                  'quantity': item.quantity,
                  'unit_price': item.unitPrice,
                  'cost_per_unit_base': item.costPerUnit,
                  'discount_amount': item.discountAmount,
                  'tax_amount': item.taxAmount,
                  if (item.selectedUnitId != null) 'selected_unit_id': item.selectedUnitId,
                  if (item.selectedUnitName != null) 'selected_unit_name': item.selectedUnitName,
                  if (item.unitFactorToBase != null) ...{
                    'unit_factor_to_base': item.unitFactorToBase,
                    'selected_quantity': item.quantity / item.unitFactorToBase!,
                  },
                })
            .toList(),
        'p_reason': reason,
        'p_period_id': finalPeriodId,
        'p_currency': currency,
        'p_exchange_rate': exchangeRate,
        'p_cash_box_id': cashBoxId,
      }) as Map<String, dynamic>;
      if (returnResponse['success'] != true ||
          returnResponse['return_id'] == null) {
        throw StateError(
            'تعذر إنشاء مرتجع نقاط البيع ومزامنة المخزون: ${returnResponse['error'] ?? 'unknown'}');
      }
      final returnId = returnResponse['return_id'] as String;
      final totalAmount = (returnResponse['total_amount'] as num).toDouble();
      final journalEntryId = returnResponse['journal_entry_id'] as String?;
      if (returnResponse['is_posted'] != true ||
          journalEntryId == null ||
          !_isValidUuid(journalEntryId)) {
        throw StateError(
          'لم تُرجع قاعدة البيانات قيداً معتمداً للمرتجع؛ يجب عدم اعتماد المرتجع دون ترحيل ذري.',
        );
      }
      _setLoading(false);
      return Result.success({
        'return_id': returnId,
        'return_number':
            returnResponse['return_number'] as String? ?? retNumber,
        'total_amount': totalAmount,
        'is_posted': true,
        'journal_entry_id': journalEntryId,
        'period_id': finalPeriodId,
        'currency': currency,
        'exchange_rate': exchangeRate,
      });
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return Result.failure(POSError(POSErrorType.databaseError, 'فشل: $e'));
    }
  }

  Future<Result<Map<String, dynamic>, POSError>> cancelReturnTransaction({
    required String returnId,
    required String userId,
    required String reason,
  }) async {
    try {
      if (_supabase.auth.currentUser?.id != userId) {
        throw StateError('هوية منفذ إلغاء المرتجع لا تطابق المستخدم المسجل');
      }
      final response = await _supabase.rpc('cancel_pos_return_v1', params: {
        'p_return_id': returnId,
        'p_reason': reason,
      });
      if (response is! Map ||
          response['success'] != true ||
          response['cancellation_journal_entry_id'] == null) {
        throw StateError('لم يُعتمد الإلغاء الذري لمرتجع نقاط البيع');
      }
      return Result.success(Map<String, dynamic>.from(response));
    } catch (e) {
      return Result.failure(
        POSError(POSErrorType.databaseError, 'فشل إلغاء مرتجع نقاط البيع: $e'),
      );
    }
  }

  // ============================================================
  // 📊 ترحيل حركة POS يدوياً
  // ============================================================
  @Deprecated(
      'POS posting is performed atomically by create_pos_transaction_full_v2')
  Future<Result<Map<String, dynamic>, POSError>> postTransactionManually({
    required String transactionId,
    required String userId,
  }) async {
    _setLoading(false);
    return Result.failure(POSError(
      POSErrorType.accountingError,
      'تم إيقاف الترحيل اليدوي المنفصل. معاملات POS الجديدة تُرحّل ذرياً مع المخزون، أما السجلات التاريخية فتحتاج مسار تسوية خادمي موثقاً بعد مطابقة حركات مخزونها وقيودها.',
    ));
  }

  // ============================================================
  // باقي دوال العرض والاستعلام
  // ============================================================

  Future<void> refreshCurrentSession() async {
    if (_currentSession == null) return;
    try {
      final r = await _supabase
          .from('pos_sessions')
          .select()
          .eq('id', _currentSession!.id!)
          .single();
      _currentSession = PosSessionModel.fromJson(r);
    } catch (e) {
      if (kDebugMode) print('Error: $e');
    }
  }

  Future<Result<PosSessionModel, POSError>> getOpenSession({
    required String cashierId,
    required String companyId,
  }) async {
    try {
      final r = await _supabase
          .from('pos_sessions')
          .select()
          .eq('cashier_id', cashierId)
          .eq('company_id', companyId)
          .eq('status', 'open')
          .order('opened_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (r == null) {
        return Result.failure(
            POSError(POSErrorType.sessionNotFound, 'tr_local_033508'.tr()));
      }
      _currentSession = PosSessionModel.fromJson(r);
      return Result.success(_currentSession!);
    } catch (e) {
      return Result.failure(POSError(POSErrorType.databaseError, 'فشل: $e'));
    }
  }

  Future<List<PosTransactionModel>> getSessionTransactions({
    required String sessionId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final r = await _supabase
          .from('pos_transactions')
          .select('*, items:pos_transaction_items(*)')
          .eq('session_id', sessionId)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
      return r.map((j) => PosTransactionModel.fromJson(j)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<int> getSessionTransactionsCount(String sessionId) async {
    try {
      final r = await _supabase
          .from('pos_transactions')
          .select('id')
          .eq('session_id', sessionId);
      return r.length;
    } catch (e) {
      return 0;
    }
  }

  Future<List<PosSessionModel>> getSessions({
    required String companyId,
    int limit = 100,
    int offset = 0,
    String? status,
    String? branchId,
  }) async {
    final cacheType =
        'pos_sessions_${branchId ?? 'all'}_${status ?? 'all'}_${limit}_$offset';
    try {
      dynamic q = _supabase
          .from('pos_sessions')
          .select(
              '*, cashier:cashier_id(id, full_name, email), warehouse:warehouse_id(id, name)')
          .eq('company_id', companyId);
      if (status != null) q = q.eq('status', status);
      if (branchId != null && branchId.isNotEmpty) {
        q = q.eq('branch_id', branchId);
      }
      final response = await q
          .order('opened_at', ascending: false)
          .range(offset, offset + limit - 1);
      final rows = List<Map<String, dynamic>>.from(response);
      await _offlineCache.replaceScope(
        companyId: companyId,
        entityType: cacheType,
        records: rows.map((row) => OfflineCacheRecord(
              companyId: companyId,
              branchId: branchId ?? '',
              entityType: cacheType,
              entityId: row['id'].toString(),
              payload: row,
              fetchedAt: DateTime.now().toUtc(),
            )),
      );
      return rows.map((row) => PosSessionModel.fromJson(row)).toList();
    } catch (e) {
      final cached = await _offlineCache.getAll(
        companyId: companyId,
        entityType: cacheType,
      );
      return cached
          .map((record) => PosSessionModel.fromJson(record.payload))
          .toList();
    }
  }

  Future<PosSessionModel?> getSessionById(String sessionId) async {
    try {
      final response = await _supabase
          .from('pos_sessions')
          .select()
          .eq('id', sessionId)
          .maybeSingle();
      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await _offlineCache.put(OfflineCacheRecord(
          companyId: companyId,
          branchId: '',
          entityType: 'pos_session_by_id',
          entityId: sessionId,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return PosSessionModel.fromJson(row);
    } catch (e) {
      final cached = await _offlineCache.getByEntityId(
        entityType: 'pos_session_by_id',
        entityId: sessionId,
      );
      return cached == null ? null : PosSessionModel.fromJson(cached.payload);
    }
  }

  Future<Map<String, dynamic>> getCashierStats({
    required String cashierId,
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final r = await _supabase.rpc('get_cashier_pos_stats', params: {
        'p_cashier_id': cashierId,
        'p_company_id': companyId,
        'p_start_date': startDate?.toIso8601String().split('T').first,
        'p_end_date': endDate?.toIso8601String().split('T').first,
      });
      return r as Map<String, dynamic>? ?? {};
    } catch (e) {
      return {};
    }
  }

  Future<List<PosTransactionModel>> getUnpostedTransactions({
    required String companyId,
    int limit = 100,
  }) async {
    try {
      final r = await _supabase
          .from('pos_transactions')
          .select('*, items:pos_transaction_items(*)')
          .eq('company_id', companyId)
          .eq('is_posted', false)
          .eq('status', 'completed')
          .order('created_at', ascending: true)
          .limit(limit);
      return r.map((j) => PosTransactionModel.fromJson(j)).toList();
    } catch (e) {
      return [];
    }
  }

  @Deprecated(
      'Historical POS reconciliation must run through an audited server-side operation')
  Future<Result<Map<String, dynamic>, POSError>> postAllUnpostedTransactions({
    required String companyId,
    required String userId,
  }) async {
    _setLoading(false);
    return Result.failure(POSError(
      POSErrorType.accountingError,
      'تم إيقاف الترحيل الجماعي من التطبيق لمنع إنشاء قيود منفصلة عن المخزون. يلزم فحص كل معاملة تاريخية ومطابقة حركاتها وقيودها عبر إجراء خادمي موحد قبل تسويتها.',
    ));
  }
}
