// lib/services/sales_return_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'company_exchange_rate_service.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_database.dart';
import '../data/offline/offline_document_repository.dart';
import '../data/offline/offline_operation_id.dart';
import 'offline_sync_service.dart';
import '../models/sales_return_model.dart';
import '../models/sales_return_item_model.dart';
import '../models/sales_invoice_item_model.dart';
import 'auth_service.dart';
import 'period_service.dart';

class SalesReturnService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final PeriodService _periodService = PeriodService();

  AuthService? _authService;

  void setAuthService(AuthService authService) {
    _authService = authService;
  }

  Future<List<SalesReturnModel>> _getQueuedSalesReturnRevisions({
    required String companyId,
    String? branchId,
    String? cashBoxId,
    String? periodId,
    String? partyId,
    String? invoiceId,
  }) async {
    const statuses = [
      OfflineDocumentStatus.pending,
      OfflineDocumentStatus.syncing,
      OfflineDocumentStatus.failed,
    ];
    final revisions = <SalesReturnModel>[];
    final documents = OfflineDocumentRepository();
    for (final status in statuses) {
      final records = await documents.getByStatus(
        companyId: companyId,
        status: status,
        branchId: branchId,
        limit: null,
      );
      for (final record in records) {
        if (record.documentType != 'sales_return_update') continue;
        final rawHeader = record.payload['header'];
        final returnId = record.payload['return_id']?.toString();
        if (rawHeader is! Map || returnId == null || returnId.isEmpty) continue;
        final header = Map<String, dynamic>.from(rawHeader)
          ..['id'] = returnId
          ..['return_number'] = rawHeader['return_number'] ?? record.localNumber
          ..['document_version'] =
              ((record.payload['expected_version'] as num?)?.toInt() ?? 1) + 2
          ..['status'] = SalesReturnModel.statusPending;
        final revision = SalesReturnModel.fromJson(header);
        if (cashBoxId != null && revision.cashBoxId != cashBoxId) continue;
        if (periodId != null && revision.periodId != periodId) continue;
        if (partyId != null && revision.partyId != partyId) continue;
        if (invoiceId != null && revision.originalInvoiceId != invoiceId) continue;
        revisions.removeWhere((item) => item.id == returnId);
        revisions.add(revision);
      }
    }
    return revisions;
  }

  Future<Set<String>> _getQueuedSalesReturnCancellationIds({
    required String companyId,
    String? branchId,
  }) async {
    const statuses = [
      OfflineDocumentStatus.pending,
      OfflineDocumentStatus.syncing,
      OfflineDocumentStatus.failed,
      OfflineDocumentStatus.synced,
      OfflineDocumentStatus.conflict,
      OfflineDocumentStatus.rejected,
    ];
    final ids = <String>{};
    final documents = OfflineDocumentRepository();
    for (final status in statuses) {
      final records = await documents.getByStatus(
        companyId: companyId,
        status: status,
        branchId: branchId,
        limit: null,
      );
      for (final record in records) {
        if (record.documentType != 'sales_return_cancel' ||
            record.status == OfflineDocumentStatus.conflict ||
            record.status == OfflineDocumentStatus.rejected) {
          continue;
        }
        final returnId = record.payload['return_id']?.toString();
        if (returnId != null && returnId.isNotEmpty) ids.add(returnId);
      }
    }
    return ids;
  }

  // ============================================================
  // ✅ دالة الحصول على رصيد الصندوق المحدثة (تقرأ من الجدول المباشر)
  // ============================================================
  Future<double> getCashBoxBalance(String cashBoxId) async {
    try {
      final result = await _supabase
          .from('cash_boxes')
          .select('base_currency_balance') // 👈 الحقل الجديد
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
  // 📋 جلب جميع مرتجعات المبيعات لشركة معينة (مع دعم الصندوق)
  // ============================================================
  Future<List<SalesReturnModel>> getSalesReturns(
    String companyId, {
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      var query = _supabase.from('sales_returns').select('''
            *,
            party:party_id(*),
            warehouses!fk_sales_returns_warehouse(*),
            original_invoice:original_invoice_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId)
          .neq('status', 'cancelled');

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);

      final response = await query.order('return_date', ascending: false);
      final returns = response.map((json) => SalesReturnModel.fromJson(json)).toList();
      final cancelledIds = await _getQueuedSalesReturnCancellationIds(
        companyId: companyId,
      );
      returns.removeWhere((item) => cancelledIds.contains(item.id));
      final revisions = await _getQueuedSalesReturnRevisions(
        companyId: companyId,
        cashBoxId: cashBoxId,
        periodId: periodId,
      );
      final revisedIds = revisions.map((item) => item.id).whereType<String>().toSet();
      returns.removeWhere((item) => revisedIds.contains(item.id));
      returns.addAll(revisions);
      return returns;
    } catch (e) {
      if (kDebugMode) print('Error fetching sales returns: $e');
      try {
        return await _getQueuedSalesReturnRevisions(
          companyId: companyId,
          cashBoxId: cashBoxId,
          periodId: periodId,
        );
      } catch (localError) {
        if (kDebugMode) print('Error fetching queued sales return revisions: $localError');
        return [];
      }
    }
  }

  Future<List<SalesReturnModel>> getSalesReturnsByPeriod(
      {required String companyId,
      required String periodId,
      String? cashBoxId}) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) return [];

      var query = _supabase
          .from('sales_returns')
          .select('''
            *,
            party:party_id(*),
            warehouses!fk_sales_returns_warehouse(*),
            original_invoice:original_invoice_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('period_id', periodId)
          .gte('return_date', period.startDate.toIso8601String())
          .lte('return_date', period.endDate.toIso8601String());

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);

      final response = await query.order('return_date', ascending: false);
      final returns = response.map((json) => SalesReturnModel.fromJson(json)).toList();
      final cancelledIds = await _getQueuedSalesReturnCancellationIds(
        companyId: companyId,
      );
      returns.removeWhere((item) => cancelledIds.contains(item.id));
      return returns;
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesReturnModel>> getSalesReturnsByBranch(
      {required String companyId,
      required String branchId,
      String? cashBoxId,
      String? periodId}) async {
    try {
      var query = _supabase.from('sales_returns').select('''
            *,
            party:party_id(*),
            warehouses!fk_sales_returns_warehouse(*),
            original_invoice:original_invoice_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId)
          .neq('status', 'cancelled').eq('branch_id', branchId);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);

      final response = await query.order('return_date', ascending: false);
      final returns = response.map((json) => SalesReturnModel.fromJson(json)).toList();
      final cancelledIds = await _getQueuedSalesReturnCancellationIds(
        companyId: companyId,
        branchId: branchId,
      );
      returns.removeWhere((item) => cancelledIds.contains(item.id));
      return returns;
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesReturnModel>> getSalesReturnsForCurrentBranch(
      {String? cashBoxId, String? periodId}) async {
    try {
      if (_authService == null) return [];
      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;

      if (companyId == null || currentBranchId == null) return [];
      return await getSalesReturnsByBranch(
          companyId: companyId,
          branchId: currentBranchId,
          cashBoxId: cashBoxId,
          periodId: periodId);
    } catch (e) {
      return [];
    }
  }

  Future<SalesReturnModel?> getSalesReturnWithDetails(String returnId,
      {String? cashBoxId}) async {
    try {
      var query = _supabase.from('sales_returns').select('''
            *,
            party:party_id(*),
            warehouses!fk_sales_returns_warehouse(*),
            original_invoice:original_invoice_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('id', returnId);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);

      final response = await query.maybeSingle();
      if (response == null) return null;
      return SalesReturnModel.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  Future<List<SalesReturnModel>> getSalesReturnsByCashBox(
      {required String companyId, required String cashBoxId}) async {
    try {
      final response = await _supabase
          .from('sales_returns')
          .select('''
            *,
            party:party_id(*),
            warehouses!fk_sales_returns_warehouse(*),
            original_invoice:original_invoice_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('cash_box_id', cashBoxId)
          .order('return_date', ascending: false);
      final returns = response.map((json) => SalesReturnModel.fromJson(json)).toList();
      final cancelledIds = await _getQueuedSalesReturnCancellationIds(
        companyId: companyId,
      );
      returns.removeWhere((item) => cancelledIds.contains(item.id));
      return returns;
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesReturnItemModel>> getSalesReturnItems(
      String returnId) async {
    try {
      final response = await _supabase
          .from('sales_return_items')
          .select('*, product:product_id(*)')
          .eq('return_id', returnId);
      return response
          .map((json) => SalesReturnItemModel.fromJson(json))
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesInvoiceItemModel>> getOriginalInvoiceItems(
      String invoiceId) async {
    try {
      final response = await _supabase
          .from('sales_invoice_items')
          .select('*, product:product_id(*)')
          .eq('invoice_id', invoiceId);
      return response
          .map((json) => SalesInvoiceItemModel.fromJson(json))
          .toList();
    } catch (e) {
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
      return SalesReturnModel.supportedCurrencies;
    }
  }

  // ============================================================
  // ✅ إنشاء مرتجع مبيعات جديد (مسار موحد للمخزون والصندوق)
  // ============================================================
  Future<SalesReturnModel?> createSalesReturn({
    required String originalInvoiceId,
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime returnDate,
    required List<SalesReturnItemModel> items,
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
      final draft = SalesReturnModel(
        returnNumber: '',
        returnDate: returnDate,
        originalInvoiceId: originalInvoiceId,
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
        status: SalesReturnModel.statusPending,
        createdBy: userId,
        companyId: companyId,
        createdAt: now,
        updatedAt: now,
        periodId: finalPeriodId,
        cashBoxId: cashBoxId,
      );

      final deviceId = await OfflineDatabase.instance.getOrCreateDeviceId();
      final document = await OfflineDocumentRepository().saveQueuedDocument(
        documentType: 'sales_return',
        operationType: 'sales_return.create',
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
            .from('sales_returns')
            .select()
            .eq('id', latest!.serverId!)
            .single();
        return SalesReturnModel.fromJson(serverRow);
      }

      return SalesReturnModel.fromJson({
        ...draft.toJson(),
        'id': document.documentId,
        'return_number': document.localNumber,
        'status': 'pending',
      });
    } catch (e) {
      if (kDebugMode) print('Error queueing sales_return: $e');
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث مرتجع مبيعات (مع مسار العكس النظامي Reversal)
  // ============================================================
  Future<Map<String, dynamic>?> updateSalesReturn({
    required String returnId,
    required String originalInvoiceId,
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime returnDate,
    required List<SalesReturnItemModel> items,
    String? reason,
    String currency = 'YER',
    double exchangeRate = 1.0,
    double bonusAmount = 0,
    required String companyId,
    required String userId,
    String? periodId,
    String? cashBoxId,
    required int expectedVersion,
    String? returnNumber,
  }) async {
    if (returnId.trim().isEmpty || originalInvoiceId.trim().isEmpty || items.isEmpty || expectedVersion < 1) {
      throw ArgumentError('معرّف المرتجع والفاتورة الأصلية وأصناف المرتجع مطلوبة');
    }
    if (!exchangeRate.isFinite || exchangeRate <= 0 || !bonusAmount.isFinite || bonusAmount < 0) {
      throw ArgumentError('سعر الصرف أو البونص غير صالح');
    }
    if (_supabase.auth.currentUser?.id != userId) {
      throw StateError('هوية منفذ التعديل لا تطابق جلسة المستخدم الحالية');
    }

    Map<String, dynamic>? current;
    try {
      current = await _supabase
          .from('sales_returns')
          .select('id,company_id,document_version,original_invoice_id,party_id,branch_id,warehouse_id,period_id,cash_box_id,status,return_number')
          .eq('id', returnId)
          .eq('company_id', companyId)
          .maybeSingle();
      if (current == null) throw StateError('مرتجع المبيعات غير موجود في الشركة الحالية');
      if (current['status'] == 'cancelled') throw StateError('لا يمكن تعديل مرتجع ملغى');
      if (current['original_invoice_id']?.toString() != originalInvoiceId ||
          current['party_id']?.toString() != partyId ||
          current['branch_id']?.toString() != branchId ||
          current['warehouse_id']?.toString() != warehouseId) {
        throw StateError('تعديل المرتجع لا يسمح بتغيير الفاتورة الأصلية أو العميل أو الفرع أو المستودع');
      }
      final currentVersion = (current['document_version'] as num?)?.toInt() ?? 1;
      if (expectedVersion != currentVersion) {
        throw StateError('تعارض تعديل المرتجع: الإصدار الحالي $currentVersion وليس $expectedVersion');
      }
    } catch (error) {
      final message = error.toString().toLowerCase();
      const transportMarkers = [
        'socketexception','failed host lookup','network is unreachable',
        'connection refused','connection reset','clientexception',
        'handshakeexception','connection timed out','failed to fetch',
      ];
      if (!transportMarkers.any(message.contains)) rethrow;
      current = null;
    }
    final version = expectedVersion;

    var subtotal = 0.0;
    var discount = 0.0;
    var tax = 0.0;
    final itemPayloads = <Map<String, dynamic>>[];
    for (final item in items) {
      if (!item.quantity.isFinite || item.quantity <= 0 ||
          !item.unitPrice.isFinite || item.unitPrice < 0 ||
          !item.discountAmount.isFinite || item.discountAmount < 0 ||
          !item.taxAmount.isFinite || item.taxAmount < 0 ||
          item.discountAmount > item.quantity * item.unitPrice) {
        throw ArgumentError('أحد أسطر المرتجع يحتوي على قيم غير صالحة');
      }
      if (item.productId != null && (item.sourceItemId == null || item.sourceItemId!.isEmpty)) {
        throw ArgumentError('يجب ربط كل صنف مخزني بسطره الأصلي في فاتورة البيع');
      }
      final lineSubtotal = item.quantity * item.unitPrice;
      final lineTotal = lineSubtotal - item.discountAmount + item.taxAmount;
      subtotal += lineSubtotal;
      discount += item.discountAmount;
      tax += item.taxAmount;
      itemPayloads.add({
        'product_id': item.productId,
        'source_item_id': item.sourceItemId,
        'product_name': item.productName ?? '',
        'quantity': item.quantity,
        'unit_price': item.unitPrice,
        'discount_amount': item.discountAmount,
        'tax_amount': item.taxAmount,
        'total': lineTotal,
        'reason': item.reason,
        if (item.selectedUnitId != null) 'selected_unit_id': item.selectedUnitId,
        if (item.selectedUnitName != null) 'selected_unit_name': item.selectedUnitName,
        if (item.selectedQuantity != null) 'selected_quantity': item.selectedQuantity,
        if (item.unitFactorToBase != null) 'unit_factor_to_base': item.unitFactorToBase,
      });
    }
    final total = subtotal - discount + tax;
    if (!total.isFinite || total <= 0) throw ArgumentError('إجمالي المرتجع غير صالح');

    final effectivePeriodId = periodId ?? current?['period_id']?.toString();
    final effectiveCashBoxId = cashBoxId ?? current?['cash_box_id']?.toString();
    final operationDocumentId = newOfflineOperationId();
    final header = <String, dynamic>{
      'company_id': companyId,
      'created_by': userId,
      'party_id': partyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'original_invoice_id': originalInvoiceId,
      'return_number': returnNumber ?? current?['return_number'],
      'date': returnDate.toIso8601String().split('T').first,
      'return_date': returnDate.toIso8601String().split('T').first,
      'period_id': effectivePeriodId,
      'cash_box_id': effectiveCashBoxId,
      'currency': currency,
      'exchange_rate': exchangeRate,
      'subtotal': subtotal,
      'discount_amount': discount,
      'tax_amount': tax,
      'total_amount': total,
      'bonus_amount': bonusAmount,
      'reason': reason,
    };

    await OfflineDocumentRepository().saveQueuedDocument(
      documentType: 'sales_return_update',
      operationType: 'sales_return.update',
      companyId: companyId,
      userId: userId,
      deviceId: await OfflineDatabase.instance.getOrCreateDeviceId(),
      documentId: operationDocumentId,
      localNumber: 'UPDATE-$returnId-$version',
      branchId: branchId,
      payload: {
        'operation': 'update',
        'return_id': returnId,
        'original_invoice_id': originalInvoiceId,
        'expected_version': version,
        'header': header,
        'items': itemPayloads,
      },
    );

    if (current != null) {
      await OfflineSyncService.instance.initialize();
      await OfflineSyncService.instance.syncPendingNow();
    }
    final queued = await OfflineDocumentRepository().getById(
      companyId: companyId,
      documentId: operationDocumentId,
    );
    if (queued?.status == OfflineDocumentStatus.synced) {
      final row = await _supabase
          .from('sales_returns')
          .select()
          .eq('id', returnId)
          .eq('company_id', companyId)
          .single();
      return {'success': true, 'pending': false, 'return': SalesReturnModel.fromJson(row)};
    }
    if (queued?.status == OfflineDocumentStatus.conflict ||
        queued?.status == OfflineDocumentStatus.rejected) {
      throw StateError(queued?.lastError ?? 'تعارض تعديل مرتجع المبيعات؛ لم تُطبق التغييرات');
    }
    return {'success': true, 'pending': true, 'return_id': returnId};
  }

  // ============================================================
  // 🗑️ حذف مرتجع مبيعات (مع عكس الحركات بالكامل)
  // ============================================================
  Future<bool> cancelSalesReturn({
    required String returnId,
    String? reason,
  }) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      final auth = _authService ?? AuthService();
      final companyId = await auth.getCurrentCompanyId();
      if (userId == null || companyId == null || returnId.trim().isEmpty) {
        return false;
      }

      final deviceId = await OfflineDatabase.instance.getOrCreateDeviceId();
      final branchId = auth.currentBranchId;
      final queued = await OfflineDocumentRepository().saveQueuedDocument(
        documentType: 'sales_return_cancel',
        operationType: 'sales_return.cancel',
        companyId: companyId,
        userId: userId,
        deviceId: deviceId,
        branchId: branchId,
        payload: {
          'return_id': returnId,
          'reason': reason,
        },
      );
      await OfflineSyncService.instance.initialize();
      await OfflineSyncService.instance.syncPendingNow();

      final latest = await OfflineDocumentRepository().getById(
        companyId: companyId,
        documentId: queued.documentId,
      );
      return latest != null &&
          latest.status != OfflineDocumentStatus.conflict &&
          latest.status != OfflineDocumentStatus.rejected;
    } catch (e) {
      debugPrint('تعذر إدراج إلغاء مرتجع المبيعات في Outbox $returnId: $e');
      return false;
    }
  }

  /// Compatibility wrapper: preserve the historical API while performing
  /// an audited cancellation instead of deleting posted ledger records.
  Future<bool> deleteSalesReturn(String returnId) async {
    return cancelSalesReturn(returnId: returnId);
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

  Future<List<SalesReturnModel>> getReturnsByParty(
      {required String companyId,
      required String partyId,
      String? cashBoxId,
      String? periodId}) async {
    try {
      var query = _supabase
          .from('sales_returns')
          .select(
              '*, party:party_id(*), warehouses!fk_sales_returns_warehouse(*), original_invoice:original_invoice_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('party_id', partyId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('return_date', ascending: false);
      final returns = response.map((json) => SalesReturnModel.fromJson(json)).toList();
      final cancelledIds = await _getQueuedSalesReturnCancellationIds(
        companyId: companyId,
      );
      returns.removeWhere((item) => cancelledIds.contains(item.id));
      return returns;
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesReturnModel>> getReturnsByDateRange(
      {required String companyId,
      required DateTime startDate,
      required DateTime endDate,
      String? cashBoxId,
      String? periodId}) async {
    try {
      var query = _supabase
          .from('sales_returns')
          .select(
              '*, party:party_id(*), warehouses!fk_sales_returns_warehouse(*), original_invoice:original_invoice_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .gte('return_date', startDate.toIso8601String())
          .lte('return_date', endDate.toIso8601String());
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('return_date', ascending: false);
      final returns = response.map((json) => SalesReturnModel.fromJson(json)).toList();
      final cancelledIds = await _getQueuedSalesReturnCancellationIds(
        companyId: companyId,
      );
      returns.removeWhere((item) => cancelledIds.contains(item.id));
      return returns;
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesReturnModel>> getReturnsByInvoice(
      {required String companyId,
      required String invoiceId,
      String? cashBoxId}) async {
    try {
      var query = _supabase
          .from('sales_returns')
          .select(
              '*, party:party_id(*), warehouses!fk_sales_returns_warehouse(*), original_invoice:original_invoice_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('original_invoice_id', invoiceId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('return_date', ascending: false);
      final returns = response.map((json) => SalesReturnModel.fromJson(json)).toList();
      final cancelledIds = await _getQueuedSalesReturnCancellationIds(
        companyId: companyId,
      );
      returns.removeWhere((item) => cancelledIds.contains(item.id));
      return returns;
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getSalesReturnStats(String companyId,
      {String? cashBoxId, String? periodId}) async {
    try {
      final returns = await getSalesReturns(companyId,
          cashBoxId: cashBoxId, periodId: periodId);
      final activeReturns = returns
          .where((r) => r.status != SalesReturnModel.statusCancelled)
          .toList();
      double totalReturns = 0;
      int pendingCount = 0, completedCount = 0;
      for (var r in activeReturns) {
        totalReturns += r.baseAmount;
        if (r.status == SalesReturnModel.statusPending) pendingCount++;
        if (r.status == SalesReturnModel.statusCompleted) completedCount++;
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

  Future<Map<String, dynamic>> getSalesReturnStatsByCashBox(
      {required String companyId, required String cashBoxId}) async {
    try {
      final returns = await getSalesReturnsByCashBox(
          companyId: companyId, cashBoxId: cashBoxId);
      final activeReturns = returns
          .where((r) => r.status != SalesReturnModel.statusCancelled)
          .toList();
      double totalReturns = 0;
      int pendingCount = 0, completedCount = 0;
      for (var r in activeReturns) {
        totalReturns += r.baseAmount;
        if (r.status == SalesReturnModel.statusPending) pendingCount++;
        if (r.status == SalesReturnModel.statusCompleted) completedCount++;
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
          .where((r) => r.status != SalesReturnModel.statusCancelled)
          .toList();
      double totalReturns = 0;
      int pendingCount = 0, completedCount = 0;
      for (var r in activeReturns) {
        totalReturns += r.baseAmount;
        if (r.status == SalesReturnModel.statusPending) pendingCount++;
        if (r.status == SalesReturnModel.statusCompleted) completedCount++;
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
