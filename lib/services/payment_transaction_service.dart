// lib/services/payment_transaction_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/payment_transaction_model.dart';

class PaymentTransactionService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();

  Future<void> _cacheRows(
    String companyId,
    String cacheType,
    List<Map<String, dynamic>> rows,
  ) async {
    await _offlineCache.replaceScope(
      companyId: companyId,
      entityType: cacheType,
      records: rows.map((row) => OfflineCacheRecord(
            companyId: companyId,
            branchId: '',
            entityType: cacheType,
            entityId: row['id'].toString(),
            payload: row,
            fetchedAt: DateTime.now().toUtc(),
          )),
    );
  }

  Future<List<PaymentTransactionModel>> _readCachedRows(
    String companyId,
    String cacheType,
  ) async {
    final rows = await _offlineCache.getAll(
      companyId: companyId,
      entityType: cacheType,
    );
    return rows
        .map((record) => PaymentTransactionModel.fromJson(record.payload))
        .toList();
  }

  // ============================================================
  // 📋 جلب جميع عمليات الدفع لشركة معينة (مع دعم الصندوق والفترة)
  // ============================================================
  Future<List<PaymentTransactionModel>> getPaymentTransactions(
    String companyId, {
    String? cashBoxId,
    String? periodId,
    String? status,
  }) async {
    final cacheType =
        'payment_transactions|${cashBoxId ?? ''}|${periodId ?? ''}|${status ?? ''}';
    try {
      var query = _supabase.from('payment_transactions').select('''
            *,
            party:party_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      if (status != null) query = query.eq('status', status);
      final response = await query.order('transaction_date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _offlineCache.replaceScope(
        companyId: companyId,
        entityType: cacheType,
        records: rows.map((row) => OfflineCacheRecord(
              companyId: companyId,
              entityType: cacheType,
              entityId: row['id'].toString(),
              payload: row,
              fetchedAt: DateTime.now().toUtc(),
            )),
      );
      return rows.map(PaymentTransactionModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching payment transactions: $e');
      final cached = await _offlineCache.getAll(
        companyId: companyId,
        entityType: cacheType,
      );
      return cached
          .map((record) => PaymentTransactionModel.fromJson(record.payload))
          .toList();
    }
  }

  Future<List<PaymentTransactionModel>> getTransactionsByStatus(
    String companyId,
    String status, {
    String? cashBoxId,
  }) async {
    final cacheType = 'payment_status|$status|${cashBoxId ?? 'all'}';
    try {
      var query = _supabase.from('payment_transactions').select('''
            *,
            party:party_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId).eq('status', status);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('transaction_date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _cacheRows(companyId, cacheType, rows);
      return rows.map(PaymentTransactionModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching transactions by status: $e');
      return _readCachedRows(companyId, cacheType);
    }
  }

  // ============================================================
  // 📋 جلب عمليات الدفع حسب طريقة الدفع (مع دعم الصندوق)
  // ============================================================
  Future<List<PaymentTransactionModel>> getTransactionsByMethod(
    String companyId,
    String paymentMethod, {
    String? cashBoxId,
  }) async {
    final cacheType = 'payment_method|$paymentMethod|${cashBoxId ?? 'all'}';
    try {
      var query = _supabase.from('payment_transactions').select('''
            *,
            party:party_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId).eq('payment_method', paymentMethod);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('transaction_date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _cacheRows(companyId, cacheType, rows);
      return rows.map(PaymentTransactionModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching transactions by method: $e');
      return _readCachedRows(companyId, cacheType);
    }
  }

  // ============================================================
  // 📋 جلب عمليات الدفع حسب الجهة (مع دعم الصندوق)
  // ============================================================
  Future<List<PaymentTransactionModel>> getTransactionsByParty(
    String companyId,
    String partyId, {
    String? cashBoxId,
  }) async {
    final cacheType = 'payment_party|$partyId|${cashBoxId ?? 'all'}';
    try {
      var query = _supabase.from('payment_transactions').select('''
            *,
            party:party_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId).eq('party_id', partyId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('transaction_date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _cacheRows(companyId, cacheType, rows);
      return rows.map(PaymentTransactionModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching transactions by party: $e');
      return _readCachedRows(companyId, cacheType);
    }
  }

  // ============================================================
  // 📋 جلب عملية دفع بالمعرف (مع دعم الصندوق)
  // ============================================================
  Future<PaymentTransactionModel?> getTransactionById(String id) async {
    try {
      final response = await _supabase.from('payment_transactions').select('''
            *,
            party:party_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('id', id).maybeSingle();
      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await _offlineCache.put(OfflineCacheRecord(
          companyId: companyId,
          entityType: 'payment_transaction_by_id',
          entityId: id,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return PaymentTransactionModel.fromJson(row);
    } catch (e) {
      if (kDebugMode) print('Error fetching transaction by id: $e');
      final cached = await _offlineCache.getByEntityId(
        entityType: 'payment_transaction_by_id',
        entityId: id,
      );
      return cached == null
          ? null
          : PaymentTransactionModel.fromJson(cached.payload);
    }
  }

  Future<List<PaymentTransactionModel>> getTransactionsByDateRange(
    String companyId,
    DateTime startDate,
    DateTime endDate, {
    String? cashBoxId,
  }) async {
    final cacheType =
        'payment_range|${startDate.toUtc().toIso8601String()}|${endDate.toUtc().toIso8601String()}|${cashBoxId ?? 'all'}';
    try {
      var query = _supabase
          .from('payment_transactions')
          .select('''
            *,
            party:party_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''')
          .eq('company_id', companyId)
          .gte('transaction_date', startDate.toIso8601String())
          .lte('transaction_date', endDate.toIso8601String());
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('transaction_date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _cacheRows(companyId, cacheType, rows);
      return rows.map(PaymentTransactionModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching transactions by date range: $e');
      return _readCachedRows(companyId, cacheType);
    }
  }

  // ============================================================
  // 💳 إنشاء عملية دفع جديدة (مع دعم الصندوق والفترة)
  // ============================================================
  Future<PaymentTransactionModel?> createTransaction({
    required String paymentId,
    required String companyId,
    String? partyId,
    required String paymentMethod,
    required double amount,
    String? currencyCode,
    double? exchangeRate,
    double? originalAmount,
    String? originalCurrencyCode,
    String? cardLastFour,
    String? cardBrand,
    String? cardHolderName,
    String? bankName,
    String? bankAccountNumber,
    String? transferReference,
    String? walletProvider,
    String? walletAccount,
    String? gatewayTransactionId,
    String? ipAddress,
    String? userAgent,
    String? cashBoxId, // 🆕
    String? periodId, // 🆕
  }) async {
    try {
      final transactionNumber = await _generateTransactionNumber(companyId);

      final transactionData = {
        'payment_id': paymentId,
        'transaction_number': transactionNumber,
        'transaction_date': DateTime.now().toIso8601String(),
        'party_id': partyId,
        'payment_method': paymentMethod,
        'status': PaymentTransactionModel.statusPending,
        'amount': amount,
        'currency_code': currencyCode ?? 'USD',
        'exchange_rate': exchangeRate ?? 1.0,
        'original_amount': originalAmount,
        'original_currency_code': originalCurrencyCode,
        'card_last_four': cardLastFour,
        'card_brand': cardBrand,
        'card_holder_name': cardHolderName,
        'bank_name': bankName,
        'bank_account_number': bankAccountNumber,
        'transfer_reference': transferReference,
        'wallet_provider': walletProvider,
        'wallet_account': walletAccount,
        'gateway_transaction_id': gatewayTransactionId,
        'ip_address': ipAddress,
        'user_agent': userAgent,
        'company_id': companyId,
        'cash_box_id': cashBoxId, // 🆕
        'period_id': periodId, // 🆕
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final response = await _supabase
          .from('payment_transactions')
          .insert(transactionData)
          .select()
          .single();

      return PaymentTransactionModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error creating payment transaction: $e');
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث حالة العملية (مع دعم الصندوق)
  // ============================================================
  Future<bool> updateTransactionStatus(
    String id,
    String status, {
    String? errorMessage,
    String? gatewayTransactionId,
    String? cashBoxId, // 🆕
  }) async {
    try {
      final data = {
        'status': status,
        'updated_at': DateTime.now().toIso8601String(),
        if (errorMessage != null) 'error_message': errorMessage,
        if (gatewayTransactionId != null)
          'gateway_transaction_id': gatewayTransactionId,
        if (cashBoxId != null) 'cash_box_id': cashBoxId,
      };

      await _supabase.from('payment_transactions').update(data).eq('id', id);
      return true;
    } catch (e) {
      if (kDebugMode) print('Error updating transaction status: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ إتمام عملية دفع (نجاح) مع دعم الصندوق
  // ============================================================
  Future<bool> completeTransaction(
    String id,
    String gatewayTransactionId, {
    String? cashBoxId, // 🆕
  }) async {
    try {
      final data = {
        'status': PaymentTransactionModel.statusSuccess,
        'gateway_transaction_id': gatewayTransactionId,
        'updated_at': DateTime.now().toIso8601String(),
        if (cashBoxId != null) 'cash_box_id': cashBoxId,
      };

      await _supabase.from('payment_transactions').update(data).eq('id', id);
      return true;
    } catch (e) {
      if (kDebugMode) print('Error completing transaction: $e');
      return false;
    }
  }

  // ============================================================
  // ❌ إلغاء عملية دفع (فشل)
  // ============================================================
  Future<bool> failTransaction(String id, String errorMessage) async {
    try {
      await _supabase.from('payment_transactions').update({
        'status': PaymentTransactionModel.statusFailed,
        'error_message': errorMessage,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      return true;
    } catch (e) {
      if (kDebugMode) print('Error failing transaction: $e');
      return false;
    }
  }

  // ============================================================
  // 🗑️ حذف عملية دفع
  // ============================================================
  Future<bool> deleteTransaction(String id) async {
    try {
      await _supabase.from('payment_transactions').delete().eq('id', id);
      return true;
    } catch (e) {
      if (kDebugMode) print('Error deleting transaction: $e');
      return false;
    }
  }

  // ============================================================
  // 📊 إحصاءات عمليات الدفع (مع دعم الصندوق)
  // ============================================================
  Future<Map<String, dynamic>> getTransactionStats(
    String companyId, {
    String? cashBoxId, // 🆕
  }) async {
    try {
      final transactions = await getPaymentTransactions(
        companyId,
        cashBoxId: cashBoxId,
      );

      int total = transactions.length;
      int success = transactions.where((t) => t.isSuccess).length;
      int pending = transactions.where((t) => t.isPending).length;
      int failed = transactions.where((t) => t.isFailed).length;
      double totalAmount = transactions.fold(0, (sum, t) => sum + t.amount);
      double successAmount = transactions
          .where((t) => t.isSuccess)
          .fold(0, (sum, t) => sum + t.amount);

      return {
        'total': total,
        'success': success,
        'pending': pending,
        'failed': failed,
        'totalAmount': totalAmount,
        'successAmount': successAmount,
        'successRate':
            total > 0 ? (success / total * 100).toStringAsFixed(2) : '0',
        'cashBoxId': cashBoxId,
      };
    } catch (e) {
      return {
        'total': 0,
        'success': 0,
        'pending': 0,
        'failed': 0,
        'totalAmount': 0.0,
        'successAmount': 0.0,
        'successRate': '0',
        'cashBoxId': cashBoxId,
      };
    }
  }

  // ============================================================
  // 📊 إحصاءات عمليات الدفع حسب الجهة (مع دعم الصندوق)
  // ============================================================
  Future<Map<String, dynamic>> getPartyTransactionStats(
    String companyId,
    String partyId, {
    String? cashBoxId, // 🆕
  }) async {
    try {
      final transactions = await getTransactionsByParty(
        companyId,
        partyId,
        cashBoxId: cashBoxId,
      );

      int total = transactions.length;
      int success = transactions.where((t) => t.isSuccess).length;
      int pending = transactions.where((t) => t.isPending).length;
      int failed = transactions.where((t) => t.isFailed).length;
      double totalAmount = transactions.fold(0, (sum, t) => sum + t.amount);
      double successAmount = transactions
          .where((t) => t.isSuccess)
          .fold(0, (sum, t) => sum + t.amount);

      return {
        'total': total,
        'success': success,
        'pending': pending,
        'failed': failed,
        'totalAmount': totalAmount,
        'successAmount': successAmount,
        'successRate':
            total > 0 ? (success / total * 100).toStringAsFixed(2) : '0',
        'partyId': partyId,
        'cashBoxId': cashBoxId,
      };
    } catch (e) {
      return {
        'total': 0,
        'success': 0,
        'pending': 0,
        'failed': 0,
        'totalAmount': 0.0,
        'successAmount': 0.0,
        'successRate': '0',
        'partyId': partyId,
        'cashBoxId': cashBoxId,
      };
    }
  }

  // ============================================================
  // 📊 إحصاءات عمليات الدفع حسب الفترة
  // ============================================================
  Future<Map<String, dynamic>> getTransactionStatsByPeriod(
    String companyId,
    String periodId, {
    String? cashBoxId, // 🆕
  }) async {
    try {
      final transactions = await getPaymentTransactions(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );

      int total = transactions.length;
      int success = transactions.where((t) => t.isSuccess).length;
      int pending = transactions.where((t) => t.isPending).length;
      int failed = transactions.where((t) => t.isFailed).length;
      double totalAmount = transactions.fold(0, (sum, t) => sum + t.amount);
      double successAmount = transactions
          .where((t) => t.isSuccess)
          .fold(0, (sum, t) => sum + t.amount);

      return {
        'total': total,
        'success': success,
        'pending': pending,
        'failed': failed,
        'totalAmount': totalAmount,
        'successAmount': successAmount,
        'successRate':
            total > 0 ? (success / total * 100).toStringAsFixed(2) : '0',
        'periodId': periodId,
        'cashBoxId': cashBoxId,
      };
    } catch (e) {
      return {
        'total': 0,
        'success': 0,
        'pending': 0,
        'failed': 0,
        'totalAmount': 0.0,
        'successAmount': 0.0,
        'successRate': '0',
        'periodId': periodId,
        'cashBoxId': cashBoxId,
      };
    }
  }

  // ============================================================
  // 🔢 إنشاء رقم عملية فريد
  // ============================================================
  Future<String> _generateTransactionNumber(String companyId) async {
    try {
      final response = await _supabase
          .from('payment_transactions')
          .select('transaction_number')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(1);

      if (response.isEmpty) {
        return 'TXN-0001';
      }

      final lastNumber = response[0]['transaction_number'] as String;
      final match = RegExp(r'TXN-(\d+)').firstMatch(lastNumber);
      if (match != null) {
        final num = int.parse(match.group(1)!) + 1;
        return 'TXN-${num.toString().padLeft(4, '0')}';
      }

      return 'TXN-0001';
    } catch (e) {
      return 'TXN-${DateTime.now().millisecondsSinceEpoch}';
    }
  }
}
