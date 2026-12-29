// lib/services/party_transaction_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/party_transaction_model.dart';
import '../models/party_model.dart';

class PartyTransactionService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 📋 جلب جميع حركات جهة معينة
  // ============================================================
  Future<List<PartyTransactionModel>> getTransactionsByParty({
    required String partyId,
    String? companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? referenceType,
    bool? isPosted,
    int? limit,
    int? offset,
  }) async {
    try {
      // ✅ استخدام var بدلاً من تحديد النوع
      var query = _supabase.from('party_transactions').select('''
            *,
            party:party_id(*)
          ''').eq('party_id', partyId);

      if (companyId != null && companyId.isNotEmpty) {
        query = query.eq('company_id', companyId);
      }

      if (startDate != null) {
        query = query.gte(
            'transaction_date', startDate.toIso8601String().split('T').first);
      }

      if (endDate != null) {
        query = query.lte(
            'transaction_date', endDate.toIso8601String().split('T').first);
      }

      if (referenceType != null && referenceType.isNotEmpty) {
        query = query.eq('reference_type', referenceType);
      }

      if (isPosted != null) {
        query = query.eq('is_posted', isPosted);
      }

      // ✅ بعد order، query تصبح من نوع PostgrestTransformBuilder
      // لذا نستخدم متغير جديد أو نعيد تعيينه
      var orderedQuery = query.order('transaction_date', ascending: false);

      if (limit != null && limit > 0) {
        orderedQuery = orderedQuery.limit(limit);
      }

      if (offset != null && offset > 0) {
        orderedQuery = orderedQuery.range(offset, offset + (limit ?? 20) - 1);
      }

      final response = await orderedQuery;

      return response
          .map((json) => PartyTransactionModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching party transactions: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب حركات جهة معينة مع إجمالي الرصيد التراكمي
  // ============================================================
  Future<List<PartyTransactionModel>> getTransactionsWithBalance({
    required String partyId,
    String? companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? referenceType,
    bool? isPosted,
  }) async {
    try {
      final transactions = await getTransactionsByParty(
        partyId: partyId,
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        referenceType: referenceType,
        isPosted: isPosted,
      );

      // حساب الرصيد التراكمي
      double runningBalance = 0;
      for (var i = 0; i < transactions.length; i++) {
        final t = transactions[i];
        if (t.type == 'credit') {
          runningBalance += t.amount; // له علينا (دائن)
        } else {
          runningBalance -= t.amount; // علينا له (مدين)
        }
        transactions[i] = t.copyWith(runningBalance: runningBalance);
      }

      return transactions;
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching transactions with balance: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب حركة حسب المرجع (فاتورة، دفعة، إلخ)
  // ============================================================
  Future<List<PartyTransactionModel>> getTransactionsByReference({
    required String referenceId,
    required String referenceType,
    String? partyId,
  }) async {
    try {
      var query = _supabase
          .from('party_transactions')
          .select('''
            *,
            party:party_id(*)
          ''')
          .eq('reference_id', referenceId)
          .eq('reference_type', referenceType);

      if (partyId != null && partyId.isNotEmpty) {
        query = query.eq('party_id', partyId);
      }

      final response = await query.order('created_at', ascending: true);

      return response
          .map((json) => PartyTransactionModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching transactions by reference: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب حركات فاتورة شراء معينة
  // ============================================================
  Future<List<PartyTransactionModel>> getTransactionsByPurchaseId({
    required String purchaseId,
    String? partyId,
  }) async {
    return await getTransactionsByReference(
      referenceId: purchaseId,
      referenceType: 'purchase_invoice',
      partyId: partyId,
    );
  }

  // ============================================================
  // 📋 جلب حركات فاتورة مبيعات معينة
  // ============================================================
  Future<List<PartyTransactionModel>> getTransactionsBySalesId({
    required String salesId,
    String? partyId,
  }) async {
    return await getTransactionsByReference(
      referenceId: salesId,
      referenceType: 'sales_invoice',
      partyId: partyId,
    );
  }

  // ============================================================
  // 📊 حساب رصيد جهة معينة (تم تعديله ليتطابق مع القيود المحاسبية)
  // ============================================================
  Future<double> getPartyBalance({
    required String partyId,
    String? companyId,
    DateTime? asOfDate,
    bool includeUnposted = false,
    String? partyType,
  }) async {
    try {
      final partyResponse = await _supabase
          .from('parties')
          .select('company_id, roles')
          .eq('id', partyId)
          .maybeSingle();
      if (partyResponse == null) throw StateError('Party was not found.');
      final roles = (partyResponse['roles'] as List? ?? const [])
          .map((value) => value.toString().trim().toLowerCase())
          .toSet();
      if (partyType == null || partyType.isEmpty) {
        if (roles.contains('customer') && roles.contains('supplier')) {
          throw StateError('A customer or supplier role must be selected for a multi-role party balance.');
        }
        if (roles.contains('customer')) {
          partyType = 'customer';
        } else if (roles.contains('supplier')) {
          partyType = 'supplier';
        } else {
          throw StateError('Party has no customer or supplier accounting role.');
        }
      }
      final selectedRole = partyType;
      if (selectedRole == null ||
          (selectedRole != 'customer' && selectedRole != 'supplier')) {
        throw StateError('A customer or supplier role is required for this balance.');
      }
      if (!roles.contains(selectedRole)) {
        throw StateError('Party does not have the selected $selectedRole role.');
      }

      if (!includeUnposted) {
        final result = await _supabase.rpc('rpc_get_party_balance', params: {
          'p_company_id': companyId ?? partyResponse['company_id'],
          'p_party_id': partyId,
          'p_party_type': selectedRole,
          'p_as_of_date': (asOfDate ?? DateTime.now()).toIso8601String().split('T').first,
        });
        final value = result is num
            ? result.toDouble()
            : double.tryParse(result?.toString() ?? '') ?? 0;
        return double.parse(value.toStringAsFixed(2));
      }

      var query = _supabase
          .from('journal_details')
          .select('''
            base_currency_debit, base_currency_credit, debit, credit,
            journal_entries!inner(is_posted, date, is_deleted, company_id)
          ''')
          .eq('party_id', partyId)
          .eq('party_type', selectedRole)
          .eq('journal_entries.company_id', companyId ?? partyResponse['company_id'])
          .eq('journal_entries.is_deleted', false);

      final details = await query;
      double totalDebit = 0;
      double totalCredit = 0;
      for (final detail in details) {
        final entry = detail['journal_entries'] as Map<String, dynamic>?;
        if (entry == null) continue;
        if (asOfDate != null) {
          final entryDate = DateTime.tryParse(entry['date']?.toString() ?? '');
          if (entryDate != null &&
              DateTime(entryDate.year, entryDate.month, entryDate.day)
                  .isAfter(DateTime(asOfDate.year, asOfDate.month, asOfDate.day))) {
            continue;
          }
        }
        totalDebit += (detail['base_currency_debit'] as num?)?.toDouble()
            ?? (detail['debit'] as num?)?.toDouble() ?? 0;
        totalCredit += (detail['base_currency_credit'] as num?)?.toDouble()
            ?? (detail['credit'] as num?)?.toDouble() ?? 0;
      }

      return double.parse(
        (selectedRole == 'customer'
                ? totalDebit - totalCredit
                : totalCredit - totalDebit)
            .toStringAsFixed(2),
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error getting party balance: $e');
      if (e is StateError || e is ArgumentError) rethrow;
      return 0;
    }
  }

  Future<double> getTotalPurchases({
    required String partyId,
    String? companyId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = _supabase
          .from('party_transactions')
          .select('amount')
          .eq('party_id', partyId)
          .eq('reference_type', 'purchase_invoice')
          .eq('type', 'credit')
          .eq('is_posted', true);

      if (companyId != null && companyId.isNotEmpty) {
        query = query.eq('company_id', companyId);
      }

      if (startDate != null) {
        query = query.gte(
            'transaction_date', startDate.toIso8601String().split('T').first);
      }

      if (endDate != null) {
        query = query.lte(
            'transaction_date', endDate.toIso8601String().split('T').first);
      }

      final response = await query;

      double total = 0;
      for (var t in response) {
        total += (t['amount'] ?? 0).toDouble();
      }

      return total;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting total purchases: $e');
      return 0;
    }
  }

  // ============================================================
  // 📊 حساب إجمالي المدفوعات لجهة معينة
  // ============================================================
  Future<double> getTotalPayments({
    required String partyId,
    String? companyId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = _supabase
          .from('party_transactions')
          .select('amount')
          .eq('party_id', partyId)
          .eq('type', 'debit')
          .eq('is_posted', true);

      if (companyId != null && companyId.isNotEmpty) {
        query = query.eq('company_id', companyId);
      }

      if (startDate != null) {
        query = query.gte(
            'transaction_date', startDate.toIso8601String().split('T').first);
      }

      if (endDate != null) {
        query = query.lte(
            'transaction_date', endDate.toIso8601String().split('T').first);
      }

      final response = await query;

      double total = 0;
      for (var t in response) {
        total += (t['amount'] ?? 0).toDouble();
      }

      return total;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting total payments: $e');
      return 0;
    }
  }

  // ============================================================
  // 📊 إحصائيات حركات جهة معينة
  // ============================================================
  Future<Map<String, dynamic>> getPartyTransactionStats({
    required String partyId,
    String? companyId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final totalPurchases = await getTotalPurchases(
        partyId: partyId,
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
      );

      final totalPayments = await getTotalPayments(
        partyId: partyId,
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
      );

      final balance = totalPurchases - totalPayments;

      final transactions = await getTransactionsByParty(
        partyId: partyId,
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
      );

      return {
        'totalPurchases': totalPurchases,
        'totalPayments': totalPayments,
        'balance': balance,
        'transactionCount': transactions.length,
        'purchaseCount': transactions
            .where((t) => t.referenceType == 'purchase_invoice')
            .length,
        'paymentCount':
            transactions.where((t) => t.referenceType == 'payment').length,
        'startDate': startDate,
        'endDate': endDate,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting party transaction stats: $e');
      return {
        'totalPurchases': 0.0,
        'totalPayments': 0.0,
        'balance': 0.0,
        'transactionCount': 0,
        'purchaseCount': 0,
        'paymentCount': 0,
      };
    }
  }

  // ============================================================
  // 📊 حساب كشف حساب مفصل (مع الرصيد التراكمي)
  // ============================================================
  Future<Map<String, dynamic>> getDetailedPartyStatement({
    required String partyId,
    String? companyId,
    String? partyType,
    DateTime? startDate,
    DateTime? endDate,
    bool includeUnposted = false,
  }) async {
    try {
      final partyResponse = await _supabase
          .from('parties')
          .select('*')
          .eq('id', partyId)
          .maybeSingle();
      if (partyResponse == null) throw StateError('Party was not found.');
      final party = PartyModel.fromJson(Map<String, dynamic>.from(partyResponse));
      final effectiveCompanyId = companyId ?? party.companyId;
      if (effectiveCompanyId != party.companyId) {
        throw StateError('Party does not belong to the requested company.');
      }

      var role = partyType;
      if (role == null || role.isEmpty) {
        if (party.isCustomer && party.isSupplier) {
          throw StateError('A customer or supplier role must be selected for a multi-role party statement.');
        }
        if (party.isCustomer) role = 'customer';
        if (party.isSupplier) role = 'supplier';
      }
      if (role != 'customer' && role != 'supplier') {
        throw StateError('A customer or supplier role is required for this statement.');
      }
      final selectedRole = role;
      if (selectedRole == null ||
          (selectedRole != 'customer' && selectedRole != 'supplier')) {
        throw StateError('A customer or supplier role is required for this statement.');
      }
      if ((selectedRole == 'customer' && !party.isCustomer) ||
          (selectedRole == 'supplier' && !party.isSupplier)) {
        throw StateError('Party does not have the selected accounting role.');
      }

      var query = _supabase
          .from('journal_details')
          .select('''
            debit, credit, base_currency_debit, base_currency_credit,
            description, party_type,
            journal_entries!inner(
              id, company_id, entry_number, date, description, reference,
              entry_type, is_posted, is_deleted, created_at
            )
          ''')
          .eq('party_id', partyId)
          .eq('party_type', selectedRole)
          .eq('journal_entries.company_id', effectiveCompanyId)
          .eq('journal_entries.is_deleted', false);

      if (!includeUnposted) query = query.eq('journal_entries.is_posted', true);
      if (startDate != null) {
        query = query.gte('journal_entries.date', startDate.toIso8601String().split('T').first);
      }
      if (endDate != null) {
        query = query.lte('journal_entries.date', endDate.toIso8601String().split('T').first);
      }

      final raw = await query;
      final rows = <Map<String, dynamic>>[];
      for (final value in raw as List) {
        final row = Map<String, dynamic>.from(value as Map);
        final journal = row['journal_entries'];
        if (journal is! Map) continue;
        row['journal'] = Map<String, dynamic>.from(journal);
        rows.add(row);
      }
      rows.sort((a, b) {
        final aj = a['journal'] as Map<String, dynamic>;
        final bj = b['journal'] as Map<String, dynamic>;
        final byDate = (aj['date']?.toString() ?? '').compareTo(bj['date']?.toString() ?? '');
        if (byDate != 0) return byDate;
        return ((aj['entry_number'] as num?)?.toInt() ?? 0)
            .compareTo((bj['entry_number'] as num?)?.toInt() ?? 0);
      });

      final openingBalance = startDate == null
          ? 0.0
          : await getPartyBalance(
              partyId: partyId,
              companyId: effectiveCompanyId,
              asOfDate: startDate.subtract(const Duration(days: 1)),
              includeUnposted: includeUnposted,
              partyType: selectedRole,
            );

      double totalDebit = 0;
      double totalCredit = 0;
      double running = openingBalance;
      final transactions = <PartyTransactionModel>[];
      for (final row in rows) {
        final journal = row['journal'] as Map<String, dynamic>;
        final debit = (row['base_currency_debit'] as num?)?.toDouble()
            ?? (row['debit'] as num?)?.toDouble() ?? 0;
        final credit = (row['base_currency_credit'] as num?)?.toDouble()
            ?? (row['credit'] as num?)?.toDouble() ?? 0;
        totalDebit += debit;
        totalCredit += credit;
        running += selectedRole == 'customer' ? debit - credit : credit - debit;
        transactions.add(PartyTransactionModel(
          partyId: partyId,
          referenceId: journal['id']?.toString() ?? '',
          referenceType: 'journal_entry',
          referenceNumber: journal['entry_number']?.toString(),
          amount: debit > 0 ? debit : credit,
          type: debit > 0 ? 'debit' : 'credit',
          transactionDate: DateTime.tryParse(journal['date']?.toString() ?? '') ?? DateTime.now(),
          description: (row['description'] ?? journal['description'] ?? journal['reference'])?.toString(),
          isPosted: journal['is_posted'] == true,
          companyId: effectiveCompanyId,
          createdAt: DateTime.tryParse(journal['created_at']?.toString() ?? '') ?? DateTime.now(),
          updatedAt: DateTime.tryParse(journal['created_at']?.toString() ?? '') ?? DateTime.now(),
          runningBalance: running,
        ));
      }

      final closingBalance = selectedRole == 'customer'
          ? openingBalance + totalDebit - totalCredit
          : openingBalance + totalCredit - totalDebit;

      return {
        'party': party,
        'partyId': partyId,
        'partyType': selectedRole,
        'transactions': transactions,
        'openingBalance': openingBalance,
        'totalCredit': totalCredit,
        'totalDebit': totalDebit,
        'closingBalance': closingBalance,
        'startDate': startDate,
        'endDate': endDate,
        'transactionCount': transactions.length,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting detailed party statement: $e');
      return {
        'party': null,
        'partyId': partyId,
        'partyType': partyType,
        'transactions': <PartyTransactionModel>[],
        'openingBalance': 0.0,
        'totalCredit': 0.0,
        'totalDebit': 0.0,
        'closingBalance': 0.0,
        'startDate': startDate,
        'endDate': endDate,
        'transactionCount': 0,
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 🗑️ حذف حركة (للتراجع)
  // ============================================================
  /// Ledger transactions are created and reversed by their source-document RPC.
  /// A generic DELETE can orphan journal/cash/stock effects, so this legacy API
  /// intentionally fails closed.
  @Deprecated('Reverse the source document through its atomic RPC.')
  Future<bool> deleteTransaction(String transactionId) async {
    debugPrint('رفض حذف حركة طرف منفردة؛ يجب عكس المستند المصدر ذرياً.');
    return false;
  }

  // ============================================================
  // 🗑️ حذف جميع حركات مرجع معين
  // ============================================================
  /// Source-linked party transactions must only be reversed by the owning
  /// invoice/return/voucher cancellation RPC.
  @Deprecated('Reverse the source document through its atomic RPC.')
  Future<bool> deleteTransactionsByReference({
    required String referenceId,
    required String referenceType,
  }) async {
    debugPrint('رفض حذف حركات الطرف حسب المرجع مباشرة؛ استخدم RPC إلغاء المستند.');
    return false;
  }

  // ============================================================
  // 🔄 تحديث حالة الترحيل لحركة
  // ============================================================
  /// Posting state is owned by the source document's atomic posting RPC.
  @Deprecated('Post or reverse the source document through its atomic RPC.')
  Future<bool> updateTransactionPostedStatus({
    required String transactionId,
    required bool isPosted,
    String? postedBy,
  }) async {
    debugPrint('رفض تغيير حالة حركة الطرف منفردة؛ حالة الترحيل تتبع المستند المصدر.');
    return false;
  }

  // ============================================================
  // 📋 جلب حركات اليوم
  // ============================================================
  Future<List<PartyTransactionModel>> getTodayTransactions({
    required String partyId,
    String? companyId,
  }) async {
    final today = DateTime.now();
    return await getTransactionsByParty(
      partyId: partyId,
      companyId: companyId,
      startDate: DateTime(today.year, today.month, today.day, 0, 0, 0),
      endDate: DateTime(today.year, today.month, today.day, 23, 59, 59),
    );
  }

  // ============================================================
  // 📋 جلب حركات الفترة الحالية
  // ============================================================
  /// جلب حركات الفترة الحالية
  Future<List<PartyTransactionModel>> getCurrentPeriodTransactions({
    required String partyId,
    required String companyId,
    DateTime? currentDate,
  }) async {
    try {
      final now = currentDate ?? DateTime.now();
      final periodNumber = (now.year * 12) + now.month;

      // ✅ استخدام period_number بدلاً من is_current
      final periodResponse = await _supabase
          .from('fiscal_periods')
          .select('start_date, end_date')
          .eq('company_id', companyId)
          .eq('period_number', periodNumber)
          .eq('is_closed', false)
          .maybeSingle();

      if (periodResponse == null) {
        // ✅ إذا لم توجد فترة، نبحث عن الفترة المفتوحة الحالية
        final fallbackResponse = await _supabase
            .from('fiscal_periods')
            .select('start_date, end_date')
            .eq('company_id', companyId)
            .eq('is_closed', false)
            .lte('start_date', now.toIso8601String().split('T').first)
            .gte('end_date', now.toIso8601String().split('T').first)
            .maybeSingle();

        if (fallbackResponse == null) {
          return await getTransactionsByParty(
            partyId: partyId,
            companyId: companyId,
          );
        }

        final startDate = DateTime.tryParse(fallbackResponse['start_date']);
        final endDate = DateTime.tryParse(fallbackResponse['end_date']);

        if (startDate == null || endDate == null) {
          return await getTransactionsByParty(
            partyId: partyId,
            companyId: companyId,
          );
        }

        return await getTransactionsByParty(
          partyId: partyId,
          companyId: companyId,
          startDate: startDate,
          endDate: endDate,
        );
      }

      final startDate = DateTime.tryParse(periodResponse['start_date']);
      final endDate = DateTime.tryParse(periodResponse['end_date']);

      if (startDate == null || endDate == null) {
        return await getTransactionsByParty(
          partyId: partyId,
          companyId: companyId,
        );
      }

      return await getTransactionsByParty(
        partyId: partyId,
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error getting current period transactions: $e');
      return await getTransactionsByParty(
        partyId: partyId,
        companyId: companyId,
      );
    }
  }

  // ============================================================
  // 📋 جلب جميع حركات الشركة
  // ============================================================
  Future<List<PartyTransactionModel>> getCompanyTransactions({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? referenceType,
    bool? isPosted,
    int? limit,
    int? offset,
  }) async {
    try {
      // ✅ استخدام var بدلاً من تحديد النوع
      var query = _supabase.from('party_transactions').select('''
            *,
            party:party_id(*)
          ''').eq('company_id', companyId);

      if (startDate != null) {
        query = query.gte(
            'transaction_date', startDate.toIso8601String().split('T').first);
      }

      if (endDate != null) {
        query = query.lte(
            'transaction_date', endDate.toIso8601String().split('T').first);
      }

      if (referenceType != null && referenceType.isNotEmpty) {
        query = query.eq('reference_type', referenceType);
      }

      if (isPosted != null) {
        query = query.eq('is_posted', isPosted);
      }

      // ✅ استخدام متغير منفصل للترتيب والترحيل
      var orderedQuery = query.order('transaction_date', ascending: false);

      if (limit != null && limit > 0) {
        orderedQuery = orderedQuery.limit(limit);
      }

      if (offset != null && offset > 0) {
        orderedQuery = orderedQuery.range(offset, offset + (limit ?? 20) - 1);
      }

      final response = await orderedQuery;

      return response
          .map((json) => PartyTransactionModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching company transactions: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 إحصائيات عامة للحركات
  // ============================================================
  Future<Map<String, dynamic>> getOverallStats({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = _supabase
          .from('party_transactions')
          .select('amount, type, reference_type')
          .eq('company_id', companyId)
          .eq('is_posted', true);

      if (startDate != null) {
        query = query.gte(
            'transaction_date', startDate.toIso8601String().split('T').first);
      }

      if (endDate != null) {
        query = query.lte(
            'transaction_date', endDate.toIso8601String().split('T').first);
      }

      final response = await query;

      double totalCredit = 0;
      double totalDebit = 0;
      double totalPurchases = 0;
      double totalSales = 0;
      double totalPayments = 0;

      for (var t in response) {
        final amount = (t['amount'] ?? 0).toDouble();
        final type = t['type'] as String? ?? 'credit';
        final refType = t['reference_type'] as String? ?? '';

        if (type == 'credit') {
          totalCredit += amount;
          if (refType == 'purchase_invoice') {
            totalPurchases += amount;
          }
        } else {
          totalDebit += amount;
          if (refType == 'payment') {
            totalPayments += amount;
          } else if (refType == 'sales_invoice') {
            totalSales += amount;
          }
        }
      }

      return {
        'totalCredit': totalCredit,
        'totalDebit': totalDebit,
        'netBalance': totalCredit - totalDebit,
        'totalPurchases': totalPurchases,
        'totalSales': totalSales,
        'totalPayments': totalPayments,
        'transactionCount': response.length,
        'startDate': startDate,
        'endDate': endDate,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting overall stats: $e');
      return {
        'totalCredit': 0.0,
        'totalDebit': 0.0,
        'netBalance': 0.0,
        'totalPurchases': 0.0,
        'totalSales': 0.0,
        'totalPayments': 0.0,
        'transactionCount': 0,
      };
    }
  }
}
