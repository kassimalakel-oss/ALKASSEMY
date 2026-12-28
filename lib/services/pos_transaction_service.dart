// lib/services/pos_transaction_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/pos_transaction_model.dart';
import '../models/pos_transaction_item_model.dart';

class PosTransactionService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final OfflineCacheRepository _cache = OfflineCacheRepository();

  Future<List<PosTransactionModel>> _readCached(
    String companyId,
    String entityType,
  ) async {
    final rows = await _cache.getAll(
      companyId: companyId,
      entityType: entityType,
    );
    return rows
        .map((row) => PosTransactionModel.fromJson(row.payload))
        .toList();
  }

  Future<void> _writeCached(
    String companyId,
    String entityType,
    List<Map<String, dynamic>> rows,
  ) async {
    await _cache.replaceScope(
      companyId: companyId,
      entityType: entityType,
      records: rows.map((row) => OfflineCacheRecord(
            companyId: companyId,
            branchId: '',
            entityType: entityType,
            entityId: row['id'].toString(),
            payload: row,
            fetchedAt: DateTime.now().toUtc(),
          )),
    );
  }

  // ✅ جلب معاملة مع تفاصيلها
  Future<PosTransactionModel?> getTransactionById(String transactionId) async {
    try {
      final response = await _supabase.from('pos_transactions').select('''
            *,
            session:pos_sessions!inner(
              session_number,
              cashier:users!inner(name)
            ),
            branch:branches!inner(name)
          ''').eq('id', transactionId).maybeSingle();

      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await _cache.put(OfflineCacheRecord(
          companyId: companyId,
          branchId: '',
          entityType: 'pos_transaction_by_id',
          entityId: transactionId,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return PosTransactionModel.fromJson(row);
    } catch (e) {
      debugPrint('Error getting transaction: $e');
      final cached = await _cache.getByEntityId(
        entityType: 'pos_transaction_by_id',
        entityId: transactionId,
      );
      return cached == null
          ? null
          : PosTransactionModel.fromJson(cached.payload);
    }
  }

  // ✅ جلب تفاصيل المعاملة (المنتجات)
  Future<List<PosTransactionItemModel>> getTransactionItems(
      String transactionId) async {
    try {
      final parent = await getTransactionById(transactionId);
      final response = await _supabase.from('pos_transaction_items').select('''
            *,
            product:products!inner(
              code,
              barcode,
              category:categories!inner(name)
            )
          ''').eq('transaction_id', transactionId);
      final rows = List<Map<String, dynamic>>.from(response);
      if (parent != null && parent.companyId.isNotEmpty) {
        await _cache.put(OfflineCacheRecord(
          companyId: parent.companyId,
          branchId: '',
          entityType: 'pos_transaction_items',
          entityId: transactionId,
          payload: {'items': rows},
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return rows.map(PosTransactionItemModel.fromJson).toList();
    } catch (e) {
      debugPrint('Error getting transaction items: $e');
      final cached = await _cache.getByEntityId(
        entityType: 'pos_transaction_items',
        entityId: transactionId,
      );
      final rows = cached?.payload['items'];
      if (rows is! List) return [];
      return rows
          .whereType<Map>()
          .map((row) => PosTransactionItemModel.fromJson(
                Map<String, dynamic>.from(row),
              ))
          .toList();
    }
  }

  // ✅ جلب معاملات جلسة معينة
  Future<List<PosTransactionModel>> getTransactionsBySession(
      String sessionId) async {
    try {
      final response = await _supabase
          .from('pos_transactions')
          .select('*')
          .eq('session_id', sessionId)
          .order('date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      String? companyId =
          rows.isEmpty ? null : rows.first['company_id']?.toString();
      if (companyId == null || companyId.isEmpty) {
        final session = await _supabase
            .from('pos_sessions')
            .select('company_id')
            .eq('id', sessionId)
            .maybeSingle();
        companyId = session?['company_id']?.toString();
      }
      if (companyId != null && companyId.isNotEmpty) {
        await _cache.put(OfflineCacheRecord(
          companyId: companyId,
          branchId: '',
          entityType: 'pos_transactions_by_session',
          entityId: sessionId,
          payload: {'transactions': rows},
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return rows.map(PosTransactionModel.fromJson).toList();
    } catch (e) {
      debugPrint('Error getting transactions by session: $e');
      final cached = await _cache.getByEntityId(
        entityType: 'pos_transactions_by_session',
        entityId: sessionId,
      );
      final rows = cached?.payload['transactions'];
      if (rows is! List) return [];
      return rows
          .whereType<Map>()
          .map((row) => PosTransactionModel.fromJson(
                Map<String, dynamic>.from(row),
              ))
          .toList();
    }
  }

  // ✅ جلب آخر المعاملات لشركة
  Future<List<PosTransactionModel>> getRecentTransactions(String companyId,
      {int limit = 20}) async {
    final cacheType = 'pos_recent_transactions_$limit';
    try {
      final response = await _supabase
          .from('pos_transactions')
          .select('''
            *,
            session:pos_sessions!inner(
              session_number,
              cashier:users!inner(name)
            ),
            branch:branches!inner(name)
          ''')
          .eq('company_id', companyId)
          .eq('is_voided', false)
          .order('date', ascending: false)
          .limit(limit);
      final rows = List<Map<String, dynamic>>.from(response);
      await _writeCached(companyId, cacheType, rows);
      return rows.map((row) => PosTransactionModel.fromJson(row)).toList();
    } catch (e) {
      debugPrint('Error getting recent transactions: $e');
      return _readCached(companyId, cacheType);
    }
  }

  // ✅ جلب معاملات اليوم
  Future<List<PosTransactionModel>> getTodayTransactions(
      String companyId) async {
    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    final dayKey = startOfDay.toIso8601String().substring(0, 10);
    final cacheType = 'pos_today_transactions_$dayKey';
    try {
      final response = await _supabase
          .from('pos_transactions')
          .select('''
            *,
            session:pos_sessions!inner(
              session_number,
              cashier:users!inner(name)
            ),
            branch:branches!inner(name)
          ''')
          .eq('company_id', companyId)
          .eq('is_voided', false)
          .gte('created_at', startOfDay.toIso8601String())
          .lt('created_at', endOfDay.toIso8601String())
          .order('created_at', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await _writeCached(companyId, cacheType, rows);
      return rows.map((row) => PosTransactionModel.fromJson(row)).toList();
    } catch (e) {
      debugPrint('Error getting today transactions: $e');
      return _readCached(companyId, cacheType);
    }
  }

  // ✅ إلغاء معاملة
  Future<bool> voidTransaction({
    required String transactionId,
    required String voidedBy,
    required String reason,
  }) async {
    try {
      if (_supabase.auth.currentUser?.id != voidedBy) {
        throw StateError('هوية منفذ الإلغاء لا تطابق المستخدم المسجل');
      }
      final result = await _supabase.rpc('cancel_pos_transaction_v1', params: {
        'p_transaction_id': transactionId,
        'p_reason': reason,
      });
      if (result is! Map ||
          result['success'] != true ||
          result['cancellation_journal_entry_id'] == null) {
        throw StateError('لم يُعتمد الإلغاء الذري لمعاملة نقاط البيع');
      }
      return true;
    } catch (e) {
      debugPrint('Error voiding transaction: $e');
      return false;
    }
  }

  // ✅ إحصائيات سريعة للمعاملات (بدون CountOption)
  Future<Map<String, dynamic>> getTransactionStats(String companyId) async {
    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final startOfMonth = DateTime(today.year, today.month, 1);

      // ✅ إجمالي اليوم
      final todayResponse = await _supabase
          .from('pos_transactions')
          .select('total_amount')
          .eq('company_id', companyId)
          .eq('is_voided', false)
          .gte('created_at', startOfDay.toIso8601String());

      // ✅ إجمالي الشهر
      final monthResponse = await _supabase
          .from('pos_transactions')
          .select('total_amount')
          .eq('company_id', companyId)
          .eq('is_voided', false)
          .gte('created_at', startOfMonth.toIso8601String());

      // ✅ عدد المعاملات اليوم (طريقة بديلة)
      final countResponse = await _supabase
          .from('pos_transactions')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_voided', false)
          .gte('created_at', startOfDay.toIso8601String());

      double todayTotal = todayResponse.fold(
          0, (sum, item) => sum + (item['total_amount'] ?? 0).toDouble());
      double monthTotal = monthResponse.fold(
          0, (sum, item) => sum + (item['total_amount'] ?? 0).toDouble());
      int todayCount = countResponse.length; // ✅ استخدام length بدلاً من count

      return {
        'todayTotal': todayTotal,
        'monthTotal': monthTotal,
        'todayCount': todayCount,
        'averageTicket': todayCount > 0 ? todayTotal / todayCount : 0,
      };
    } catch (e) {
      debugPrint('Error getting transaction stats: $e');
      return {
        'todayTotal': 0.0,
        'monthTotal': 0.0,
        'todayCount': 0,
        'averageTicket': 0.0,
      };
    }
  }

  // ✅ البحث عن معاملة برقمها
  Future<PosTransactionModel?> getTransactionByNumber(
      String companyId, String transactionNumber) async {
    try {
      final response = await _supabase
          .from('pos_transactions')
          .select('''
            *,
            session:pos_sessions!inner(
              session_number,
              cashier:users!inner(name)
            ),
            branch:branches!inner(name)
          ''')
          .eq('company_id', companyId)
          .eq('transaction_number', transactionNumber)
          .maybeSingle();

      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      await _cache.put(OfflineCacheRecord(
        companyId: companyId,
        branchId: '',
        entityType: 'pos_transaction_by_number',
        entityId: '$companyId|$transactionNumber',
        payload: row,
        fetchedAt: DateTime.now().toUtc(),
      ));
      return PosTransactionModel.fromJson(row);
    } catch (e) {
      debugPrint('Error getting transaction by number: $e');
      final cached = await _cache.getByEntityId(
        entityType: 'pos_transaction_by_number',
        entityId: '$companyId|$transactionNumber',
      );
      return cached == null
          ? null
          : PosTransactionModel.fromJson(cached.payload);
    }
  }

  // ✅ جلب معاملات كاشير معين
  Future<List<PosTransactionModel>> getTransactionsByCashier(
      String companyId, String cashierId,
      {int limit = 50}) async {
    try {
      final response = await _supabase
          .from('pos_transactions')
          .select('''
            *,
            session:pos_sessions!inner(
              session_number,
              cashier:users!inner(name)
            ),
            branch:branches!inner(name)
          ''')
          .eq('company_id', companyId)
          .eq('created_by', cashierId)
          .eq('is_voided', false)
          .order('created_at', ascending: false)
          .limit(limit);

      final rows = List<Map<String, dynamic>>.from(response);
      final cacheType = 'pos_cashier_transactions_${cashierId}_$limit';
      await _writeCached(companyId, cacheType, rows);
      return rows.map(PosTransactionModel.fromJson).toList();
    } catch (e) {
      debugPrint('Error getting transactions by cashier: $e');
      final cacheType = 'pos_cashier_transactions_${cashierId}_$limit';
      return _readCached(companyId, cacheType);
    }
  }
}
