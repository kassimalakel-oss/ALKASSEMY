// lib/services/purchase_service.dart
// ============================================================
// 🔧 نسخة مُصحَّحة — إصلاح تضاعف المخزون + توحيد الصندوق
// المبدأ 1: المخزون يمر عبر stock_movements فقط.
// المبدأ 2: الصندوق يُقرأ من base_currency_balance والـ Triggers مسؤولة عن التحديث.
// ============================================================
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'company_exchange_rate_service.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline.dart';
import 'offline_sync_service.dart';
import '../models/purchase_model.dart';
import '../models/purchase_item_model.dart';
import '../services/subscription_service.dart';
import 'tax_service.dart';
import 'accounting_service.dart';
import 'auth_service.dart';
import 'period_service.dart';
import 'voucher_service.dart';

import 'package:easy_localization/easy_localization.dart';

class PurchaseService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final TaxService _taxService = TaxService();
  final AccountingService _accountingService = AccountingService();
  final SubscriptionService _subscriptionService = SubscriptionService();
  final PeriodService _periodService = PeriodService();
  final VoucherService _voucherService = VoucherService();
  final OfflineDocumentRepository _offlineDocuments =
      OfflineDocumentRepository();
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();

  AuthService? _authService;

  void setAuthService(AuthService authService) {
    _authService = authService;
  }

  // ============================================================
  // ✅ دالة مساعدة للحصول على رصيد الصندوق من الحقل المباشر
  // ============================================================
  Future<double> getCashBoxBalance(String cashBoxId) async {
    try {
      final result = await _supabase
          .from('cash_boxes') // 👈 قراءة من الجدول مباشرة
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
  // 🏦 محرك تسجيل حركة الصندوق المحدث للتوثيق
  // ============================================================
  // ============================================================
  // 🔄 محرك عكس حركة الصندوق عند الحذف والتعديل
  // ============================================================
  Future<Map<String, dynamic>> _checkSubscriptionBeforeCreate(
    String companyId,
  ) async {
    try {
      final isValid = await _subscriptionService.isSubscriptionValid(companyId);
      if (!isValid) {
        final isTrial = await _subscriptionService.isTrialActive(companyId);
        if (!isTrial) {
          return {
            'can_create': false,
            'message': 'tr_local_f4e761'.tr(),
            'reason': 'expired',
          };
        }
      }
      return {
        'can_create': true,
        'message': 'tr_local_8106b8'.tr(),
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

  Future<bool> checkCanCreatePurchase(String companyId) async {
    final check = await _checkSubscriptionBeforeCreate(companyId);
    return check['can_create'] == true;
  }

  Future<String?> getSubscriptionErrorMessage(String companyId) async {
    final check = await _checkSubscriptionBeforeCreate(companyId);
    return check['can_create'] == true ? null : check['message'] as String?;
  }

  Future<List<PurchaseModel>> _getOfflinePurchases({
    required String companyId,
    String? branchId,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
    Set<String>? serverIds,
  }) async {
    const statuses = [
      OfflineDocumentStatus.pending,
      OfflineDocumentStatus.syncing,
      OfflineDocumentStatus.synced,
      OfflineDocumentStatus.failed,
      OfflineDocumentStatus.conflict,
      OfflineDocumentStatus.rejected,
    ];
    // A queued/synced cancellation is a tombstone for both the server ID
    // and its local document ID. Conflict/rejected cancellations stay visible
    // so the user can resolve the failed request.
    final cancelledPurchaseIds = <String>{};
    // Keep only the newest local representation of each purchase. When the
    // server is unreachable, older synced revisions must never overwrite a
    // newer pending revision merely because statuses are queried separately.
    final latestByPurchaseId = <String, OfflineDocumentRecord>{};
    for (final status in statuses) {
      final records = await _offlineDocuments.getByStatus(
        companyId: companyId,
        status: status,
        branchId: branchId,
        limit: null,
      );
      for (final record in records) {
        if (record.documentType == 'purchase_invoice_cancel') {
          if (record.status != OfflineDocumentStatus.conflict &&
              record.status != OfflineDocumentStatus.rejected) {
            final purchaseId = record.payload['purchase_id']?.toString();
            final localDocumentId = record.payload['local_document_id']
                ?.toString();
            if (purchaseId != null && purchaseId.isNotEmpty) {
              cancelledPurchaseIds.add(purchaseId);
            }
            if (localDocumentId != null && localDocumentId.isNotEmpty) {
              cancelledPurchaseIds.add(localDocumentId);
            }
          }
          continue;
        }
        final isCreate = record.documentType == 'purchase_invoice';
        final isUpdate = record.documentType == 'purchase_invoice_update';
        if (!isCreate && !isUpdate) continue;
        if (isUpdate &&
            (status == OfflineDocumentStatus.conflict ||
                status == OfflineDocumentStatus.rejected)) {
          continue;
        }
        if (record.status == OfflineDocumentStatus.synced &&
            record.serverId != null &&
            serverIds?.contains(record.serverId) == true) {
          continue;
        }
        final rawHeader = record.payload['header'];
        if (rawHeader is! Map) continue;
        final header = Map<String, dynamic>.from(rawHeader);
        final purchaseId = header['id']?.toString();
        if (purchaseId == null || purchaseId.isEmpty) continue;
        final previous = latestByPurchaseId[purchaseId];
        final candidateVersion =
            int.tryParse('${header['document_version'] ?? 1}') ?? 1;
        final previousHeader = previous?.payload['header'];
        final previousVersion = previousHeader is Map
            ? int.tryParse('${previousHeader['document_version'] ?? 1}') ?? 1
            : 0;
        if (previous == null ||
            candidateVersion > previousVersion ||
            (candidateVersion == previousVersion &&
                record.updatedAt.isAfter(previous.updatedAt))) {
          latestByPurchaseId[purchaseId] = record;
        }
      }
    }

    final purchases = <PurchaseModel>[];
    for (final record in latestByPurchaseId.values) {
      final rawHeader = record.payload['header'];
      if (rawHeader is! Map) continue;
      final purchase = PurchaseModel.fromJson(
        Map<String, dynamic>.from(rawHeader),
      );
      if (periodId != null && purchase.periodId != periodId) continue;
      if (cashBoxId != null && purchase.cashBoxId != cashBoxId) continue;
      if (branchId != null && purchase.branchId != branchId) continue;
      if (costCenterId != null && purchase.costCenterId != costCenterId) {
        continue;
      }
      purchases.add(purchase);
    }
    purchases.removeWhere(
      (purchase) => cancelledPurchaseIds.contains(purchase.id),
    );
    purchases.sort((a, b) => b.date.compareTo(a.date));
    return purchases;
  }

  Future<List<PurchaseModel>> getPurchases(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    final cacheBranchId = branchId ?? '';
    final serverPurchases = <PurchaseModel>[];
    var serverReadSucceeded = false;
    try {
      var query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('''
          *,
          party:party_id(*),
          warehouse:warehouse_id(*),
          cash_box:cash_boxes(id, code, name_ar)
        ''')
          .eq('company_id', companyId)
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

      final response = await query.order('date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      serverPurchases.addAll(rows.map(PurchaseModel.fromJson));
      serverReadSucceeded = true;

      // Store only complete branch/company datasets; never replace an
      // unfiltered offline snapshot with a period/cash-box/cost-center subset.
      final cacheable =
          (periodId == null || periodId.isEmpty) &&
          (cashBoxId == null || cashBoxId.isEmpty) &&
          (costCenterId == null || costCenterId.isEmpty);
      if (cacheable) {
        try {
          await _offlineCache.replaceScope(
            companyId: companyId,
            branchId: cacheBranchId,
            entityType: 'purchases',
            records: rows.map(
              (row) => OfflineCacheRecord(
                companyId: companyId,
                branchId: cacheBranchId,
                entityType: 'purchases',
                entityId: row['id'].toString(),
                payload: row,
                serverVersion: row['document_version']?.toString(),
                fetchedAt: DateTime.now().toUtc(),
              ),
            ),
          );
        } catch (cacheError) {
          if (kDebugMode) {
            print(
              'Unable to refresh purchase invoice offline snapshot: $cacheError',
            );
          }
        }
      }
    } catch (e) {
      if (kDebugMode) print('Error fetching purchases from server: $e');
    }

    if (!serverReadSucceeded) {
      try {
        var cached = await _offlineCache.getAll(
          companyId: companyId,
          branchId: cacheBranchId,
          entityType: 'purchases',
        );
        if (cached.isEmpty && branchId != null && branchId.isNotEmpty) {
          cached = await _offlineCache.getAll(
            companyId: companyId,
            branchId: '',
            entityType: 'purchases',
          );
        }
        serverPurchases.addAll(
          cached
              .map((record) => PurchaseModel.fromJson(record.payload))
              .where(
                (purchase) =>
                    (periodId == null || purchase.periodId == periodId) &&
                    (cashBoxId == null || purchase.cashBoxId == cashBoxId) &&
                    (branchId == null || purchase.branchId == branchId) &&
                    (costCenterId == null ||
                        purchase.costCenterId == costCenterId),
              ),
        );
      } catch (cacheError) {
        if (kDebugMode) {
          print('Error reading cached purchase invoices: $cacheError');
        }
      }
    }

    final localPurchases = await _getOfflinePurchases(
      companyId: companyId,
      branchId: branchId,
      periodId: periodId,
      cashBoxId: cashBoxId,
      costCenterId: costCenterId,
      serverIds: serverPurchases
          .map((purchase) => purchase.id)
          .whereType<String>()
          .toSet(),
    );
    final merged = [...serverPurchases];
    for (final localPurchase in localPurchases) {
      final existingIndex = merged.indexWhere(
        (item) => item.id == localPurchase.id,
      );
      if (existingIndex >= 0) {
        final existing = merged[existingIndex];
        merged[existingIndex] = localPurchase.copyWith(
          party: existing.party,
          warehouse: existing.warehouse,
          period: existing.period,
          periodName: existing.periodName,
          cashBox: existing.cashBox,
          cashBoxName: existing.cashBoxName,
        );
      } else {
        merged.add(localPurchase);
      }
    }
    merged.sort((a, b) => b.date.compareTo(a.date));
    return merged;
  }

  Future<List<PurchaseModel>> getPurchasesByPeriod({
    required String companyId,
    required String periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) return [];

      var query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('''
          *,
          party:party_id(*),
          warehouse:warehouse_id(*),
          cash_box:cash_boxes(id, code, name_ar)
        ''')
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
      return response.map((json) => PurchaseModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<PurchaseModel>> getUnpaidPurchases(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('''
          *,
          party:party_id(*),
          warehouse:warehouse_id(*),
          cash_box:cash_boxes(id, code, name_ar)
        ''')
          .eq('company_id', companyId)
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
      return response.map((json) => PurchaseModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<PurchaseModel>> getOverduePurchases(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final now = DateTime.now().toIso8601String().split('T').first;
      var query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('''
          *,
          party:party_id(*),
          warehouse:warehouse_id(*),
          cash_box:cash_boxes(id, code, name_ar)
        ''')
          .eq('company_id', companyId)
          .inFilter('payment_status', ['unpaid', 'partial'])
          .lt('due_date', now);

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
      return response.map((json) => PurchaseModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<PurchaseModel?> getPurchaseWithDetails(
    String purchaseId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    OfflineDocumentRecord? localCreate;
    try {
      localCreate = await _offlineDocuments.getByDocumentId(
        documentId: purchaseId,
        documentType: 'purchase_invoice',
      );
    } catch (error) {
      debugPrint('تعذر قراءة مستند فاتورة الشراء المحلي: $error');
    }
    final localServerId = localCreate?.serverId;
    final lookupPurchaseId = localServerId != null && localServerId.isNotEmpty
        ? localServerId
        : purchaseId;

    Map<String, dynamic>? serverPurchase;
    Object? serverReadError;
    try {
      var query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('''
          *,
          party:party_id(*),
          warehouse:warehouse_id(*),
          cash_box:cash_boxes(id, code, name_ar)
        ''')
          .eq('id', lookupPurchaseId);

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

      final response = await query.maybeSingle();
      if (response != null) {
        serverPurchase = Map<String, dynamic>.from(response);
      }
    } catch (error) {
      serverReadError = error;
    }

    OfflineDocumentRecord? localRevision;
    final userId = await OfflineUserScope.currentUserId();
    if (userId != null) {
      try {
        localRevision = await _offlineDocuments.getLatestPurchaseUpdate(
          purchaseId: purchaseId,
          userId: userId,
        );
        if (localRevision == null && lookupPurchaseId != purchaseId) {
          localRevision = await _offlineDocuments.getLatestPurchaseUpdate(
            purchaseId: lookupPurchaseId,
            userId: userId,
          );
        }
      } catch (error) {
        debugPrint('تعذر قراءة رأس تعديل فاتورة الشراء المحلي: $error');
      }
    }

    final hasUncommittedRevision =
        localRevision != null &&
        (localRevision.status == OfflineDocumentStatus.pending ||
            localRevision.status == OfflineDocumentStatus.syncing ||
            localRevision.status == OfflineDocumentStatus.failed);
    final rawRevisionHeader = localRevision?.payload['header'];
    final rawCreateHeader = localCreate?.payload['header'];
    final hasUncommittedCreate =
        localCreate != null &&
        (localCreate.status == OfflineDocumentStatus.pending ||
            localCreate.status == OfflineDocumentStatus.syncing ||
            localCreate.status == OfflineDocumentStatus.failed ||
            localCreate.status == OfflineDocumentStatus.conflict ||
            localCreate.status == OfflineDocumentStatus.rejected);
    final hasLocalCreate = hasUncommittedCreate && rawCreateHeader is Map;

    if (serverPurchase == null) {
      // New invoices remain openable before first sync. A synced local
      // snapshot is used only for an actual server-read failure, not when the
      // server successfully confirms that the row does not exist.
      final fallbackHeader = hasUncommittedRevision && rawRevisionHeader is Map
          ? rawRevisionHeader
          : hasLocalCreate
              ? rawCreateHeader
              : null;
      if ((hasLocalCreate || hasUncommittedRevision) && fallbackHeader is Map) {
        return PurchaseModel.fromJson(
          Map<String, dynamic>.from(fallbackHeader),
        );
      }
      if (serverReadError != null &&
          localCreate != null &&
          rawCreateHeader is Map) {
        return PurchaseModel.fromJson(
          Map<String, dynamic>.from(rawCreateHeader),
        );
      }
      return null;
    }

    if (hasUncommittedRevision && rawRevisionHeader is Map) {
      // Keep server-side relation objects while presenting the complete local
      // revision header, including nullable fields such as due_date.
      return PurchaseModel.fromJson({
        ...serverPurchase,
        ...Map<String, dynamic>.from(rawRevisionHeader),
        'party': serverPurchase['party'],
        'warehouse': serverPurchase['warehouse'],
        'cash_box': serverPurchase['cash_box'],
      });
    }
    return PurchaseModel.fromJson(serverPurchase);
  }

  Future<List<PurchaseModel>> getPurchasesByCashBox({
    required String companyId,
    required String cashBoxId,
  }) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('''
            *,
            party:party_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .eq('cash_box_id', cashBoxId)
          .neq('status', 'cancelled')
          .order('date', ascending: false);
      return response.map((json) => PurchaseModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<PurchaseModel>> getPurchasesByParty({
    required String companyId,
    required String partyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('''
          *,
          party:party_id(*),
          warehouse:warehouse_id(*),
          cash_box:cash_boxes(id, code, name_ar)
        ''')
          .eq('company_id', companyId)
          .eq('party_id', partyId)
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

      final response = await query.order('date', ascending: false);
      return response.map((json) => PurchaseModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<PurchaseItemModel>> getPurchaseItems(String purchaseId) async {
    OfflineDocumentRecord? localRevision;
    final userId = await OfflineUserScope.currentUserId();
    if (userId != null) {
      try {
        localRevision = await _offlineDocuments.getLatestPurchaseUpdate(
          purchaseId: purchaseId,
          userId: userId,
        );
      } catch (e) {
        debugPrint('تعذر قراءة تعديل فاتورة الشراء المحلي: $e');
      }
    }

    OfflineDocumentRecord? localCreate;
    try {
      localCreate = await _offlineDocuments.getByDocumentId(
        documentId: purchaseId,
        documentType: 'purchase_invoice',
      );
    } catch (e) {
      debugPrint('تعذر قراءة سطور فاتورة الشراء المحلية: $e');
    }

    List<PurchaseItemModel> parseLocalItems(dynamic rawItems) {
      if (rawItems is! List) return <PurchaseItemModel>[];
      return rawItems
          .whereType<Map>()
          .map(
            (item) => PurchaseItemModel.fromJson({
              ...Map<String, dynamic>.from(item),
              'purchase_id': purchaseId,
            }),
          )
          .toList();
    }

    final rawRevisionItems = localRevision?.payload['items'];
    final hasUncommittedRevision =
        localRevision != null &&
        (localRevision.status == OfflineDocumentStatus.pending ||
            localRevision.status == OfflineDocumentStatus.syncing ||
            localRevision.status == OfflineDocumentStatus.failed);
    final revisionItems = parseLocalItems(rawRevisionItems);

    // An explicitly empty local list is meaningful: do not resurrect older
    // server lines while an uncommitted revision is waiting for synchronization.
    if (hasUncommittedRevision && rawRevisionItems is List) {
      return revisionItems;
    }

    final localCreateItems = parseLocalItems(localCreate?.payload['items']);
    final hasUncommittedCreate =
        localCreate != null &&
        (localCreate.status == OfflineDocumentStatus.pending ||
            localCreate.status == OfflineDocumentStatus.syncing ||
            localCreate.status == OfflineDocumentStatus.failed ||
            localCreate.status == OfflineDocumentStatus.conflict ||
            localCreate.status == OfflineDocumentStatus.rejected);
    final localServerId = localCreate?.serverId;
    final serverPurchaseId = localServerId != null && localServerId.isNotEmpty
        ? localServerId
        : purchaseId;

    try {
      final response = await _supabase
          .from(SupabaseConfig.tablePurchaseItems)
          .select('*, product:product_id(*)')
          .eq('purchase_id', serverPurchaseId);
      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isNotEmpty) {
        return rows.map(PurchaseItemModel.fromJson).toList();
      }
      // A pending local create may not have server-side lines yet. Do not
      // resurrect stale local lines after the server confirms an empty result.
      if (hasUncommittedCreate && localCreateItems.isNotEmpty) {
        return localCreateItems;
      }
      return [];
    } catch (e) {
      if (localCreateItems.isNotEmpty) return localCreateItems;
      return [];
    }
  }

  Map<String, double> _calculatePurchaseTotals({
    required List<PurchaseItemModel> items,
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

    final headerDiscount =
        (subtotal - lineDiscountTotal) * (discountPercent / 100);
    final discountAmount = lineDiscountTotal + headerDiscount;
    final afterDiscount = subtotal - discountAmount;

    double finalBonusAmount;
    double finalBonusPercent;
    if (bonusAmount > 0) {
      finalBonusAmount = bonusAmount;
      finalBonusPercent = afterDiscount > 0
          ? (bonusAmount / afterDiscount) * 100
          : 0;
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
    final lineTaxBeforeHeaderDiscount = items.fold<double>(0, (sum, item) {
      final lineSubtotal = item.quantity * item.unitPrice;
      final lineDiscount = item.discountAmount > 0
          ? item.discountAmount
          : lineSubtotal * (item.discountPercent / 100);
      return sum + (lineSubtotal - lineDiscount) * (item.taxRate / 100);
    });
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
  // ✅ إنشاء فاتورة شراء جديدة
  // ============================================================
  /// Network reachability is separated from authorization/business failures:
  /// only transport errors route the document to the offline outbox.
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

  Future<String?> _resolvePurchaseBaseCurrency({
    required String companyId,
    required String branchId,
    required bool allowNetworkLookup,
    String? suppliedCode,
  }) async {
    Future<void> cacheCode(String code) async {
      await _offlineCache.put(
        OfflineCacheRecord(
          companyId: companyId,
          branchId: '',
          entityType: 'company_settings',
          entityId: companyId,
          payload: {'base_currency_code': code},
          fetchedAt: DateTime.now().toUtc(),
        ),
      );
    }

    final supplied = suppliedCode?.trim();
    if (supplied != null && supplied.isNotEmpty) {
      await cacheCode(supplied);
      return supplied;
    }
    if (allowNetworkLookup) {
      try {
        final settings = await _supabase
            .from('company_settings')
            .select('base_currency_code')
            .eq('company_id', companyId)
            .maybeSingle();
        final code = settings?['base_currency_code']?.toString().trim();
        if (code != null && code.isNotEmpty) {
          await cacheCode(code);
          return code;
        }
      } catch (_) {
        // The accounting service may still resolve a configured base currency.
      }
      final code = await _accountingService.getCompanyBaseCurrency(companyId);
      if (code.trim().isNotEmpty) {
        await cacheCode(code.trim());
        return code.trim();
      }
    }
    for (final scope in <String>{'', branchId}) {
      final records = await _offlineCache.getAll(
        companyId: companyId,
        branchId: scope,
        entityType: 'company_settings',
      );
      for (final record in records) {
        final code = record.payload['base_currency_code']?.toString().trim();
        if (code != null && code.isNotEmpty) return code;
      }
    }
    return null;
  }

  Future<PurchaseModel> _saveOfflinePurchase({
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime date,
    DateTime? dueDate,
    required List<PurchaseItemModel> items,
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
    required String baseCurrencyCode,
  }) async {
    if (items.isEmpty) throw ArgumentError('لا يمكن حفظ فاتورة شراء دون أصناف');
    for (final item in items) {
      if (item.productId == null || item.productId!.trim().isEmpty) {
        throw ArgumentError('يجب ربط كل سطر شراء بصنف صالح');
      }
      if (!item.quantity.isFinite ||
          item.quantity <= 0 ||
          !item.unitPrice.isFinite ||
          item.unitPrice < 0 ||
          !item.discountPercent.isFinite ||
          item.discountPercent < 0 ||
          item.discountPercent > 100 ||
          !item.taxRate.isFinite ||
          item.taxRate < 0) {
        throw ArgumentError('بيانات أحد أصناف الشراء غير صالحة');
      }
    }
    if (!exchangeRate.isFinite ||
        exchangeRate <= 0 ||
        !paidAmount.isFinite ||
        paidAmount < 0) {
      throw ArgumentError('سعر الصرف أو مبلغ السداد غير صالح');
    }
    if (paidAmount > 0 && paymentMethod == 'credit') {
      throw ArgumentError(
        'الدفعة الجزئية تتطلب تحديد طريقة دفع نقدية أو بنكية',
      );
    }
    if (paidAmount > 0 && paymentMethod == 'cash' && cashBoxId == null) {
      throw ArgumentError('يجب تحديد الصندوق للدفعة النقدية');
    }

    final calculations = _calculatePurchaseTotals(
      items: items,
      discountPercent: discountPercent,
      bonusPercent: bonusPercent,
      bonusAmount: bonusAmount,
      taxRate: taxRate,
      paidAmount: paidAmount,
    );
    if (calculations['remainingAmount']! < -0.000001) {
      throw ArgumentError('مبلغ السداد أكبر من إجمالي فاتورة الشراء');
    }

    final now = DateTime.now();
    final deviceId = await OfflineDeviceIdentity.id;
    final documentId = newOfflineOperationId();
    final localNumber =
        'LOCAL-${deviceId.substring(0, deviceId.length < 8 ? deviceId.length : 8)}-'
        '${now.microsecondsSinceEpoch}';
    final header = <String, dynamic>{
      'id': documentId,
      'purchase_number': localNumber,
      'date': date.toIso8601String().split('T').first,
      'due_date': dueDate?.toIso8601String().split('T').first,
      'party_id': partyId,
      'supplier_id': partyId,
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
      'status': PurchaseModel.statusDraft,
      'requested_status': PurchaseModel.statusConfirmed,
      'payment_status': paymentStatus,
      'payment_method': paymentMethod,
      'notes': notes,
      'created_by': userId,
      'company_id': companyId,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'period_id': periodId,
      'cash_box_id': cashBoxId,
      'is_posted': false,
      'validation_deferred_until_sync': true,
    };
    final itemPayloads = items.map((item) {
      final lineSubtotal = item.quantity * item.unitPrice;
      final lineDiscount = lineSubtotal * (item.discountPercent / 100);
      final lineTax = (lineSubtotal - lineDiscount) * (item.taxRate / 100);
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
        if (item.selectedUnitId != null)
          'selected_unit_id': item.selectedUnitId,
        if (item.selectedUnitName != null)
          'selected_unit_name': item.selectedUnitName,
        if (item.selectedQuantity != null)
          'selected_quantity': item.selectedQuantity,
        if (item.unitFactorToBase != null)
          'unit_factor_to_base': item.unitFactorToBase,
        if (item.expiryDate != null)
          'expiry_date': item.expiryDate!.toIso8601String().split('T').first,
      };
    }).toList();

    final saved = await _offlineDocuments.saveQueuedDocument(
      documentType: 'purchase_invoice',
      operationType: 'purchase_invoice.create',
      companyId: companyId,
      branchId: branchId,
      userId: userId,
      deviceId: deviceId,
      documentId: documentId,
      localNumber: localNumber,
      payload: {'header': header, 'items': itemPayloads},
    );

    unawaited(OfflineSyncService.instance.syncPendingNow());
    return PurchaseModel(
      id: saved.documentId,
      purchaseNumber: saved.localNumber,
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
      status: PurchaseModel.statusDraft,
      paymentStatus: paymentStatus,
      paymentMethod: paymentMethod,
      notes: notes,
      createdBy: userId,
      companyId: companyId,
      createdAt: now,
      updatedAt: now,
      periodId: periodId,
      cashBoxId: cashBoxId,
    );
  }

  Future<PurchaseModel?> createPurchase({
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime date,
    DateTime? dueDate,
    required List<PurchaseItemModel> items,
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
    String? baseCurrencyCode,
  }) async {
    final hasConnection = await _hasBackendConnection(branchId);
    final resolvedBaseCurrency = await _resolvePurchaseBaseCurrency(
      companyId: companyId,
      branchId: branchId,
      allowNetworkLookup: hasConnection,
      suppliedCode: baseCurrencyCode,
    );
    if (resolvedBaseCurrency == null || resolvedBaseCurrency.isEmpty) {
      throw StateError(
        'العملة الأساسية غير متاحة محلياً؛ حدّث إعدادات الشركة أو مرّر رمز العملة الأساسية قبل إنشاء فاتورة شراء دون اتصال.',
      );
    }

    final localPurchase = await _saveOfflinePurchase(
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
      baseCurrencyCode: resolvedBaseCurrency,
    );

    if (!hasConnection) return localPurchase;

    // Online and offline creation share the same durable outbox and atomic RPC.
    await OfflineSyncService.instance.syncPendingNow();
    final record = await _offlineDocuments.getById(
      companyId: companyId,
      documentId: localPurchase.id!,
    );
    if (record?.status == OfflineDocumentStatus.synced &&
        record?.serverId != null) {
      final serverPurchase = await getPurchaseWithDetails(record!.serverId!);
      if (serverPurchase != null) return serverPurchase;
    }
    return localPurchase;
  }

  // ============================================================
  // ✏️ تحديث فاتورة شراء موجودة
  // ============================================================
  Future<PurchaseModel?> updatePurchase({
    required String purchaseId,
    required int expectedVersion,
    required String companyId,
    required String purchaseNumber,
    required String partyId,
    required String branchId,
    required String warehouseId,
    required DateTime date,
    required DateTime? dueDate,
    required List<PurchaseItemModel> items,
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
  }) async {
    if (items.isEmpty) throw ArgumentError('لا يمكن حفظ فاتورة شراء دون أصناف');
    if (items.any(
      (item) => item.productId == null || item.productId!.trim().isEmpty,
    )) {
      throw ArgumentError('يجب ربط كل سطر شراء بصنف صالح');
    }
    if (expectedVersion < 1) {
      throw ArgumentError('إصدار فاتورة الشراء غير صالح');
    }
    if (companyId.trim().isEmpty) {
      throw ArgumentError('الشركة المالكة للفاتورة غير محددة');
    }

    final hasConnection = await _hasBackendConnection(branchId);
    final userId = await OfflineUserScope.currentUserId();
    if (userId == null) {
      throw StateError('يجب تسجيل الدخول لتعديل فاتورة الشراء');
    }
    Map<String, dynamic>? current;
    if (hasConnection) {
      current = await _supabase
          .from(SupabaseConfig.tablePurchases)
          .select(
            'company_id, document_version, cost_center_id, period_id, cash_box_id',
          )
          .eq('id', purchaseId)
          .maybeSingle();
      if (current == null) throw StateError('فاتورة الشراء غير موجودة');
      if (current['company_id']?.toString() != companyId) {
        throw StateError(
          'الشركة المرسلة لا تطابق الشركة المالكة لفاتورة الشراء',
        );
      }
      final currentVersion =
          int.tryParse('${current['document_version'] ?? 1}') ?? 1;
      if (currentVersion != expectedVersion) {
        throw StateError(
          'تعارض تعديل الفاتورة: الإصدار الحالي $currentVersion وليس $expectedVersion',
        );
      }
    }

    final baseCurrency = await _resolvePurchaseBaseCurrency(
      companyId: companyId,
      branchId: branchId,
      allowNetworkLookup: hasConnection,
    );
    if (baseCurrency == null || baseCurrency.isEmpty) {
      throw StateError(
        'العملة الأساسية غير متاحة محلياً؛ لا يمكن حفظ تعديل آمن دونها',
      );
    }
    final effectivePeriodId = periodId ?? current?['period_id']?.toString();
    final effectiveCashBoxId = cashBoxId ?? current?['cash_box_id']?.toString();
    final header = <String, dynamic>{
      'company_id': companyId,
      'created_by': userId,
      'party_id': partyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'date': date.toIso8601String().split('T').first,
      if (dueDate != null)
        'due_date': dueDate.toIso8601String().split('T').first,
      if (effectivePeriodId != null) 'period_id': effectivePeriodId,
      if (effectiveCashBoxId != null) 'cash_box_id': effectiveCashBoxId,
      if (current != null) 'cost_center_id': current['cost_center_id'],
      'currency': currency,
      'exchange_rate': exchangeRate,
      'base_currency_code': baseCurrency,
      'payment_method': paymentMethod,
      'paid_amount': paidAmount,
      'payment_status': paymentStatus,
      'discount_percent': discountPercent,
      'tax_rate': taxRate,
      'bonus_percent': bonusPercent,
      'bonus_amount': bonusAmount,
      'notes': notes,
      'requested_status': 'confirmed',
    };
    final itemPayloads = items.map((item) {
      if (!item.quantity.isFinite ||
          item.quantity <= 0 ||
          !item.unitPrice.isFinite ||
          item.unitPrice < 0 ||
          !item.discountPercent.isFinite ||
          item.discountPercent < 0 ||
          item.discountPercent > 100 ||
          !item.taxRate.isFinite ||
          item.taxRate < 0) {
        throw ArgumentError('بيانات أحد أصناف الشراء غير صالحة');
      }
      final subtotal = item.quantity * item.unitPrice;
      final discount = subtotal * item.discountPercent / 100;
      final tax = (subtotal - discount) * item.taxRate / 100;
      return <String, dynamic>{
        'product_id': item.productId,
        'product_name': item.productName ?? '',
        'quantity': item.quantity,
        'unit_price': item.unitPrice,
        'discount_percent': item.discountPercent,
        'discount_amount': discount,
        'tax_rate': item.taxRate,
        'tax_amount': tax,
        'total': subtotal - discount + tax,
        if (item.selectedUnitId != null)
          'selected_unit_id': item.selectedUnitId,
        if (item.selectedUnitName != null)
          'selected_unit_name': item.selectedUnitName,
        if (item.selectedQuantity != null)
          'selected_quantity': item.selectedQuantity,
        if (item.unitFactorToBase != null)
          'unit_factor_to_base': item.unitFactorToBase,
        if (item.expiryDate != null)
          'expiry_date': item.expiryDate!.toIso8601String().split('T').first,
      };
    }).toList();

    final calculations = _calculatePurchaseTotals(
      items: items,
      discountPercent: discountPercent,
      bonusPercent: bonusPercent,
      bonusAmount: bonusAmount,
      taxRate: taxRate,
      paidAmount: paidAmount,
    );
    if (calculations['remainingAmount']! < -0.000001) {
      throw ArgumentError('مبلغ السداد أكبر من إجمالي فاتورة الشراء');
    }
    for (final status in [
      OfflineDocumentStatus.pending,
      OfflineDocumentStatus.syncing,
      OfflineDocumentStatus.failed,
      OfflineDocumentStatus.conflict,
    ]) {
      final existingOperations = await _offlineDocuments.getByStatus(
        companyId: companyId,
        status: status,
        branchId: branchId,
      );
      if (existingOperations.any(
        (entry) =>
            entry.documentType == 'purchase_invoice_update' &&
            entry.payload['purchase_id']?.toString() == purchaseId,
      )) {
        throw StateError(
          'يوجد تعديل سابق لهذه الفاتورة بانتظار المزامنة أو معالجة التعارض؛ حدّث الفاتورة أولاً.',
        );
      }
    }
    final operationDocumentId = newOfflineOperationId();
    final now = DateTime.now().toIso8601String();
    final calculatedPaymentStatus = calculations['remainingAmount']! <= 0.009
        ? PurchaseModel.paymentPaid
        : paidAmount > 0
        ? PurchaseModel.paymentPartial
        : PurchaseModel.paymentUnpaid;
    final localHeader = <String, dynamic>{
      'id': purchaseId,
      'purchase_number': purchaseNumber,
      'company_id': companyId,
      'created_by': userId,
      'created_at': now,
      'updated_at': now,
      'document_version': expectedVersion + 1,
      'status': PurchaseModel.statusConfirmed,
      'is_posted': true,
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
      'payment_method': paymentMethod,
      'payment_status': calculatedPaymentStatus,
      'notes': notes,
      if (effectivePeriodId != null) 'period_id': effectivePeriodId,
      if (effectiveCashBoxId != null) 'cash_box_id': effectiveCashBoxId,
    };
    await _offlineDocuments.saveQueuedDocument(
      documentType: 'purchase_invoice_update',
      operationType: 'purchase_invoice.update',
      companyId: companyId,
      branchId: branchId,
      userId: userId,
      deviceId: await OfflineDeviceIdentity.id,
      documentId: operationDocumentId,
      localNumber: 'UPDATE-$purchaseId-$expectedVersion',
      payload: {
        'operation': 'update',
        'purchase_id': purchaseId,
        'expected_version': expectedVersion,
        'header': {...header, ...localHeader},
        'items': itemPayloads,
      },
    );
    if (!hasConnection) return null;
    await OfflineSyncService.instance.syncPendingNow();
    final queued = await _offlineDocuments.getById(
      companyId: companyId,
      documentId: operationDocumentId,
    );
    if (queued?.status == OfflineDocumentStatus.synced) {
      return getPurchaseWithDetails(purchaseId);
    }
    if (queued?.status == OfflineDocumentStatus.conflict ||
        queued?.status == OfflineDocumentStatus.rejected) {
      throw StateError(queued?.lastError ?? 'تعذر مزامنة تعديل فاتورة الشراء');
    }
    return null;
  }

  // ============================================================
  // 🗑️ حذف فاتورة شراء وإرجاع المخزون والأموال
  // ============================================================
  /// Queues a durable cancellation request. The server RPC reverses the
  /// journal, supplier ledger and stock movements in one PostgreSQL transaction.
  /// The local tombstone hides the invoice until sync succeeds; conflicts restore
  /// visibility so the user can resolve the rejected cancellation.
  Future<bool> cancelPurchase(PurchaseModel purchase, {String? reason}) async {
    final purchaseId = purchase.id;
    final companyId = purchase.companyId;
    final branchId = purchase.branchId;
    final userId = await OfflineUserScope.currentUserId();
    if (purchaseId == null ||
        purchaseId.isEmpty ||
        companyId == null ||
        companyId.isEmpty ||
        userId == null) {
      return false;
    }
    if (purchase.status == PurchaseModel.statusCancelled) return true;

    var serverPurchaseId = purchaseId;
    var localDocumentId = purchaseId;
    try {
      final localSnapshot = await _offlineDocuments.getById(
        companyId: companyId,
        documentId: purchaseId,
      );
      if (localSnapshot != null &&
          localSnapshot.documentType == 'purchase_invoice') {
        if (localSnapshot.status != OfflineDocumentStatus.synced ||
            localSnapshot.serverId == null ||
            localSnapshot.serverId!.isEmpty) {
          // A locally created invoice must reach the server before it can be
          // cancelled; otherwise the create and cancel could race or orphan.
          return false;
        }
        serverPurchaseId = localSnapshot.serverId!;
        localDocumentId = localSnapshot.documentId;
      }

      const cancellationStatuses = [
        OfflineDocumentStatus.pending,
        OfflineDocumentStatus.syncing,
        OfflineDocumentStatus.failed,
        OfflineDocumentStatus.conflict,
        OfflineDocumentStatus.rejected,
        OfflineDocumentStatus.synced,
      ];
      for (final status in cancellationStatuses) {
        final existingRecords = await _offlineDocuments.getByStatus(
          companyId: companyId,
          status: status,
          branchId: branchId,
          limit: null,
        );
        OfflineDocumentRecord? existingCancellation;
        for (final record in existingRecords) {
          if (record.documentType == 'purchase_invoice_cancel' &&
              record.payload['purchase_id']?.toString() == serverPurchaseId) {
            existingCancellation = record;
            break;
          }
        }
        if (existingCancellation != null) {
          if (existingCancellation.status == OfflineDocumentStatus.pending ||
              existingCancellation.status == OfflineDocumentStatus.syncing ||
              existingCancellation.status == OfflineDocumentStatus.failed ||
              existingCancellation.status == OfflineDocumentStatus.synced) {
            return true;
          }
          // A permanent business rejection can be retried after the linked
          // voucher/return or stock condition has been corrected. Use a fresh
          // local document ID; the server operation remains deterministic.
          continue;
        }
      }

      final cancellationDocumentId =
          'purchase-cancel-$serverPurchaseId-${newOfflineOperationId()}';
      final saved = await _offlineDocuments.saveQueuedDocument(
        documentType: 'purchase_invoice_cancel',
        operationType: 'purchase_invoice.cancel',
        companyId: companyId,
        branchId: branchId,
        userId: userId,
        deviceId: await OfflineDeviceIdentity.id,
        documentId: cancellationDocumentId,
        localNumber: 'CANCEL-${purchase.purchaseNumber}',
        payload: {
          'purchase_id': serverPurchaseId,
          'local_document_id': localDocumentId,
          'reason': (reason?.trim().isNotEmpty ?? false)
              ? reason!.trim()
              : 'إلغاء فاتورة شراء ${purchase.purchaseNumber}',
        },
      );

      await OfflineSyncService.instance.syncPendingNow();
      final latest = await _offlineDocuments.getById(
        companyId: companyId,
        documentId: saved.documentId,
      );
      return latest?.status != OfflineDocumentStatus.conflict &&
          latest?.status != OfflineDocumentStatus.rejected;
    } catch (error) {
      debugPrint('تعذر تسجيل طلب إلغاء فاتورة الشراء: $error');
      return false;
    }
  }

  /// Backward-compatible entry point for older callers. New UI passes the
  /// loaded document so offline cancellation retains company/branch context.
  Future<bool> deletePurchase(String purchaseId) async {
    final purchase = await getPurchaseWithDetails(purchaseId);
    if (purchase == null) return false;
    return cancelPurchase(purchase);
  }

  // ============================================================
  // دوال مساعدة أخرى
  // ============================================================
  Future<bool> updatePaymentStatus({
    required String purchaseId,
    required double paidAmount,
    String? cashBoxId,
  }) async {
    try {
      if (!paidAmount.isFinite || paidAmount <= 0) {
        return false;
      }
      final user = _supabase.auth.currentUser;
      if (user == null) return false;
      final invoice = await _supabase
          .from(SupabaseConfig.tablePurchases)
          .select(
            'id,company_id,branch_id,party_id,purchase_number,total_amount,paid_amount,remaining_amount,currency,exchange_rate,date,period_id,cost_center_id,status,is_posted',
          )
          .eq('id', purchaseId)
          .maybeSingle();
      if (invoice == null ||
          invoice['company_id'] == null ||
          invoice['branch_id'] == null ||
          invoice['party_id'] == null ||
          invoice['is_posted'] != true) {
        return false;
      }
      final currency = (invoice['currency'] ?? 'YER').toString();
      final rate = (invoice['exchange_rate'] as num?)?.toDouble() ?? 1.0;
      final remaining =
          (invoice['remaining_amount'] as num?)?.toDouble() ??
          ((invoice['total_amount'] as num).toDouble() -
              (invoice['paid_amount'] as num? ?? 0).toDouble());
      if (paidAmount > remaining + 0.009 || remaining <= 0.009) return false;
      final voucher = await _voucherService.createPaymentVoucher(
        date: DateTime.now(),
        branchId: invoice['branch_id'].toString(),
        partyId: invoice['party_id'].toString(),
        partyName: null,
        amount: paidAmount,
        paymentMethod: cashBoxId == null ? 'bank' : 'cash',
        referenceNumber: invoice['purchase_number']?.toString(),
        notes: 'دفعة مرتبطة بفاتورة شراء ${invoice['purchase_number']}',
        companyId: invoice['company_id'].toString(),
        userId: user.id,
        currency: currency,
        exchangeRate: rate,
        cashBoxId: cashBoxId,
        periodId: null, // Resolve the active period for the payment date.
        costCenterId: invoice['cost_center_id']?.toString(),
        sourceDocumentType: 'purchase_invoice',
        sourceDocumentId: purchaseId,
      );
      return voucher != null;
    } catch (e) {
      debugPrint('تعذر إنشاء سند صرف مرتبط بفاتورة الشراء: $e');
      return false;
    }
  }

  Future<bool> updatePurchaseStatus({
    required String purchaseId,
    required String status,
  }) async {
    debugPrint(
      'رفض تغيير حالة فاتورة الشراء مباشرةً؛ يجب أن يتم التغيير عبر مسار ترحيل أو إلغاء ذري.',
    );
    return false;
  }

  Future<List<PurchaseModel>> getPurchasesByDateRange({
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
          .from(SupabaseConfig.tablePurchases)
          .select(
            '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)',
          )
          .eq('company_id', companyId)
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
      return response.map((json) => PurchaseModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getPurchasesStats(
    String companyId, {
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
  }) async {
    try {
      final purchases = await getPurchases(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
      double totalPurchases = 0,
          totalPaid = 0,
          totalRemaining = 0,
          totalTax = 0,
          totalBonus = 0,
          totalBasePurchases = 0;
      final Map<String, double> purchasesByCurrency = {};
      for (var pur in purchases) {
        if (pur.status == PurchaseModel.statusConfirmed ||
            pur.status == PurchaseModel.statusCompleted) {
          totalPurchases += pur.totalAmount;
          totalPaid += pur.paidAmount;
          totalRemaining += pur.remainingAmount;
          totalTax += pur.taxAmount;
          totalBonus += pur.bonusAmount;
          totalBasePurchases += pur.baseAmount;
          purchasesByCurrency[pur.currency] =
              (purchasesByCurrency[pur.currency] ?? 0) + pur.totalAmount;
        }
      }
      return {
        'total': purchases.length,
        'totalPurchases': totalPurchases,
        'totalPaid': totalPaid,
        'totalRemaining': totalRemaining,
        'totalTax': totalTax,
        'totalBonus': totalBonus,
        'totalBasePurchases': totalBasePurchases,
        'purchasesByCurrency': purchasesByCurrency,
        'periodId': periodId,
        'cashBoxId': cashBoxId,
        'branchId': branchId,
        'costCenterId': costCenterId,
      };
    } catch (e) {
      return {
        'total': 0,
        'totalPurchases': 0.0,
        'totalPaid': 0.0,
        'totalRemaining': 0.0,
        'totalTax': 0.0,
        'totalBonus': 0.0,
        'totalBasePurchases': 0.0,
        'purchasesByCurrency': {},
        'periodId': periodId,
        'cashBoxId': cashBoxId,
        'branchId': branchId,
        'costCenterId': costCenterId,
      };
    }
  }

  Future<Map<String, dynamic>> getPurchasesStatsByCashBox({
    required String companyId,
    required String cashBoxId,
  }) async {
    try {
      final boxBalance = await getCashBoxBalance(cashBoxId);

      final purchases = await getPurchasesByCashBox(
        companyId: companyId,
        cashBoxId: cashBoxId,
      );
      double totalPurchases = 0,
          totalPaid = 0,
          totalRemaining = 0,
          totalTax = 0,
          totalBonus = 0,
          totalBasePurchases = 0;
      final Map<String, double> purchasesByCurrency = {};
      for (var pur in purchases) {
        if (pur.status == PurchaseModel.statusConfirmed ||
            pur.status == PurchaseModel.statusCompleted) {
          totalPurchases += pur.totalAmount;
          totalPaid += pur.paidAmount;
          totalRemaining += pur.remainingAmount;
          totalTax += pur.taxAmount;
          totalBonus += pur.bonusAmount;
          totalBasePurchases += pur.baseAmount;
          purchasesByCurrency[pur.currency] =
              (purchasesByCurrency[pur.currency] ?? 0) + pur.totalAmount;
        }
      }
      return {
        'total': purchases.length,
        'totalPurchases': totalPurchases,
        'totalPaid': totalPaid,
        'totalRemaining': totalRemaining,
        'totalTax': totalTax,
        'totalBonus': totalBonus,
        'totalBasePurchases': totalBasePurchases,
        'purchasesByCurrency': purchasesByCurrency,
        'cashBoxId': cashBoxId,
        'cashBoxBalance': boxBalance,
      };
    } catch (e) {
      return {
        'total': 0,
        'totalPurchases': 0.0,
        'totalPaid': 0.0,
        'totalRemaining': 0.0,
        'totalTax': 0.0,
        'totalBonus': 0.0,
        'totalBasePurchases': 0.0,
        'purchasesByCurrency': {},
        'cashBoxId': cashBoxId,
        'cashBoxBalance': 0.0,
      };
    }
  }

  Future<List<PurchaseModel>> getPurchasesByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select(
            '*, party:party_id(*), warehouse:warehouse_id(*), cash_box:cash_boxes(id, code, name_ar)',
          )
          .eq('company_id', companyId)
          .eq('branch_id', branchId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('date', ascending: false);
      return response.map((json) => PurchaseModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<PurchaseModel>> getPurchasesForCurrentBranch({
    String? cashBoxId,
  }) async {
    try {
      if (_authService == null) return [];
      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;
      if (companyId == null || currentBranchId == null) return [];
      return await getPurchasesByBranch(
        companyId: companyId,
        branchId: currentBranchId,
        cashBoxId: cashBoxId,
      );
    } catch (e) {
      return [];
    }
  }

  Future<double> calculatePurchaseTax(double amount, String companyId) async {
    try {
      final defaultTax = await _taxService.getDefaultTaxSetting(companyId);
      if (defaultTax != null) return amount * (defaultTax.rate / 100);
      return 0;
    } catch (e) {
      return 0;
    }
  }

  Future<double> getExchangeRate(String currencyCode, {String? companyId}) {
    return CompanyExchangeRateService().getRate(
      currencyCode,
      companyId: companyId,
    );
  }

  Future<List<Map<String, dynamic>>> getCurrencies() async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCurrencies)
          .select('*')
          .order('name');
      return response.map((json) => Map<String, dynamic>.from(json)).toList();
    } catch (e) {
      return PurchaseModel.supportedCurrencies;
    }
  }
}
