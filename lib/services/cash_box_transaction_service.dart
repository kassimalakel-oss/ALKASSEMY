// lib/services/cash_box_transaction_service.dart

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/cash_box_transaction_model.dart';

import 'cash_box_service.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CashBoxTransactionService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();

  String _cacheType({String? cashBoxId, DateTime? startDate, DateTime? endDate, String? transactionType, String? transactionSource, bool? isReconciled, required int limit}) =>
      'cash_box_transactions|${cashBoxId ?? ''}|${startDate?.toUtc().toIso8601String() ?? ''}|${endDate?.toUtc().toIso8601String() ?? ''}|${transactionType ?? ''}|${transactionSource ?? ''}|${isReconciled?.toString() ?? ''}|$limit';

  Future<List<CashBoxTransactionModel>> _cachedTransactions(String companyId, String cacheType) async {
    final rows = await _offlineCache.getAll(companyId: companyId, entityType: cacheType);
    return rows.map((row) => CashBoxTransactionModel.fromJson(row.payload)).toList();
  }

  final CashBoxService _cashBoxService = CashBoxService();

  final CurrencyService _currencyService = CurrencyService();

  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // ============================================================
  // 📋 جلب حركات الصندوق
  // ============================================================

  Future<List<CashBoxTransactionModel>> getTransactions({
    required String companyId,
    String? cashBoxId,
    DateTime? startDate,
    DateTime? endDate,
    String? transactionType,
    String? transactionSource,
    bool? isReconciled,
    int limit = 100,
  }) async {
    final safeLimit = limit > 0 ? limit : 100;
    final cacheType = _cacheType(cashBoxId: cashBoxId, startDate: startDate, endDate: endDate, transactionType: transactionType, transactionSource: transactionSource, isReconciled: isReconciled, limit: safeLimit);
    try {
      var query = _supabase.from('cash_box_transactions').select('''
            *,
            cash_box:cash_box_id(
              code,
              name_ar
            ),
            created_by_user:created_by(
              full_name
            ),
            journal_entry:journal_entry_id(
              *
            )
          ''').eq(
        'company_id',
        companyId,
      );

      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq(
          'cash_box_id',
          cashBoxId,
        );
      }

      if (startDate != null) {
        query = query.gte(
          'created_at',
          startDate.toIso8601String(),
        );
      }

      if (endDate != null) {
        query = query.lte(
          'created_at',
          endDate.toIso8601String(),
        );
      }

      if (transactionType != null && transactionType.isNotEmpty) {
        query = query.eq(
          'transaction_type',
          transactionType,
        );
      }

      if (transactionSource != null && transactionSource.isNotEmpty) {
        query = query.eq(
          'transaction_source',
          transactionSource,
        );
      }

      if (isReconciled != null) {
        query = query.eq(
          'is_reconciled',
          isReconciled,
        );
      }

      final response = await query
          .order(
            'created_at',
            ascending: false,
          )
          .limit(safeLimit);

      final rows = List<Map<String, dynamic>>.from(response);
      await _offlineCache.replaceScope(
        companyId: companyId,
        entityType: cacheType,
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: cacheType,
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(CashBoxTransactionModel.fromJson).toList();
    } catch (e) {
      debugPrint(
        '❌ Error getting transactions: $e',
      );

      return _cachedTransactions(companyId, cacheType);
    }
  }

  // ============================================================
  // 📋 جلب حركات صندوق معين
  // ============================================================

  Future<List<CashBoxTransactionModel>> getCashBoxTransactions(
    String cashBoxId, {
    DateTime? startDate,
    DateTime? endDate,
    String? transactionSource,
    bool? isReconciled,
    int limit = 100,
  }) async {
    try {
      final box = await _cashBoxService.getCashBoxById(
        cashBoxId,
      );

      if (box == null) {
        return [];
      }

      return await getTransactions(
        companyId: box.companyId,
        cashBoxId: cashBoxId,
        startDate: startDate,
        endDate: endDate,
        transactionSource: transactionSource,
        isReconciled: isReconciled,
        limit: limit,
      );
    } catch (e) {
      debugPrint(
        '❌ Error getting cash box '
        'transactions: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 📋 جلب حركات مرتبطة بقيد محاسبي
  // ============================================================

  Future<List<CashBoxTransactionModel>> getTransactionsByJournalEntry(
    String journalEntryId,
  ) async {
    try {
      final response = await _supabase
          .from('cash_box_transactions')
          .select('''
            *,
            cash_box:cash_box_id(
              code,
              name_ar
            ),
            created_by_user:created_by(
              full_name
            )
          ''')
          .eq(
            'journal_entry_id',
            journalEntryId,
          )
          .order(
            'created_at',
            ascending: false,
          );

      return response
          .map(
            (json) => CashBoxTransactionModel.fromJson(
              json,
            ),
          )
          .toList();
    } catch (e) {
      debugPrint(
        '❌ Error getting transactions '
        'by journal entry: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 💰 إضافة حركة قبض
  // ============================================================

  Future<CashBoxTransactionModel?> addReceipt({
    required String cashBoxId,
    required double amount,
    String? referenceType,
    String? referenceId,
    String? referenceNumber,
    String? description,
    String? createdBy,
    String? periodId,
    String? transactionSource,
    String? journalEntryId,
  }) async {
    return await _addTransaction(
      cashBoxId: cashBoxId,
      transactionType: 'receipt',
      amount: amount,
      referenceType: referenceType,
      referenceId: referenceId,
      referenceNumber: referenceNumber,
      description: description ?? 'tr_local_edfc9b'.tr(),
      createdBy: createdBy,
      periodId: periodId,
      transactionSource: transactionSource ?? 'manual',
      journalEntryId: journalEntryId,
    );
  }

  // ============================================================
  // 💰 إضافة حركة صرف
  // ============================================================

  Future<CashBoxTransactionModel?> addPayment({
    required String cashBoxId,
    required double amount,
    String? referenceType,
    String? referenceId,
    String? referenceNumber,
    String? description,
    String? createdBy,
    String? periodId,
    String? transactionSource,
    String? journalEntryId,
  }) async {
    return await _addTransaction(
      cashBoxId: cashBoxId,
      transactionType: 'payment',
      amount: amount,
      referenceType: referenceType,
      referenceId: referenceId,
      referenceNumber: referenceNumber,
      description: description ?? 'tr_local_f4bbd3'.tr(),
      createdBy: createdBy,
      periodId: periodId,
      transactionSource: transactionSource ?? 'manual',
      journalEntryId: journalEntryId,
    );
  }

  // ============================================================
  // 🔄 تحويل بين صناديق
  // ============================================================

  Future<Map<String, dynamic>> transferBetweenBoxes({
    required String fromBoxId,
    required String toBoxId,
    required double amount,
    String? description,
    String? createdBy,
    String? periodId,
    String? transactionSource,
    String? journalEntryId,
  }) async {
    try {
      // --------------------------------------------------------
      // Validation
      // --------------------------------------------------------

      if (!amount.isFinite || amount <= 0) {
        return {
          'success': false,
          'error': 'tr_local_4ba49e'.tr(),
        };
      }

      if (fromBoxId == toBoxId) {
        return {
          'success': false,
          'error': 'tr_local_e503ce'.tr(),
        };
      }

      final fromBox = await _cashBoxService.getCashBoxById(
        fromBoxId,
      );

      final toBox = await _cashBoxService.getCashBoxById(
        toBoxId,
      );

      if (fromBox == null || toBox == null) {
        return {
          'success': false,
          'error': 'tr_local_5ce6fb'.tr(),
        };
      }

      if (fromBox.companyId != toBox.companyId) {
        return {
          'success': false,
          'error': 'tr_local_0a4efb'.tr() + 'tr_local_4ceee0'.tr(),
        };
      }

      if (fromBox.isClosed || !fromBox.isActive) {
        return {
          'success': false,
          'error': 'tr_local_710c0a'.tr(),
        };
      }

      if (toBox.isClosed || !toBox.isActive) {
        return {
          'success': false,
          'error': 'tr_local_79e4b2'.tr(),
        };
      }

      /*
       * currentBalance هنا قادم من
       * cash_box_summary.
       *
       * لا يتم تخزين الرصيد داخل cash_boxes.
       */
      if (fromBox.currentBalance < amount) {
        return {
          'success': false,
          'error': 'insufficientBalance'.tr(),
        };
      }

      final source = transactionSource ?? 'transfer';

      // --------------------------------------------------------
      // حركة الخروج
      // --------------------------------------------------------

      final outTransaction = await _addTransaction(
        cashBoxId: fromBoxId,
        transactionType: 'transfer_out',
        amount: amount,
        referenceType: 'transfer',
        description: description ??
            'tr_local_c2082a'.tr() + toBox.displayName,
        createdBy: createdBy,
        periodId: periodId,
        transactionSource: source,
        journalEntryId: journalEntryId,
      );

      if (outTransaction == null) {
        return {
          'success': false,
          'error': 'tr_local_21ed61'.tr(),
        };
      }

      // --------------------------------------------------------
      // حركة الدخول
      // --------------------------------------------------------

      final inTransaction = await _addTransaction(
        cashBoxId: toBoxId,
        transactionType: 'transfer_in',
        amount: amount,
        referenceType: 'transfer',
        description: description ??
            'tr_local_1da3fe'.tr() + fromBox.displayName,
        createdBy: createdBy,
        periodId: periodId,
        transactionSource: source,
        journalEntryId: journalEntryId,
      );

      if (inTransaction == null) {
        final rolledBack = await _rollbackTransaction(
          outTransaction.id!,
        );

        if (!rolledBack) {
          debugPrint(
            '❌ Failed to rollback '
            'transfer-out transaction: '
            '${outTransaction.id}',
          );
        }

        return {
          'success': false,
          'error': 'tr_local_2de9d9'.tr(),
        };
      }

      return {
        'success': true,
        'message': 'tr_local_932efb'.tr(),
        'from_transaction': outTransaction,
        'to_transaction': inTransaction,
      };
    } catch (e) {
      debugPrint(
        '❌ Error transferring '
        'between boxes: $e',
      );

      return {
        'success': false,
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // ✅ تسوية حركة صندوق
  // ============================================================

  Future<bool> reconcileTransaction({
    required String transactionId,
    required String reconciledBy,
  }) async {
    try {
      await _supabase.from('cash_box_transactions').update({
        'is_reconciled': true,
        'reconciled_at': DateTime.now().toIso8601String(),
        'reconciled_by': reconciledBy,
      }).eq(
        'id',
        transactionId,
      );

      return true;
    } catch (e) {
      debugPrint(
        '❌ Error reconciling '
        'transaction: $e',
      );

      return false;
    }
  }

  // ============================================================
  // 🔄 عكس تسوية حركة صندوق
  // ============================================================

  Future<bool> unreconcileTransaction(
    String transactionId,
  ) async {
    try {
      await _supabase.from('cash_box_transactions').update({
        'is_reconciled': false,
        'reconciled_at': null,
        'reconciled_by': null,
      }).eq(
        'id',
        transactionId,
      );

      return true;
    } catch (e) {
      debugPrint(
        '❌ Error unreconciling '
        'transaction: $e',
      );

      return false;
    }
  }

  // ============================================================
  // 📊 جلب الحركات غير المسوية
  // ============================================================

  Future<List<CashBoxTransactionModel>> getUnreconciledTransactions({
    required String cashBoxId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    return await getCashBoxTransactions(
      cashBoxId,
      startDate: startDate,
      endDate: endDate,
      isReconciled: false,
      limit: 1000,
    );
  }

  // ============================================================
  // 🧮 إضافة حركة
  // ============================================================
  //
  // ملاحظة مهمة:
  //
  // لا نقوم بتحديث current_balance هنا.
  //
  // current_balance لم يعد موجوداً في
  // cash_boxes، وهو محسوب ديناميكياً
  // بواسطة cash_box_summary اعتماداً
  // على القيود المحاسبية المرحلة.
  //
  // balance_before و balance_after
  // هنا Snapshot للحركة فقط وليسا
  // المصدر الرسمي لرصيد الصندوق.
  // ============================================================

  Future<CashBoxTransactionModel?> _addTransaction({
    required String cashBoxId,
    required String transactionType,
    required double amount,
    String? referenceType,
    String? referenceId,
    String? referenceNumber,
    String? description,
    String? createdBy,
    String? periodId,
    String? transactionSource,
    String? journalEntryId,
  }) async {
    try {
      // --------------------------------------------------------
      // Validation
      // --------------------------------------------------------

      if (!amount.isFinite || amount <= 0) {
        throw Exception(
          'tr_local_a57ba4'.tr() + 'tr_local_042d8e'.tr(),
        );
      }

      final box = await _cashBoxService.getCashBoxById(
        cashBoxId,
      );

      if (box == null) {
        throw Exception(
          'tr_local_5ce6fb'.tr(),
        );
      }

      if (box.isClosed || !box.isActive) {
        throw Exception(
          'tr_local_cd787e'.tr(),
        );
      }

      // --------------------------------------------------------
      // الرصيد الحالي من الـ View
      // --------------------------------------------------------

      final oldBalance = box.currentBalance;

      double newBalance;

      switch (transactionType) {
        case 'receipt':
        case 'transfer_in':
          newBalance = oldBalance + amount;
          break;

        case 'payment':
        case 'transfer_out':
          if (oldBalance < amount) {
            throw Exception(
              'insufficientBalance'.tr(),
            );
          }

          newBalance = oldBalance - amount;
          break;

        default:
          throw Exception(
            '${'tr_local_14d3dc'.tr()} $transactionType',
          );
      }

      // --------------------------------------------------------
      // حساب المبلغ بالعملة الأساسية
      // --------------------------------------------------------

      double? baseAmount;
      double transactionExchangeRate = 1.0;

      final baseCurrency = await _currencyService.getCompanyBaseCurrency(
        box.companyId,
      );

      final baseCurrencyCode = baseCurrency?.code ?? 'YER';

      if (box.currencyCode == baseCurrencyCode) {
        baseAmount = amount;
        transactionExchangeRate = 1.0;
      } else {
        final rate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: box.currencyCode,
          toCurrencyCode: baseCurrencyCode,
          companyId: box.companyId,
        );

        if (rate != null) {
          transactionExchangeRate = rate;

          baseAmount = amount * rate;
        } else {
          /*
           * لا نستخدم exchangeRate القديم
           * للصندوق باعتباره سعر الحركة.
           * إذا لم يتوفر سعر حالي، يبقى
           * base_currency_amount = null.
           */
          transactionExchangeRate = box.exchangeRate ?? 1.0;
        }
      }

      // --------------------------------------------------------
      // بيانات الحركة
      // --------------------------------------------------------

      final transactionData = <String, dynamic>{
        'cash_box_id': cashBoxId,
        'transaction_type': transactionType,
        'amount': amount,
        'balance_before': oldBalance,
        'balance_after': newBalance,
        'base_currency_amount': baseAmount,
        'reference_type': referenceType,
        'reference_id': referenceId,
        'reference_number': referenceNumber,
        'description': description,
        'currency_code': box.currencyCode,
        'exchange_rate': transactionExchangeRate,
        'period_id': periodId,
        'created_by': createdBy,
        'company_id': box.companyId,
        'transaction_source': transactionSource ?? 'manual',
        'journal_entry_id': journalEntryId,
        'is_reconciled': false,
      };

      // --------------------------------------------------------
      // إدراج الحركة فقط
      // --------------------------------------------------------
      //
      // لا يوجد تحديث لرصيد cash_boxes.
      //
      // الرصيد الفعلي يحسبه
      // cash_box_summary من القيود
      // المحاسبية المرحلة.
      // --------------------------------------------------------

      final response = await _supabase
          .from(
            'cash_box_transactions',
          )
          .insert(
            transactionData,
          )
          .select()
          .single();

      return CashBoxTransactionModel.fromJson(
        response,
      );
    } catch (e) {
      debugPrint(
        '❌ Error adding '
        'transaction: $e',
      );

      return null;
    }
  }

  // ============================================================
  // ↩️ التراجع عن حركة
  // ============================================================
  //
  // حذف سجل cash_box_transactions فقط.
  //
  // لا تتم استعادة balance_before إلى
  // cash_boxes لأن الرصيد غير مخزن هناك.
  // ============================================================

  Future<bool> _rollbackTransaction(
    String transactionId,
  ) async {
    try {
      final transaction = await _supabase
          .from(
            'cash_box_transactions',
          )
          .select('id')
          .eq(
            'id',
            transactionId,
          )
          .maybeSingle();

      if (transaction == null) {
        return false;
      }

      await _supabase
          .from(
            'cash_box_transactions',
          )
          .delete()
          .eq(
            'id',
            transactionId,
          );

      return true;
    } catch (e) {
      debugPrint(
        '❌ Error rolling back '
        'transaction: $e',
      );

      return false;
    }
  }

  // ============================================================
  // 🗑️ حذف حركة
  // ============================================================
  //
  // حذف الحركة لا يقوم بتغيير رصيد
  // cash_boxes مباشرة.
  //
  // ملاحظة:
  // إذا كانت الحركة مرتبطة بقيد محاسبي
  // مرحل، حذف هذا السجل وحده لن يلغي
  // أثر القيد على cash_box_summary.
  // ============================================================

  Future<bool> deleteTransaction(
    String transactionId,
  ) async {
    try {
      final transaction = await _supabase
          .from(
            'cash_box_transactions',
          )
          .select(
            'id, journal_entry_id',
          )
          .eq(
            'id',
            transactionId,
          )
          .maybeSingle();

      if (transaction == null) {
        return false;
      }

      await _supabase
          .from(
            'cash_box_transactions',
          )
          .delete()
          .eq(
            'id',
            transactionId,
          );

      return true;
    } catch (e) {
      debugPrint(
        '❌ Error deleting '
        'transaction: $e',
      );

      return false;
    }
  }

  // ============================================================
  // 📊 إحصائيات حركات الصندوق
  // ============================================================

  Future<Map<String, dynamic>> getTransactionStats({
    required String cashBoxId,
    DateTime? startDate,
    DateTime? endDate,
    bool? isReconciled,
  }) async {
    try {
      final transactions = await getCashBoxTransactions(
        cashBoxId,
        startDate: startDate,
        endDate: endDate,
        isReconciled: isReconciled,
        limit: 1000,
      );

      double totalReceipts = 0;
      double totalPayments = 0;
      double totalTransfersIn = 0;
      double totalTransfersOut = 0;

      int reconciledCount = 0;
      int unreconciledCount = 0;

      for (final transaction in transactions) {
        if (transaction.isReconciled) {
          reconciledCount++;
        } else {
          unreconciledCount++;
        }

        switch (transaction.transactionType) {
          case 'receipt':
            totalReceipts += transaction.amount;
            break;

          case 'payment':
            totalPayments += transaction.amount;
            break;

          case 'transfer_in':
            totalTransfersIn += transaction.amount;
            break;

          case 'transfer_out':
            totalTransfersOut += transaction.amount;
            break;
        }
      }

      final netMovement =
          totalReceipts + totalTransfersIn - totalPayments - totalTransfersOut;

      return {
        'total_transactions': transactions.length,
        'total_receipts': totalReceipts,
        'total_payments': totalPayments,
        'total_transfers_in': totalTransfersIn,
        'total_transfers_out': totalTransfersOut,
        'net_movement': netMovement,
        'reconciled_count': reconciledCount,
        'unreconciled_count': unreconciledCount,
        'transactions': transactions,
      };
    } catch (e) {
      debugPrint(
        '❌ Error getting transaction '
        'stats: $e',
      );

      return {
        'total_transactions': 0,
        'total_receipts': 0.0,
        'total_payments': 0.0,
        'total_transfers_in': 0.0,
        'total_transfers_out': 0.0,
        'net_movement': 0.0,
        'reconciled_count': 0,
        'unreconciled_count': 0,
        'transactions': <CashBoxTransactionModel>[],
      };
    }
  }
}
