// lib/services/voucher_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline.dart';
import 'offline_sync_service.dart';
import '../models/receipt_voucher_model.dart';
import '../models/payment_voucher_model.dart';
import 'accounting_service.dart';
import 'party_service.dart';
import 'auth_service.dart';
import 'exchange_rate_service.dart';
import 'period_service.dart';

import 'package:easy_localization/easy_localization.dart';
class VoucherService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final AccountingService _accountingService = AccountingService();
  final PartyService _partyService = PartyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();
  final PeriodService _periodService = PeriodService();
  final OfflineDocumentRepository _offlineDocuments = OfflineDocumentRepository();

  AuthService? _authService;

  void setAuthService(AuthService authService) {
    _authService = authService;
  }

  // ============================================================
  // ✅ دالة الحصول على رصيد الصندوق المحدثة (تقرأ من جدول الصناديق مباشرة)
  // ============================================================
  Future<OfflineDocumentRecord> _queueVoucher({
    required String kind,
    required String companyId,
    required String branchId,
    required String userId,
    required Map<String, dynamic> header,
  }) async {
    final deviceId = await OfflineDeviceIdentity.id;
    final now = DateTime.now();
    final localNumber =
        'LOCAL-${deviceId.substring(0, deviceId.length < 8 ? deviceId.length : 8)}-'
        '${now.microsecondsSinceEpoch}';
    final isInvoicePayment =
        header['source_document_type'] != null &&
        header['source_document_id'] != null;
    return _offlineDocuments.saveQueuedDocument(
      documentType: isInvoicePayment ? 'invoice_payment' : '${kind}_voucher',
      operationType: isInvoicePayment
          ? 'invoice_payment.create'
          : '${kind}_voucher.create',
      companyId: companyId,
      branchId: branchId,
      userId: userId,
      deviceId: deviceId,
      documentId: newOfflineOperationId(),
      localNumber: localNumber,
      payload: {'header': header},
    );
  }

  Future<List<OfflineDocumentRecord>> _pendingVoucherDocuments({
    required String companyId,
    required String documentType,
    String? branchId,
  }) async {
    final records = <OfflineDocumentRecord>[];
    // Keep synchronized local documents as an offline read model. Without
    // them, a voucher disappears from the register as soon as it syncs and
    // the device later loses connectivity.
    for (final status in OfflineDocumentStatus.values) {
      records.addAll(await _offlineDocuments.getByStatus(
        companyId: companyId,
        status: status,
        branchId: branchId,
        limit: null,
      ));
    }
    return records.where((record) {
      if (record.documentType == documentType) return true;
      if (record.documentType != 'invoice_payment') return false;
      final header = record.payload['header'];
      if (header is! Map) return false;
      return documentType == 'receipt_voucher'
          ? header['source_document_type'] == 'sales_invoice'
          : documentType == 'payment_voucher' &&
              header['source_document_type'] == 'purchase_invoice';
    }).toList();
  }

  ReceiptVoucherModel _receiptFromOffline(OfflineDocumentRecord record) {
    final header = Map<String, dynamic>.from(record.payload['header'] as Map);
    return ReceiptVoucherModel.fromJson({
      // Use canonical server identity after sync so online rows deduplicate
      // against the durable local copy. Keep the local ID/number while queued.
      'id': record.serverId ?? record.documentId,
      'voucher_number': record.serverNumber ?? record.localNumber,
      'date': header['date'],
      'party_id': header['party_id'],
      'party_name': header['party_name'],
      'amount': header['amount'],
      'payment_method': header['payment_method'],
      'reference_number': header['reference_number'],
      'bank_name': header['bank_name'],
      'notes': header['notes'],
      'account_id': header['account_id'],
      'status': record.status == OfflineDocumentStatus.synced ? 'posted' : 'draft',
      'created_by': record.userId,
      'company_id': record.companyId,
      'branch_id': record.branchId,
      'created_at': record.createdAt.toIso8601String(),
      'updated_at': record.updatedAt.toIso8601String(),
      'currency': header['currency'] ?? 'YER',
      'exchange_rate': header['exchange_rate'] ?? 1,
      'period_id': header['period_id'],
      'cash_box_id': header['cash_box_id'],
      'cost_center_id': header['cost_center_id'],
      'source_document_type': header['source_document_type'],
      'source_document_id': header['source_document_id'],
    });
  }

  PaymentVoucherModel _paymentFromOffline(OfflineDocumentRecord record) {
    final header = Map<String, dynamic>.from(record.payload['header'] as Map);
    return PaymentVoucherModel.fromJson({
      // Match the receipt projection: once synced, use the canonical server
      // identity so the local read model deduplicates with the server register.
      'id': record.serverId ?? record.documentId,
      'voucher_number': record.serverNumber ?? record.localNumber,
      'date': header['date'],
      'party_id': header['party_id'],
      'party_name': header['party_name'],
      'amount': header['amount'],
      'payment_method': header['payment_method'],
      'reference_number': header['reference_number'],
      'bank_name': header['bank_name'],
      'notes': header['notes'],
      'account_id': header['account_id'],
      'status': record.status == OfflineDocumentStatus.synced ? 'posted' : 'draft',
      'created_by': record.userId,
      'company_id': record.companyId,
      'branch_id': record.branchId,
      'created_at': record.createdAt.toIso8601String(),
      'updated_at': record.updatedAt.toIso8601String(),
      'currency': header['currency'] ?? 'YER',
      'exchange_rate': header['exchange_rate'] ?? 1,
      'period_id': header['period_id'],
      'cash_box_id': header['cash_box_id'],
      'cost_center_id': header['cost_center_id'],
      'source_document_type': header['source_document_type'],
      'source_document_id': header['source_document_id'],
    });
  }

  Future<List<ReceiptVoucherModel>> _mergeReceiptVouchers({
    required String companyId,
    required List<ReceiptVoucherModel> server,
    String? branchId,
    String? cashBoxId,
    String? periodId,
  }) async {
    final local = await _pendingVoucherDocuments(
      companyId: companyId, documentType: 'receipt_voucher', branchId: branchId);
    final serverIds = server.map((voucher) => voucher.id).whereType<String>().toSet();
    final pending = local.map(_receiptFromOffline).where((voucher) =>
      !serverIds.contains(voucher.id) &&
      (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
      (periodId == null || voucher.periodId == periodId));
    final merged = [...server, ...pending];
    merged.sort((a,b) => b.date.compareTo(a.date));
    return merged;
  }
