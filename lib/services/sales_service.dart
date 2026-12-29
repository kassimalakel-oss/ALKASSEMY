// lib/services/sales_service.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline.dart';
import 'offline_sync_service.dart';
import '../models/sales_invoice_model.dart';
import '../models/sales_invoice_item_model.dart';
import '../services/subscription_service.dart';
import 'tax_service.dart';
import 'accounting_service.dart';
import 'notification_service.dart';
import 'auth_service.dart';
import 'period_service.dart';
import 'voucher_service.dart';

import 'package:easy_localization/easy_localization.dart';
class SalesService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final TaxService _taxService = TaxService();
  final AccountingService _accountingService = AccountingService();
  final NotificationService _notificationService = NotificationService();
  final SubscriptionService _subscriptionService = SubscriptionService();
  final PeriodService _periodService = PeriodService();
  final VoucherService _voucherService = VoucherService();

  final OfflineDocumentRepository _offlineDocuments =
      OfflineDocumentRepository();
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();

  /// Treat server-side authorization/business errors as online responses.
  /// Only transport failures or a timeout switch invoice creation to local queue.
  Future<bool> _hasBackendConnection(String branchId) async {
    try {
      await _supabase
          .from('company_branches')
          .select('id')
          .eq('id', branchId)
          .limit(1)
          .timeout(const Duration(seconds: 4));
      return true;
    } on TimeoutException {
      return false;
    } catch (error) {
      final message = error.toString().toLowerCase();
      const transportMarkers = [
        'socketexception',
        'failed host lookup',
        'network is unreachable',
        'connection refused',
        'connection reset',
        'clientexception',
        'handshakeexception',
        'connection timed out',
        'failed to fetch',
      ];
      return !transportMarkers.any(message.contains);
    }
  }

  /// Captures acquisition cost from the local product snapshot. Offline
  /// invoices are rejected when a stock item's historical cost is unavailable.
  Future<List<SalesInvoiceItemModel>> _withCostSnapshots({
    required List<SalesInvoiceItemModel> items,
    required String companyId,
    required String branchId,
    required String warehouseId,
    required String baseCurrencyCode,
    required bool allowNetworkLookup,
  }) async {
    final cached = <String, Map<String, dynamic>>{};
    // Load the company-wide snapshot first, then let the branch-specific
    // snapshot override it when both contain the same product.
    for (final scope in <String>{'', branchId}) {
      final records = await _offlineCache.getAll(
        companyId: companyId,
        branchId: scope,
        entityType: 'products',
      );
      for (final record in records) {
        cached[record.entityId] = record.payload;
      }
    }

    final prepared = <SalesInvoiceItemModel>[];
    for (final item in items) {
      if (item.productId == null) {
        prepared.add(item);
        continue;
      }
      double? cost = item.costPerUnitBase;
      String? costCurrency = item.costCurrencyCode;
      if (cost != null && costCurrency == null) {
        throw StateError('تكلفة الصنف محفوظة دون رمز عملتها؛ أوقف المعالجة لمنع اختلاف العملة الأساسية.');
      }
      final cachedProduct = cached[item.productId!];
      if (cost == null && item.id != null) {
        throw StateError('هذا السطر قديم ولا يحتوي على تكلفة تاريخية محفوظة؛ لا يمكن استبدالها بسعر الشراء الحالي عند تعديل الفاتورة.');
      }
      final rawCachedCost = cachedProduct?['purchase_price'];
      if (cost == null && allowNetworkLookup) {
        final resolved = await _supabase.rpc(
          'get_product_warehouse_average_cost',
          params: {
            'p_company_id': companyId,
            'p_product_id': item.productId,
            'p_warehouse_id': warehouseId,
          },
        );
        if (resolved is num && resolved.isFinite && resolved >= 0) {
          cost = resolved.toDouble();
          costCurrency = baseCurrencyCode;
        } else {
          throw StateError(
            'لا يوجد متوسط تكلفة مخزني موثوق للصنف ${item.productName ?? item.productId} في هذا المخزن؛ توجد فجوة أو رصيد تاريخي يحتاج إلى تسوية قبل البيع.',
          );
        }
      }
      if (cost == null && !allowNetworkLookup && rawCachedCost != null) {
        // Offline-only fallback: retain the last synchronized base-currency cost.
        costCurrency = cachedProduct?['purchase_price_currency_code']?.toString() ?? baseCurrencyCode;
        cost = rawCachedCost is num
            ? rawCachedCost.toDouble()
            : double.tryParse(rawCachedCost.toString());
      }
      if (cost == null || !cost.isFinite || cost < 0) {
        throw StateError(
          'تعذر حفظ تكلفة الشراء التاريخية للصنف ${item.productName ?? item.productId}. حدّث بيانات الأصناف قبل إنشاء الفاتورة.',
        );
      }
      if (costCurrency == null || costCurrency != baseCurrencyCode) {
        throw StateError(
          'عملة تكلفة الصنف لا تطابق العملة الأساسية الحالية؛ يلزم إعادة تحديد تكلفة الصنف قبل البيع.',
        );
      }
      prepared.add(SalesInvoiceItemModel(
        id: item.id,
        invoiceId: item.invoiceId,
        productId: item.productId,
        productName: item.productName,
        quantity: item.quantity,
        unitPrice: item.unitPrice,
        discountPercent: item.discountPercent,
        discountAmount: item.discountAmount,
        taxRate: item.taxRate,
        taxAmount: item.taxAmount,
        total: item.total,
        costPerUnitBase: cost,
        costCurrencyCode: costCurrency,
        createdAt: item.createdAt,
        product: item.product,
        expiryDate: item.expiryDate,
      ));
    }
    return prepared;
  }

  Future<SalesInvoiceModel> _saveOfflineSalesInvoice({
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime date,
    DateTime? dueDate,
    required List<SalesInvoiceItemModel> items,
    required double discountPercent,
    required double taxRate,
    required double bonusPercent,
    required double bonusAmount,
    required String currency,
    required double exchangeRate,
    required String paymentMethod,
    required double paidAmount,
    required String paymentStatus,
    String? notes,
    required String companyId,
    required String userId,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
    required String baseCurrencyCode,
  }) async {
    items = await _withCostSnapshots(
      items: items,
      companyId: companyId,
      branchId: branchId,
      warehouseId: warehouseId,
      baseCurrencyCode: baseCurrencyCode,
      allowNetworkLookup: false,
    );
    if (items.isEmpty) {
      throw ArgumentError('لا يمكن حفظ فاتورة بيع دون أصناف');
    }
    for (final item in items) {
      if (item.quantity <= 0 || item.unitPrice < 0) {
        throw ArgumentError('كمية الصنف يجب أن تكون موجبة وسعره غير سالب');
      }
    }

    final calculations = _calculateInvoiceTotals(
      items: items,
      discountPercent: discountPercent,
      bonusPercent: bonusPercent,
      bonusAmount: bonusAmount,
      taxRate: taxRate,
      paidAmount: paidAmount,
    );
    final now = DateTime.now();
    final deviceId = await OfflineDeviceIdentity.id;
    final documentId = newOfflineOperationId();
    final localNumber =
        'LOCAL-${deviceId.substring(0, deviceId.length < 8 ? deviceId.length : 8)}-'
        '${now.microsecondsSinceEpoch}';

    final itemPayloads = <Map<String, dynamic>>[];
    for (final item in items) {
      final itemSubtotal = item.quantity * item.unitPrice;
      final itemDiscount = item.discountAmount > 0
          ? item.discountAmount
          : itemSubtotal * (item.discountPercent / 100);
      final itemAfterDiscount = itemSubtotal - itemDiscount;
      final itemTax = itemAfterDiscount * (item.taxRate / 100);
      final itemTotal = itemAfterDiscount + itemTax;
      itemPayloads.add(SalesInvoiceItemModel(
        invoiceId: documentId,
        productId: item.productId,
        productName: item.productName,
        quantity: item.quantity,
        unitPrice: item.unitPrice,
        discountPercent: item.discountPercent,
        discountAmount: itemDiscount,
        taxRate: item.taxRate,
        taxAmount: itemTax,
        total: itemTotal,
        costPerUnitBase: item.costPerUnitBase,
        costCurrencyCode: item.costCurrencyCode,
        createdAt: now,
        expiryDate: item.expiryDate,
      ).toJson());
    }

    final header = <String, dynamic>{
      'id': documentId,
      'invoice_number': localNumber,
      'date': date.toIso8601String().split('T').first,
      if (dueDate != null)
        'due_date': dueDate.toIso8601String().split('T').first,
      'party_id': partyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'subtotal': calculations['subtotal'],
      'discount_percent': discountPercent,
      'discount_amount': calculations['discountAmount'],
      'bonus_percent': calculations['bonusPercent'],
      'bonus_amount': calculations['bonusAmount'],
      'tax_rate': taxRate,
      'tax_amount': calculations['taxAmount'],
      'total_amount': calculations['totalAmount'],
      'paid_amount': paidAmount,
      'remaining_amount': calculations['remainingAmount'],
      'currency': currency,
      'exchange_rate': exchangeRate,
      'base_currency_code': baseCurrencyCode,
      'status': SalesInvoiceModel.statusDraft,
      'requested_status': SalesInvoiceModel.statusConfirmed,
      'payment_status': paymentStatus,
      'payment_method': paymentMethod,
      'notes': notes,
      'created_by': userId,
      'company_id': companyId,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'period_id': periodId,
      'cash_box_id': cashBoxId,
      'cost_center_id': costCenterId,
      'is_posted': false,
      'validation_deferred_until_sync': true,
    };

    final saved = await _offlineDocuments.saveQueuedDocument(
      documentType: 'sales_invoice',
      operationType: 'sales_invoice.create',
      companyId: companyId,
      branchId: branchId,
      userId: userId,
      deviceId: deviceId,
      documentId: documentId,
      localNumber: localNumber,
      payload: {
        'header': header,
        'items': itemPayloads,
      },
    );

    // Start delivery immediately after the local document and outbox event
    // have committed together. The durable outbox remains the source of truth.
    unawaited(OfflineSyncService.instance.syncPendingNow());

    return SalesInvoiceModel(
      id: saved.documentId,
      invoiceNumber: saved.localNumber,
      date: date,
      dueDate: dueDate,
      partyId: partyId,
      branchId: branchId,
      warehouseId: warehouseId,
      subtotal: calculations['subtotal']!,
      discountPercent: discountPercent,
      discountAmount: calculations['discountAmount']!,
      bonusPercent: calculations['bonusPercent']!,
      bonusAmount: calculations['bonusAmount']!,
      taxRate: taxRate,
      taxAmount: calculations['taxAmount']!,
      totalAmount: calculations['totalAmount']!,
      paidAmount: paidAmount,
      remainingAmount: calculations['remainingAmount']!,
      currency: currency,
      exchangeRate: exchangeRate,
      baseCurrencyCode: baseCurrencyCode,
      status: SalesInvoiceModel.statusDraft,
      paymentStatus: paymentStatus,
      paymentMethod: paymentMethod,
      notes: notes,
      createdBy: userId,
      companyId: companyId,
      createdAt: now,
      updatedAt: now,
      periodId: periodId,
      cashBoxId: cashBoxId,
      costCenterId: costCenterId,
    );
  }

  Future<List<SalesInvoiceModel>> _getOfflineSalesInvoices({
    required String companyId,
    String? branchId,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
    Set<String>? serverIds,
  }) async {
    const statuses = [
      OfflineDocumentStatus.pending,
      OfflineDocumentStatus.synced,
      OfflineDocumentStatus.syncing,
      OfflineDocumentStatus.failed,
      OfflineDocumentStatus.conflict,
      OfflineDocumentStatus.rejected,
    ];
    final invoices = <SalesInvoiceModel>[];
    final revisedInvoiceIds = <String>{};
    final cancelledInvoiceIds = <String>{};
    for (final status in statuses) {
      final records = await _offlineDocuments.getByStatus(
        companyId: companyId,
        status: status,
        branchId: branchId,
      );
      for (final record in records) {
        if (record.documentType == 'sales_invoice_cancel') {
          if (record.status != OfflineDocumentStatus.conflict &&
              record.status != OfflineDocumentStatus.rejected) {
            final cancelledId = record.payload['invoice_id']?.toString();
            if (cancelledId != null && cancelledId.isNotEmpty) {
              cancelledInvoiceIds.add(cancelledId);
            }
          }
          continue;
        }
        if (record.documentType == 'sales_invoice_update') {
          if (record.status == OfflineDocumentStatus.conflict ||
              record.status == OfflineDocumentStatus.rejected ||
              (record.status == OfflineDocumentStatus.synced &&
                  serverIds?.contains(record.payload['invoice_id']?.toString()) == true)) {
            continue;
          }
          final invoiceId = record.payload['invoice_id']?.toString();
          final rawHeader = record.payload['header'];
          if (invoiceId == null || rawHeader is! Map) continue;
          final header = Map<String, dynamic>.from(rawHeader)
            ..['id'] = invoiceId
            ..['invoice_number'] = rawHeader['invoice_number'] ?? record.localNumber
            ..['document_version'] = ((record.payload['expected_version'] as num?)?.toInt() ?? 1) + 2
            ..['status'] = 'pending'
            ..['is_posted'] = true;
          final invoice = SalesInvoiceModel.fromJson(header);
          invoices.removeWhere((existing) => existing.id == invoiceId);
          revisedInvoiceIds.add(invoiceId);
          if (periodId != null && invoice.periodId != periodId) continue;
          if (cashBoxId != null && invoice.cashBoxId != cashBoxId) continue;
          if (costCenterId != null && invoice.costCenterId != costCenterId) continue;
          invoices.add(invoice);
          continue;
        }
        if (record.documentType != 'sales_invoice') continue;
        if (revisedInvoiceIds.contains(record.documentId)) continue;
        // Keep confirmed local documents available while offline. When the
        // server result is present, hide the local copy to avoid duplicates.
        if (record.status == OfflineDocumentStatus.synced &&
            record.serverId != null &&
            serverIds?.contains(record.serverId) == true) {
          continue;
        }
        final rawHeader = record.payload['header'];
        if (rawHeader is! Map) continue;
        final header = Map<String, dynamic>.from(rawHeader);
        final invoice = SalesInvoiceModel.fromJson(header);
        if (periodId != null && invoice.periodId != periodId) continue;
        if (cashBoxId != null && invoice.cashBoxId != cashBoxId) continue;
        if (costCenterId != null && invoice.costCenterId != costCenterId) {
          continue;
        }
        invoices.add(invoice);
      }
    }
    invoices.removeWhere((invoice) => cancelledInvoiceIds.contains(invoice.id));
    invoices.sort((a, b) => b.date.compareTo(a.date));
    return invoices;
  }

  Future<Set<String>> _getQueuedSalesInvoiceCancellationIds({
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
    for (final status in statuses) {
      final records = await _offlineDocuments.getByStatus(
        companyId: companyId,
        status: status,
        branchId: branchId,
        limit: null,
      );
      for (final record in records) {
        if (record.status == OfflineDocumentStatus.conflict ||
            record.status == OfflineDocumentStatus.rejected) {
          continue;
        }
        if (record.documentType == 'sales_invoice_cancel') {
          final invoiceId = record.payload['invoice_id']?.toString();
          if (invoiceId != null && invoiceId.isNotEmpty) ids.add(invoiceId);
        } else if (record.documentType == 'sales_invoice_update' &&
            record.status != OfflineDocumentStatus.synced) {
          final invoiceId = record.payload['invoice_id']?.toString();
          if (invoiceId != null && invoiceId.isNotEmpty) ids.add(invoiceId);
        }
      }
    }
    return ids;
  }

  // 📌 (معاد بناؤه) خدمة المصادقة
  AuthService? _authServiceInstance;
  AuthService _getAuthService() => _authServiceInstance ??= AuthService();

  // ============================================================
  // ✅ دالة مساعدة للحصول على رصيد الصندوق من cash_box_summary View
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
  // 🏦 محرك تسجيل حركة الصندوق (معطل مؤقتاً)
  // ⚠️ الرصيد يُحسب من cash_box_summary View
  // ============================================================
// ============================================================
  // 🔄 محرك عكس حركة الصندوق عند الحذف (معطل مؤقتاً)
  // 🔧 إصلاح: الحذف كان بـ reference_type='invoice' وهو عمود لا
  //    نكتبه عند الإدخال (نكتب transaction_source='sales_invoice')
  //    → الحذف لم يكن يطابق أي سجل وتتراكم سجلات يتيمة
  // ============================================================
// ============================================================
  // 📋 جلب جميع فواتير البيع لشركة معينة (مع دعم الصندوق)
  // ============================================================
  /// Preloads invoice lines with the invoice headers so a previously
  /// synchronized invoice can be opened completely while offline, even if
  /// the user did not open its details screen before disconnecting.
  Future<void> _cacheSalesInvoiceItemsForOffline(
    String companyId,
    List<Map<String, dynamic>> invoiceRows,
  ) async {
    final invoiceIds = invoiceRows
        .map((row) => row['id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    for (var offset = 0; offset < invoiceIds.length; offset += 100) {
      final end = (offset + 100 < invoiceIds.length)
          ? offset + 100
          : invoiceIds.length;
      final ids = invoiceIds.sublist(offset, end);
      try {
        final response = await _supabase
            .from(SupabaseConfig.tableSalesInvoiceItems)
            .select('*, product:product_id(*)')
            .inFilter('invoice_id', ids);
        final grouped = <String, List<Map<String, dynamic>>>{};
        for (final row in response) {
          final item = Map<String, dynamic>.from(row);
          final invoiceId = item['invoice_id']?.toString();
          if (invoiceId == null || invoiceId.isEmpty) continue;
          grouped.putIfAbsent(invoiceId, () => <Map<String, dynamic>>[]).add(item);
        }
        for (final invoiceId in ids) {
          await _offlineCache.put(OfflineCacheRecord(
            companyId: companyId,
            entityType: 'sales_invoice_items',
            entityId: invoiceId,
            payload: {'items': grouped[invoiceId] ?? <Map<String, dynamic>>[]},
            fetchedAt: DateTime.now().toUtc(),
          ));
        }
      } catch (error) {
        if (kDebugMode) {
          print('Unable to preload offline sales invoice items: $error');
        }
      }
    }
  }

  Future<List<SalesInvoiceModel>> getSalesInvoices(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    final cacheBranchId = branchId ?? '';
    var serverInvoices = <SalesInvoiceModel>[];
    var serverReadSucceeded = false;
    try {
      var query = _supabase.from(SupabaseConfig.tableSalesInvoices).select('''
          *,
          party:party_id(*),
          warehouse:warehouse_id(*),
          cash_box:cash_boxes(id, code, name_ar)
        ''').eq('company_id', companyId)
          .neq('status', 'cancelled');

      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }

      // Page through the full company invoice history. Supabase's default
      // response cap must not silently truncate the offline invoice snapshot.
      final rows = <Map<String, dynamic>>[];
      const pageSize = 500;
      for (var offset = 0;; offset += pageSize) {
        final response = await query
            .order('date', ascending: false)
            .range(offset, offset + pageSize - 1);
        final page = List<Map<String, dynamic>>.from(response);
        rows.addAll(page);
        if (page.length < pageSize) break;
      }
      serverInvoices = rows.map(SalesInvoiceModel.fromJson).toList();
      serverReadSucceeded = true;
      await _cacheSalesInvoiceItemsForOffline(companyId, rows);

      // Cache only an unfiltered dataset. A filtered report/list response must
      // never replace the broader offline read model with a partial result.
      final cacheable = (periodId == null || periodId.isEmpty) &&
          (cashBoxId == null || cashBoxId.isEmpty) &&
          (costCenterId == null || costCenterId.isEmpty);
      if (cacheable) {
        try {
          await _offlineCache.replaceScope(
            companyId: companyId,
            branchId: cacheBranchId,
            entityType: 'sales_invoices',
            records: rows.map((row) => OfflineCacheRecord(
              companyId: companyId,
              branchId: cacheBranchId,
              entityType: 'sales_invoices',
              entityId: row['id'].toString(),
              payload: row,
              serverVersion: row['document_version']?.toString(),
              fetchedAt: DateTime.now().toUtc(),
            )),
          );
        } catch (cacheError) {
          if (kDebugMode) {
            print('Unable to refresh sales invoice offline snapshot: $cacheError');
          }
        }
      }
    } catch (e) {
      if (kDebugMode) print('Error fetching sales invoices: $e');
    }

    if (!serverReadSucceeded) {
      try {
        var cached = await _offlineCache.getAll(
          companyId: companyId,
          branchId: cacheBranchId,
          entityType: 'sales_invoices',
        );
        // A branch-filtered view may safely use this same user's company
        // snapshot when no branch-specific snapshot has been populated.
        if (cached.isEmpty && branchId != null && branchId.isNotEmpty) {
          cached = await _offlineCache.getAll(
            companyId: companyId,
            branchId: '',
            entityType: 'sales_invoices',
          );
        }
        serverInvoices = cached
            .map((record) => SalesInvoiceModel.fromJson(record.payload))
            .where((invoice) =>
                (periodId == null || invoice.periodId == periodId) &&
                (cashBoxId == null || invoice.cashBoxId == cashBoxId) &&
                (branchId == null || invoice.branchId == branchId) &&
                (costCenterId == null || invoice.costCenterId == costCenterId))
            .toList();
      } catch (cacheError) {
        if (kDebugMode) print('Error reading cached sales invoices: $cacheError');
      }
    }

    final queuedCancellationIds = await _getQueuedSalesInvoiceCancellationIds(
      companyId: companyId,
      branchId: branchId,
    );
    serverInvoices.removeWhere(
      (invoice) => queuedCancellationIds.contains(invoice.id),
    );
    final serverIds = serverInvoices
        .map((invoice) => invoice.id)
        .whereType<String>()
        .toSet();
    final localInvoices = await _getOfflineSalesInvoices(
      companyId: companyId,
      branchId: branchId,
      periodId: periodId,
      cashBoxId: cashBoxId,
      costCenterId: costCenterId,
      serverIds: serverIds,
    );
    return [
      ...localInvoices.where((invoice) => !serverIds.contains(invoice.id)),
      ...serverInvoices,
    ];
  }

  Future<List<SalesInvoiceModel>> getSalesInvoicesByPeriod(
      {required String companyId,
      required String periodId,
      String? cashBoxId,
      String? branchId,
      String? costCenterId}) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) return [];
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .gte('date', period.startDate.toIso8601String().split('T').first)
          .lte('date', period.endDate.toIso8601String().split('T').first);
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }
      final response = await query.order('date', ascending: false);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesInvoiceModel>> getUnpaidSalesInvoices(String companyId,
      {String? periodId,
      String? cashBoxId,
      String? branchId,
      String? costCenterId}) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .inFilter('payment_status', ['unpaid', 'partial']);
      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }
      final response = await query.order('due_date', ascending: true);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<SalesInvoiceModel?> getSalesInvoiceWithDetails(String invoiceId,
      {String? periodId,
      String? cashBoxId,
      String? branchId,
      String? costCenterId}) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('id', invoiceId);
      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }
      final response = await query.maybeSingle().timeout(
            const Duration(seconds: 4),
          );
      if (response != null) {
        final row = Map<String, dynamic>.from(response);
        final companyId = row['company_id']?.toString();
        if (companyId != null && companyId.isNotEmpty) {
          await _offlineCache.put(OfflineCacheRecord(
            companyId: companyId,
            branchId: row['branch_id']?.toString() ?? '',
            entityType: 'sales_invoices',
            entityId: invoiceId,
            payload: row,
            serverVersion: row['document_version']?.toString(),
            fetchedAt: DateTime.now().toUtc(),
          ));
        }
        return SalesInvoiceModel.fromJson(row);
      }
    } catch (e) {
      if (kDebugMode) print('Offline sales invoice detail fallback: $e');
    }

    // First use the last server snapshot, then the durable local document.
    try {
      final cached = await _offlineCache.getByEntityId(
        entityType: 'sales_invoices',
        entityId: invoiceId,
      );
      if (cached != null) {
        final invoice = SalesInvoiceModel.fromJson(cached.payload);
        if ((periodId == null || invoice.periodId == periodId) &&
            (cashBoxId == null || invoice.cashBoxId == cashBoxId) &&
            (branchId == null || invoice.branchId == branchId) &&
            (costCenterId == null || invoice.costCenterId == costCenterId)) {
          return invoice;
        }
      }
      final companyId = await _getAuthService().getCurrentCompanyId();
      if (companyId != null) {
        final local = await _offlineDocuments.getById(
          companyId: companyId,
          documentId: invoiceId,
        );
        final rawHeader = local?.payload['header'];
        if (rawHeader is Map) {
          return SalesInvoiceModel.fromJson(
            Map<String, dynamic>.from(rawHeader),
          );
        }
      }
    } catch (cacheError) {
      if (kDebugMode) print('Unable to read cached sales invoice detail: $cacheError');
    }
    return null;
  }

  // ============================================================
  // 🆕 التحقق من صحة الصندوق
  // ============================================================
// ============================================================
  // ✅ إنشاء فاتورة بيع جديدة - الدورة المستندية الكاملة
  // 🔧 الإصلاح الجوهري (الخصم المزدوج — بيع 10 كان يخصم 20):
  //    - حُذف الخصم المباشر لـ products.quantity
  //    - حركة sale_out هي المسار الوحيد + branchId (لصيانة
  //      branch_inventory الذي يقرؤه POS) + lineId (درع التكرار)
  //    - 🆕 فحص توفر المخزون من المصدر الموحد قبل أي كتابة
  //      (منع الرصيد السالب — معيار ERP)
  // ============================================================
  Future<SalesInvoiceModel?> createSalesInvoice({
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime date,
    DateTime? dueDate,
    required List<SalesInvoiceItemModel> items,
    required double discountPercent,
    required double taxRate,
    double bonusPercent = 0,
    double bonusAmount = 0,
    String currency = 'YER',
    double exchangeRate = 1.0,
    String paymentMethod = 'credit',
    double paidAmount = 0,
    String paymentStatus = 'unpaid',
    String? notes,
    required String companyId,
    required String userId,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
    String? baseCurrencyCode,
  }) async {
    try {
      final hasConnection = await _hasBackendConnection(branchId);
      final resolvedBaseCurrencyCode = baseCurrencyCode ??
          (hasConnection
              ? await _accountingService.getCompanyBaseCurrency(companyId)
              : null);
      if (resolvedBaseCurrencyCode == null ||
          resolvedBaseCurrencyCode.trim().isEmpty) {
        throw StateError(
          'العملة الأساسية غير متاحة محلياً؛ حدّث إعدادات العملة قبل إنشاء فاتورة دون اتصال.',
        );
      }

      // Resolve and freeze acquisition costs before the document enters the outbox.
      final preparedItems = await _withCostSnapshots(
        items: items,
        companyId: companyId,
        branchId: branchId,
        warehouseId: warehouseId,
        baseCurrencyCode: resolvedBaseCurrencyCode,
        allowNetworkLookup: hasConnection,
      );

      // Always commit the document and its outbox event locally first.
      final localInvoice = await _saveOfflineSalesInvoice(
        partyId: partyId,
        branchId: branchId,
        warehouseId: warehouseId,
        date: date,
        dueDate: dueDate,
        items: preparedItems,
        discountPercent: discountPercent,
        taxRate: taxRate,
        bonusPercent: bonusPercent,
        bonusAmount: bonusAmount,
        currency: currency,
        exchangeRate: exchangeRate,
        paymentMethod: paymentMethod,
        paidAmount: paidAmount,
        paymentStatus: paymentStatus,
        notes: notes,
        companyId: companyId,
        userId: userId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        costCenterId: costCenterId,
        baseCurrencyCode: resolvedBaseCurrencyCode,
      );

      if (!hasConnection) return localInvoice;

      // The same queued operation is used online and offline; the server RPC
      // atomically creates the invoice, stock movements and journal entry.
      await OfflineSyncService.instance.syncPendingNow();
      final localRecord = await _offlineDocuments.getById(
        companyId: companyId,
        documentId: localInvoice.id!,
      );
      if (localRecord?.status == OfflineDocumentStatus.synced &&
          localRecord?.serverId != null) {
        try {
          final serverInvoice = await _supabase
              .from(SupabaseConfig.tableSalesInvoices)
              .select()
              .eq('id', localRecord!.serverId!)
              .eq('company_id', companyId)
          .neq('status', 'cancelled')
              .maybeSingle();
          if (serverInvoice != null) {
            return SalesInvoiceModel.fromJson(serverInvoice);
          }
        } catch (error) {
          if (kDebugMode) {
            print('Invoice synced but server refresh is temporarily unavailable: $error');
          }
        }
      }

      // A queued invoice remains visible locally if the network drops or the
      // server rejects it; its outbox/document status carries the actual result.
      return localInvoice;
    } catch (e) {
      if (kDebugMode) print('Error queuing sales invoice: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 إنشاء القيد المحاسبي للبيع
  // ============================================================
  /// يمنع تعديل/حذف فاتورة سبق ترحيلها محاسبياً قبل تنفيذ
  /// مسار إلغاء خادمي ذري يعكس القيد والصندوق والمخزون معاً.
// ============================================================
  // 🗑️ حذف فاتورة بيع وعكس العمليات
  // 🔧 الإصلاح:
  //    - ❌ (محذوف) حذف stock_movements (ممنوع الآن من درع القاعدة —
  //      كان سيرمي استثناء ويُبتلع صامتاً → الفاتورة لا تُحذف أبداً!)
  //    - ✅ عكس موثّق (حركة معاكسة لكل حركة — صافي صفر + أثر تدقيق)
  //    - ❌ (محذوف) الاستعادة المباشرة للكميات
  // ============================================================
  Future<bool> cancelSalesInvoice({
    required String invoiceId,
    String? reason,
  }) async {
    try {
      final userId = await OfflineUserScope.currentUserId();
      final companyId = await _getAuthService().getCurrentCompanyId();
      if (userId == null || companyId == null || invoiceId.trim().isEmpty) {
        return false;
      }

      // A cancellation is a durable local command. The server RPC performs
      // the journal, stock and customer-ledger reversals atomically.
      final deviceId = await OfflineDeviceIdentity.id;
      final branchId = _getAuthService().currentBranchId;
      final queued = await _offlineDocuments.saveQueuedDocument(
        documentType: 'sales_invoice_cancel',
        operationType: 'sales_invoice.cancel',
        companyId: companyId,
        userId: userId,
        deviceId: deviceId,
        branchId: branchId,
        payload: {
          'invoice_id': invoiceId,
          'reason': reason,
        },
      );
      await OfflineSyncService.instance.initialize();
      await OfflineSyncService.instance.syncPendingNow();

      final latest = await _offlineDocuments.getById(
        companyId: companyId,
        documentId: queued.documentId,
      );
      return latest != null &&
          latest.status != OfflineDocumentStatus.conflict &&
          latest.status != OfflineDocumentStatus.rejected;
    } catch (e) {
      if (kDebugMode) print('Error queueing sales invoice cancellation: $e');
      return false;
    }
  }

  /// Compatibility wrapper for older screens and integrations.
  Future<bool> deleteSalesInvoice(String invoiceId) =>
      cancelSalesInvoice(invoiceId: invoiceId);

  Future<SalesInvoiceModel?> updateSalesInvoice({
    required String invoiceId,
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime date,
    required DateTime? dueDate,
    required List<SalesInvoiceItemModel> items,
    required double discountPercent,
    required double taxRate,
    double bonusPercent = 0,
    double bonusAmount = 0,
    String currency = 'YER',
    double exchangeRate = 1.0,
    required String paymentMethod,
    required double paidAmount,
    required String paymentStatus,
    String? notes,
    String? periodId,
    String? cashBoxId,
    required int expectedVersion,
    String? baseCurrencyCode,
    String? costCenterId,
    String? invoiceNumber,
  }) async {
    if (invoiceId.trim().isEmpty || items.isEmpty || expectedVersion < 1) {
      throw ArgumentError('معرّف الفاتورة وأصنافها مطلوبة للتعديل');
    }
    if (!exchangeRate.isFinite || exchangeRate <= 0 ||
        !paidAmount.isFinite || paidAmount < 0 ||
        !discountPercent.isFinite || discountPercent < 0 ||
        !bonusPercent.isFinite || bonusPercent < 0 ||
        !bonusAmount.isFinite || bonusAmount < 0 ||
        !taxRate.isFinite || taxRate < 0) {
      throw ArgumentError('قيم تعديل فاتورة البيع غير صالحة');
    }

    final auth = _getAuthService();
    final userId = await OfflineUserScope.currentUserId();
    final companyId = await auth.getCurrentCompanyId();
    if (userId == null || companyId == null) {
      throw StateError('يجب تسجيل الدخول وتحديد الشركة لتعديل فاتورة البيع');
    }

    final hasConnection = await _hasBackendConnection(branchId);
    Map<String, dynamic>? current;
    if (hasConnection) {
      current = await _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select('id,company_id,document_version,base_currency_code,cost_center_id,period_id,cash_box_id,invoice_number,status,is_posted')
          .eq('id', invoiceId)
          .eq('company_id', companyId)
          .maybeSingle();
      if (current == null) throw StateError('فاتورة البيع غير موجودة في الشركة الحالية');
      if (current['status'] == 'cancelled' || current['is_posted'] != true) {
        throw StateError('لا يمكن تعديل فاتورة بيع ملغاة أو غير مرحلة');
      }
      final currentVersion = (current['document_version'] as num?)?.toInt() ?? 1;
      if (expectedVersion != currentVersion) {
        throw StateError('تعارض تعديل الفاتورة: الإصدار الحالي $currentVersion وليس $expectedVersion');
      }
    }

    final resolvedBaseCurrency = baseCurrencyCode ??
        current?['base_currency_code']?.toString() ??
        (hasConnection ? await _accountingService.getCompanyBaseCurrency(companyId) : null);
    final baseCurrency = resolvedBaseCurrency?.trim() ?? '';
    if (baseCurrency.isEmpty) {
      throw StateError('العملة الأساسية غير متاحة محلياً؛ لا يمكن تعديل الفاتورة دون تكلفة مخزون موثقة');
    }
    final preparedItems = await _withCostSnapshots(
      items: items,
      companyId: companyId,
      branchId: branchId,
      warehouseId: warehouseId,
      baseCurrencyCode: baseCurrency,
      allowNetworkLookup: hasConnection,
    );

    var subtotal = 0.0;
    for (final item in preparedItems) {
      if (!item.quantity.isFinite || item.quantity <= 0 ||
          !item.unitPrice.isFinite || item.unitPrice < 0 ||
          !item.discountPercent.isFinite || item.discountPercent < 0 ||
          item.discountPercent > 100 || !item.taxRate.isFinite || item.taxRate < 0) {
        throw ArgumentError('أحد أصناف فاتورة البيع يحتوي على قيم غير صالحة');
      }
      subtotal += item.quantity * item.unitPrice;
    }
    final discount = subtotal * discountPercent / 100;
    final afterDiscount = subtotal - discount;
    final bonus = bonusAmount > 0 ? bonusAmount : afterDiscount * bonusPercent / 100;
    if (bonus > afterDiscount) throw ArgumentError('البونص يتجاوز صافي الفاتورة');
    final afterBonus = afterDiscount - bonus;
    final tax = afterBonus * taxRate / 100;
    final total = afterBonus + tax;
    if (paidAmount > total + 0.01) throw ArgumentError('المبلغ المدفوع أكبر من إجمالي الفاتورة');

    final itemPayloads = preparedItems.map((item) {
      final lineSubtotal = item.quantity * item.unitPrice;
      final lineDiscount = lineSubtotal * item.discountPercent / 100;
      final lineTax = (lineSubtotal - lineDiscount) * item.taxRate / 100;
      return <String, dynamic>{
        'product_id': item.productId,
        'product_name': item.productName ?? '',
        'quantity': item.quantity,
        'unit_price': item.unitPrice,
        'discount_percent': item.discountPercent,
        'discount_amount': lineDiscount,
        'tax_rate': item.taxRate,
        'tax_amount': lineTax,
        'total': lineSubtotal - lineDiscount + lineTax,
        'cost_per_unit_base': item.costPerUnitBase,
        'cost_currency_code': item.costCurrencyCode,
        if (item.expiryDate != null)
          'expiry_date': item.expiryDate!.toIso8601String().split('T').first,
      };
    }).toList();

    final effectivePeriodId = periodId ?? current?['period_id']?.toString();
    final effectiveCashBoxId = cashBoxId ?? current?['cash_box_id']?.toString();
    final operationDocumentId = newOfflineOperationId();
    final header = <String, dynamic>{
      'company_id': companyId,
      'created_by': userId,
      'party_id': partyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'date': date.toIso8601String().split('T').first,
      if (dueDate != null) 'due_date': dueDate.toIso8601String().split('T').first,
      'period_id': effectivePeriodId,
      'cash_box_id': effectiveCashBoxId,
      'cost_center_id': costCenterId ?? current?['cost_center_id'],
      'invoice_number': invoiceNumber ?? current?['invoice_number'],
      'currency': currency,
      'exchange_rate': exchangeRate,
      'base_currency_code': baseCurrency,
      'payment_method': paymentMethod,
      'paid_amount': paidAmount,
      'remaining_amount': (total - paidAmount).clamp(0, double.infinity),
      'payment_status': paidAmount >= total - 0.01
          ? 'paid'
          : paidAmount > 0
              ? 'partial'
              : 'unpaid',
      'discount_percent': discountPercent,
      'bonus_percent': bonusPercent,
      'bonus_amount': bonus,
      'tax_rate': taxRate,
      'subtotal': subtotal,
      'discount_amount': discount,
      'tax_amount': tax,
      'total_amount': total,
      'requested_status': 'confirmed',
      'notes': notes,
    };

    await _offlineDocuments.saveQueuedDocument(
      documentType: 'sales_invoice_update',
      operationType: 'sales_invoice.update',
      companyId: companyId,
      branchId: branchId,
      userId: userId,
      deviceId: await OfflineDeviceIdentity.id,
      documentId: operationDocumentId,
      localNumber: 'UPDATE-$invoiceId-$expectedVersion',
      payload: {
        'operation': 'update',
        'invoice_id': invoiceId,
        'expected_version': expectedVersion,
        'header': header,
        'items': itemPayloads,
      },
    );

    if (hasConnection) {
      await OfflineSyncService.instance.initialize();
      await OfflineSyncService.instance.syncPendingNow();
    }
    final queued = await _offlineDocuments.getById(
      companyId: companyId,
      documentId: operationDocumentId,
    );
    if (queued?.status == OfflineDocumentStatus.synced) {
      final row = await _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select()
          .eq('id', invoiceId)
          .eq('company_id', companyId)
          .single();
      return SalesInvoiceModel.fromJson(row);
    }
    if (queued?.status == OfflineDocumentStatus.conflict ||
        queued?.status == OfflineDocumentStatus.rejected) {
      throw StateError(queued?.lastError ?? 'تعارض تعديل فاتورة البيع؛ لم تُطبق التغييرات');
    }
    return SalesInvoiceModel.fromJson({
      ...header,
      'id': invoiceId,
      'invoice_number': invoiceNumber ?? current?['invoice_number'] ?? 'PENDING-$invoiceId',
      'document_version': expectedVersion + 2,
      'status': 'pending',
      'is_posted': true,
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  // ============================================================
  // 📊 دوال الإحصائيات والاستعلامات
  // ============================================================

  Future<List<SalesInvoiceModel>> getSalesInvoicesByCashBox(
      {required String companyId, required String cashBoxId}) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('cash_box_id', cashBoxId)
          .order('date', ascending: false);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getSalesStatsByCashBox(
      {required String companyId, required String cashBoxId}) async {
    try {
      final boxBalance = await getCashBoxBalance(cashBoxId);

      final invoices = await getSalesInvoicesByCashBox(
          companyId: companyId, cashBoxId: cashBoxId);
      double totalSales = 0,
          totalPaid = 0,
          totalRemaining = 0,
          totalTax = 0,
          totalBonus = 0,
          totalBaseSales = 0;
      final Map<String, double> salesByCurrency = {};

      for (var inv in invoices) {
        if (inv.status == SalesInvoiceModel.statusConfirmed ||
            inv.status == SalesInvoiceModel.statusCompleted) {
          totalSales += inv.totalAmount;
          totalPaid += inv.paidAmount;
          totalRemaining += inv.remainingAmount;
          totalTax += inv.taxAmount;
          totalBonus += inv.bonusAmount;
          totalBaseSales += inv.baseAmount;
          salesByCurrency[inv.currency] =
              (salesByCurrency[inv.currency] ?? 0) + inv.totalAmount;
        }
      }
      return {
        'total': invoices.length,
        'totalSales': totalSales,
        'totalPaid': totalPaid,
        'totalRemaining': totalRemaining,
        'totalTax': totalTax,
        'totalBonus': totalBonus,
        'totalBaseSales': totalBaseSales,
        'salesByCurrency': salesByCurrency,
        'cashBoxId': cashBoxId,
        'cashBoxBalance': boxBalance,
      };
    } catch (e) {
      return {
        'total': 0,
        'totalSales': 0.0,
        'totalPaid': 0.0,
        'totalRemaining': 0.0,
        'totalTax': 0.0,
        'totalBonus': 0.0,
        'totalBaseSales': 0.0,
        'salesByCurrency': {},
        'cashBoxId': cashBoxId,
        'cashBoxBalance': 0.0,
      };
    }
  }

  Future<List<SalesInvoiceModel>> getSalesInvoicesByBranch(
      {required String companyId,
      required String branchId,
      String? cashBoxId}) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('branch_id', branchId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('date', ascending: false);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesInvoiceModel>> getSalesInvoicesForCurrentBranch(
      {String? cashBoxId}) async {
    try {
      final authService = _getAuthService();
      final companyId = await authService.getCurrentCompanyId();
      final currentBranchId = authService.currentBranchId;
      if (companyId == null || currentBranchId == null) return [];
      return await getSalesInvoicesByBranch(
          companyId: companyId,
          branchId: currentBranchId,
          cashBoxId: cashBoxId);
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesInvoiceModel>> getSalesInvoicesByBranchAndDateRange(
      {required String companyId,
      required String branchId,
      required DateTime startDate,
      required DateTime endDate,
      String? cashBoxId}) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('branch_id', branchId)
          .gte('date', startDate.toIso8601String())
          .lte('date', endDate.toIso8601String());
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('date', ascending: false);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getSalesStatsByBranch(
      {required String companyId,
      required String branchId,
      String? cashBoxId}) async {
    try {
      final invoices = await getSalesInvoicesByBranch(
          companyId: companyId, branchId: branchId, cashBoxId: cashBoxId);
      double totalSales = 0,
          totalPaid = 0,
          totalRemaining = 0,
          totalTax = 0,
          totalBonus = 0,
          totalBaseSales = 0;
      final Map<String, double> salesByCurrency = {};
      for (var inv in invoices) {
        if (inv.status == SalesInvoiceModel.statusConfirmed ||
            inv.status == SalesInvoiceModel.statusCompleted) {
          totalSales += inv.totalAmount;
          totalPaid += inv.paidAmount;
          totalRemaining += inv.remainingAmount;
          totalTax += inv.taxAmount;
          totalBonus += inv.bonusAmount;
          totalBaseSales += inv.baseAmount;
          salesByCurrency[inv.currency] =
              (salesByCurrency[inv.currency] ?? 0) + inv.totalAmount;
        }
      }
      return {
        'total': invoices.length,
        'totalSales': totalSales,
        'totalPaid': totalPaid,
        'totalRemaining': totalRemaining,
        'totalTax': totalTax,
        'totalBonus': totalBonus,
        'totalBaseSales': totalBaseSales,
        'salesByCurrency': salesByCurrency,
        'cashBoxId': cashBoxId
      };
    } catch (e) {
      return {
        'total': 0,
        'totalSales': 0.0,
        'totalPaid': 0.0,
        'totalRemaining': 0.0,
        'totalTax': 0.0,
        'totalBonus': 0.0,
        'totalBaseSales': 0.0,
        'salesByCurrency': {},
        'cashBoxId': cashBoxId
      };
    }
  }

  Future<Map<String, dynamic>> getCurrentBranchSalesStats(
      {String? cashBoxId}) async {
    try {
      final authService = _getAuthService();
      final companyId = await authService.getCurrentCompanyId();
      final currentBranchId = authService.currentBranchId;
      if (companyId == null || currentBranchId == null) {
        return {
          'total': 0,
          'totalSales': 0.0,
          'totalPaid': 0.0,
          'totalRemaining': 0.0,
          'totalTax': 0.0,
          'totalBonus': 0.0,
          'totalBaseSales': 0.0,
          'salesByCurrency': {},
          'cashBoxId': cashBoxId
        };
      }
      return await getSalesStatsByBranch(
          companyId: companyId,
          branchId: currentBranchId,
          cashBoxId: cashBoxId);
    } catch (e) {
      return {
        'total': 0,
        'totalSales': 0.0,
        'totalPaid': 0.0,
        'totalRemaining': 0.0,
        'totalTax': 0.0,
        'totalBonus': 0.0,
        'totalBaseSales': 0.0,
        'salesByCurrency': {},
        'cashBoxId': cashBoxId
      };
    }
  }

  Future<List<SalesInvoiceModel>> getInvoicesByParty({
    required String companyId,
    required String partyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .eq('party_id', partyId);
      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }
      final response = await query.order('date', ascending: false);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<SalesInvoiceModel>> getOverdueSalesInvoices(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final now = DateTime.now().toIso8601String().split('T').first;
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .inFilter('payment_status', ['unpaid', 'partial']).lt(
              'due_date', now);
      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }
      final response = await query.order('due_date', ascending: true);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getSalesStats(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final invoices = await getSalesInvoices(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      double totalSales = 0,
          totalPaid = 0,
          totalRemaining = 0,
          totalTax = 0,
          totalBonus = 0,
          totalBaseSales = 0;
      final Map<String, double> salesByCurrency = {};
      for (var inv in invoices) {
        if (inv.status == SalesInvoiceModel.statusConfirmed ||
            inv.status == SalesInvoiceModel.statusCompleted) {
          totalSales += inv.totalAmount;
          totalPaid += inv.paidAmount;
          totalRemaining += inv.remainingAmount;
          totalTax += inv.taxAmount;
          totalBonus += inv.bonusAmount;
          totalBaseSales += inv.baseAmount;
          salesByCurrency[inv.currency] =
              (salesByCurrency[inv.currency] ?? 0) + inv.totalAmount;
        }
      }
      return {
        'total': invoices.length,
        'totalSales': totalSales,
        'totalPaid': totalPaid,
        'totalRemaining': totalRemaining,
        'totalTax': totalTax,
        'totalBonus': totalBonus,
        'totalBaseSales': totalBaseSales,
        'salesByCurrency': salesByCurrency,
        'periodId': periodId,
        'cashBoxId': cashBoxId,
        'branchId': branchId,
        'costCenterId': costCenterId,
      };
    } catch (e) {
      return {
        'total': 0,
        'totalSales': 0.0,
        'totalPaid': 0.0,
        'totalRemaining': 0.0,
        'totalTax': 0.0,
        'totalBonus': 0.0,
        'totalBaseSales': 0.0,
        'salesByCurrency': {},
        'periodId': periodId,
        'cashBoxId': cashBoxId,
        'branchId': branchId,
        'costCenterId': costCenterId,
      };
    }
  }

  Future<List<SalesInvoiceModel>> getInvoicesByDateRange({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select(
              '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .gte('date', startDate.toIso8601String())
          .lte('date', endDate.toIso8601String());
      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (costCenterId != null && costCenterId.isNotEmpty) {
        query = query.eq('cost_center_id', costCenterId);
      }
      final response = await query.order('date', ascending: false);
      return response.map((json) => SalesInvoiceModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  /// Queues a receipt explicitly linked to this invoice. The server RPC
  /// posts the voucher and updates invoice balances in one transaction.
  Future<bool> updatePaymentStatus({
    required String invoiceId,
    required double paidAmount,
    String? cashBoxId,
  }) async {
    try {
      if (!paidAmount.isFinite || paidAmount <= 0) {
        return false;
      }
      final user = _supabase.auth.currentUser;
      if (user == null) return false;
      final invoice = await _supabase.from(SupabaseConfig.tableSalesInvoices)
          .select('id,company_id,branch_id,party_id,invoice_number,total_amount,paid_amount,remaining_amount,currency,exchange_rate,date,period_id,cost_center_id,status,is_posted')
          .eq('id', invoiceId).maybeSingle();
      if (invoice == null ||
          invoice['company_id'] == null ||
          invoice['branch_id'] == null ||
          invoice['party_id'] == null ||
          invoice['is_posted'] != true) {
        return false;
      }
      final currency = (invoice['currency'] ?? 'YER').toString();
      final rate = (invoice['exchange_rate'] as num?)?.toDouble() ?? 1.0;
      final remaining = (invoice['remaining_amount'] as num?)?.toDouble() ??
          ((invoice['total_amount'] as num).toDouble() -
              (invoice['paid_amount'] as num? ?? 0).toDouble());
      if (paidAmount > remaining + 0.009 || remaining <= 0.009) return false;
      final voucher = await _voucherService.createReceiptVoucher(
        date: DateTime.now(),
        branchId: invoice['branch_id'].toString(),
        partyId: invoice['party_id'].toString(),
        partyName: null,
        amount: paidAmount,
        paymentMethod: cashBoxId == null ? 'bank' : 'cash',
        referenceNumber: invoice['invoice_number']?.toString(),
        notes: 'دفعة مرتبطة بفاتورة بيع ${invoice['invoice_number']}',
        companyId: invoice['company_id'].toString(),
        userId: user.id,
        currency: currency,
        exchangeRate: rate,
        cashBoxId: cashBoxId,
        periodId: null, // Resolve the active period for the payment date.
        costCenterId: invoice['cost_center_id']?.toString(),
        sourceDocumentType: 'sales_invoice',
        sourceDocumentId: invoiceId,
      );
      return voucher != null;
    } catch (e) {
      debugPrint('تعذر إنشاء سند قبض مرتبط بفاتورة البيع: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> getTaxReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      List<SalesInvoiceModel> invoices;
      if (startDate != null && endDate != null) {
        invoices = await getInvoicesByDateRange(
          companyId: companyId,
          startDate: startDate,
          endDate: endDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        );
      } else {
        invoices = await getSalesInvoices(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        );
      }
      double totalTaxableAmount = 0, totalTaxAmount = 0, totalBonusAmount = 0;
      int invoiceCount = 0;
      final Map<String, double> taxByCurrency = {};

      for (var inv in invoices) {
        if (inv.status == SalesInvoiceModel.statusConfirmed ||
            inv.status == SalesInvoiceModel.statusCompleted) {
          totalTaxableAmount += inv.afterBonus;
          totalTaxAmount += inv.taxAmount;
          totalBonusAmount += inv.bonusAmount;
          invoiceCount++;
          taxByCurrency[inv.currency] =
              (taxByCurrency[inv.currency] ?? 0) + inv.taxAmount;
        }
      }
      return {
        'invoiceCount': invoiceCount,
        'totalTaxableAmount': totalTaxableAmount,
        'totalTaxAmount': totalTaxAmount,
        'totalBonusAmount': totalBonusAmount,
        'averageTaxRate': totalTaxableAmount > 0
            ? (totalTaxAmount / totalTaxableAmount) * 100
            : 0,
        'taxByCurrency': taxByCurrency,
        'periodId': periodId,
        'cashBoxId': cashBoxId,
        'branchId': branchId,
        'costCenterId': costCenterId,
      };
    } catch (e) {
      return {
        'invoiceCount': 0,
        'totalTaxableAmount': 0.0,
        'totalTaxAmount': 0.0,
        'totalBonusAmount': 0.0,
        'averageTaxRate': 0.0,
        'taxByCurrency': {},
        'periodId': periodId,
        'cashBoxId': cashBoxId,
        'branchId': branchId,
        'costCenterId': costCenterId,
      };
    }
  }

  Future<bool> updateInvoiceStatus({
    required String invoiceId,
    required String status,
  }) async {
    debugPrint('رفض تغيير حالة فاتورة البيع مباشرةً؛ يجب استخدام مسار ترحيل أو إلغاء ذري.');
    return false;
  }

  Future<void> checkAndNotifyOverdueInvoices(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final now = DateTime.now();
      final invoices = await getSalesInvoices(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      for (var invoice in invoices) {
        if (invoice.dueDate != null &&
            invoice.dueDate!.isBefore(now) &&
            invoice.paymentStatus != SalesInvoiceModel.paymentPaid &&
            invoice.id != null) {
          final daysOverdue = now.difference(invoice.dueDate!).inDays;
          await _notificationService.notifyInvoiceOverdue(
            companyId: companyId,
            invoiceNumber: invoice.invoiceNumber,
            amount: invoice.baseRemainingAmount,
            daysOverdue: daysOverdue,
            invoiceId: invoice.id!,
          );
        }
      }
    } catch (e) {
      if (kDebugMode) print('Error checking overdue invoices: $e');
    }
  }

  Future<SalesInvoiceModel?> createSalesInvoiceWithAutoTax({
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime date,
    DateTime? dueDate,
    required List<SalesInvoiceItemModel> items,
    required double discountPercent,
    double bonusPercent = 0,
    double bonusAmount = 0,
    String currency = 'YER',
    double exchangeRate = 1.0,
    String paymentMethod = 'credit',
    double paidAmount = 0,
    String? notes,
    required String companyId,
    required String userId,
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      final taxRate = await getDefaultTaxRate(companyId);
      final calculations = _calculateInvoiceTotals(
        items: items,
        discountPercent: discountPercent,
        bonusPercent: bonusPercent,
        bonusAmount: bonusAmount,
        taxRate: taxRate,
        paidAmount: paidAmount,
      );
      final totalAmount = calculations['totalAmount']!;
      final paymentStatus = paidAmount <= 0
          ? 'unpaid'
          : (paidAmount >= totalAmount ? 'paid' : 'partial');
      return await createSalesInvoice(
        partyId: partyId,
        branchId: branchId,
        warehouseId: warehouseId,
        date: date,
        dueDate: dueDate,
        items: items,
        discountPercent: discountPercent,
        taxRate: taxRate,
        bonusPercent: bonusPercent,
        bonusAmount: bonusAmount,
        currency: currency,
        exchangeRate: exchangeRate,
        paymentMethod: paymentMethod,
        paidAmount: paidAmount,
        paymentStatus: paymentStatus,
        notes: notes,
        companyId: companyId,
        userId: userId,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );
    } catch (e) {
      return null;
    }
  }

  Future<List<SalesInvoiceItemModel>> getSalesInvoiceItems(
      String invoiceId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSalesInvoiceItems)
          .select('*, product:product_id(*)')
          .eq('invoice_id', invoiceId)
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      try {
        final companyId = await _getAuthService().getCurrentCompanyId();
        if (companyId != null) {
          await _offlineCache.put(OfflineCacheRecord(
            companyId: companyId,
            entityType: 'sales_invoice_items',
            entityId: invoiceId,
            payload: {'items': rows},
            fetchedAt: DateTime.now().toUtc(),
          ));
        }
      } catch (cacheError) {
        if (kDebugMode) print('Unable to cache sales invoice items: $cacheError');
      }
      return rows.map(SalesInvoiceItemModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Offline sales invoice items fallback: $e');
      try {
        final cached = await _offlineCache.getByEntityId(
          entityType: 'sales_invoice_items',
          entityId: invoiceId,
        );
        final rawItems = cached?.payload['items'];
        if (rawItems is List) {
          return rawItems
              .whereType<Map>()
              .map((row) => SalesInvoiceItemModel.fromJson(
                    Map<String, dynamic>.from(row),
                  ))
              .toList();
        }
        final companyId = await _getAuthService().getCurrentCompanyId();
        if (companyId != null) {
          final local = await _offlineDocuments.getById(
            companyId: companyId,
            documentId: invoiceId,
          );
          final localItems = local?.payload['items'];
          if (localItems is List) {
            return localItems
                .whereType<Map>()
                .map((row) => SalesInvoiceItemModel.fromJson(
                      Map<String, dynamic>.from(row),
                    ))
                .toList();
          }
        }
      } catch (cacheError) {
        if (kDebugMode) print('Unable to read cached sales invoice items: $cacheError');
      }
      return [];
    }
  }

  // ============================================================
  // 🧮 الحسابات المالية للفاتورة (مكتملة — كانت مقطوعة)
  // ============================================================
  Map<String, double> _calculateInvoiceTotals({
    required List<SalesInvoiceItemModel> items,
    required double discountPercent,
    required double bonusPercent,
    required double bonusAmount,
    required double taxRate,
    required double paidAmount,
  }) {
    double subtotal = 0;
    double lineDiscountTotal = 0;
    for (final item in items) {
      final lineSubtotal = item.quantity * item.unitPrice;
      subtotal += lineSubtotal;
      lineDiscountTotal += item.discountAmount > 0
          ? item.discountAmount
          : lineSubtotal * (item.discountPercent / 100);
    }
    final headerDiscount = (subtotal - lineDiscountTotal) * (discountPercent / 100);
    final discountAmount = lineDiscountTotal + headerDiscount;
    final afterDiscount = subtotal - discountAmount;
    double finalBonusAmount, finalBonusPercent;
    if (bonusAmount > 0) {
      finalBonusAmount = bonusAmount;
      finalBonusPercent =
          afterDiscount > 0 ? (bonusAmount / afterDiscount) * 100 : 0;
    } else if (bonusPercent > 0) {
      finalBonusPercent = bonusPercent;
      finalBonusAmount = afterDiscount * (bonusPercent / 100);
    } else {
      finalBonusAmount = 0;
      finalBonusPercent = 0;
    }
    final afterBonus = afterDiscount - finalBonusAmount;
    final taxableBaseBeforeHeaderDiscount = subtotal - lineDiscountTotal;
    final taxableRatio = taxableBaseBeforeHeaderDiscount > 0
        ? afterBonus / taxableBaseBeforeHeaderDiscount
        : 0.0;
    final lineTaxBeforeHeaderDiscount = items.fold<double>(
      0,
      (sum, item) {
        final lineSubtotal = item.quantity * item.unitPrice;
        final lineDiscount = item.discountAmount > 0
            ? item.discountAmount
            : lineSubtotal * (item.discountPercent / 100);
        final effectiveRate = item.taxRate > 0 ? item.taxRate : taxRate;
        return sum + (lineSubtotal - lineDiscount) * (effectiveRate / 100);
      },
    );
    final taxAmount = lineTaxBeforeHeaderDiscount * taxableRatio;
    final totalAmount = afterBonus + taxAmount;
    double remainingAmount = totalAmount - paidAmount;
    return {
      'subtotal': subtotal,
      'discountAmount': discountAmount,
      'afterDiscount': afterDiscount,
      'bonusPercent': finalBonusPercent,
      'bonusAmount': finalBonusAmount,
      'afterBonus': afterBonus,
      'taxAmount': taxAmount,
      'totalAmount': totalAmount,
      'remainingAmount': remainingAmount,
    };
  }

  // ============================================================
  // 📌 دوال معاد بناؤها (الملف الأصلي كان مقطوعاً) — قارنها بنسختك
  // ============================================================

  // 📌 فحص الاشتراك (نفس نمط الشراء)
  Future<Map<String, dynamic>> _checkSubscriptionBeforeCreate(
      String companyId) async {
    try {
      final isValid = await _subscriptionService.isSubscriptionValid(companyId);
      if (!isValid) {
        final isTrial = await _subscriptionService.isTrialActive(companyId);
        if (!isTrial) {
          return {
            'can_create': false,
            'message':
                'tr_local_f4e761'.tr(),
            'reason': 'expired',
          };
        }
      }
      return {
        'can_create': true,
        'message': 'tr_local_925fe2'.tr(),
        'reason': 'ok',
      };
    } catch (e) {
      return {
        'can_create': true,
        'message': 'tr_local_411091'.tr(),
        'reason': 'error_bypass',
      };
    }
  }

  // 📌 ترقيم الفواتير — ذرّي عبر RPC مع fallback
  // ============================================================
  // 🟢 دوال فحص الاشتراك الموجهة للواجهات (UI Interface)
  // ============================================================

  /// فحص إمكانية إنشاء فاتورة بيع جديدة بناءً على صلاحية الاشتراك
  Future<bool> checkCanCreateInvoice(String companyId) async {
    final result = await _checkSubscriptionBeforeCreate(companyId);
    return result['can_create'] as bool? ?? false;
  }

  /// إرجاع نص رسالة سبب منع إنشاء الفاتورة
  Future<String> getSubscriptionErrorMessage(String companyId) async {
    final result = await _checkSubscriptionBeforeCreate(companyId);
    return result['message'] as String? ??
        'tr_local_c636c3'.tr();
  }

  // 📌 الضريبة الافتراضية
  Future<double> getDefaultTaxRate(String companyId) async {
    try {
      final defaultTax = await _taxService.getDefaultTaxSetting(companyId);
      if (defaultTax != null) return defaultTax.rate;
      return 0;
    } catch (e) {
      return 0;
    }
  }
}
