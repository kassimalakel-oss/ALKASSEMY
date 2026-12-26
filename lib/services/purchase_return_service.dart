// lib/services/purchase_return_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'company_exchange_rate_service.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_database.dart';
import '../data/offline/offline_document_repository.dart';
import 'offline_sync_service.dart';
import '../models/purchase_return_model.dart';
import '../models/purchase_return_item_model.dart';
import '../models/purchase_item_model.dart';
import 'auth_service.dart';
import 'period_service.dart';

class PurchaseReturnService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final PeriodService _periodService = PeriodService();

  AuthService? _authService;

  void setAuthService(AuthService authService) {
    _authService = authService;
  }

  // ============================================================
  // ✅ دالة الحصول على رصيد الصندوق المحدثة (تقرأ من الجدول المباشر)
  // ============================================================
  Future<double> getCashBoxBalance(String cashBoxId) async {
    try {
      final result = await _supabase
          .from('cash_boxes')
          .select('base_currency_balance')
          .eq('id', cashBoxId)
          .maybeSingle();
      return (result?['base_currency_balance'] ?? 0).toDouble();
    } catch (e) {
      debugPrint('❌ Error getting cash box balance: $e');
      return 0;
    }
  }

  // ============================================================
  // 🆕 التحقق من صحة الصندوق
  // ============================================================
  // ============================================================
  // 📋 جلب جميع مرتجعات المشتريات لشركة معينة (مع دعم الصندوق وتصحيح ربط purchase)
  // ============================================================
  Future<List<PurchaseReturnModel>> getPurchaseReturns(
    String companyId, {
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      var query = _supabase.from('purchase_returns').select('''
            *,
            party:party_id(*),
            warehouses!fk_purchase_returns_warehouse(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);

      final response = await query.order('return_date', ascending: false);
      return response
          .map((json) => PurchaseReturnModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching purchase returns: $e');
      return [];
    }
  }

  Future<List<PurchaseReturnModel>> getPurchaseReturnsByPeriod({
    required String companyId,
    required String periodId,
    String? cashBoxId,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) return [];

      var query = _supabase
          .from('purchase_returns')
          .select('''
            *,
            party:party_id(*),
            warehouses!fk_purchase_returns_warehouse(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .gte('return_date', period.startDate.toIso8601String())
          .lte('return_date', period.endDate.toIso8601String());

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);

      final response = await query.order('return_date', ascending: false);
      return response
          .map((json) => PurchaseReturnModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching purchase returns by period: $e');
      return [];
    }
  }

  Future<List<PurchaseReturnModel>> getPurchaseReturnsByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      var query = _supabase.from('purchase_returns').select('''
            *,
            party:party_id(*),
            warehouses!fk_purchase_returns_warehouse(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId).eq('branch_id', branchId);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);

      final response = await query.order('return_date', ascending: false);
      return response
          .map((json) => PurchaseReturnModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching purchase returns by branch: $e');
      return [];
    }
  }

  Future<List<PurchaseReturnModel>> getPurchaseReturnsForCurrentBranch({
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      if (_authService == null) return [];
      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;

      if (companyId == null || currentBranchId == null) return [];

      return await getPurchaseReturnsByBranch(
        companyId: companyId,
        branchId: currentBranchId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching purchase returns for current branch: $e');
      }
      return [];
    }
  }

  Future<PurchaseReturnModel?> getPurchaseReturnWithDetails(String returnId,
      {String? cashBoxId}) async {
    try {
      var query = _supabase.from('purchase_returns').select('''
            *,
            party:party_id(*),
            warehouses!fk_purchase_returns_warehouse(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('id', returnId);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);

      final response = await query.maybeSingle();
      if (response == null) return null;
      return PurchaseReturnModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching purchase return with details: $e');
      return null;
    }
  }

  Future<List<PurchaseReturnModel>> getPurchaseReturnsByCashBox(
      {required String companyId, required String cashBoxId}) async {
    try {
      final response = await _supabase
          .from('purchase_returns')
          .select('''
            *,
            party:party_id(*),
            warehouses!fk_purchase_returns_warehouse(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .eq('cash_box_id', cashBoxId)
          .order('return_date', ascending: false);

      return response
          .map((json) => PurchaseReturnModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching purchase returns by cash box: $e');
      return [];
    }
  }

  Future<List<PurchaseReturnItemModel>> getPurchaseReturnItems(
      String returnId) async {
    try {
      final response = await _supabase
          .from('purchase_return_items')
          .select('*, product:product_id(*)')
          .eq('return_id', returnId);
      return response
          .map((json) => PurchaseReturnItemModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching purchase return items: $e');
      return [];
    }
  }

  Future<List<PurchaseItemModel>> getOriginalPurchaseItems(
      String purchaseId) async {
    try {
      final response = await _supabase
          .from('purchase_items')
          .select('*, product:product_id(*)')
          .eq('purchase_id', purchaseId);
      return response.map((json) => PurchaseItemModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching original purchase items: $e');
      return [];
    }
  }

  Future<double> getExchangeRate(String currencyCode, {String? companyId}) {
    return CompanyExchangeRateService().getRate(currencyCode, companyId: companyId);
  }


  Future<List<Map<String, dynamic>>> getCurrencies() async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCurrencies)
          .select('*')
          .order('name');
      return response.map((json) => json).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching currencies: $e');
      return PurchaseReturnModel.supportedCurrencies;
    }
  }

  // ============================================================
  // ✅ إنشاء مرتجع مشتريات جديد (مع تمرير purchaseId بشكل صحيح)
  // ============================================================
  Future<PurchaseReturnModel?> createPurchaseReturn({
    required String purchaseId,
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime returnDate,
    required List<PurchaseReturnItemModel> items,
    String? reason,
    String currency = 'YER',
    double exchangeRate = 1.0,
    double bonusAmount = 0,
    required String companyId,
    required String userId,
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      if (items.isEmpty || !exchangeRate.isFinite || exchangeRate <= 0) {
        throw ArgumentError('بيانات المرتجع أو سعر الصرف غير صالحة');
      }

      // When the caller already selected a period, preserve it without a
      // network round-trip. The server revalidates its state at commit time.
      String? finalPeriodId = periodId;
      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        final period = await _periodService.getPeriodByDate(companyId, returnDate);
        if (period == null || period.isClosed) {
          throw StateError('لا توجد فترة مالية مفتوحة لتاريخ المرتجع');
        }
        finalPeriodId = period.id;
      }

      double subtotal = 0;
      double discountAmount = 0;
      double taxAmount = 0;
      for (final item in items) {
        if (!item.quantity.isFinite || item.quantity <= 0 ||
            !item.unitPrice.isFinite || item.unitPrice < 0 ||
            !item.discountAmount.isFinite || item.discountAmount < 0 ||
            !item.taxAmount.isFinite || item.taxAmount < 0) {
          throw ArgumentError('أحد أسطر المرتجع يحتوي على قيم غير صالحة');
        }
        subtotal += item.subtotal;
        discountAmount += item.discountAmount;
        taxAmount += item.taxAmount;
      }
      final totalAmount = subtotal - discountAmount + taxAmount;
      if (!totalAmount.isFinite || totalAmount <= 0 || bonusAmount < 0) {
        throw ArgumentError('إجمالي المرتجع غير صالح');
      }

      final now = DateTime.now();
      final draft = PurchaseReturnModel(
        returnNumber: '',
        returnDate: returnDate,
        purchaseId: purchaseId,
        partyId: partyId,
        branchId: branchId,
        warehouseId: warehouseId,
        subtotal: subtotal,
        discountAmount: discountAmount,
        bonusAmount: bonusAmount,
        taxAmount: taxAmount,
        totalAmount: totalAmount,
        currency: currency,
        exchangeRate: exchangeRate,
        reason: reason,
        status: PurchaseReturnModel.statusPending,
        createdBy: userId,
        companyId: companyId,
        createdAt: now,
        updatedAt: now,
        periodId: finalPeriodId,
        cashBoxId: cashBoxId,
      );

      final deviceId = await OfflineDatabase.instance.getOrCreateDeviceId();
      final document = await OfflineDocumentRepository().saveQueuedDocument(
        documentType: 'purchase_return',
        operationType: 'purchase_return.create',
        companyId: companyId,
        userId: userId,
        deviceId: deviceId,
        branchId: branchId,
        payload: {
          'header': draft.toJson(),
          'items': items.map((item) => item.toJson()).toList(),
        },
      );

      // The outbox worker calls the atomic RPC. A network failure leaves the
      // complete document queued locally; no partial server rows are created.
      await OfflineSyncService.instance.initialize();
      await OfflineSyncService.instance.syncPendingNow();

      final latest = await OfflineDocumentRepository().getById(
        companyId: companyId,
        documentId: document.documentId,
      );
      if (latest?.status == OfflineDocumentStatus.synced &&
          latest?.serverId != null) {
        final serverRow = await _supabase
            .from('purchase_returns')
            .select()
            .eq('id', latest!.serverId!)
            .single();
        return PurchaseReturnModel.fromJson(serverRow);
      }

      return PurchaseReturnModel.fromJson({
        ...draft.toJson(),
        'id': document.documentId,
        'return_number': document.localNumber,
        'status': 'pending',
      });
    } catch (e) {
      if (kDebugMode) print('Error queueing purchase_return: $e');
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث مرتجع مشتريات (مع تصحيح حقل purchase_id)
  // ============================================================
  Future<Map<String, dynamic>?> updatePurchaseReturn({
    required String returnId,
    required String purchaseId, // تم التصحيح هنا
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime returnDate,
    required List<PurchaseReturnItemModel> items,
    String? reason,
    String currency = 'YER',
    double exchangeRate = 1.0,
    double bonusAmount = 0,
    required String companyId,
    required String userId,
    String? periodId,
    String? cashBoxId,
  }) async {
    return {'success': false, 'error': 'لا يمكن تعديل مرتجع مرحّل قبل توفر مسار عكس ذري للقيد والصندوق والمخزون'};
  }

  // ============================================================
  // 🗑️ حذف مرتجع مشتريات (مع عكس الحركات بالكامل)
  // ============================================================
  Future<bool> cancelPurchaseReturn({
    required String returnId,
    String? reason,
  }) async {
    try {
      final response = await _supabase.rpc('cancel_return_v1', params: {
        'p_return_kind': 'purchase',
        'p_return_id': returnId,
        'p_reason': reason,
      });
      final result = Map<String, dynamic>.from(response as Map);
      return result['success'] == true;
    } catch (e) {
      debugPrint('تعذر إلغاء مرتجع المشتريات $returnId: $e');
      return false;
    }
  }

  /// Compatibility wrapper: cancel through the atomic ledger reversal RPC.
  Future<bool> deletePurchaseReturn(String returnId) async {
    return cancelPurchaseReturn(returnId: returnId);
  }

  Future<bool> updateReturnStatus(
      {required String returnId, required String status}) async {
    // Return status is a posting-state, not an editable UI field. Changing it
    // directly would bypass the atomic journal, stock and cash-box workflow.
    // Until a dedicated transactional status RPC exists, fail closed.
    debugPrint(
      'رفض تغيير حالة المرتجع $returnId مباشرةً إلى $status: يجب أن يتم التغيير عبر مسار ترحيل ذري',
    );
    return false;
  }

  Future<List<PurchaseReturnModel>> getReturnsByParty(
      {required String companyId,
      required String partyId,
      String? cashBoxId,
      String? periodId}) async {
    try {
      var query = _supabase
          .from('purchase_returns')
          .select(
              '*, party:party_id(*), warehouses!fk_purchase_returns_warehouse(*), purchase:purchase_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId)
          .eq('party_id', partyId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('return_date', ascending: false);
      return response
          .map((json) => PurchaseReturnModel.fromJson(json))
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<PurchaseReturnModel>> getReturnsByDateRange(
      {required String companyId,
      required DateTime startDate,
      required DateTime endDate,
      String? cashBoxId,
      String? periodId}) async {
    try {
      var query = _supabase
          .from('purchase_returns')
          .select(
              '*, party:party_id(*), warehouses!fk_purchase_returns_warehouse(*), purchase:purchase_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId)
          .gte('return_date', startDate.toIso8601String())
          .lte('return_date', endDate.toIso8601String());
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('return_date', ascending: false);
      return response
          .map((json) => PurchaseReturnModel.fromJson(json))
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<PurchaseReturnModel>> getReturnsByPurchase(
      {required String companyId,
      required String purchaseId,
      String? cashBoxId}) async {
    try {
      var query = _supabase
          .from('purchase_returns')
          .select(
              '*, party:party_id(*), warehouses!fk_purchase_returns_warehouse(*), purchase:purchase_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .eq('purchase_id', purchaseId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('return_date', ascending: false);
      return response
          .map((json) => PurchaseReturnModel.fromJson(json))
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getPurchaseReturnStats(String companyId,
      {String? cashBoxId, String? periodId}) async {
    try {
      final returns = await getPurchaseReturns(companyId,
          cashBoxId: cashBoxId, periodId: periodId);
      final activeReturns = returns
          .where((r) => r.status != PurchaseReturnModel.statusCancelled)
          .toList();
      double totalReturns = 0;
      int pendingCount = 0, completedCount = 0;
      for (var r in activeReturns) {
        totalReturns += r.baseAmount;
        if (r.status == PurchaseReturnModel.statusPending) pendingCount++;
        if (r.status == PurchaseReturnModel.statusCompleted) completedCount++;
      }
      return {
        'total': activeReturns.length,
        'totalReturns': totalReturns,
        'pending': pendingCount,
        'completed': completedCount,
        'cashBoxId': cashBoxId,
        'periodId': periodId
      };
    } catch (e) {
      return {
        'total': 0,
        'totalReturns': 0.0,
        'pending': 0,
        'completed': 0,
        'cashBoxId': cashBoxId,
        'periodId': periodId
      };
    }
  }

  Future<Map<String, dynamic>> getPurchaseReturnStatsByCashBox(
      {required String companyId, required String cashBoxId}) async {
    try {
      final returns = await getPurchaseReturnsByCashBox(
          companyId: companyId, cashBoxId: cashBoxId);
      final activeReturns = returns
          .where((r) => r.status != PurchaseReturnModel.statusCancelled)
          .toList();
      double totalReturns = 0;
      int pendingCount = 0, completedCount = 0;
      for (var r in activeReturns) {
        totalReturns += r.baseAmount;
        if (r.status == PurchaseReturnModel.statusPending) pendingCount++;
        if (r.status == PurchaseReturnModel.statusCompleted) completedCount++;
      }
      return {
        'total': activeReturns.length,
        'totalReturns': totalReturns,
        'pending': pendingCount,
        'completed': completedCount,
        'cashBoxId': cashBoxId
      };
    } catch (e) {
      return {
        'total': 0,
        'totalReturns': 0.0,
        'pending': 0,
        'completed': 0,
        'cashBoxId': cashBoxId
      };
    }
  }

  Future<Map<String, dynamic>> getReturnStatsByDateRange(
      {required String companyId,
      required DateTime startDate,
      required DateTime endDate,
      String? cashBoxId}) async {
    try {
      final returns = await getReturnsByDateRange(
          companyId: companyId,
          startDate: startDate,
          endDate: endDate,
          cashBoxId: cashBoxId);
      final activeReturns = returns
          .where((r) => r.status != PurchaseReturnModel.statusCancelled)
          .toList();
      double totalReturns = 0;
      int pendingCount = 0, completedCount = 0;
      for (var r in activeReturns) {
        totalReturns += r.baseAmount;
        if (r.status == PurchaseReturnModel.statusPending) pendingCount++;
        if (r.status == PurchaseReturnModel.statusCompleted) completedCount++;
      }
      return {
        'total': activeReturns.length,
        'totalReturns': totalReturns,
        'pending': pendingCount,
        'completed': completedCount,
        'cashBoxId': cashBoxId
      };
    } catch (e) {
      return {
        'total': 0,
        'totalReturns': 0.0,
        'pending': 0,
        'completed': 0,
        'cashBoxId': cashBoxId
      };
    }
  }

}
