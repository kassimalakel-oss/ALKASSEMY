// lib/services/payment_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/payment_model.dart';
import '../models/sales_invoice_model.dart';
import '../models/purchase_model.dart';
import '../models/payment_transaction_model.dart';
import 'notification_service.dart';
import 'party_service.dart';
import 'accounting_service.dart';
import 'auth_service.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';
import '../data/offline/offline_cache_repository.dart';

import 'package:easy_localization/easy_localization.dart';
class PaymentService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final NotificationService _notificationService = NotificationService();
  final PartyService _partyService = PartyService();
  final AccountingService _accountingService = AccountingService();
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  AuthService? _authService;

  void setAuthService(AuthService authService) {
    _authService = authService;
  }

  // ============================================================
  // 🏦 محرك تسجيل حركة الصندوق وتحديث رصيده (الدفتر المساعد)
  // ============================================================
  Future<void> _processCashBoxTransaction({
    required String cashBoxId,
    required String transactionType, // 'receipt'or'.tr()payment'
    required double amount,
    required String referenceId,
    required String referenceNumber,
    required String companyId,
    required String userId,
    String? periodId,
    String? description,
    String currencyCode = 'YER',
    double exchangeRate = 1.0,
  }) async {
    try {
      // 1. جلب الصندوق الحالي لمعرفة رصيده من الحقل الجديد
      final boxData = await _supabase
          .from('cash_boxes')
          .select('base_currency_balance')
          .eq('id', cashBoxId)
          .maybeSingle();

      double currentBal = (boxData?['base_currency_balance'] ?? 0).toDouble();

      // 2. حساب الرصيد الجديد (القبض يزيد الصندوق، الصرف ينقصه) للتوثيق فقط
      double newBal = transactionType == 'receipt'
          ? currentBal + amount
          : currentBal - amount;

      // 3. توثيق الحركة في دفتر الصندوق المساعد (Sub-Ledger)
      await _supabase.from('cash_box_transactions').insert({
        'cash_box_id': cashBoxId,
        'transaction_type': transactionType,
        'amount': amount,
        'balance_before': currentBal,
        'balance_after': newBal,
        'reference_type': 'payment', // نوع المرجع
        'reference_id': referenceId,
        'reference_number': referenceNumber,
        'description': description ?? 'حركة مالية لدفعة رقم $referenceNumber',
        'currency_code': currencyCode,
        'exchange_rate': exchangeRate,
        'period_id': periodId,
        'created_by': userId,
        'company_id': companyId,
        'transaction_source':
            transactionType == 'receipt' ? 'receipt' : 'payment',
        'is_reconciled': false,
        'created_at': DateTime.now().toIso8601String(),
      });

      // ⚠️ ملاحظة: تم إزالة التحديث اليدوي لجدول cash_boxes
      // لأن قاعدة البيانات ستتكفل بتحديث base_currency_balance تلقائياً عبر الـ Triggers

      debugPrint('✅ تم تسجيل حركة الصندوق بنجاح ($transactionType)');
    } catch (e) {
      debugPrint('❌ فشل في تسجيل حركة الصندوق: $e');
    }
  }

  // ============================================================
  // 🔄 محرك عكس حركة الصندوق عند الحذف (Reversal Engine)
  // ============================================================
  Future<void> _reverseCashBoxTransaction({
    required String cashBoxId,
    required String referenceId,
    required double amount,
    required String transactionType, // نوع الحركة الأصلية
  }) async {
    try {
      // ⚠️ فقط نقوم بمسح السجل، وسيتم ضبط الرصيد تلقائياً في قاعدة البيانات
      await _supabase
          .from('cash_box_transactions')
          .delete()
          .eq('reference_id', referenceId);

      debugPrint('✅ تم عكس حركة الصندوق بنجاح لتصحيح الرصيد');
    } catch (e) {
      debugPrint('❌ فشل في عكس حركة الصندوق: $e');
    }
  }

  // ============================================================
  // 💰 جلب رصيد الجهة المحاسبي (من دفتر الأستاذ المساعد للقيود)
  // ============================================================
  Future<double> getPartyBalanceFromAccounting(
    String partyId, {
    String? partyType,
  }) async {
    try {
      final party = await _partyService.getPartyById(partyId);
      if (party == null) return 0;

      final resolvedPartyType = partyType ??
          (party.isCustomer && !party.isSupplier
              ? 'customer'
              : party.isSupplier && !party.isCustomer
                  ? 'supplier'
                  : null);
      if (resolvedPartyType != 'customer' &&
          resolvedPartyType != 'supplier') {
        throw StateError(
          'الجهة متعددة الأدوار؛ يجب تحديد حساب العميل أو المورد صراحةً.',
        );
      }

      return await _accountingService.getPartyBalance(
        partyId: partyId,
        partyType: resolvedPartyType!,
      );
    } catch (e) {
      debugPrint('❌ Error getting party balance from accounting: $e');
      return 0;
    }
  }

  // ============================================================
  // 💰 جلب رصيد الجهة المستحق حسب دور المعاملة
  // ============================================================
  Future<double> getPartyOutstandingBalance(
    String partyId, {
    String? partyType,
  }) async {
    try {
      final rawBalance = await getPartyBalanceFromAccounting(
        partyId,
        partyType: partyType,
      );
      return rawBalance.abs();
    } catch (e) {
      debugPrint('❌ Error getting party outstanding balance: $e');
      return 0;
    }
  }

  // ============================================================
  // 📝 إضافة حركة في كشف حساب الجهة (الجدول القديم للتوافقية)
  // ============================================================
  Future<void> _addPartyTransaction({
    required String partyId,
    required String referenceId,
    required String referenceNumber,
    required double amount,
    required DateTime date,
    required String userId,
    required String companyId,
    String? description,
    String transactionType = 'debit',
    String referenceType = 'payment',
  }) async {
    try {
      final transaction = {
        'party_id': partyId,
        'reference_id': referenceId,
        'reference_type': referenceType,
        'reference_number': referenceNumber,
        'amount': amount,
        'type': transactionType,
        'transaction_date': date.toIso8601String().split('T').first,
        'description': description ?? 'سند رقم $referenceNumber',
        'is_posted': true,
        'posted_at': DateTime.now().toIso8601String(),
        'posted_by': userId,
        'company_id': companyId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      await _supabase.from('party_transactions').insert(transaction);

      if (kDebugMode) {
        print('✅ Added party transaction: $referenceNumber');
      }
    } catch (e) {
      if (kDebugMode) print('❌ Failed to add party transaction: $e');
    }
  }

  static const String _offlinePaymentsCacheType = 'legacy_payments';

  Future<void> _cachePaymentRows({
    required String companyId,
    String branchId = '',
    required List<dynamic> rows,
  }) async {
    try {
      final now = DateTime.now().toUtc();
      await OfflineCacheRepository().replaceScope(
        companyId: companyId,
        branchId: branchId,
        entityType: _offlinePaymentsCacheType,
        records: rows.map((value) {
          final row = Map<String, dynamic>.from(value as Map);
          final id = row['id']?.toString();
          if (id == null || id.isEmpty) {
            throw StateError('Payment cache row has no stable id.');
          }
          return OfflineCacheRecord(
            companyId: companyId,
            branchId: branchId,
            entityType: _offlinePaymentsCacheType,
            entityId: id,
            payload: row,
            fetchedAt: now,
          );
        }),
      );
    } catch (error) {
      // A cache write must never turn a successful server read into a failure.
      debugPrint('Payment offline cache write skipped: $error');
    }
  }

  Future<List<PaymentModel>> _readCachedPayments({
    required String companyId,
    String? branchId,
  }) async {
    try {
      final repository = OfflineCacheRepository();
      var records = <OfflineCacheRecord>[];
      if (branchId != null && branchId.isNotEmpty) {
        records = await repository.getAll(
          companyId: companyId,
          branchId: branchId,
          entityType: _offlinePaymentsCacheType,
        );
      }
      if (records.isEmpty) {
        records = await repository.getAll(
          companyId: companyId,
          entityType: _offlinePaymentsCacheType,
        );
      }
      return records
          .map((record) => PaymentModel.fromJson(record.payload))
          .where((payment) => branchId == null || payment.branchId == branchId)
          .toList()
        ..sort((a, b) => b.paymentDate.compareTo(a.paymentDate));
    } catch (error) {
      debugPrint('Payment offline cache read skipped: $error');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب جميع المدفوعات لشركة معينة (مع دعم الصندوق)
  // ============================================================
  Future<List<PaymentModel>> getPayments(String companyId) async {
    try {
      final response = await _supabase
          .from('payments')
          .select('''
            *,
            party:party_id(*),
            invoice:invoice_id(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .order('payment_date', ascending: false);

      await _cachePaymentRows(
        companyId: companyId,
        rows: List<dynamic>.from(response),
      );
      return response.map((json) => PaymentModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching payments; using offline snapshot: $e');
      return _readCachedPayments(companyId: companyId);
    }
  }

  // ============================================================
  // 🆕 جلب المدفوعات حسب الفرع (مع دعم الصندوق)
  // ============================================================
  Future<List<PaymentModel>> getPaymentsByBranch({
    required String companyId,
    required String branchId,
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase.from('payments').select('''
            *,
            party:party_id(*),
            invoice:invoice_id(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''').eq('company_id', companyId).eq('branch_id', branchId);

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.order('payment_date', ascending: false);
      await _cachePaymentRows(
        companyId: companyId,
        branchId: branchId,
        rows: List<dynamic>.from(response),
      );
      return response.map((json) => PaymentModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching payments by branch; using offline snapshot: $e');
      return _readCachedPayments(companyId: companyId, branchId: branchId);
    }
  }

  // ============================================================
  // 📋 جلب المدفوعات حسب الصندوق
  // ============================================================
  Future<List<PaymentModel>> getPaymentsByCashBox({
    required String companyId,
    required String cashBoxId,
  }) async {
    try {
      final response = await _supabase
          .from('payments')
          .select('''
            *,
            party:party_id(*),
            invoice:invoice_id(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .eq('cash_box_id', cashBoxId)
          .order('payment_date', ascending: false);

      return response.map((json) => PaymentModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching payments by cash box: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب مدفوعات الجهة (سندات قبض) مع دعم الصندوق
  // ============================================================
  Future<List<PaymentModel>> getPartyReceipts(
    String partyId, {
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase
          .from('payments')
          .select('''
            *,
            party:party_id(*),
            invoice:invoice_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('party_id', partyId)
          .eq('payment_type', PaymentModel.typeReceipt);

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.order('payment_date', ascending: false);
      return response.map((json) => PaymentModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching party receipts: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب مدفوعات الجهة (سندات صرف) مع دعم الصندوق
  // ============================================================
  Future<List<PaymentModel>> getPartyPayments(
    String partyId, {
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase
          .from('payments')
          .select('''
            *,
            party:party_id(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('party_id', partyId)
          .eq('payment_type', PaymentModel.typePayment);

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.order('payment_date', ascending: false);
      return response.map((json) => PaymentModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching party payments: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب دفعة بالمعرف (مع دعم الصندوق)
  // ============================================================
  Future<PaymentModel?> getPaymentById(String id) async {
    try {
      final response = await _supabase.from('payments').select('''
            *,
            party:party_id(*),
            invoice:invoice_id(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''').eq('id', id).maybeSingle();

      if (response == null) return null;
      return PaymentModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching payment by id; using offline snapshot: $e');
      final companyId = await _authService?.getCurrentCompanyId();
      if (companyId == null || companyId.isEmpty) return null;
      final cached = await _readCachedPayments(companyId: companyId);
      for (final payment in cached) {
        if (payment.id == id) return payment;
      }
      return null;
    }
  }

  // ============================================================
  // 💰 إنشاء سند قبض من فاتورة
  // ============================================================
  Future<PaymentModel?> createPartyReceipt({
    required String partyId,
    required String invoiceId,
    required String branchId,
    required double amount,
    required String paymentMethod,
    required DateTime paymentDate,
    String? referenceNumber,
    String? bankName,
    String? notes,
    required String companyId,
    required String userId,
    String? currencyCode,
    double? exchangeRate,
    String? cashBoxId,
    String? periodId,
    String? costCenterId,
  }) async {
    try {
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) throw Exception('tr_local_826757'.tr());
      }

      final paymentNumber = await _generatePaymentNumber(companyId, 'RC');

      final invoiceResponse = await _supabase
          .from('sales_invoices')
          .select('*, party:party_id(*)')
          .eq('id', invoiceId)
          .eq('party_id', partyId)
          .maybeSingle();

      if (invoiceResponse == null) return null;

      final currentPaid = (invoiceResponse['paid_amount'] ?? 0).toDouble();
      final totalAmount = (invoiceResponse['total_amount'] ?? 0).toDouble();
      final companyBaseCurrency = await _accountingService.getCompanyBaseCurrency(companyId);
      final invoiceCurrency = (invoiceResponse['currency_code'] as String? ??
              invoiceResponse['currency'] as String? ??
              companyBaseCurrency)
          .trim()
          .toUpperCase();

      final actualCurrency = (currencyCode ?? invoiceCurrency).trim().toUpperCase();
      double amountInInvoiceCurrency = amount;
      if (actualCurrency != invoiceCurrency.toUpperCase()) {
        final result = await _exchangeRateService.convertAmount(
          amount: amount,
          fromCurrencyCode: actualCurrency,
          toCurrencyCode: invoiceCurrency.toUpperCase(),
          companyId: companyId,
          effectiveDate: paymentDate,
        );
        if (!result.success) {
          throw StateError(result.error ?? 'Payment currency conversion rate is unavailable');
        }
        amountInInvoiceCurrency = result.amount;
      }

      final finalExchangeRate = await _accountingService.getExchangeRate(
        companyId, invoiceCurrency, effectiveDate: paymentDate,
      );
      final originalExchangeRate = await _accountingService.getExchangeRate(
        companyId, actualCurrency, effectiveDate: paymentDate,
      );
      final cashBaseAmount = _accountingService.convertTransactionToBase(
        amount, originalExchangeRate,
      );

      final newPaid = currentPaid + amountInInvoiceCurrency;
      final remaining = totalAmount - newPaid;
      final invoiceNumber = invoiceResponse['invoice_number'] as String;

      final paymentStatus = remaining <= 0
          ? SalesInvoiceModel.paymentPaid
          : SalesInvoiceModel.paymentPartial;

      await _supabase.from('sales_invoices').update({
        'paid_amount': newPaid,
        'remaining_amount': remaining,
        'payment_status': paymentStatus,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', invoiceId);

      final payment = PaymentModel(
        paymentNumber: paymentNumber,
        paymentDate: paymentDate,
        paymentType: PaymentModel.typeReceipt,
        invoiceId: invoiceId,
        partyId: partyId,
        branchId: branchId,
        amount: amountInInvoiceCurrency,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        createdBy: userId,
        companyId: companyId,
        createdAt: DateTime.now(),
        currencyCode: invoiceCurrency,
        exchangeRate: finalExchangeRate,
        originalAmount: amount,
        originalCurrencyCode: actualCurrency,
        originalExchangeRate: originalExchangeRate,
        cashBoxId: cashBoxId,
        periodId: periodId,
        costCenterId: costCenterId,
      );

      final response = await _supabase
          .from('payments')
          .insert(payment.toJson())
          .select()
          .single();
      final createdPayment = PaymentModel.fromJson(response);

      // ✅ 1. تحديث الصندوق وحفظ الحركة فيه
      if (cashBoxId != null) {
        await _processCashBoxTransaction(
          cashBoxId: cashBoxId,
          transactionType: 'receipt',
          amount: amount, // مبلغ الدفعة الذي استلمناه
          referenceId: createdPayment.id!,
          referenceNumber: paymentNumber,
          companyId: companyId,
          userId: userId,
          periodId: periodId,
          description:
              notes ?? 'سند قبض رقم $paymentNumber عن فاتورة $invoiceNumber',
          currencyCode: actualCurrency,
          exchangeRate: originalExchangeRate,
        );
      }

      // ✅ 2. توثيق حساب العميل
      if (partyId.isNotEmpty) {
        await _addPartyTransaction(
          partyId: partyId,
          referenceId: createdPayment.id!,
          referenceNumber: paymentNumber,
          amount: amountInInvoiceCurrency,
          date: paymentDate,
          userId: userId,
          companyId: companyId,
          description: notes ?? 'سند قبض رقم $paymentNumber عن $invoiceNumber',
          transactionType: 'debit',
          referenceType: 'receipt_payment',
        );
      }

      // ✅ 3. الترحيل للقيد المحاسبي المزدوج (تحتاج دالة postReceiptVoucher إلى cashBoxId لمعرفة حساب الصندوق)
      await _accountingService.postReceiptVoucher(
        companyId: companyId,
        voucherNumber: paymentNumber,
        date: paymentDate,
        amount: amountInInvoiceCurrency,
        createdBy: userId,
        partyId: partyId,
        partyType: 'customer',
        description:
            notes ?? 'سند قبض رقم $paymentNumber عن فاتورة $invoiceNumber',
        paymentMethod: paymentMethod,
        currency: invoiceCurrency,
        exchangeRate: finalExchangeRate,
        cashBaseAmount: cashBaseAmount,
        cashBoxId: cashBoxId, // تمرير الصندوق للمحاسبة
      );

      await _notificationService.notifyPaymentReceived(
        companyId: companyId,
        amount: amountInInvoiceCurrency,
        customerName: invoiceNumber,
        paymentId: createdPayment.id,
      );

      if (paymentStatus == SalesInvoiceModel.paymentPaid) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: companyId,
          type: 'invoice_paid',
          title: 'lbl_فاتورة_مسددة_بالكامل'.tr(),
          message: 'تم سداد فاتورة رقم $invoiceNumber بالكامل',
          data: {'invoice_id': invoiceId, 'payment_id': createdPayment.id},
        );
      }

      return createdPayment;
    } catch (e) {
      if (kDebugMode) print('Error creating party receipt: $e');
      return null;
    }
  }

  // ============================================================
  // 💰 إنشاء سند صرف لفاتورة مورد
  // ============================================================
  Future<PaymentModel?> createPartyPayment({
    required String partyId,
    required String purchaseId,
    required String branchId,
    required double amount,
    required String paymentMethod,
    required DateTime paymentDate,
    String? referenceNumber,
    String? bankName,
    String? notes,
    required String companyId,
    required String userId,
    String? currencyCode,
    double? exchangeRate,
    String? cashBoxId,
    String? periodId,
    String? costCenterId,
  }) async {
    try {
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) throw Exception('tr_local_826757'.tr());
      }

      final paymentNumber = await _generatePaymentNumber(companyId, 'PY');

      final purchaseResponse = await _supabase
          .from('purchases')
          .select('*, party:party_id(*)')
          .eq('id', purchaseId)
          .eq('party_id', partyId)
          .maybeSingle();

      if (purchaseResponse == null) return null;

      final currentPaid = (purchaseResponse['paid_amount'] ?? 0).toDouble();
      final totalAmount = (purchaseResponse['total_amount'] ?? 0).toDouble();
      final companyBaseCurrency = await _accountingService.getCompanyBaseCurrency(companyId);
      final purchaseCurrency = (purchaseResponse['currency'] as String? ??
              purchaseResponse['currency_code'] as String? ??
              companyBaseCurrency)
          .trim()
          .toUpperCase();

      final actualCurrency = (currencyCode ?? purchaseCurrency).trim().toUpperCase();
      double amountInPurchaseCurrency = amount;
      if (actualCurrency != purchaseCurrency.toUpperCase()) {
        final result = await _exchangeRateService.convertAmount(
          amount: amount,
          fromCurrencyCode: actualCurrency,
          toCurrencyCode: purchaseCurrency.toUpperCase(),
          companyId: companyId,
          effectiveDate: paymentDate,
        );
        if (!result.success) {
          throw StateError(result.error ?? 'Payment currency conversion rate is unavailable');
        }
        amountInPurchaseCurrency = result.amount;
      }

      final finalExchangeRate = await _accountingService.getExchangeRate(
        companyId, purchaseCurrency, effectiveDate: paymentDate,
      );
      final originalExchangeRate = await _accountingService.getExchangeRate(
        companyId, actualCurrency, effectiveDate: paymentDate,
      );
      final cashBaseAmount = _accountingService.convertTransactionToBase(
        amount, originalExchangeRate,
      );

      final newPaid = currentPaid + amountInPurchaseCurrency;
      final remaining = totalAmount - newPaid;
      final purchaseNumber = purchaseResponse['purchase_number'] as String;

      final paymentStatus = remaining <= 0
          ? PurchaseModel.paymentPaid
          : PurchaseModel.paymentPartial;

      await _supabase.from('purchases').update({
        'paid_amount': newPaid,
        'remaining_amount': remaining,
        'payment_status': paymentStatus,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', purchaseId);

      final payment = PaymentModel(
        paymentNumber: paymentNumber,
        paymentDate: paymentDate,
        paymentType: PaymentModel.typePayment,
        purchaseId: purchaseId,
        partyId: partyId,
        branchId: branchId,
        amount: amountInPurchaseCurrency,
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        createdBy: userId,
        companyId: companyId,
        createdAt: DateTime.now(),
        currencyCode: purchaseCurrency,
        exchangeRate: finalExchangeRate,
        originalAmount: amount,
        originalCurrencyCode: actualCurrency,
        originalExchangeRate: originalExchangeRate,
        cashBoxId: cashBoxId,
        periodId: periodId,
        costCenterId: costCenterId,
      );

      final response = await _supabase
          .from('payments')
          .insert(payment.toJson())
          .select()
          .single();
      final createdPayment = PaymentModel.fromJson(response);

      // ✅ 1. تحديث الصندوق وحفظ الحركة فيه (سند الصرف يقلل الصندوق)
      if (cashBoxId != null) {
        await _processCashBoxTransaction(
          cashBoxId: cashBoxId,
          transactionType: 'payment',
          amount: amount,
          referenceId: createdPayment.id!,
          referenceNumber: paymentNumber,
          companyId: companyId,
          userId: userId,
          periodId: periodId,
          description:
              notes ?? 'سند صرف رقم $paymentNumber لفاتورة $purchaseNumber',
          currencyCode: actualCurrency,
          exchangeRate: originalExchangeRate,
        );
      }

      // ✅ 2. توثيق حساب المورد
      if (partyId.isNotEmpty) {
        await _addPartyTransaction(
          partyId: partyId,
          referenceId: createdPayment.id!,
          referenceNumber: paymentNumber,
          amount: amountInPurchaseCurrency,
          date: paymentDate,
          userId: userId,
          companyId: companyId,
          description:
              notes ?? 'سند صرف رقم $paymentNumber لفاتورة $purchaseNumber',
          transactionType: 'credit',
          referenceType: 'payment_voucher',
        );
      }

      // ✅ 3. الترحيل للقيد المحاسبي المزدوج
      await _accountingService.postPaymentVoucher(
        companyId: companyId,
        voucherNumber: paymentNumber,
        date: paymentDate,
        amount: amountInPurchaseCurrency,
        createdBy: userId,
        partyId: partyId,
        partyType: 'supplier',
        description:
            notes ?? 'سند صرف رقم $paymentNumber لفاتورة $purchaseNumber',
        paymentMethod: paymentMethod,
        currency: purchaseCurrency,
        exchangeRate: finalExchangeRate,
        cashBaseAmount: cashBaseAmount,
        cashBoxId: cashBoxId, // تمرير الصندوق للمحاسبة
      );

      await _notificationService.notifyAllCompanyUsers(
        companyId: companyId,
        type: 'payment_sent',
        title: 'lbl_دفعة_لمورد'.tr(),
        message:
            'تم دفع ${amountInPurchaseCurrency.toStringAsFixed(2)} - فاتورة رقم $purchaseNumber',
        data: {'purchase_id': purchaseId, 'payment_id': createdPayment.id},
      );

      if (paymentStatus == PurchaseModel.paymentPaid) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: companyId,
          type: 'purchase_paid',
          title: 'lbl_فاتورة_شراء_مسددة_بالكامل'.tr(),
          message: 'تم سداد فاتورة شراء رقم $purchaseNumber بالكامل',
          data: {'purchase_id': purchaseId, 'payment_id': createdPayment.id},
        );
      }

      return createdPayment;
    } catch (e) {
      if (kDebugMode) print('Error creating party payment: $e');
      return null;
    }
  }

  // ============================================================
  // 🆕 التحقق من صحة الصندوق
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
      return false;
    }
  }

  Future<String?> getDefaultCashBoxId(String companyId) async {
    try {
      final response = await _supabase
          .from('cash_boxes')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_default', true)
          .eq('is_active', true)
          .eq('is_closed', false)
          .eq('is_deleted', false)
          .maybeSingle();

      return response?['id'] as String?;
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 🆕 جلب المدفوعات حسب الفترة والصندوق
  // ============================================================
  Future<List<PaymentModel>> getPaymentsByDateRange({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase
          .from('payments')
          .select('''
            *,
            party:party_id(*),
            invoice:invoice_id(*),
            purchase:purchase_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .gte('payment_date', startDate.toIso8601String())
          .lte('payment_date', endDate.toIso8601String());

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('payment_date', ascending: false);
      return response.map((json) => PaymentModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 💳 إنشاء سندات مع توثيق الحركات (Payment Transactions)
  // ============================================================
  Future<PaymentModel?> createPartyReceiptWithTransaction({
    required String partyId,
    required String invoiceId,
    required String branchId,
    required double amount,
    required String paymentMethod,
    required DateTime paymentDate,
    String? referenceNumber,
    String? bankName,
    String? cardLastFour,
    String? cardBrand,
    String? notes,
    required String companyId,
    required String userId,
    String? ipAddress,
    String? userAgent,
    String? currencyCode,
    double? exchangeRate,
    String? cashBoxId,
    String? periodId,
    String? costCenterId,
  }) async {
    try {
      final payment = await createPartyReceipt(
        partyId: partyId,
        invoiceId: invoiceId,
        branchId: branchId,
        amount: amount,
        paymentMethod: paymentMethod,
        paymentDate: paymentDate,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currencyCode: currencyCode,
        exchangeRate: exchangeRate,
        cashBoxId: cashBoxId,
        periodId: periodId,
        costCenterId: costCenterId,
      );

      if (payment != null) {
        final transactionNumber = await _generateTransactionNumber(companyId);
        final transactionData = {
          'payment_id': payment.id,
          'transaction_number': transactionNumber,
          'transaction_date': paymentDate.toIso8601String(),
          'payment_method': paymentMethod,
          'amount': payment.amount,
          'currency_code': payment.currencyCode,
          'exchange_rate': payment.exchangeRate,
          'original_amount': payment.originalAmount,
          'original_currency_code': payment.originalCurrencyCode,
          'status': PaymentTransactionModel.statusSuccess,
          'card_last_four': cardLastFour,
          'card_brand': cardBrand,
          'bank_name': bankName,
          'transfer_reference': referenceNumber,
          'ip_address': ipAddress,
          'user_agent': userAgent,
          'company_id': companyId,
          'created_by': userId,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
          'period_id': periodId,
          'cost_center_id': costCenterId,
        };
        await _supabase.from('payment_transactions').insert(transactionData);
      }
      return payment;
    } catch (e) {
      return null;
    }
  }

  Future<PaymentModel?> createPartyPaymentWithTransaction({
    required String partyId,
    required String purchaseId,
    required String branchId,
    required double amount,
    required String paymentMethod,
    required DateTime paymentDate,
    String? referenceNumber,
    String? bankName,
    String? notes,
    required String companyId,
    required String userId,
    String? ipAddress,
    String? userAgent,
    String? currencyCode,
    double? exchangeRate,
    String? cashBoxId,
    String? periodId,
    String? costCenterId,
  }) async {
    try {
      final payment = await createPartyPayment(
        partyId: partyId,
        purchaseId: purchaseId,
        branchId: branchId,
        amount: amount,
        paymentMethod: paymentMethod,
        paymentDate: paymentDate,
        referenceNumber: referenceNumber,
        bankName: bankName,
        notes: notes,
        companyId: companyId,
        userId: userId,
        currencyCode: currencyCode,
        exchangeRate: exchangeRate,
        cashBoxId: cashBoxId,
        periodId: periodId,
        costCenterId: costCenterId,
      );

      if (payment != null) {
        final transactionNumber = await _generateTransactionNumber(companyId);
        final transactionData = {
          'payment_id': payment.id,
          'transaction_number': transactionNumber,
          'transaction_date': paymentDate.toIso8601String(),
          'payment_method': paymentMethod,
          'amount': payment.amount,
          'currency_code': payment.currencyCode,
          'exchange_rate': payment.exchangeRate,
          'original_amount': payment.originalAmount,
          'original_currency_code': payment.originalCurrencyCode,
          'status': PaymentTransactionModel.statusSuccess,
          'bank_name': bankName,
          'transfer_reference': referenceNumber,
          'ip_address': ipAddress,
          'user_agent': userAgent,
          'company_id': companyId,
          'created_by': userId,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
          'period_id': periodId,
          'cost_center_id': costCenterId,
        };
        await _supabase.from('payment_transactions').insert(transactionData);
      }
      return payment;
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 🗑️ حذف دفعة مع عكس تأثيرها على الصندوق والحسابات
  // ============================================================
  Future<bool> deletePayment(String paymentId) async {
    try {
      final payment = await getPaymentById(paymentId);
      if (payment == null) return false;

      // ✅ مسح حركة الصندوق أولاً إذا كانت مرتبطة بصندوق
      if (payment.cashBoxId != null) {
        await _reverseCashBoxTransaction(
          cashBoxId: payment.cashBoxId!,
          referenceId: paymentId,
          amount: payment.amount,
          transactionType: payment.isReceipt ? 'receipt' : 'payment',
        );
      }

      if (payment.isReceipt && payment.invoiceId != null) {
        final invoiceResponse = await _supabase
            .from('sales_invoices')
            .select('paid_amount, total_amount, party_id')
            .eq('id', payment.invoiceId!)
            .maybeSingle();
        if (invoiceResponse != null) {
          final currentPaid = (invoiceResponse['paid_amount'] ?? 0).toDouble();
          final totalAmount = (invoiceResponse['total_amount'] ?? 0).toDouble();
          final newPaid = currentPaid - payment.amount;
          final remaining = totalAmount - newPaid;

          String paymentStatus;
          if (newPaid <= 0) {
            paymentStatus = SalesInvoiceModel.paymentUnpaid;
          } else if (newPaid >= totalAmount) {
            paymentStatus = SalesInvoiceModel.paymentPaid;
          } else {
            paymentStatus = SalesInvoiceModel.paymentPartial;
          }

          await _supabase.from('sales_invoices').update({
            'paid_amount': newPaid,
            'remaining_amount': remaining,
            'payment_status': paymentStatus,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', payment.invoiceId!);
        }
      } else if (payment.isPayment && payment.purchaseId != null) {
        final purchaseResponse = await _supabase
            .from('purchases')
            .select('paid_amount, total_amount, party_id')
            .eq('id', payment.purchaseId!)
            .maybeSingle();
        if (purchaseResponse != null) {
          final currentPaid = (purchaseResponse['paid_amount'] ?? 0).toDouble();
          final totalAmount =
              (purchaseResponse['total_amount'] ?? 0).toDouble();
          final newPaid = currentPaid - payment.amount;
          final remaining = totalAmount - newPaid;

          String paymentStatus;
          if (newPaid <= 0) {
            paymentStatus = PurchaseModel.paymentUnpaid;
          } else if (newPaid >= totalAmount) {
            paymentStatus = PurchaseModel.paymentPaid;
          } else {
            paymentStatus = PurchaseModel.paymentPartial;
          }

          await _supabase.from('purchases').update({
            'paid_amount': newPaid,
            'remaining_amount': remaining,
            'payment_status': paymentStatus,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', payment.purchaseId!);
        }
      }

      await _supabase
          .from('party_transactions')
          .delete()
          .eq('reference_id', paymentId)
          .inFilter('reference_type', ['receipt_payment', 'payment_voucher']);
      await _supabase
          .from('payment_transactions')
          .delete()
          .eq('payment_id', paymentId);
      await _supabase.from('payments').delete().eq('id', paymentId);

      // هنا يفضل أيضاً استدعاء دالة لعكس أو حذف القيد المحاسبي في AccountingService

      return true;
    } catch (e) {
      if (kDebugMode) print('Error deleting payment: $e');
      return false;
    }
  }

  // ============================================================
  // 📊 إحصائيات المدفوعات حسب الصندوق
  // ============================================================
  Future<Map<String, dynamic>> getPaymentStatsByCashBox(
      {required String companyId, required String cashBoxId}) async {
    try {
      final payments = await getPaymentsByCashBox(
          companyId: companyId, cashBoxId: cashBoxId);
      double totalReceipts = 0, totalPayments = 0;
      final Map<String, double> receiptsByCurrency = {};
      final Map<String, double> paymentsByCurrency = {};

      for (var p in payments) {
        final currency = p.currencyCode ?? 'USD';
        if (p.isReceipt) {
          totalReceipts += p.amount;
          receiptsByCurrency[currency] =
              (receiptsByCurrency[currency] ?? 0) + p.amount;
        } else {
          totalPayments += p.amount;
          paymentsByCurrency[currency] =
              (paymentsByCurrency[currency] ?? 0) + p.amount;
        }
      }

      return {
        'total': payments.length,
        'totalReceipts': totalReceipts,
        'totalPayments': totalPayments,
        'netCashFlow': totalReceipts - totalPayments,
        'receiptsByCurrency': receiptsByCurrency,
        'paymentsByCurrency': paymentsByCurrency
      };
    } catch (e) {
      return {
        'total': 0,
        'totalReceipts': 0.0,
        'totalPayments': 0.0,
        'netCashFlow': 0.0,
        'receiptsByCurrency': {},
        'paymentsByCurrency': {}
      };
    }
  }

  // ============================================================
  // 📋 جلب قائمة الفواتير غير المسددة للجهة
  // ============================================================
  Future<List<Map<String, dynamic>>> getPartyUnpaidInvoices(String partyId,
      {String? cashBoxId}) async {
    try {
      var query = _supabase
          .from('sales_invoices')
          .select(
              'id, invoice_number, date, total_amount, paid_amount, remaining_amount, due_date, currency_code, cash_box:cash_boxes(id, code, name_ar)')
          .eq('party_id', partyId)
          .inFilter('payment_status', ['unpaid', 'partial']);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('due_date', ascending: true);
      final companyId = await _getCompanyId();
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'USD';

      return response.map((inv) {
        final currencyCode = inv['currency_code'] as String? ?? 'USD';
        return {
          'id': inv['id'],
          'invoiceNumber': inv['invoice_number'],
          'date': inv['date'],
          'totalAmount': (inv['total_amount'] ?? 0).toDouble(),
          'paidAmount': (inv['paid_amount'] ?? 0).toDouble(),
          'remainingAmount': (inv['remaining_amount'] ?? 0).toDouble(),
          'dueDate': inv['due_date'],
          'currencyCode': currencyCode,
          'baseCurrencyCode': baseCurrencyCode,
          'isOverdue': inv['due_date'] != null &&
              DateTime.parse(inv['due_date']).isBefore(DateTime.now()),
          'cashBoxId': inv['cash_box']?['id'],
          'cashBoxName': inv['cash_box']?['name_ar'],
        };
      }).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getPartyUnpaidPurchases(String partyId,
      {String? cashBoxId}) async {
    try {
      var query = _supabase
          .from('purchases')
          .select(
              'id, purchase_number, date, total_amount, paid_amount, remaining_amount, due_date, currency_code, cash_box:cash_boxes(id, code, name_ar)')
          .eq('party_id', partyId)
          .inFilter('payment_status', ['unpaid', 'partial']);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('due_date', ascending: true);
      final companyId = await _getCompanyId();
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'USD';

      return response.map((pur) {
        final currencyCode = pur['currency_code'] as String? ?? 'USD';
        return {
          'id': pur['id'],
          'purchaseNumber': pur['purchase_number'],
          'date': pur['date'],
          'totalAmount': (pur['total_amount'] ?? 0).toDouble(),
          'paidAmount': (pur['paid_amount'] ?? 0).toDouble(),
          'remainingAmount': (pur['remaining_amount'] ?? 0).toDouble(),
          'dueDate': pur['due_date'],
          'currencyCode': currencyCode,
          'baseCurrencyCode': baseCurrencyCode,
          'isOverdue': pur['due_date'] != null &&
              DateTime.parse(pur['due_date']).isBefore(DateTime.now()),
          'cashBoxId': pur['cash_box']?['id'],
          'cashBoxName': pur['cash_box']?['name_ar'],
        };
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 🔄 تحويل العملات والإحصائيات
  // ============================================================
  Future<Map<String, dynamic>> getPaymentStats(String companyId) async {
    try {
      final payments = await getPayments(companyId);
      double totalReceipts = 0,
          totalPayments = 0,
          cashReceipts = 0,
          cardReceipts = 0,
          bankReceipts = 0;
      final Map<String, double> receiptsByCurrency = {};
      final Map<String, double> paymentsByCurrency = {};

      for (var p in payments) {
        final currency = p.currencyCode ?? 'USD';
        if (p.isReceipt) {
          totalReceipts += p.amount;
          receiptsByCurrency[currency] =
              (receiptsByCurrency[currency] ?? 0) + p.amount;
          if (p.paymentMethod == PaymentModel.methodCash) {
            cashReceipts += p.amount;
          }
          if (p.paymentMethod == PaymentModel.methodCreditCard) {
            cardReceipts += p.amount;
          }
          if (p.paymentMethod == PaymentModel.methodBankTransfer) {
            bankReceipts += p.amount;
          }
        } else {
          totalPayments += p.amount;
          paymentsByCurrency[currency] =
              (paymentsByCurrency[currency] ?? 0) + p.amount;
        }
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      return {
        'total': payments.length,
        'totalReceipts': totalReceipts,
        'totalPayments': totalPayments,
        'netCashFlow': totalReceipts - totalPayments,
        'cashReceipts': cashReceipts,
        'cardReceipts': cardReceipts,
        'bankReceipts': bankReceipts,
        'receiptsByCurrency': receiptsByCurrency,
        'paymentsByCurrency': paymentsByCurrency,
        'baseCurrencyCode': baseCurrency?.code ?? 'USD',
        'currencies':
            {...receiptsByCurrency.keys, ...paymentsByCurrency.keys}.toList(),
      };
    } catch (e) {
      return {
        'total': 0,
        'totalReceipts': 0.0,
        'totalPayments': 0.0,
        'netCashFlow': 0.0,
        'cashReceipts': 0.0,
        'cardReceipts': 0.0,
        'bankReceipts': 0.0,
        'receiptsByCurrency': {},
        'paymentsByCurrency': {},
        'baseCurrencyCode': 'USD',
        'currencies': []
      };
    }
  }

  Future<Map<String, dynamic>> getPaymentStatsByDateRange(
      {required String companyId,
      required DateTime startDate,
      required DateTime endDate}) async {
    try {
      final response = await _supabase
          .from('payments')
          .select()
          .eq('company_id', companyId)
          .gte('payment_date', startDate.toIso8601String())
          .lte('payment_date', endDate.toIso8601String());
      final payments =
          response.map((json) => PaymentModel.fromJson(json)).toList();
      double totalReceipts = 0, totalPayments = 0;
      final Map<String, double> receiptsByCurrency = {},
          paymentsByCurrency = {};

      for (var p in payments) {
        final currency = p.currencyCode ?? 'USD';
        if (p.isReceipt) {
          totalReceipts += p.amount;
          receiptsByCurrency[currency] =
              (receiptsByCurrency[currency] ?? 0) + p.amount;
        } else {
          totalPayments += p.amount;
          paymentsByCurrency[currency] =
              (paymentsByCurrency[currency] ?? 0) + p.amount;
        }
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      return {
        'total': payments.length,
        'totalReceipts': totalReceipts,
        'totalPayments': totalPayments,
        'netCashFlow': totalReceipts - totalPayments,
        'receiptsByCurrency': receiptsByCurrency,
        'paymentsByCurrency': paymentsByCurrency,
        'baseCurrencyCode': baseCurrency?.code ?? 'USD'
      };
    } catch (e) {
      return {
        'total': 0,
        'totalReceipts': 0.0,
        'totalPayments': 0.0,
        'netCashFlow': 0.0,
        'receiptsByCurrency': {},
        'paymentsByCurrency': {},
        'baseCurrencyCode': 'USD'
      };
    }
  }

  Future<Map<String, dynamic>> getDailyPaymentSummary(String companyId) async {
    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final response = await _supabase
          .from('payments')
          .select('payment_type, amount, currency_code')
          .eq('company_id', companyId)
          .gte('payment_date', startOfDay.toIso8601String())
          .lt('payment_date',
              startOfDay.add(const Duration(days: 1)).toIso8601String());
      double totalReceipts = 0, totalPayments = 0;
      final Map<String, double> receiptsByCurrency = {},
          paymentsByCurrency = {};

      for (var p in response) {
        final type = p['payment_type'] as String;
        final amount = (p['amount'] ?? 0).toDouble();
        final currency = p['currency_code'] as String? ?? 'USD';
        if (type == PaymentModel.typeReceipt) {
          totalReceipts += amount;
          receiptsByCurrency[currency] =
              (receiptsByCurrency[currency] ?? 0) + amount;
        } else {
          totalPayments += amount;
          paymentsByCurrency[currency] =
              (paymentsByCurrency[currency] ?? 0) + amount;
        }
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      return {
        'totalReceipts': totalReceipts,
        'totalPayments': totalPayments,
        'netCashFlow': totalReceipts - totalPayments,
        'receiptsByCurrency': receiptsByCurrency,
        'paymentsByCurrency': paymentsByCurrency,
        'baseCurrencyCode': baseCurrency?.code ?? 'USD'
      };
    } catch (e) {
      return {
        'totalReceipts': 0,
        'totalPayments': 0,
        'netCashFlow': 0,
        'receiptsByCurrency': {},
        'paymentsByCurrency': {},
        'baseCurrencyCode': 'USD'
      };
    }
  }

  Future<String> _getCompanyId() async {
    if (_authService != null) {
      final companyId = await _authService!.getCurrentCompanyId();
      if (companyId != null && companyId.isNotEmpty) return companyId;
    }
    try {
      final companies = await _supabase.from('companies').select('id').limit(1);
      if (companies.isNotEmpty) return companies.first['id'] as String;
    } catch (e) {
      debugPrint('Error retrieving fallback company ID: $e');
    }
    return '';
  }

  Future<List<PaymentModel>> getPaymentsByCurrency(
      {required String companyId,
      required String currencyCode,
      String? cashBoxId}) async {
    try {
      var query = _supabase
          .from('payments')
          .select(
              '*, party:party_id(*), invoice:invoice_id(*), purchase:purchase_id(*), cash_box:cash_boxes(id, code, name_ar)')
          .eq('company_id', companyId)
          .eq('currency_code', currencyCode);
      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);
      final response = await query.order('payment_date', ascending: false);
      return response.map((json) => PaymentModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<String> formatPaymentAmount(double amount, String currencyCode) async {
    try {
      final currency = await _currencyService.getCurrencyByCode(currencyCode);
      if (currency != null) return currency.format(amount);
      return amount.toStringAsFixed(2);
    } catch (e) {
      return amount.toStringAsFixed(2);
    }
  }

  Future<String> _generateTransactionNumber(String companyId) async {
    try {
      final response = await _supabase
          .from('payment_transactions')
          .select('transaction_number')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(1);
      if (response.isEmpty) return 'TRX-0001';
      final match = RegExp(r'TRX-(\d+)')
          .firstMatch(response[0]['transaction_number'] as String);
      if (match != null) {
        return 'TRX-${(int.parse(match.group(1)!) + 1).toString().padLeft(4, '0')}';
      }
      return 'TRX-0001';
    } catch (e) {
      return 'TRX-${DateTime.now().millisecondsSinceEpoch}';
    }
  }

  Future<String> _generatePaymentNumber(String companyId, String prefix) async {
    try {
      final response = await _supabase
          .from('payments')
          .select('payment_number')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(1);
      if (response.isEmpty) return '$prefix-0001';
      final match = RegExp('$prefix-(\\d+)')
          .firstMatch(response[0]['payment_number'] as String);
      if (match != null) {
        return '$prefix-${(int.parse(match.group(1)!) + 1).toString().padLeft(4, '0')}';
      }
      return '$prefix-0001';
    } catch (e) {
      return '$prefix-${DateTime.now().millisecondsSinceEpoch}';
    }
  }
}
