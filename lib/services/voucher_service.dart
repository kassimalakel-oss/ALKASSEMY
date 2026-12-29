// lib/services/voucher_service.dart
import 'dart:async';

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
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();

  Future<void> _cacheVoucherRows({
    required String companyId,
    required String entityType,
    required List<Map<String, dynamic>> rows,
    String? branchId,
  }) async {
    final scope = branchId ?? '';
    await _offlineCache.replaceScope(
      companyId: companyId,
      branchId: scope,
      entityType: entityType,
      records: rows.map((row) => OfflineCacheRecord(
        companyId: companyId,
        branchId: scope,
        entityType: entityType,
        entityId: row['id'].toString(),
        payload: row,
        fetchedAt: DateTime.now().toUtc(),
      )),
    );
  }

  Future<List<Map<String, dynamic>>> _readCachedVoucherRows({
    required String companyId,
    required String entityType,
    String? branchId,
  }) async {
    final cached = await _offlineCache.getAll(
      companyId: companyId,
      branchId: branchId ?? '',
      entityType: entityType,
    );
    return cached.map((record) => record.payload).toList();
  }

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
      // Keep the same canonical server identity used by receipt vouchers so
      // synced local rows deduplicate against the server register.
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

  Future<List<PaymentVoucherModel>> _mergePaymentVouchers({
    required String companyId,
    required List<PaymentVoucherModel> server,
    String? branchId,
    String? cashBoxId,
    String? periodId,
  }) async {
    final local = await _pendingVoucherDocuments(
      companyId: companyId, documentType: 'payment_voucher', branchId: branchId);
    final serverIds = server.map((voucher) => voucher.id).whereType<String>().toSet();
    final pending = local.map(_paymentFromOffline).where((voucher) =>
      !serverIds.contains(voucher.id) &&
      (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
      (periodId == null || voucher.periodId == periodId));
    final merged = [...server, ...pending];
    merged.sort((a,b) => b.date.compareTo(a.date));
    return merged;
  }

  Future<ReceiptVoucherModel> _finishQueuedReceipt(OfflineDocumentRecord queued) async {
    // The local document + Outbox event are already committed atomically.
    // Return immediately so offline users can continue; sync retries in the background.
    unawaited(OfflineSyncService.instance.syncPendingNow());
    return _receiptFromOffline(queued);
  }

  Future<PaymentVoucherModel> _finishQueuedPayment(OfflineDocumentRecord queued) async {
    unawaited(OfflineSyncService.instance.syncPendingNow());
    return _paymentFromOffline(queued);
  }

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
  // 🏦 محرك تسجيل حركة الصندوق (يقرأ الحقل الجديد للتوثيق فقط)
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
      debugPrint('❌ Error validating cash box: $e');
      return false;
    }
  }

  Future<double> getCurrentExchangeRate({
    required String companyId,
    required String currencyCode,
  }) async {
    final baseCurrencyCode = await _accountingService.getCompanyBaseCurrency(companyId);
    final normalizedCode = currencyCode.trim().toUpperCase();
    if (normalizedCode == baseCurrencyCode) return 1.0;

    final rate = await _exchangeRateService.getExchangeRateValue(
      fromCurrencyCode: baseCurrencyCode,
      toCurrencyCode: normalizedCode,
      companyId: companyId,
      rateType: 'SPOT',
    );
    if (rate == null || !rate.isFinite || rate <= 0) {
      throw StateError('No valid rate from $baseCurrencyCode to $normalizedCode');
    }
    return rate;
  }

  Future<Map<String, dynamic>> getPartyBalanceInfo(
    String partyId, {required String partyTypeStr}) async {
    try {
      final party = await _partyService.getPartyById(partyId);
      if (party == null) {
        return {'exists': false, 'error': 'tr_local_4aa5df'.tr()};
      }

      if ((partyTypeStr == 'customer' && !party.isCustomer) ||
          (partyTypeStr == 'supplier' && !party.isSupplier)) {
        return {
          'exists': false,
          'error': 'الجهة لا تحمل دور ${partyTypeStr == 'customer' ? 'العميل' : 'المورد'}.',
        };
      }
      if (partyTypeStr != 'customer' && partyTypeStr != 'supplier') {
        return {'exists': false, 'error': 'نوع حساب الجهة غير صالح.'};
      }

      final rawBalance = await _accountingService.getPartyBalance(
        partyId: partyId,
        partyType: partyTypeStr,
      );

      String balanceType;
      String balanceTypeAr;
      double displayBalance = rawBalance.abs();

      if (partyTypeStr == 'supplier') {
        if (rawBalance > 0) {
          balanceType = 'supplier_credit';
          balanceTypeAr = 'tr_local_99df11'.tr();
        } else if (rawBalance < 0) {
          balanceType = 'supplier_debit';
          balanceTypeAr = 'tr_local_689cc3'.tr();
        } else {
          balanceType = 'balanced';
          balanceTypeAr = 'tr_local_b8b06f'.tr();
        }
      } else if (partyTypeStr == 'customer') {
        if (rawBalance > 0) {
          balanceType = 'customer_debit';
          balanceTypeAr = 'tr_local_527947'.tr();
        } else if (rawBalance < 0) {
          balanceType = 'customer_credit';
          balanceTypeAr = 'tr_local_49c063'.tr();
        } else {
          balanceType = 'balanced';
          balanceTypeAr = 'tr_local_b8b06f'.tr();
        }
      } else {
        balanceType = 'unknown';
        balanceTypeAr = 'not_specified'.tr();
      }

      return {
        'exists': true,
        'partyId': party.id,
        'partyName': party.displayName,
        'partyCode': party.code,
        'partyType': party.typeDisplayAr,
        'isCustomer': party.isCustomer,
        'isSupplier': party.isSupplier,
        'outstandingBalance': displayBalance,
        'displayBalance': displayBalance,
        'balanceType': balanceType,
        'hasOutstanding': displayBalance > 0,
        'creditLimit': party.creditLimit,
        'isOverLimit': party.creditLimit != null &&
            displayBalance > party.creditLimit! &&
            party.creditLimit! > 0,
        'balanceFormatted': displayBalance.toStringAsFixed(2),
        'balanceTypeAr': balanceTypeAr,
      };
    } catch (e) {
      return {'exists': false, 'error': e.toString()};
    }
  }

  Future<Map<String, double>> getCashAccountsBalances(String companyId,
      {String? cashBoxId}) async {
    try {
      if (cashBoxId != null) {
        final box = await _supabase
            .from('cash_boxes')
            .select('base_currency_balance')
            .eq('id', cashBoxId)
            .maybeSingle();
        double bal = (box?['base_currency_balance'] ?? 0).toDouble();
        return {
          'cashBalance': bal,
          'bankBalance': 0,
          'totalBalance': bal,
        };
      }

      final cashAccount = await _accountingService.getCashAccount(companyId);
      final bankAccount = await _accountingService.getBankAccount(companyId);

      double cashBalance = 0;
      double bankBalance = 0;

      if (cashAccount?.id != null) {
        cashBalance = await _accountingService.getAccountBalance(
            accountId: cashAccount!.id!);
      }
      if (bankAccount?.id != null) {
        bankBalance = await _accountingService.getAccountBalance(
            accountId: bankAccount!.id!);
      }

      return {
        'cashBalance': cashBalance,
        'bankBalance': bankBalance,
        'totalBalance': cashBalance + bankBalance,
      };
    } catch (e) {
      return {'cashBalance': 0, 'bankBalance': 0, 'totalBalance': 0};
    }
  }

  Future<Map<String, dynamic>> validateReceiptVoucherCreation({
    required String companyId,
    required String partyId,
    required double amount,
    required String paymentMethod,
    String? cashBoxId,
  }) async {
    final result = <String, dynamic>{};

    final partyInfo = await getPartyBalanceInfo(partyId, partyTypeStr: 'customer');
    if (!partyInfo['exists']) {
      return {'valid': false, 'error': partyInfo['error']};
    }
    result['partyInfo'] = partyInfo;
    result['cashBalances'] =
        await getCashAccountsBalances(companyId, cashBoxId: cashBoxId);

    if (amount <= 0) {
      return {'valid': false, 'error': 'tr_local_944f57'.tr()};
    }

    result['valid'] = true;
    result['amount'] = amount;
    result['paymentMethod'] = paymentMethod;

    return result;
  }

  Future<Map<String, dynamic>> validatePaymentVoucherCreation({
    required String companyId,
    required String partyId,
    required double amount,
    required String paymentMethod,
    String? cashBoxId,
  }) async {
    final result = <String, dynamic>{};

    final partyInfo = await getPartyBalanceInfo(partyId, partyTypeStr: 'supplier');
    if (!partyInfo['exists']) {
      return {'valid': false, 'error': partyInfo['error']};
    }
    result['partyInfo'] = partyInfo;

    if (cashBoxId != null) {
      final box = await _supabase
          .from('cash_boxes')
          .select('base_currency_balance, name_ar')
          .eq('id', cashBoxId)
          .maybeSingle();
      if (box != null) {
        final boxBal = (box['base_currency_balance'] ?? 0).toDouble();
        if (amount > boxBal) {
          return {
            'valid': false,
            'error':
                'الرصيد في صندوق (${box['name_ar'] ?? cashBoxId}) غير كافٍ. الرصيد المتاح: $boxBal',
            'availableBalance': boxBal,
          };
        }
      } else {
        return {
          'valid': false,
          'error': 'tr_local_d336d7'.tr(),
        };
      }
    } else {
      final cashBalances = await getCashAccountsBalances(companyId);
      result['cashBalances'] = cashBalances;

      if (paymentMethod == 'cash') {
        final cashBalance = cashBalances['cashBalance'] ?? 0;
        if (amount > cashBalance) {
          return {
            'valid': false,
            'error': 'الرصيد النقدي غير كافٍ. المتاح: $cashBalance'
          };
        }
      }
      if (paymentMethod == 'bank') {
        final bankBalance = cashBalances['bankBalance'] ?? 0;
        if (amount > bankBalance) {
          return {
            'valid': false,
            'error': 'الرصيد البنكي غير كافٍ. المتاح: $bankBalance'
          };
        }
      }
    }

    if (amount <= 0) {
      return {'valid': false, 'error': 'tr_local_944f57'.tr()};
    }

    result['valid'] = true;
    result['amount'] = amount;
    result['paymentMethod'] = paymentMethod;

    return result;
  }

  Future<List<ReceiptVoucherModel>> getReceiptVouchers(String companyId,
      {String? cashBoxId, String? periodId}) async {
    var server = <ReceiptVoucherModel>[];
    try {
      var query = _supabase.from('receipt_vouchers')
          .select('*, party:party_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('date', ascending: false)
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      if (cashBoxId == null && periodId == null) {
        await _cacheVoucherRows(companyId: companyId, entityType: 'receipt_vouchers', rows: rows);
      }
      server = rows.map(ReceiptVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    } catch (e) {
      debugPrint('Receipt voucher register: using local snapshot: $e');
      final rows = await _readCachedVoucherRows(companyId: companyId, entityType: 'receipt_vouchers');
      server = rows.map(ReceiptVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    }
    return _mergeReceiptVouchers(companyId: companyId, server: server,
      cashBoxId: cashBoxId, periodId: periodId);
  }

  Future<List<PaymentVoucherModel>> getPaymentVouchers(String companyId,
      {String? cashBoxId, String? periodId}) async {
    var server = <PaymentVoucherModel>[];
    try {
      var query = _supabase.from('payment_vouchers')
          .select('*, party:party_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('date', ascending: false)
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      if (cashBoxId == null && periodId == null) {
        await _cacheVoucherRows(companyId: companyId, entityType: 'payment_vouchers', rows: rows);
      }
      server = rows.map(PaymentVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    } catch (e) {
      debugPrint('Payment voucher register: using local snapshot: $e');
      final rows = await _readCachedVoucherRows(companyId: companyId, entityType: 'payment_vouchers');
      server = rows.map(PaymentVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    }
    return _mergePaymentVouchers(companyId: companyId, server: server,
      cashBoxId: cashBoxId, periodId: periodId);
  }

  Future<List<ReceiptVoucherModel>> getReceiptVouchersByBranch(
      {required String companyId, required String branchId,
      String? cashBoxId, String? periodId}) async {
    var server = <ReceiptVoucherModel>[];
    try {
      var query = _supabase.from('receipt_vouchers')
          .select('*, party:party_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId).eq('branch_id', branchId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('date', ascending: false)
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      if (cashBoxId == null && periodId == null) {
        await _cacheVoucherRows(companyId: companyId, branchId: branchId,
          entityType: 'receipt_vouchers', rows: rows);
      }
      server = rows.map(ReceiptVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    } catch (e) {
      debugPrint('Branch receipt vouchers: using local snapshot: $e');
      final rows = await _readCachedVoucherRows(companyId: companyId,
        branchId: branchId, entityType: 'receipt_vouchers');
      server = rows.map(ReceiptVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    }
    return _mergeReceiptVouchers(companyId: companyId, branchId: branchId,
      server: server, cashBoxId: cashBoxId, periodId: periodId);
  }

  Future<List<PaymentVoucherModel>> getPaymentVouchersByBranch(
      {required String companyId, required String branchId,
      String? cashBoxId, String? periodId}) async {
    var server = <PaymentVoucherModel>[];
    try {
      var query = _supabase.from('payment_vouchers')
          .select('*, party:party_id(*), cash_box:cash_boxes(id, code, name_ar), period:fiscal_periods(id, period_name)')
          .eq('company_id', companyId).eq('branch_id', branchId);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      if (periodId != null) query = query.eq('period_id', periodId);
      final response = await query.order('date', ascending: false)
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      if (cashBoxId == null && periodId == null) {
        await _cacheVoucherRows(companyId: companyId, branchId: branchId,
          entityType: 'payment_vouchers', rows: rows);
      }
      server = rows.map(PaymentVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    } catch (e) {
      debugPrint('Branch payment vouchers: using local snapshot: $e');
      final rows = await _readCachedVoucherRows(companyId: companyId,
        branchId: branchId, entityType: 'payment_vouchers');
      server = rows.map(PaymentVoucherModel.fromJson).where((voucher) =>
        (cashBoxId == null || voucher.cashBoxId == cashBoxId) &&
        (periodId == null || voucher.periodId == periodId)).toList();
    }
    return _mergePaymentVouchers(companyId: companyId, branchId: branchId,
      server: server, cashBoxId: cashBoxId, periodId: periodId);
  }

  Future<List<ReceiptVoucherModel>> getReceiptVouchersForCurrentBranch(
      {String? cashBoxId, String? periodId}) async {
    try {
      if (_authService == null) return [];
      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;
      if (companyId == null || currentBranchId == null) return [];
      return await getReceiptVouchersByBranch(
          companyId: companyId,
          branchId: currentBranchId,
          cashBoxId: cashBoxId,
          periodId: periodId);
    } catch (e) {
      return [];
    }
  }

  Future<List<PaymentVoucherModel>> getPaymentVouchersForCurrentBranch(
      {String? cashBoxId, String? periodId}) async {
    try {
      if (_authService == null) return [];
      final companyId = await _authService!.getCurrentCompanyId();
      final currentBranchId = _authService!.currentBranchId;
      if (companyId == null || currentBranchId == null) return [];
      return await getPaymentVouchersByBranch(
          companyId: companyId,
          branchId: currentBranchId,
          cashBoxId: cashBoxId,
          periodId: periodId);
    } catch (e) {
      return [];
    }
  }

  Future<ReceiptVoucherModel?> createReceiptVoucher({
    required DateTime date,
    required String branchId,
    required String? partyId,
    required String? partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    required String companyId,
    required String userId,
    String? currency,
    double? exchangeRate,
    String? cashBoxId,
    String? periodId,
    String? accountId,
    String? costCenterId,
    String? sourceDocumentType,
    String? sourceDocumentId,
  }) async {
    try {
      // The payment form already holds the last synchronized display
      // currency and rate. Prefer that snapshot so queuing a receipt never
      // requires a network round-trip before the durable local commit.
      final suppliedCurrency = currency?.trim().toUpperCase();
      final suppliedRate = exchangeRate != null &&
              exchangeRate.isFinite &&
              exchangeRate > 0
          ? exchangeRate
          : null;
      final baseCurrencyCode = suppliedCurrency != null && suppliedRate != null
          ? suppliedCurrency
          : await _accountingService.getCompanyBaseCurrency(companyId);
      final resolvedCurrency = suppliedCurrency ?? baseCurrencyCode;
      final resolvedExchangeRate = suppliedRate ??
          (resolvedCurrency == baseCurrencyCode
              ? 1.0
              : await _accountingService.getExchangeRate(
                  companyId, resolvedCurrency, effectiveDate: date,
                ));

      if (!amount.isFinite || amount <= 0 || !resolvedExchangeRate.isFinite || resolvedExchangeRate <= 0 ||
          !{'cash','bank','bank_transfer','check','credit_card'}.contains(paymentMethod) ||
          ((sourceDocumentType == null) != (sourceDocumentId == null)) ||
          (sourceDocumentType != null && sourceDocumentType != 'sales_invoice')) {
        return null;
      }
      final now = DateTime.now().toUtc();
      final header = <String, dynamic>{
        'date': date.toIso8601String().split('T').first,
        'branch_id': branchId,
        'party_id': partyId == null || partyId.isEmpty ? null : partyId,
        'party_name': partyName,
        'amount': amount,
        'payment_method': paymentMethod,
        'reference_number': referenceNumber,
        'bank_name': bankName,
        'notes': notes,
        'account_id': accountId,
        'created_by': userId,
        'company_id': companyId,
        'currency': resolvedCurrency,
        'exchange_rate': resolvedExchangeRate,
        'period_id': periodId,
        'cash_box_id': paymentMethod == 'cash' ? cashBoxId : null,
        'cost_center_id': costCenterId,
        if (sourceDocumentType != null) 'source_document_type': sourceDocumentType,
        if (sourceDocumentId != null) 'source_document_id': sourceDocumentId,
        'created_at': now.toIso8601String(),
      };
      final queued = await _queueVoucher(kind: 'receipt', companyId: companyId,
        branchId: branchId, userId: userId, header: header);
      return await _finishQueuedReceipt(queued);
    } catch (e) {
      debugPrint('❌ Receipt voucher queue failed safely: $e');
      return null;
    }
  }

  Future<PaymentVoucherModel?> createPaymentVoucher({
    required DateTime date,
    required String branchId,
    required String? partyId,
    required String? partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    required String companyId,
    required String userId,
    String currency = 'YER',
    double exchangeRate = 1.0,
    String? cashBoxId,
    String? periodId,
    String? costCenterId,
    String? accountId,
    String? sourceDocumentType,
    String? sourceDocumentId,
  }) async {
    try {
      if (!amount.isFinite || amount <= 0 || !exchangeRate.isFinite || exchangeRate <= 0 ||
          !{'cash','bank','bank_transfer','check','credit_card'}.contains(paymentMethod) ||
          ((sourceDocumentType == null) != (sourceDocumentId == null)) ||
          (sourceDocumentType != null && sourceDocumentType != 'purchase_invoice')) {
        return null;
      }
      final now = DateTime.now().toUtc();
      final header = <String, dynamic>{
        'date': date.toIso8601String().split('T').first,
        'branch_id': branchId,
        'party_id': partyId == null || partyId.isEmpty ? null : partyId,
        'party_name': partyName,
        'amount': amount,
        'payment_method': paymentMethod,
        'reference_number': referenceNumber,
        'bank_name': bankName,
        'notes': notes,
        'account_id': accountId,
        'created_by': userId,
        'company_id': companyId,
        'currency': currency,
        'exchange_rate': exchangeRate,
        'period_id': periodId,
        'cash_box_id': paymentMethod == 'cash' ? cashBoxId : null,
        'cost_center_id': costCenterId,
        if (sourceDocumentType != null) 'source_document_type': sourceDocumentType,
        if (sourceDocumentId != null) 'source_document_id': sourceDocumentId,
        'created_at': now.toIso8601String(),
      };
      final queued = await _queueVoucher(kind: 'payment', companyId: companyId,
        branchId: branchId, userId: userId, header: header);
      return await _finishQueuedPayment(queued);
    } catch (e) {
      debugPrint('❌ Payment voucher queue failed safely: $e');
      return null;
    }
  }

  Future<bool> updateReceiptVoucher({
    required String id,
    required int expectedVersion,
    required DateTime date,
    required String branchId,
    required String partyId,
    required String partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    String? currency,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
  }) async {
    try {
      final existing = await _supabase
          .from('receipt_vouchers')
          .select('id, status, company_id, voucher_number, journal_entry_id')
          .eq('id', id)
          .maybeSingle();

      if (existing == null || expectedVersion < 1) {
        debugPrint('❌ Receipt voucher missing or expected version invalid: $id');
        return false;
      }

      if (existing['status'] != 'draft' || existing['journal_entry_id'] != null) {
        debugPrint('❌ Only draft receipt vouchers can be edited: $id');
        return false;
      }

      final companyId = existing['company_id'] as String;
      final priorJournal = await _supabase.from('journal_entries').select('id')
          .eq('company_id', companyId).eq('reference', existing['voucher_number']).maybeSingle();
      if (priorJournal != null) {
        return false;
      }

      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) return false;
      }

      if (periodId != null) {
        final period = await _periodService.getPeriodById(periodId);
        if (period == null || period.isClosed) return false;
      }

      final updateData = {
        'date': date.toIso8601String().split('T').first,
        'branch_id': branchId,
        'party_id': partyId,
        'party_name': partyName,
        'amount': amount,
        'payment_method': paymentMethod,
        'reference_number': referenceNumber,
        'bank_name': bankName,
        'notes': notes,
        'currency': currency ?? 'YER',
        'period_id': periodId,
        'cash_box_id': cashBoxId,
        'cost_center_id': costCenterId,
        'updated_at': DateTime.now().toIso8601String(),
      };

      final updated = await _supabase.from('receipt_vouchers').update(updateData)
          .eq('id', id).eq('status', 'draft')
          .eq('document_version', expectedVersion).select('id').maybeSingle();
      if (updated == null) return false;
      debugPrint('✅ Receipt voucher updated successfully: $id');
      return true;
    } catch (e) {
      debugPrint('❌ Error updating receipt voucher: $e');
      return false;
    }
  }

  Future<bool> updatePaymentVoucher({
    required String id,
    required int expectedVersion,
    required DateTime date,
    required String branchId,
    required String partyId,
    required String partyName,
    required double amount,
    required String paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    String? currency,
    String? periodId,
    String? cashBoxId,
    String? costCenterId,
  }) async {
    try {
      final existing = await _supabase
          .from('payment_vouchers')
          .select('id, status, company_id, voucher_number, journal_entry_id')
          .eq('id', id)
          .maybeSingle();

      if (existing == null || expectedVersion < 1) {
        debugPrint('❌ Payment voucher missing or expected version invalid: $id');
        return false;
      }

      if (existing['status'] != 'draft' || existing['journal_entry_id'] != null) {
        debugPrint('❌ Only draft payment vouchers can be edited: $id');
        return false;
      }

      final companyId = existing['company_id'] as String;
      final priorJournal = await _supabase.from('journal_entries').select('id')
          .eq('company_id', companyId).eq('reference', existing['voucher_number']).maybeSingle();
      if (priorJournal != null) {
        return false;
      }

      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) return false;
      }

      if (periodId != null) {
        final period = await _periodService.getPeriodById(periodId);
        if (period == null || period.isClosed) return false;
      }

      final updateData = {
        'date': date.toIso8601String().split('T').first,
        'branch_id': branchId,
        'party_id': partyId,
        'party_name': partyName,
        'amount': amount,
        'payment_method': paymentMethod,
        'reference_number': referenceNumber,
        'bank_name': bankName,
        'notes': notes,
        'currency': currency ?? 'YER',
        'period_id': periodId,
        'cash_box_id': cashBoxId,
        'cost_center_id': costCenterId,
        'updated_at': DateTime.now().toIso8601String(),
      };

      final updated = await _supabase.from('payment_vouchers').update(updateData)
          .eq('id', id).eq('status', 'draft')
          .eq('document_version', expectedVersion).select('id').maybeSingle();
      if (updated == null) return false;
      debugPrint('✅ Payment voucher updated successfully: $id');
      return true;
    } catch (e) {
      debugPrint('❌ Error updating payment voucher: $e');
      return false;
    }
  }

  /// Drafts have no posted journal/cash/party effects and may be deleted.
  /// Posted vouchers are immutable and must go through an atomic reversal RPC.
  Future<bool> deleteReceiptVoucher(String voucherId) async {
    try {
      final existing = await _supabase.from('receipt_vouchers')
          .select('id,status,company_id,voucher_number,journal_entry_id')
          .eq('id', voucherId).maybeSingle();
      if (existing == null || existing['status'] != 'draft' ||
          existing['journal_entry_id'] != null) {
        return false;
      }
      final priorJournal = await _supabase.from('journal_entries').select('id')
          .eq('company_id', existing['company_id'])
          .eq('reference', existing['voucher_number']).maybeSingle();
      if (priorJournal != null) {
        return false;
      }
      final deleted = await _supabase.from('receipt_vouchers').delete()
          .eq('id', voucherId).eq('status', 'draft').select('id');
      return deleted.isNotEmpty;
    } catch (e) {
      debugPrint('❌ Failed to delete draft receipt voucher: $e');
      return false;
    }
  }

  /// Never delete ledger effects independently from their voucher header.
  Future<bool> deletePaymentVoucher(String voucherId) async {
    try {
      final existing = await _supabase.from('payment_vouchers')
          .select('id,status,company_id,voucher_number,journal_entry_id')
          .eq('id', voucherId).maybeSingle();
      if (existing == null || existing['status'] != 'draft' ||
          existing['journal_entry_id'] != null) {
        return false;
      }
      final priorJournal = await _supabase.from('journal_entries').select('id')
          .eq('company_id', existing['company_id'])
          .eq('reference', existing['voucher_number']).maybeSingle();
      if (priorJournal != null) {
        return false;
      }
      final deleted = await _supabase.from('payment_vouchers').delete()
          .eq('id', voucherId).eq('status', 'draft').select('id');
      return deleted.isNotEmpty;
    } catch (e) {
      debugPrint('❌ Failed to delete draft payment voucher: $e');
      return false;
    }
  }

  /// Posted vouchers require a balanced, atomic journal reversal. Until the
  /// server RPC is installed, fail closed rather than deleting ledger rows.
  Future<bool> cancelReceiptVoucher(String voucherId, {String? reason}) async {
    try {
      final result = await _supabase.rpc('cancel_invoice_payment_v1', params: {
        'p_voucher_kind': 'receipt',
        'p_voucher_id': voucherId,
        'p_reason': reason,
      });
      return result is Map && result['success'] == true;
    } catch (e) {
      debugPrint('❌ Receipt voucher cancellation rejected safely: $e');
      return false;
    }
  }

  Future<bool> cancelPaymentVoucher(String voucherId, {String? reason}) async {
    try {
      final result = await _supabase.rpc('cancel_invoice_payment_v1', params: {
        'p_voucher_kind': 'payment',
        'p_voucher_id': voucherId,
        'p_reason': reason,
      });
      return result is Map && result['success'] == true;
    } catch (e) {
      debugPrint('❌ Payment voucher cancellation rejected safely: $e');
      return false;
    }
  }

// ============================================================
  // ✅ الترحيل اليدوي لسندات القبض (الفعلية)
  // ============================================================
  Future<bool> postReceiptVoucher({
    required String voucherId,
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      final result = await _supabase.rpc('post_voucher_v1', params: {
        'p_voucher_kind': 'receipt',
        'p_voucher_id': voucherId,
        'p_operation_id': newOfflineOperationId(),
        if (cashBoxId != null) 'p_cash_box_id': cashBoxId,
        if (periodId != null) 'p_period_id': periodId,
      });
      return result is Map && result['success'] == true;
    } catch (e) {
      debugPrint('❌ Atomic receipt voucher posting failed: $e');
      return false;
    }
  }

  Future<bool> postPaymentVoucher({
    required String voucherId,
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      final result = await _supabase.rpc('post_voucher_v1', params: {
        'p_voucher_kind': 'payment',
        'p_voucher_id': voucherId,
        'p_operation_id': newOfflineOperationId(),
        if (cashBoxId != null) 'p_cash_box_id': cashBoxId,
        if (periodId != null) 'p_period_id': periodId,
      });
      return result is Map && result['success'] == true;
    } catch (e) {
      debugPrint('❌ Atomic payment voucher posting failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> getReceiptVouchersStats(String companyId,
      {String? cashBoxId, String? periodId}) async {
    final vouchers = await getReceiptVouchers(companyId,
        cashBoxId: cashBoxId, periodId: periodId);
    double totalAmount = 0;
    var draftCount = 0, postedCount = 0, cancelledCount = 0;
    final amountByCurrency = <String, double>{};
    for (final voucher in vouchers) {
      // Cancelled vouchers are retained in counts for audit, but their
      // reversed value must not inflate the active financial total.
      if (voucher.status == 'cancelled') {
        cancelledCount++;
        continue;
      }
      totalAmount += voucher.amount;
      if (voucher.status == 'draft') draftCount++;
      if (voucher.status == 'posted') postedCount++;
      amountByCurrency[voucher.currency] =
          (amountByCurrency[voucher.currency] ?? 0) + voucher.amount;
    }
    return {
      'total': vouchers.length, 'totalAmount': totalAmount,
      'draft': draftCount, 'posted': postedCount, 'cancelled': cancelledCount,
      'amountByCurrency': amountByCurrency, 'cashBoxId': cashBoxId,
      'periodId': periodId,
    };
  }

  Future<Map<String, dynamic>> getPaymentVouchersStats(String companyId,
      {String? cashBoxId, String? periodId}) async {
    final vouchers = await getPaymentVouchers(companyId,
        cashBoxId: cashBoxId, periodId: periodId);
    double totalAmount = 0;
    var draftCount = 0, postedCount = 0, cancelledCount = 0;
    final amountByCurrency = <String, double>{};
    for (final voucher in vouchers) {
      // Cancelled vouchers are retained in counts for audit, but their
      // reversed value must not inflate the active financial total.
      if (voucher.status == 'cancelled') {
        cancelledCount++;
        continue;
      }
      totalAmount += voucher.amount;
      if (voucher.status == 'draft') draftCount++;
      if (voucher.status == 'posted') postedCount++;
      amountByCurrency[voucher.currency] =
          (amountByCurrency[voucher.currency] ?? 0) + voucher.amount;
    }
    return {
      'total': vouchers.length, 'totalAmount': totalAmount,
      'draft': draftCount, 'posted': postedCount, 'cancelled': cancelledCount,
      'amountByCurrency': amountByCurrency, 'cashBoxId': cashBoxId,
      'periodId': periodId,
    };
  }

  Future<Map<String, dynamic>?> _offlineVoucherDetails(
    String voucherId, {
    required bool isReceipt,
  }) async {
    final entityType = isReceipt ? 'receipt_vouchers' : 'payment_vouchers';
    final cached = await _offlineCache.getByEntityId(
      entityType: entityType,
      entityId: voucherId,
    );
    if (cached != null) {
      final voucher = isReceipt
          ? ReceiptVoucherModel.fromJson(cached.payload)
          : PaymentVoucherModel.fromJson(cached.payload);
      return {
        'exists': true,
        'voucher': voucher,
        'partyBalance': {'exists': false, 'offline': true},
        'cashBalances': {'cashBalance': 0.0, 'bankBalance': 0.0, 'totalBalance': 0.0},
        'cashBoxId': isReceipt
            ? (voucher as ReceiptVoucherModel).cashBoxId
            : (voucher as PaymentVoucherModel).cashBoxId,
        'cashBoxName': cached.payload['cash_box']?['name_ar'],
        'offline': true,
      };
    }

    final record = await _offlineDocuments.getByIdOrServerId(voucherId);
    if (record == null) return null;
    final headerValue = record.payload['header'];
    if (headerValue is! Map) return null;
    final header = Map<String, dynamic>.from(headerValue);
    final isInvoiceReceipt = record.documentType == 'invoice_payment' &&
        header['source_document_type'] == 'sales_invoice';
    final isInvoicePayment = record.documentType == 'invoice_payment' &&
        header['source_document_type'] == 'purchase_invoice';
    final matches = isReceipt
        ? record.documentType == 'receipt_voucher' || isInvoiceReceipt
        : record.documentType == 'payment_voucher' || isInvoicePayment;
    if (!matches) return null;

    final voucher = isReceipt
        ? _receiptFromOffline(record)
        : _paymentFromOffline(record);
    final cashBoxId = header['cash_box_id']?.toString();
    final cashBox = cashBoxId == null
        ? null
        : await _offlineCache.getByEntityId(
            entityType: 'active_cash_boxes',
            entityId: cashBoxId,
          );
    return {
      'exists': true,
      'voucher': voucher,
      'partyBalance': {'exists': false, 'offline': true},
      'cashBalances': {'cashBalance': 0.0, 'bankBalance': 0.0, 'totalBalance': 0.0},
      'cashBoxId': cashBoxId,
      'cashBoxName': cashBox?.payload['name_ar'],
      'offline': true,
      'syncStatus': record.status.name,
    };
  }

  Future<void> _refreshVoucherDetailSnapshot(
    String voucherId, {
    required bool isReceipt,
  }) async {
    final entityType = isReceipt ? 'receipt_vouchers' : 'payment_vouchers';
    final table = isReceipt ? 'receipt_vouchers' : 'payment_vouchers';
    try {
      final response = await _supabase
          .from(table)
          .select('''
            *, party:party_id(*), cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''')
          .eq('id', voucherId)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      if (response == null) return;
      await _offlineCache.put(OfflineCacheRecord(
        companyId: response['company_id'].toString(),
        branchId: response['branch_id']?.toString() ?? '',
        entityType: entityType,
        entityId: response['id'].toString(),
        payload: Map<String, dynamic>.from(response),
        fetchedAt: DateTime.now().toUtc(),
      ));
    } catch (e) {
      debugPrint('Voucher detail background refresh skipped: $e');
    }
  }

  Future<Map<String, dynamic>> getReceiptVoucherWithBalance(
      String voucherId) async {
    // Read the durable SQLite snapshot first. Details and edit screens must
    // render immediately offline instead of waiting for a failed HTTP call.
    final local = await _offlineVoucherDetails(voucherId, isReceipt: true);
    if (local != null) {
      unawaited(_refreshVoucherDetailSnapshot(voucherId, isReceipt: true));
      return local;
    }
    try {
      final response = await _supabase.from('receipt_vouchers').select('''
          *, party:party_id(*), cash_box:cash_boxes(id, code, name_ar),
          period:fiscal_periods(id, period_name)
        ''').eq('id', voucherId).maybeSingle()
          .timeout(const Duration(seconds: 4));

      if (response == null) {
        final local = await _offlineVoucherDetails(voucherId, isReceipt: true);
        return local ?? {'exists': false, 'error': 'tr_local_5f6791'.tr()};
      }
      final receiptRow = Map<String, dynamic>.from(response);
      await _offlineCache.put(OfflineCacheRecord(
        companyId: response['company_id'].toString(),
        branchId: response['branch_id']?.toString() ?? '',
        entityType: 'receipt_vouchers',
        entityId: response['id'].toString(),
        payload: receiptRow,
        fetchedAt: DateTime.now().toUtc(),
      ));
      final voucher = ReceiptVoucherModel.fromJson(response);
      final partyBalance = voucher.partyId == null || voucher.partyId!.isEmpty
          ? <String, dynamic>{}
          : await getPartyBalanceInfo(voucher.partyId!, partyTypeStr: 'customer');
      final cashBalances = await getCashAccountsBalances(
        voucher.companyId!, cashBoxId: voucher.cashBoxId);
      return {
        'exists': true, 'voucher': voucher, 'partyBalance': partyBalance,
        'cashBalances': cashBalances, 'cashBoxId': voucher.cashBoxId,
        'cashBoxName': response['cash_box']?['name_ar'],
      };
    } catch (e) {
      if (kDebugMode) print('Error in getReceiptVoucherWithBalance: $e');
      final local = await _offlineVoucherDetails(voucherId, isReceipt: true);
      return local ?? {'exists': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> getPaymentVoucherWithBalance(
      String voucherId) async {
    // Same cache-first contract for payment vouchers.
    final local = await _offlineVoucherDetails(voucherId, isReceipt: false);
    if (local != null) {
      unawaited(_refreshVoucherDetailSnapshot(voucherId, isReceipt: false));
      return local;
    }
    try {
      final response = await _supabase.from('payment_vouchers').select('''
          *, party:party_id(*), cash_box:cash_boxes(id, code, name_ar),
          period:fiscal_periods(id, period_name)
        ''').eq('id', voucherId).maybeSingle()
          .timeout(const Duration(seconds: 4));

      if (response == null) {
        final local = await _offlineVoucherDetails(voucherId, isReceipt: false);
        return local ?? {'exists': false, 'error': 'tr_local_638c64'.tr()};
      }
      final paymentRow = Map<String, dynamic>.from(response);
      await _offlineCache.put(OfflineCacheRecord(
        companyId: response['company_id'].toString(),
        branchId: response['branch_id']?.toString() ?? '',
        entityType: 'payment_vouchers',
        entityId: response['id'].toString(),
        payload: paymentRow,
        fetchedAt: DateTime.now().toUtc(),
      ));
      final voucher = PaymentVoucherModel.fromJson(response);
      final partyBalance = voucher.partyId == null || voucher.partyId!.isEmpty
          ? <String, dynamic>{}
          : await getPartyBalanceInfo(voucher.partyId!, partyTypeStr: 'supplier');
      final cashBalances = await getCashAccountsBalances(
        voucher.companyId!, cashBoxId: voucher.cashBoxId);
      return {
        'exists': true, 'voucher': voucher, 'partyBalance': partyBalance,
        'cashBalances': cashBalances, 'cashBoxId': voucher.cashBoxId,
        'cashBoxName': response['cash_box']?['name_ar'],
      };
    } catch (e) {
      if (kDebugMode) print('Error in getPaymentVoucherWithBalance: $e');
      final local = await _offlineVoucherDetails(voucherId, isReceipt: false);
      return local ?? {'exists': false, 'error': e.toString()};
    }
  }
}
