// lib/services/supabase_service.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

class SupabaseService extends ChangeNotifier {
  final SupabaseClient _client = SupabaseConfig.client;

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  // ============================================================
  // ✅ اختبار الاتصال بقاعدة البيانات
  // ============================================================
  Future<bool> testConnection() async {
    try {
      await _client.from(SupabaseConfig.tableCompanies).select().limit(1);
      debugPrint('✅ Supabase connection successful');
      return true;
    } catch (e) {
      debugPrint('❌ Supabase connection failed: $e');
      return false;
    }
  }

  // ============================================================
  // 📋 تنفيذ استعلام SELECT
  // ============================================================
  Future<List<Map<String, dynamic>>> query({
    required String table,
    List<String> columns = const ['*'],
    String? filterColumn,
    dynamic filterValue,
    String? orderColumn,
    bool ascending = true,
    int? limit,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      dynamic query = _client.from(table).select(columns.join(','));

      if (filterColumn != null && filterValue != null) {
        query = query.eq(filterColumn, filterValue);
      }

      if (orderColumn != null) {
        query = query.order(orderColumn, ascending: ascending);
      }

      if (limit != null) {
        query = query.limit(limit);
      }

      final response = await query;
      _isLoading = false;
      notifyListeners();
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return [];
    }
  }

  // ============================================================
  // 📋 استعلام مع JOIN (مخصص للاشتراكات)
  // ============================================================
  Future<List<Map<String, dynamic>>> queryWithJoin({
    required String table,
    required String joinTable,
    required String joinField,
    List<String> columns = const ['*'],
    String? filterColumn,
    dynamic filterValue,
    String? orderColumn,
    bool ascending = true,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final queryString = '''
        *,
        $joinTable:$joinField(*)
      ''';

      dynamic query = _client.from(table).select(queryString);

      if (filterColumn != null && filterValue != null) {
        query = query.eq(filterColumn, filterValue);
      }

      if (orderColumn != null) {
        query = query.order(orderColumn, ascending: ascending);
      }

      final response = await query;
      _isLoading = false;
      notifyListeners();
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return [];
    }
  }

  // ============================================================
  // ➕ إدراج بيانات جديدة
  // ============================================================
  Future<Map<String, dynamic>?> insert({
    required String table,
    required Map<String, dynamic> data,
    bool returnData = true,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      dynamic query = _client.from(table).insert(data);

      if (returnData) {
        final response = await query.select().single();
        _isLoading = false;
        notifyListeners();
        return Map<String, dynamic>.from(response);
      } else {
        await query;
        _isLoading = false;
        notifyListeners();
        return null;
      }
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  // ============================================================
  // ➕ إدراج多条 بيانات (Batch Insert)
  // ============================================================
  Future<List<Map<String, dynamic>>?> insertBatch({
    required String table,
    required List<Map<String, dynamic>> data,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _client.from(table).insert(data).select();
      _isLoading = false;
      notifyListeners();
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث بيانات
  // ============================================================
  Future<Map<String, dynamic>?> update({
    required String table,
    required String id,
    required Map<String, dynamic> data,
    bool returnData = true,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      dynamic query = _client.from(table).update(data).eq('id', id);

      if (returnData) {
        final response = await query.select().single();
        _isLoading = false;
        notifyListeners();
        return Map<String, dynamic>.from(response);
      } else {
        await query;
        _isLoading = false;
        notifyListeners();
        return null;
      }
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث مع شرط مخصص
  // ============================================================
  Future<List<Map<String, dynamic>>?> updateWhere({
    required String table,
    required Map<String, dynamic> data,
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _client
          .from(table)
          .update(data)
          .eq(filterColumn, filterValue)
          .select();

      _isLoading = false;
      notifyListeners();
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  // ============================================================
  // ❌ حذف بيانات
  // ============================================================
  Future<bool> delete({
    required String table,
    required String id,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _client.from(table).delete().eq('id', id);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // ❌ حذف مع شرط مخصص
  // ============================================================
  Future<bool> deleteWhere({
    required String table,
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _client.from(table).delete().eq(filterColumn, filterValue);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 📄 الحصول على سجل واحد
  // ============================================================
  Future<Map<String, dynamic>?> getById({
    required String table,
    required String id,
    List<String> columns = const ['*'],
  }) async {
    try {
      final response = await _client
          .from(table)
          .select(columns.join(','))
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return Map<String, dynamic>.from(response);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 📄 الحصول على سجل واحد مع شرط
  // ============================================================
  Future<Map<String, dynamic>?> getOneWhere({
    required String table,
    required String filterColumn,
    required dynamic filterValue,
    List<String> columns = const ['*'],
  }) async {
    try {
      final response = await _client
          .from(table)
          .select(columns.join(','))
          .eq(filterColumn, filterValue)
          .maybeSingle();

      if (response == null) return null;
      return Map<String, dynamic>.from(response);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
// 📊 الحصول على عدد السجلات - الطريقة الأبسط
// ============================================================
  Future<int> count({
    required String table,
    String? filterColumn,
    dynamic filterValue,
  }) async {
    try {
      dynamic query = _client.from(table).select();

      if (filterColumn != null && filterValue != null) {
        query = query.eq(filterColumn, filterValue);
      }

      final response = await query;
      return response.length; // ✅ ببساطة، طول القائمة هو العدد
    } catch (e) {
      return 0;
    }
  }

  // ============================================================
  // 🆕 دوال خاصة بالاشتراكات والمحافظ
  // ============================================================

  /// جلب اشتراك شركة مع تفاصيل الخطة
  Future<Map<String, dynamic>?> getCompanySubscription({
    required String companyId,
    String status = 'active',
  }) async {
    try {
      final response = await _client
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('*, plan:plan_id(*)')
          .eq('company_id', companyId)
          .eq('status', status)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      return response;
    } catch (e) {
      return null;
    }
  }

  /// جلب جميع اشتراكات شركة مع الدفعات المرتبطة
  Future<List<Map<String, dynamic>>> getCompanySubscriptionsWithPayments({
    required String companyId,
  }) async {
    try {
      final response = await _client
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('*, plan:plan_id(*), payments:wallet_payments(*)')
          .eq('company_id', companyId)
          .order('created_at', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// جلب دفعات شركة
  Future<List<Map<String, dynamic>>> getCompanyWalletPayments({
    required String companyId,
    String? status,
  }) async {
    try {
      dynamic query = _client
          .from('wallet_payments')
          .select('*, subscription:subscription_id(*)')
          .eq('company_id', companyId)
          .order('created_at', ascending: false);

      if (status != null) {
        query = query.eq('status', status);
      }

      final response = await query;
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// جلب جميع دفعات المحفظة (للمشرف)
  Future<List<Map<String, dynamic>>> getAllWalletPayments({
    String? status,
  }) async {
    try {
      dynamic query = _client
          .from('wallet_payments')
          .select(
              '*, subscription:subscription_id(*, plan:plan_id(*)), company:company_id(*)')
          .order('created_at', ascending: false);

      if (status != null) {
        query = query.eq('status', status);
      }

      final response = await query;
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// جلب إحصائيات الدفعات
  Future<Map<String, dynamic>> getWalletPaymentStats() async {
    try {
      final allPayments =
          await _client.from('wallet_payments').select('amount, status');

      double totalRevenue = 0;
      int pending = 0;
      int approved = 0;
      int rejected = 0;

      for (var p in allPayments) {
        final status = p['status'] as String;
        final amount = (p['amount'] as num).toDouble();

        switch (status) {
          case 'approved':
            totalRevenue += amount;
            approved++;
            break;
          case 'pending':
            pending++;
            break;
          case 'rejected':
            rejected++;
            break;
        }
      }

      return {
        'total_revenue': totalRevenue,
        'pending': pending,
        'approved': approved,
        'rejected': rejected,
        'total': allPayments.length,
      };
    } catch (e) {
      return {
        'total_revenue': 0,
        'pending': 0,
        'approved': 0,
        'rejected': 0,
        'total': 0,
      };
    }
  }

  /// جلب إحصائيات الاشتراكات
  Future<Map<String, dynamic>> getSubscriptionStats() async {
    try {
      final subscriptions = await _client
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('status');

      int active = 0;
      int trial = 0;
      int expired = 0;
      int pending = 0;
      int cancelled = 0;

      for (var s in subscriptions) {
        final status = s['status'] as String;
        switch (status) {
          case 'active':
            active++;
            break;
          case 'trial':
            trial++;
            break;
          case 'expired':
            expired++;
            break;
          case 'pending':
            pending++;
            break;
          case 'cancelled':
            cancelled++;
            break;
        }
      }

      return {
        'active': active,
        'trial': trial,
        'expired': expired,
        'pending': pending,
        'cancelled': cancelled,
        'total': subscriptions.length,
      };
    } catch (e) {
      return {
        'active': 0,
        'trial': 0,
        'expired': 0,
        'pending': 0,
        'cancelled': 0,
        'total': 0,
      };
    }
  }

  /// جلب الإيرادات الشهرية
  Future<Map<String, double>> getMonthlyRevenue({int months = 6}) async {
    try {
      final payments = await _client
          .from('wallet_payments')
          .select('amount, approved_at')
          .eq('status', 'approved')
          .order('approved_at', ascending: true);

      final monthlyRevenue = <String, double>{};
      final now = DateTime.now();

      for (var p in payments) {
        final approvedAt = p['approved_at'] as String?;
        if (approvedAt != null && approvedAt.length >= 7) {
          final month = approvedAt.substring(0, 7);
          final amount = (p['amount'] as num).toDouble();
          monthlyRevenue[month] = (monthlyRevenue[month] ?? 0) + amount;
        }
      }

      // تعبئة الأشهر الفارغة
      for (int i = 0; i < months; i++) {
        final date = DateTime(now.year, now.month - i, 1);
        final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
        monthlyRevenue.putIfAbsent(key, () => 0);
      }

      return monthlyRevenue;
    } catch (e) {
      return {};
    }
  }

  /// جلب الخطط الأكثر مبيعاً
  Future<List<Map<String, dynamic>>> getTopPlans({int limit = 5}) async {
    try {
      final subscriptions = await _client
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('plan_id, plan:plan_id(name_ar, display_name)')
          .eq('status', 'active');

      final planCount = <String, Map<String, dynamic>>{};

      for (var s in subscriptions) {
        final planId = s['plan_id'] as String;
        final plan = s['plan'] as Map<String, dynamic>;
        final planName = plan['display_name'] ?? plan['name_ar'] ?? 'غير معروف';

        if (!planCount.containsKey(planId)) {
          planCount[planId] = {
            'name': planName,
            'count': 0,
          };
        }
        planCount[planId]!['count'] = planCount[planId]!['count'] + 1;
      }

      // ترتيب حسب العدد
      final sorted = planCount.values.toList()
        ..sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));

      return sorted.take(limit).toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // ⚡ تنفيذ استعلام مخصص (RPC)
  // ============================================================
  Future<dynamic> rpc({
    required String function,
    Map<String, dynamic> params = const {},
  }) async {
    try {
      final response = await _client.rpc(function, params: params);
      return response;
    } catch (e) {
      _error = e.toString();
      return null;
    }
  }

  // ============================================================
  // 🔧 دوال مساعدة
  // ============================================================

  /// الحصول على SupabaseClient (للاستخدام المباشر)
  SupabaseClient get client => _client;

  /// تنظيف الأخطاء
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
