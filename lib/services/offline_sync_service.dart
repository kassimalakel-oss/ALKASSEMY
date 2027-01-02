import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../data/offline/offline_document_repository.dart';
import '../data/offline/sync_outbox_repository.dart';

/// Classifies server errors without turning transient serialization/lock
/// states into permanent conflicts. SQLSTATE 40001 is retryable unless the
/// server explicitly marks the payload as a business conflict.
bool isPermanentOfflineSyncFailure(String? code, String message) {
  if (code == '40001') {
    final normalized = message.toUpperCase();
    return normalized.contains('CONFLICT:') ||
        normalized.contains('STALE_DOCUMENT_VERSION:');
  }
  return const {
    'P0001',
    '22023',
    '23502',
    '23503',
    '23505',
    '23514',
    '22001',
    '42501',
    '55000',
  }.contains(code);
}

class OfflineSyncDocumentBindingException implements Exception {
  const OfflineSyncDocumentBindingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Verifies that a claimed outbox event is still bound to its exact local
/// document before its payload is sent to the server. This prevents a stale or
/// corrupted document reference from being replayed under another operation ID.
bool isOfflineSyncDocumentBindingValid({
  required String expectedOperationId,
  required String actualOperationId,
  required String expectedCompanyId,
  required String actualCompanyId,
  required String? expectedBranchId,
  required String? actualBranchId,
  required String expectedUserId,
  required String actualUserId,
  required String expectedDocumentType,
  required String actualDocumentType,
  required OfflineDocumentStatus actualStatus,
}) {
  return expectedOperationId == actualOperationId &&
      expectedCompanyId == actualCompanyId &&
      expectedBranchId == actualBranchId &&
      expectedUserId == actualUserId &&
      expectedDocumentType == actualDocumentType &&
      actualStatus == OfflineDocumentStatus.syncing;
}

/// RPC adapter used by integration tests and alternate transports.
typedef OfflineSyncRpc = Future<dynamic> Function(
  String functionName,
  Map<String, dynamic> params,
);

Map<String, dynamic> _payloadWithOutboxActor(
  Map<String, dynamic> source, {
  required String actorId,
  required String deviceId,
  required String operationId,
}) {
  final payload = Map<String, dynamic>.from(source);
  final auditContext = <String, dynamic>{
    'actor_id': actorId,
    'device_id': deviceId,
    'operation_id': operationId,
  };
  payload['_audit_context'] = auditContext;
  payload['device_id'] = deviceId;
  payload['operation_id'] = operationId;
  payload.putIfAbsent('changed_by', () => actorId);
  payload.putIfAbsent('created_by', () => actorId);
  payload['updated_by'] = actorId;
  payload['changed_by'] = actorId;
  final headerValue = payload['header'];
  if (headerValue is Map) {
    final header = Map<String, dynamic>.from(headerValue);
    header.putIfAbsent('created_by', () => actorId);
    header['updated_by'] = actorId;
    header['changed_by'] = actorId;
    header['_audit_context'] = auditContext;
    payload['header'] = header;
  }
  return payload;
}

/// Dispatches durable local outbox operations to server-side atomic handlers.
/// The server is authoritative: local "synced" is set only after the RPC commits.
class OfflineSyncService with WidgetsBindingObserver {
  OfflineSyncService._({
    this._supabase,
    SyncOutboxRepository? outbox,
    OfflineDocumentRepository? documents,
    this.currentUserId,
    this.companyIdResolver,
    this.rpc,
    this._allowUnauthenticatedTesting = false,
  })  : _outbox = outbox ?? SyncOutboxRepository(),
        _documents = documents ?? OfflineDocumentRepository();

  /// Runs the production sync worker against isolated repositories and a fake
  /// RPC transport. Tests call syncPendingNow directly without auth listeners.
  factory OfflineSyncService.testing({
    required SyncOutboxRepository outbox,
    required OfflineDocumentRepository documents,
    required String? Function() currentUserId,
    required Future<String?> Function(String userId) companyIdResolver,
    required OfflineSyncRpc rpc,
  }) =>
      OfflineSyncService._(
        outbox: outbox,
        documents: documents,
        currentUserId: currentUserId,
        companyIdResolver: companyIdResolver,
        rpc: rpc,
      );

  /// Exercises the production SupabaseClient.rpc path with an isolated
  /// transport. The session guard is bypassed only for this test factory.
  factory OfflineSyncService.testingWithSupabase({
    required SupabaseClient supabase,
    required SyncOutboxRepository outbox,
    required OfflineDocumentRepository documents,
    required String? Function() currentUserId,
    required Future<String?> Function(String userId) companyIdResolver,
  }) =>
      OfflineSyncService._(
        supabase: supabase,
        outbox: outbox,
        documents: documents,
        currentUserId: currentUserId,
        companyIdResolver: companyIdResolver,
        allowUnauthenticatedTesting: true,
      );

  static final OfflineSyncService instance =
      OfflineSyncService._(supabase: SupabaseConfig.client);

  final SupabaseClient? _supabase;
  final bool _allowUnauthenticatedTesting;
  final SyncOutboxRepository _outbox;
  final OfflineDocumentRepository _documents;
  final String? Function()? currentUserId;
  final Future<String?> Function(String userId)? companyIdResolver;
  final OfflineSyncRpc? rpc;

  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Timer? _retryTimer;
  bool _initialized = false;
  bool _running = false;
  Future<void>? _initializing;

  /// Concurrent callers share one initialization attempt. A failed recovery
  /// leaves the service retryable instead of permanently marking it ready.
  Future<void> initialize() => _initializing ??= _initializeOnce();

  Future<void> _initializeOnce() async {
    if (_initialized) return;

    WidgetsBinding.instance.addObserver(this);
    try {
      // Recover durable work before accepting new sync cycles.
      await _outbox.recoverInterruptedSyncs();

      _authSubscription = _supabase!.auth.onAuthStateChange.listen((event) {
        if (event.session != null) {
          unawaited(syncPendingNow());
        }
      });

      // Resume queued writes as soon as network connectivity returns instead
      // of waiting for the periodic retry interval.
      try {
        _connectivitySubscription =
            Connectivity().onConnectivityChanged.listen((results) {
          if (results.any((result) => result != ConnectivityResult.none)) {
            unawaited(syncPendingNow());
          }
        });
      } catch (error) {
        // Periodic/lifecycle retries remain available if the platform has no
        // connectivity plugin implementation (for example a test target).
        debugPrint('Connectivity event stream unavailable: $error');
      }

      _retryTimer = Timer.periodic(const Duration(seconds: 45), (_) {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          unawaited(syncPendingNow());
        }
      });

      _initialized = true;
      if (_supabase.auth.currentSession != null) {
        unawaited(syncPendingNow());
      }
    } catch (_) {
      _retryTimer?.cancel();
      _retryTimer = null;
      await _authSubscription?.cancel();
      _authSubscription = null;
      await _connectivitySubscription?.cancel();
      _connectivitySubscription = null;
      WidgetsBinding.instance.removeObserver(this);
      rethrow;
    } finally {
      _initializing = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncPendingNow());
    }
  }

  /// Safe to call after queuing a document or when connectivity returns.

  /// A purchase may reference a product that was created on this device but
  /// has not reached the server yet. Do not send the dependent invoice until
  /// that exact product document is confirmed synced. Existing server products
  /// have no local product-create document and remain valid references.
  Future<void> _ensurePurchaseProductReferencesSynchronized(
    OfflineDocumentRecord purchase,
  ) async {
    final rawItems = purchase.payload['items'];
    if (rawItems is! List) {
      throw const FormatException('تفاصيل فاتورة الشراء غير صالحة للمزامنة');
    }
    final productIds = rawItems
        .whereType<Map>()
        .map((item) => item['product_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
    for (final productId in productIds) {
      final localProduct = await _documents.getById(
        companyId: purchase.companyId,
        documentId: productId,
      );
      if (localProduct == null || localProduct.documentType != 'product') {
        continue;
      }
      if (localProduct.status != OfflineDocumentStatus.synced) {
        throw StateError(
          'فاتورة الشراء مؤجلة حتى تتم مزامنة الصنف المحلي $productId '
          '(الحالة: ${localProduct.status.name}).',
        );
      }
    }

    final unitIds = rawItems
        .whereType<Map>()
        .map((item) => item['selected_unit_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
    for (final unitId in unitIds) {
      final localUnit = await _documents.getLatestProductUomOperation(
        companyId: purchase.companyId,
        unitId: unitId,
      );
      if (localUnit != null &&
          localUnit.status != OfflineDocumentStatus.synced) {
        throw StateError(
          'فاتورة الشراء مؤجلة حتى تتم مزامنة وحدة الصنف $unitId '
          '(الحالة: ${localUnit.status.name}).',
        );
      }
    }
  }

  Future<void> syncPendingNow() async {
    if (_running) return;
    // Never use a locally cached/synthetic user to call protected RPCs.
    // A real Supabase session is required so RLS remains authoritative.
    if (rpc == null &&
        _supabase?.auth.currentSession == null &&
        !_allowUnauthenticatedTesting) {
      return;
    }
    final userId = currentUserId?.call() ?? _supabase?.auth.currentUser?.id;
    if (userId == null) return;

    _running = true;
    try {
      final companyId = companyIdResolver != null
          ? await companyIdResolver!(userId)
          : (await _supabase!
                  .from('user_profiles')
                  .select('company_id')
                  .eq('id', userId)
                  .maybeSingle())?['company_id']
              ?.toString();
      if (companyId == null || companyId.isEmpty) return;

      final operations = await _outbox.claimPending(
        companyId: companyId,
        userId: userId,
        limit: 20,
      );

      for (final operation in operations) {
        if (operation.userId != userId) {
          await _outbox.markFailed(
            operation.operationId,
            error: 'يلزم تسجيل الدخول بالمستخدم الذي أنشأ العملية لمزامنتها.',
            retryAt: DateTime.now().toUtc().add(const Duration(minutes: 5)),
          );
          continue;
        }

        if (operation.schemaVersion != 1) {
          // Never reinterpret a payload created under an unknown contract.
          // Keep it durable for a compatible app version instead of corrupting
          // or permanently conflicting the business document.
          await _outbox.markFailed(
            operation.operationId,
            error: 'إصدار بيانات العملية غير مدعوم: ${operation.schemaVersion}',
            retryAt: DateTime.now().toUtc().add(const Duration(days: 30)),
          );
          continue;
        }

        const supportedOperations = {
          'sales_invoice.create': (
            'sales_invoice',
            'sync_sales_invoice_create_v1'
          ),
          'sales_invoice.update': (
            'sales_invoice_update',
            'sync_sales_invoice_update_v1'
          ),
          'sales_invoice.cancel': (
            'sales_invoice_cancel',
            'cancel_sales_invoice_v1'
          ),
          'purchase_invoice.create': (
            'purchase_invoice',
            'sync_purchase_invoice_create_v1'
          ),
          'purchase_invoice.update': (
            'purchase_invoice_update',
            'sync_purchase_invoice_create_v1'
          ),
          'purchase_invoice.cancel': (
            'purchase_invoice_cancel',
            'cancel_purchase_invoice_v1'
          ),
          'sales_return.create': (
            'sales_return',
            'sync_sales_return_create_v1'
          ),
          'sales_return.update': (
            'sales_return_update',
            'sync_sales_return_update_v1'
          ),
          'sales_return.cancel': ('sales_return_cancel', 'cancel_return_v1'),
          'purchase_return.create': (
            'purchase_return',
            'sync_purchase_return_create_v1'
          ),
          'receipt_voucher.create': (
            'receipt_voucher',
            'sync_receipt_voucher_create_v1'
          ),
          'payment_voucher.create': (
            'payment_voucher',
            'sync_payment_voucher_create_v1'
          ),
          'invoice_payment.create': (
            'invoice_payment',
            'sync_invoice_payment_create_v1'
          ),
          // Inventory adjustments and transfers are sent only through their
          // idempotent atomic server RPCs. Local queueing never mutates stock.
          'stock_adjustment.apply': (
            'stock_adjustment',
            'sync_stock_adjustment_v1'
          ),
          'journal_entry.create': ('journal_entry', 'post_journal_entry_v3'),
          'stock_transfer.apply': ('stock_transfer', 'sync_stock_transfer_v1'),
          'product.create': ('product', 'sync_product_create_v1'),
          'product.update': ('product_update', 'sync_product_update_v1'),
          'product.delete': ('product_delete', 'sync_product_delete_v1'),
          'product_category.upsert': ('product_category', 'sync_product_category_upsert_v1'),
          'product_uom.upsert': (
            'product_uom',
            'sync_product_uom_upsert_v1'
          ),
        };
        final operationContract = supportedOperations[operation.operationType];
        if (operationContract == null) {
          // Preserve unknown operations durably for a compatible app version.
          await _outbox.markFailed(
            operation.operationId,
            error:
                'نوع العملية غير مدعوم في إصدار المزامنة الحالي: ${operation.operationType}',
            retryAt: DateTime.now().toUtc().add(const Duration(days: 30)),
          );
          continue;
        }

        try {
          final documentId = operation.payload['document_id']?.toString();
          if (documentId == null || documentId.isEmpty) {
            throw const FormatException(
                'معرّف المستند المحلي مفقود من سجل Outbox');
          }

          final document = await _documents.getById(
            companyId: operation.companyId,
            documentId: documentId,
          );
          if (document == null) {
            throw FormatException(
              'تعذر العثور على المستند المحلي المرتبط بالعملية: ${operationContract.$1}',
            );
          }
          if (!isOfflineSyncDocumentBindingValid(
            expectedOperationId: operation.operationId,
            actualOperationId: document.operationId,
            expectedCompanyId: operation.companyId,
            actualCompanyId: document.companyId,
            expectedBranchId: operation.branchId,
            actualBranchId: document.branchId,
            expectedUserId: operation.userId,
            actualUserId: document.userId,
            expectedDocumentType: operationContract.$1,
            actualDocumentType: document.documentType,
            actualStatus: document.status,
          )) {
            throw const OfflineSyncDocumentBindingException(
              'تعارض في ربط سجل المزامنة بالمستند المحلي؛ أُوقفت العملية لحماية بيانات المستند.',
            );
          }

          if (operation.operationType == 'purchase_invoice.create' ||
              operation.operationType == 'purchase_invoice.update') {
            await _ensurePurchaseProductReferencesSynchronized(document);
          }

          final params = switch (operation.operationType) {
            'journal_entry.create' => <String, dynamic>{
                'p_company_id': operation.companyId,
                'p_period_id': document.payload['period_id'],
                'p_date': document.payload['date'],
                'p_description': document.payload['description'],
                'p_reference': document.payload['reference'],
                'p_created_by': operation.userId,
                'p_entry_type': document.payload['entry_type'] ?? 'MANUAL',
                'p_details': document.payload['details'],
                'p_currency_code': document.payload['currency_code'] ?? 'YER',
                'p_exchange_rate': document.payload['exchange_rate'] ?? 1,
                'p_cash_box_id': document.payload['cash_box_id'],
                'p_cost_center_id': document.payload['cost_center_id'],
                'p_branch_id': operation.branchId,
                'p_party_id': null,
                'p_idempotency_key': document.payload['idempotency_key'],
              },
            'purchase_invoice.cancel' => <String, dynamic>{
                'p_purchase_id': document.payload['purchase_id'],
                'p_reason': document.payload['reason'],
              },
            'sales_invoice.cancel' => <String, dynamic>{
                'p_invoice_id': document.payload['invoice_id'],
                'p_reason': document.payload['reason'],
              },
            'sales_return.cancel' => <String, dynamic>{
                'p_return_kind': 'sales',
                'p_return_id': document.payload['return_id'],
                'p_reason': document.payload['reason'],
              },
            _ => <String, dynamic>{
                'p_operation_id': operation.operationId,
                'p_payload': _payloadWithOutboxActor(
                  document.payload,
                  actorId: operation.userId,
                  deviceId: operation.deviceId,
                  operationId: operation.operationId,
                ),
              },
          };
          final response = rpc != null
              ? await rpc!(operationContract.$2, params)
              : await _supabase!.rpc(operationContract.$2, params: params);

          if (response is! Map) {
            throw StateError('استجابة خادم المزامنة ليست كائناً صالحاً');
          }
          final result = Map<String, dynamic>.from(response);
          final isJournalEntry = operation.operationType == 'journal_entry.create';
          final isPurchase =
              operation.operationType.startsWith('purchase_invoice.');
          final isReturn =
              operation.operationType.startsWith('sales_return.') ||
                  operation.operationType.startsWith('purchase_return.');
          final isInvoicePayment =
              operation.operationType == 'invoice_payment.create';
          final isProductUom =
              operation.operationType == 'product_uom.upsert';
          final isProductCategory = operation.operationType == 'product_category.upsert';
          final isVoucher =
              operation.operationType.endsWith('_voucher.create') ||
                  isInvoicePayment;
          final isProductOperation = const {
            'product.create',
            'product.update',
            'product.delete',
          }.contains(operation.operationType);
          final serverId = isProductOperation
              ? result['product_id']
              : isJournalEntry
                  ? result['entry_id']
                  : isVoucher
                      ? result['voucher_id']
                      : isReturn
                          ? result['return_id']
                          : isProductUom
                              ? result['product_uom_id']
                              : isProductCategory
                                  ? result['category_id']
                                  : isPurchase
                                      ? result['purchase_id']
                                      : result['invoice_id'];
          final serverNumber = isProductOperation
              ? result['product_code']
              : isJournalEntry
                  ? result['entry_number']
                  : isVoucher
                      ? result['voucher_number']
                      : isReturn
                          ? result['return_number']
                          : isProductUom || isProductCategory
                              ? result['name']
                              : isPurchase
                                  ? result['purchase_number']
                                  : result['invoice_number'];
          final isStockAdjustment =
              operation.operationType == 'stock_adjustment.apply';
          final isStockTransfer =
              operation.operationType == 'stock_transfer.apply';
          final stockAdjustmentAccepted = isStockAdjustment &&
              (result['no_change'] == true ||
                  (result['movement_id'] != null &&
                      result['movement_id'].toString().isNotEmpty));
          final stockTransferAccepted = isStockTransfer &&
              result['transfer_id'] != null &&
              result['from_movement_id'] != null &&
              result['to_movement_id'] != null;
          if (result['success'] != true ||
              (isStockAdjustment
                  ? !stockAdjustmentAccepted
                  : isStockTransfer
                      ? !stockTransferAccepted
                      : serverId == null || serverNumber == null)) {
            throw StateError(
              result['message']?.toString() ??
                  (isStockAdjustment
                      ? 'لم يؤكد الخادم اعتماد تسوية المخزون'
                      : isStockTransfer
                          ? 'لم يؤكد الخادم اعتماد تحويل المخزون'
                          : isReturn
                              ? 'لم يؤكد الخادم اعتماد المرتجع'
                              : isPurchase
                                  ? 'لم يؤكد الخادم اعتماد فاتورة الشراء'
                                  : isJournalEntry
                                      ? 'لم يؤكد الخادم ترحيل القيد اليومي'
                                      : isProductUom
                                          ? 'لم يؤكد الخادم حفظ وحدة القياس'
                                          : isProductCategory
                                              ? 'لم يؤكد الخادم حفظ مجموعة الأصناف'
                                              : 'لم يؤكد الخادم اعتماد فاتورة البيع'),
            );
          }

          await _outbox.markSynced(
            operation.operationId,
            serverResult: result,
          );
          if (isProductCategory) {
            try { await _markProductCategoryCacheSynced(operationId: operation.operationId, result: result); }
            catch (cacheError) { debugPrint('Product category cache confirmation failed: $cacheError'); }
          }
          if (isProductUom) {
            try {
              await _markProductUomCacheSynced(
                operationId: operation.operationId,
                result: result,
              );
            } catch (cacheError) {
              // The server operation is already committed. A cache refresh
              // failure must never turn that successful Outbox item into a retry.
              debugPrint('Product UoM cache confirmation failed: $cacheError');
            }
          }
          if (isProductOperation) {
            try {
              await _markProductCacheSynced(
                operationId: operation.operationId,
                companyId: operation.companyId,
                result: result,
              );
            } catch (cacheError) {
              // The server transaction is committed; cache confirmation is
              // repairable and must not cause the RPC to be replayed.
              debugPrint('Product cache confirmation failed: $cacheError');
            }
          }
        } on OfflineSyncDocumentBindingException catch (error) {
          await _outbox.markConflict(
            operation.operationId,
            error: error.message,
          );
        } on PostgrestException catch (error) {
          final message = error.message;
          if (isPermanentOfflineSyncFailure(error.code, error.message)) {
            await _outbox.markConflict(
              operation.operationId,
              error: message,
            );
            if (operation.operationType == 'product.create') {
              try {
                final product = operation.payload['product'];
                final productId = product is Map
                    ? product['id']?.toString() ?? ''
                    : '';
                await _markProductCreateConflict(
                  operationId: operation.operationId,
                  companyId: operation.companyId,
                  productId: productId,
                );
              } catch (cacheError) {
                debugPrint('Product create conflict marker failed: $cacheError');
              }
            } else if (operation.operationType == 'product.update' ||
                operation.operationType == 'product.delete') {
              try {
                await _refreshProductCacheAfterConflict(
                  operationId: operation.operationId,
                  companyId: operation.companyId,
                  productId: operation.payload['product_id']?.toString() ?? '',
                );
              } catch (cacheError) {
                debugPrint('Product conflict cache refresh failed: $cacheError');
              }
            }
          } else {
            await _outbox.markFailed(
              operation.operationId,
              error: message,
            );
          }
        } catch (error) {
          await _outbox.markFailed(
            operation.operationId,
            error: error.toString(),
          );
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Offline sync cycle failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _running = false;
    }
  }

  Future<void> _markProductCacheSynced({
    required String operationId,
    required String companyId,
    required Map<String, dynamic> result,
  }) async {
    final productId = result['product_id']?.toString();
    if (productId == null || productId.isEmpty) return;
    final cache = OfflineCacheRepository();
    final record = await cache.getByEntityId(
      companyId: companyId,
      entityType: 'products',
      entityId: productId,
      includeDeleted: true,
    );
    if (record == null ||
        record.payload['_offline_operation_id']?.toString() != operationId) {
      return;
    }
    final serverProduct = result['product'];
    final payload = serverProduct is Map
        ? Map<String, dynamic>.from(serverProduct)
        : Map<String, dynamic>.from(record.payload);
    payload.remove('_offline_pending_sync');
    payload.remove('_offline_operation_id');
    payload['last_sync_operation_id'] =
        result['last_sync_operation_id']?.toString() ?? operationId;
    await cache.put(OfflineCacheRecord(
      companyId: record.companyId,
      branchId: record.branchId,
      entityType: 'products',
      entityId: productId,
      payload: payload,
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: payload['updated_at']?.toString() ?? record.serverVersion,
      isDeleted: record.isDeleted || payload['is_active'] == false,
    ));
  }

  Future<void> _markProductCreateConflict({
    required String operationId,
    required String companyId,
    required String productId,
  }) async {
    if (productId.isEmpty) return;
    final cache = OfflineCacheRepository();
    final record = await cache.getByEntityId(
      companyId: companyId,
      entityType: 'products',
      entityId: productId,
      includeDeleted: true,
    );
    if (record == null ||
        record.payload['_offline_operation_id']?.toString() != operationId) {
      return;
    }
    final payload = Map<String, dynamic>.from(record.payload)
      ..remove('_offline_pending_sync')
      ..remove('_offline_operation_id')
      ..['_offline_sync_conflict'] = true;
    await cache.put(OfflineCacheRecord(
      companyId: record.companyId,
      branchId: record.branchId,
      entityType: 'products',
      entityId: productId,
      payload: payload,
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: record.serverVersion,
      isDeleted: false,
    ));
  }

  Future<void> _refreshProductCacheAfterConflict({
    required String operationId,
    required String companyId,
    required String productId,
  }) async {
    if (productId.isEmpty || _supabase == null) return;
    final cache = OfflineCacheRepository();
    final record = await cache.getByEntityId(
      companyId: companyId,
      entityType: 'products',
      entityId: productId,
      includeDeleted: true,
    );
    if (record == null ||
        record.payload['_offline_operation_id']?.toString() != operationId) {
      return;
    }
    // Mark the conflict locally before attempting a refresh. If the refresh
    // itself is unavailable, the screen must still distinguish a conflict
    // from a retryable pending operation.
    final localConflict = Map<String, dynamic>.from(record.payload)
      ..remove('_offline_pending_sync')
      ..remove('_offline_operation_id')
      ..['_offline_sync_conflict'] = true;
    await cache.put(OfflineCacheRecord(
      companyId: record.companyId,
      branchId: record.branchId,
      entityType: 'products',
      entityId: productId,
      payload: localConflict,
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: record.serverVersion,
      isDeleted: record.isDeleted,
    ));
    final serverRow = await _supabase
        .from(SupabaseConfig.tableProducts)
        .select()
        .eq('company_id', companyId)
        .eq('id', productId)
        .maybeSingle();
    if (serverRow == null) {
      final payload = Map<String, dynamic>.from(record.payload)
        ..remove('_offline_pending_sync')
        ..remove('_offline_operation_id')
        ..['_offline_sync_conflict'] = true;
      await cache.put(OfflineCacheRecord(
        companyId: record.companyId,
        branchId: record.branchId,
        entityType: 'products',
        entityId: productId,
        payload: payload,
        fetchedAt: DateTime.now().toUtc(),
        serverVersion: record.serverVersion,
        isDeleted: true,
      ));
      return;
    }
    final payload = Map<String, dynamic>.from(serverRow)
      ..remove('_offline_pending_sync')
      ..remove('_offline_operation_id')
      ..['_offline_sync_conflict'] = true;
    await cache.put(OfflineCacheRecord(
      companyId: record.companyId,
      branchId: record.branchId,
      entityType: 'products',
      entityId: productId,
      payload: payload,
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: payload['updated_at']?.toString() ?? record.serverVersion,
      isDeleted: payload['is_active'] == false,
    ));
  }

  Future<void> _markProductCategoryCacheSynced({required String operationId,required Map<String,dynamic> result}) async {
    final id=result['category_id']?.toString(); if(id==null||id.isEmpty)return;
    final cache=OfflineCacheRepository(); final record=await cache.getByEntityId(entityType:'product_categories',entityId:id);
    if(record==null||record.payload['_offline_operation_id']?.toString()!=operationId)return;
    final payload=Map<String,dynamic>.from(record.payload)..remove('_offline_pending_sync')..remove('_offline_operation_id');
    payload['last_sync_operation_id']=result['last_sync_operation_id']?.toString()??operationId;
    final updatedAt=result['updated_at']?.toString(); if(updatedAt!=null)payload['updated_at']=updatedAt;
    await cache.put(OfflineCacheRecord(companyId:record.companyId,branchId:record.branchId,entityType:record.entityType,entityId:record.entityId,payload:payload,fetchedAt:DateTime.now().toUtc(),serverVersion:updatedAt??record.serverVersion,isDeleted:record.isDeleted));
  }

  Future<void> _markProductUomCacheSynced({
    required String operationId,
    required Map<String, dynamic> result,
  }) async {
    final unitId = result['product_uom_id']?.toString();
    if (unitId == null || unitId.isEmpty) return;

    final cache = OfflineCacheRepository();
    final record = await cache.getByEntityId(
      entityType: 'product_uoms',
      entityId: unitId,
    );
    if (record == null ||
        record.payload['_offline_operation_id']?.toString() != operationId) {
      // A newer local edit is already queued for this unit; do not clear its
      // pending marker when an earlier operation completes.
      return;
    }

    final payload = Map<String, dynamic>.from(record.payload)
      ..remove('_offline_pending_sync')
      ..remove('_offline_operation_id')
      ..remove('expected_last_sync_operation_id');
    payload['last_sync_operation_id'] =
        result['last_sync_operation_id']?.toString() ?? operationId;
    final updatedAt = result['updated_at']?.toString();
    if (updatedAt != null) payload['updated_at'] = updatedAt;

    await cache.put(OfflineCacheRecord(
      companyId: record.companyId,
      branchId: record.branchId,
      entityType: record.entityType,
      entityId: record.entityId,
      payload: payload,
      fetchedAt: DateTime.now().toUtc(),
      serverVersion: updatedAt ?? record.serverVersion,
      isDeleted: record.isDeleted,
    ));
  }

  Future<void> dispose() async {
    _retryTimer?.cancel();
    await _authSubscription?.cancel();
    await _connectivitySubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _initialized = false;
  }
}
