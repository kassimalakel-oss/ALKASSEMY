// lib/services/opening_balance_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/accounting_service.dart';
import '../services/period_service.dart';
import '../../models/journal_detail_model.dart';
import '../services/currency_service.dart';
import '../services/exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class OpeningBalanceService {
  final SupabaseClient _supabase = Supabase.instance.client;
  final PeriodService _periodService = PeriodService();
  final AccountingService _accountingService = AccountingService();
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // ============================================================
  // 🏦 محرك مزامنة الأرصدة الافتتاحية المحدث (للصناديق)
  // ============================================================
  Future<void> _syncCashBoxesWithOpeningBalances({
    required String companyId,
    required List<OpeningBalance> balances,
    required String entryId,
    required String periodId,
    required String userId,
    required String currencyCode,
  }) async {
    try {
      final boxes = await _supabase
          .from('cash_boxes')
          .select('id, account_id, base_currency_balance')
          .eq('company_id', companyId)
          .not('account_id', 'is', null);

      final Map<String, dynamic> accountToBoxMap = {};
      for (var b in boxes) {
        accountToBoxMap[b['account_id']] = b;
      }

      for (var balance in balances) {
        if (accountToBoxMap.containsKey(balance.accountId)) {
          final box = accountToBoxMap[balance.accountId];
          final boxId = box['id'];
          final currentBal = (box['base_currency_balance'] ?? 0).toDouble();

          double netAmount =
              balance.type == 'DEBIT' ? balance.amount : -balance.amount;

          if (netAmount == 0) continue;

          double newBal = currentBal + netAmount;
          String transactionType = netAmount > 0 ? 'receipt' : 'payment';

          await _supabase.from('cash_box_transactions').insert({
            'cash_box_id': boxId,
            'transaction_type': transactionType,
            'amount': netAmount.abs(),
            'balance_before': currentBal,
            'balance_after': newBal,
            'reference_type': 'opening_balance',
            'reference_id': entryId,
            'reference_number': 'OB-$periodId',
            'description':
                balance.description ?? 'tr_local_2f8d3b'.tr(),
            'currency_code': balance.currencyCode ?? currencyCode,
            'exchange_rate': 1.0,
            'period_id': periodId,
            'created_by': userId,
            'company_id': companyId,
            'transaction_source': 'manual',
            'is_reconciled': true,
            'created_at': DateTime.now().toIso8601String(),
          });

          debugPrint('✅ تم توريد الرصيد الافتتاحي للصندوق $boxId');
        }
      }
    } catch (e) {
      debugPrint('❌ خطأ في مزامنة الأرصدة الافتتاحية مع الصناديق: $e');
    }
  }

  // ============================================================
  // 👥 محرك مزامنة الأرصدة الافتتاحية مع (العملاء والموردين)
  // ============================================================
  Future<void> _syncPartiesWithOpeningBalances({
    required String companyId,
    required List<OpeningBalance> balances,
    required String entryId,
    required String periodId,
    required String userId,
  }) async {
    try {
      for (var balance in balances) {
        // إذا كان الرصيد يخص جهة (عميل/مورد) قم بتوثيقه في دفتر الجهة
        if (balance.partyId != null && balance.partyId!.isNotEmpty) {
          await _supabase.from('party_transactions').insert({
            'party_id': balance.partyId,
            'reference_id': entryId,
            'reference_type': 'opening_balance',
            'reference_number': 'OB-$periodId',
            'amount': balance.amount.abs(),
            'type': balance.type
                .toLowerCase(), // 'debit'tr_local_bd5680'.tr()credit' للموردين
            'transaction_date':
                DateTime.now().toIso8601String().split('T').first,
            'description':
                balance.description ?? 'tr_local_2f8d3b'.tr(),
            'is_posted': true,
            'posted_at': DateTime.now().toIso8601String(),
            'posted_by': userId,
            'company_id': companyId,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });
          debugPrint('✅ تم توريد الرصيد الافتتاحي للجهة ${balance.partyId}');
        }
      }
    } catch (e) {
      debugPrint('❌ خطأ في مزامنة الأرصدة الافتتاحية مع الجهات: $e');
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

  // ============================================================
  // 📝 إنشاء قيد افتتاحي من الأرصدة المدخلة (مع دعم الصناديق والجهات)
  // ============================================================
  Future<OpeningBalanceResult> createOpeningEntry({
    required String companyId,
    required String periodId,
    required List<OpeningBalance> balances,
    required String createdBy,
    required String description,
    String? currencyCode,
    String? cashBoxId,
    bool isCarryForward = false,
  }) async {
    try {
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) {
          return OpeningBalanceResult.error('tr_local_826757'.tr());
        }
      }

      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        return OpeningBalanceResult.error('tr_local_ad632b'.tr());
      }

      if (period.isClosed) {
        return OpeningBalanceResult.error(
            'tr_local_2ede10'.tr());
      }

      final existing = await _supabase
          .from('journal_entries')
          .select('id')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .eq('entry_type', 'OPENING')
          .maybeSingle();

      if (existing != null) {
        return OpeningBalanceResult.error('tr_local_b22e52'.tr());
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'USD';
      final entryCurrencyCode = currencyCode ?? baseCurrencyCode;

      double totalDebit = 0;
      double totalCredit = 0;
      final List<JournalDetailModel> journalDetails = [];

      for (var balance in balances) {
        double amountInEntryCurrency = balance.amount;
        double? exchangeRate;

        if (balance.currencyCode != null &&
            balance.currencyCode != entryCurrencyCode) {
          final result = await _exchangeRateService.convertAmount(
            amount: balance.amount,
            fromCurrencyCode: balance.currencyCode!,
            toCurrencyCode: entryCurrencyCode,
            companyId: companyId,
          );
          if (result.success) {
            amountInEntryCurrency = result.amount;
            exchangeRate = result.rate;
          }
        }

        final detail = JournalDetailModel(
          entryId: '',
          accountId: balance.accountId,
          debit: balance.type == 'DEBIT' ? amountInEntryCurrency : 0,
          credit: balance.type == 'CREDIT' ? amountInEntryCurrency : 0,
          description: balance.description ?? '_pdf_dynamic_label_0232'.tr(),
          currencyCode: entryCurrencyCode,
          exchangeRate: exchangeRate,
          originalAmount: balance.amount,
          originalCurrencyCode: balance.currencyCode,
          partyId: balance.partyId, // ✅ تمرير معرف الجهة
          partyType: balance.partyType, // ✅ تمرير نوع الجهة
        );

        journalDetails.add(detail);

        if (balance.type == 'DEBIT') {
          totalDebit += amountInEntryCurrency;
        } else {
          totalCredit += amountInEntryCurrency;
        }
      }

      if ((totalDebit - totalCredit).abs() > 0.001) {
        return OpeningBalanceResult.error(
            'مجموع الأرصدة المدين (${totalDebit.toStringAsFixed(2)}) لا يساوي الدائن (${totalCredit.toStringAsFixed(2)})');
      }

      final periodNumber = period.periodNumber.toString();

      final result = await _accountingService.postJournalEntry(
        companyId: companyId,
        date: period.startDate,
        description: description,
        reference: 'OPENING-$periodNumber',
        createdBy: createdBy,
        details: journalDetails,
        entryType: 'OPENING',
        periodId: periodId,
        currency: entryCurrencyCode,
        cashBoxId: cashBoxId,
      );

      if (!result['success']) {
        return OpeningBalanceResult.error(result['error'] ?? 'فشل ترحيل القيد');
      }

      // ✅ 🛡️ التوريد للصناديق والجهات فقط إذا كان الرصيد يدوياً
      if (!isCarryForward) {
        await _syncCashBoxesWithOpeningBalances(
          companyId: companyId,
          balances: balances,
          entryId: result['entry_id'],
          periodId: periodId,
          userId: createdBy,
          currencyCode: entryCurrencyCode,
        );

        // ✅ استدعاء المزامنة الجديدة للجهات
        await _syncPartiesWithOpeningBalances(
          companyId: companyId,
          balances: balances,
          entryId: result['entry_id'],
          periodId: periodId,
          userId: createdBy,
        );
      }

      await _supabase.from('fiscal_periods').update({
        'opening_entry_id': result['entry_id'],
        'currency_code': entryCurrencyCode,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', periodId);

      return OpeningBalanceResult.success(
        message: 'tr_local_4658f5'.tr(),
        entryId: result['entry_id'],
        totalDebit: totalDebit,
        totalCredit: totalCredit,
        currencyCode: entryCurrencyCode,
      );
    } catch (e) {
      return OpeningBalanceResult.error('خطأ في إنشاء القيد الافتتاحي: $e');
    }
  }

  // ============================================================
  // 🔄 ترحيل الأرصدة من فترة إلى أخرى
  // ============================================================
  Future<CarryForwardResult> carryForwardBalances({
    required String fromPeriodId,
    required String toPeriodId,
    required String companyId,
    required String createdBy,
    bool includeRevenueAndExpense = false,
    String? targetCurrencyCode,
    String? cashBoxId,
  }) async {
    try {
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) {
          return CarryForwardResult.error('tr_local_826757'.tr());
        }
      }

      final fromPeriod = await _periodService.getPeriodById(fromPeriodId);
      final toPeriod = await _periodService.getPeriodById(toPeriodId);

      if (fromPeriod == null || toPeriod == null) {
        return CarryForwardResult.error('tr_local_ad632b'.tr());
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'USD';
      final targetCurrency = targetCurrencyCode ?? baseCurrencyCode;

      final closingBalances = await _calculateBalancesFromEntries(
        companyId: companyId,
        startDate: fromPeriod.startDate,
        endDate: fromPeriod.endDate,
        includeRevenueAndExpense: includeRevenueAndExpense,
        targetCurrencyCode: targetCurrency,
      );

      final openingEntries = closingBalances
          .where((balance) => balance.balance.abs() > 0.001)
          .map((balance) => OpeningBalance(
                accountId: balance.accountId,
                amount: balance.balance.abs(),
                type: balance.balance >= 0 ? 'DEBIT' : 'CREDIT',
                description: 'ترحيل من الفترة ${fromPeriod.periodName}',
                currencyCode: targetCurrency,
              ))
          .toList();

      if (openingEntries.isEmpty) {
        return CarryForwardResult.success(
          message: 'tr_local_9c1aa3'.tr(),
          entryId: '',
          totalAccounts: 0,
          currencyCode: targetCurrency,
        );
      }

      final result = await createOpeningEntry(
        companyId: companyId,
        periodId: toPeriodId,
        balances: openingEntries,
        createdBy: createdBy,
        description: 'قيد افتتاحي تلقائي من الفترة ${fromPeriod.periodName}',
        currencyCode: targetCurrency,
        cashBoxId: cashBoxId,
        isCarryForward: true,
      );

      if (!result.success) {
        return CarryForwardResult.error(result.errorMessage!);
      }

      return CarryForwardResult.success(
        message: 'tr_local_182437'.tr(),
        entryId: result.entryId!,
        totalAccounts: closingBalances.length,
        currencyCode: targetCurrency,
      );
    } catch (e) {
      return CarryForwardResult.error('خطأ في ترحيل الأرصدة: $e');
    }
  }

  // ============================================================
  // 🧮 حساب الأرصدة من القيود فقط (مع دعم العملات)
  // ============================================================
  Future<List<AccountBalance>> _calculateBalancesFromEntries({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    bool includeRevenueAndExpense = false,
    String? targetCurrencyCode,
  }) async {
    final accounts = await _supabase
        .from('chart_of_accounts')
        .select()
        .eq('company_id', companyId)
        .eq('is_active', true);

    final entries = await _supabase
        .from('journal_entries')
        .select('''
          *,
          journal_details (
            *,
            account:chart_of_accounts(*)
          )
        ''')
        .eq('company_id', companyId)
        .gte('date', startDate.toIso8601String())
        .lte('date', endDate.toIso8601String())
        .neq('entry_type', 'CLOSING')
        .eq('is_posted', true);

    Map<String, AccountBalance> balances = {};

    for (var entry in entries) {
      final entryCurrency = entry['currency_code'] as String? ?? 'USD';

      for (var line in entry['journal_details']) {
        final accountId = line['account_id'];
        double debit = (line['debit'] ?? 0).toDouble();
        double credit = (line['credit'] ?? 0).toDouble();
        final account = line['account'];
        final normalBalance = account['normal_balance'];

        final accountType = account['account_type'];
        if (!includeRevenueAndExpense &&
            (accountType == 'revenue' || accountType == 'expense')) {
          continue;
        }

        if (targetCurrencyCode != null && entryCurrency != targetCurrencyCode) {
          final rate = await _exchangeRateService.getExchangeRateValue(
            fromCurrencyCode: entryCurrency,
            toCurrencyCode: targetCurrencyCode,
            companyId: companyId,
          );
          if (rate != null && rate > 0) {
            debit *= rate;
            credit *= rate;
          }
        }

        if (!balances.containsKey(accountId)) {
          balances[accountId] = AccountBalance(
            accountId: accountId,
            accountCode: account['code'],
            accountName: account['name_ar'],
            accountType: accountType,
            normalBalance: normalBalance,
            balance: 0,
            currencyCode: targetCurrencyCode ?? entryCurrency,
          );
        }

        double delta = 0;
        if (normalBalance == 'debit') {
          delta = debit - credit;
        } else {
          delta = credit - debit;
        }

        balances[accountId]!.balance += delta;
      }
    }

    if (kDebugMode) {
      print(
          '📊 Total accounts: ${accounts.length}, Accounts with balance: ${balances.length}');
    }

    return balances.values.toList();
  }

  // ============================================================
  // 💰 إنشاء أرصدة افتتاحية للفترة الجديدة
  // ============================================================
  Future<Map<String, dynamic>> createOpeningBalancesForPeriod({
    required String companyId,
    required String periodId,
    required String fromPeriodId,
    required String createdBy,
    String? currencyCode,
    String? cashBoxId,
  }) async {
    try {
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) {
          return {'success': false, 'error': 'tr_local_826757'.tr()};
        }
      }

      final fromPeriod = await _periodService.getPeriodById(fromPeriodId);
      if (fromPeriod == null) {
        return {'success': false, 'error': 'tr_local_e3cc00'.tr()};
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'USD';
      final targetCurrency = currencyCode ?? baseCurrencyCode;

      final closingBalances = await _calculateBalancesFromEntries(
        companyId: companyId,
        startDate: fromPeriod.startDate,
        endDate: fromPeriod.endDate,
        includeRevenueAndExpense: false,
        targetCurrencyCode: targetCurrency,
      );

      if (closingBalances.isEmpty) {
        return {
          'success': true,
          'message': 'tr_local_9c1aa3'.tr(),
          'entriesCount': 0,
          'currencyCode': targetCurrency
        };
      }

      final openingBalances = closingBalances
          .where((b) => b.balance.abs() > 0.001)
          .map((balance) => OpeningBalance(
                accountId: balance.accountId,
                amount: balance.balance.abs(),
                type: balance.balance >= 0 ? 'DEBIT' : 'CREDIT',
                description: 'رصيد افتتاحي من الفترة ${fromPeriod.periodName}',
                currencyCode: targetCurrency,
              ))
          .toList();

      if (openingBalances.isEmpty) {
        return {
          'success': true,
          'message': 'tr_local_9b7b09'.tr(),
          'entriesCount': 0,
          'currencyCode': targetCurrency
        };
      }

      final result = await createOpeningEntry(
        companyId: companyId,
        periodId: periodId,
        balances: openingBalances,
        createdBy: createdBy,
        description: 'أرصدة افتتاحية من الفترة ${fromPeriod.periodName}',
        currencyCode: targetCurrency,
        cashBoxId: cashBoxId,
        isCarryForward: true, // 🛡️ تفعيل صمام الأمان
      );

      if (!result.success) {
        return {'success': false, 'error': result.errorMessage};
      }

      return {
        'success': true,
        'message': 'tr_local_b8c86e'.tr(),
        'entryId': result.entryId,
        'entriesCount': openingBalances.length,
        'totalDebit': result.totalDebit,
        'totalCredit': result.totalCredit,
        'currencyCode': targetCurrency
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 📋 جلب الأرصدة الافتتاحية حسب الفترة (الآن تدعم جلب اسم الجهة)
  // ============================================================
  Future<List<OpeningBalanceEntry>> getOpeningEntries({
    required String companyId,
    required String periodId,
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              *,
              account:chart_of_accounts(*),
              party:parties(id, full_name) 
            ),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .eq('entry_type', 'OPENING')
          .eq('is_posted', true);

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);

      final response = await query.maybeSingle();
      if (response == null) return [];

      final entryCurrency = response['currency_code'] as String? ?? 'USD';
      final lines = response['journal_details'] as List? ?? [];
      final cashBox = response['cash_box'] as Map<String, dynamic>?;

      return lines
          .map((line) => OpeningBalanceEntry(
                accountId: line['account_id'],
                accountCode: line['account']['code'],
                accountName: line['account']['name_ar'],
                amount: (line['debit'] ?? 0).toDouble() +
                    (line['credit'] ?? 0).toDouble(),
                lineType: (line['debit'] ?? 0) > 0 ? 'debit' : 'credit',
                description: line['description'] ?? '',
                currencyCode: line['currency_code'] ?? entryCurrency,
                originalAmount: (line['original_amount'] as num?)?.toDouble(),
                originalCurrencyCode: line['original_currency_code'],
                exchangeRate: (line['exchange_rate'] as num?)?.toDouble(),
                cashBoxId: response['cash_box_id'] ?? cashBox?['id'],
                cashBoxName: cashBox?['name_ar'] ?? cashBox?['name'],
                partyId: line['party_id'], // ✅ استرجاع ID الجهة
                partyName: line['party']?['full_name'], // ✅ استرجاع اسم الجهة
              ))
          .toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching opening entries: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 التحقق من توازن الفترة
  // ============================================================
  Future<Map<String, dynamic>> checkPeriodBalance({
    required String companyId,
    required String periodId,
    String? cashBoxId,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        return {'balanced': false, 'error': 'tr_local_ad632b'.tr()};
      }

      var query = _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              debit,
              credit,
              currency_code,
              exchange_rate,
              original_amount,
              original_currency_code
            )
          ''')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .eq('is_posted', true)
          .neq('entry_type', 'CLOSING');

      if (cashBoxId != null) query = query.eq('cash_box_id', cashBoxId);

      final entries = await query;

      double totalDebit = 0;
      double totalCredit = 0;
      final Map<String, double> debitByCurrency = {};
      final Map<String, double> creditByCurrency = {};

      for (var entry in entries) {
        final entryCurrency = entry['currency_code'] as String? ?? 'USD';
        final details = entry['journal_details'] as List? ?? [];

        for (var line in details) {
          final lineCurrency =
              line['currency_code'] as String? ?? entryCurrency;
          final debit = (line['debit'] ?? 0).toDouble();
          final credit = (line['credit'] ?? 0).toDouble();

          totalDebit += debit;
          totalCredit += credit;

          debitByCurrency[lineCurrency] =
              (debitByCurrency[lineCurrency] ?? 0) + debit;
          creditByCurrency[lineCurrency] =
              (creditByCurrency[lineCurrency] ?? 0) + credit;
        }
      }

      final isBalanced = (totalDebit - totalCredit).abs() < 0.01;

      return {
        'balanced': isBalanced,
        'totalDebit': totalDebit,
        'totalCredit': totalCredit,
        'difference': (totalDebit - totalCredit).abs(),
        'periodId': periodId,
        'periodName': period.periodName,
        'entriesCount': entries.length,
        'debitByCurrency': debitByCurrency,
        'creditByCurrency': creditByCurrency,
        'currencies':
            {...debitByCurrency.keys, ...creditByCurrency.keys}.toList(),
        'cashBoxId': cashBoxId,
      };
    } catch (e) {
      return {'balanced': false, 'error': e.toString()};
    }
  }
}

// ============================================================
// 📦 النماذج
// ============================================================

class OpeningBalance {
  final String accountId;
  final double amount;
  final String type; // 'DEBIT', 'CREDIT'
  final String? description;
  final String? currencyCode;

  // ✅ الحقول الجديدة لربط العملاء والموردين
  final String? partyId;
  final String? partyType; // 'customer' or 'supplier'

  OpeningBalance({
    required this.accountId,
    required this.amount,
    required this.type,
    this.description,
    this.currencyCode,
    this.partyId,
    this.partyType,
  });
}

class OpeningBalanceEntry {
  final String accountId;
  final String accountCode;
  final String accountName;
  final double amount;
  final String lineType; // 'debit', 'credit'
  final String description;
  final String? currencyCode;
  final double? originalAmount;
  final String? originalCurrencyCode;
  final double? exchangeRate;
  final String? cashBoxId;
  final String? cashBoxName;

  // ✅ الحقول الجديدة للاسترجاع
  final String? partyId;
  final String? partyName;

  OpeningBalanceEntry({
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    required this.amount,
    required this.lineType,
    required this.description,
    this.currencyCode,
    this.originalAmount,
    this.originalCurrencyCode,
    this.exchangeRate,
    this.cashBoxId,
    this.cashBoxName,
    this.partyId,
    this.partyName,
  });

  String get formattedAmount => amount.toStringAsFixed(2);
  String get typeName => lineType == 'debit' ? 'مدين' : 'دائن';
  String get displayCurrency => currencyCode ?? 'USD';

  String get displayOriginalAmount {
    if (originalAmount != null && originalCurrencyCode != null) {
      return '${originalAmount!.toStringAsFixed(2)} $originalCurrencyCode';
    }
    return formattedAmount;
  }

  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;
  String get displayCashBoxName => cashBoxName ?? 'not_specified'.tr();

  bool get hasParty => partyId != null && partyId!.isNotEmpty;
  String get displayPartyName => partyName ?? 'tr_local_71e70d'.tr();
}

class OpeningBalanceResult {
  final bool success;
  final String? message;
  final String? errorMessage;
  final String? entryId;
  final double? totalDebit;
  final double? totalCredit;
  final String? currencyCode;

  OpeningBalanceResult._({
    required this.success,
    this.message,
    this.errorMessage,
    this.entryId,
    this.totalDebit,
    this.totalCredit,
    this.currencyCode,
  });

  factory OpeningBalanceResult.success({
    required String message,
    required String entryId,
    required double totalDebit,
    required double totalCredit,
    String? currencyCode,
  }) {
    return OpeningBalanceResult._(
      success: true,
      message: message,
      entryId: entryId,
      totalDebit: totalDebit,
      totalCredit: totalCredit,
      currencyCode: currencyCode,
    );
  }

  factory OpeningBalanceResult.error(String errorMessage) {
    return OpeningBalanceResult._(
      success: false,
      errorMessage: errorMessage,
    );
  }
}

class CarryForwardResult {
  final bool success;
  final String? message;
  final String? errorMessage;
  final String? entryId;
  final int? totalAccounts;
  final String? currencyCode;

  CarryForwardResult._({
    required this.success,
    this.message,
    this.errorMessage,
    this.entryId,
    this.totalAccounts,
    this.currencyCode,
  });

  factory CarryForwardResult.success({
    required String message,
    required String entryId,
    required int totalAccounts,
    String? currencyCode,
  }) {
    return CarryForwardResult._(
      success: true,
      message: message,
      entryId: entryId,
      totalAccounts: totalAccounts,
      currencyCode: currencyCode,
    );
  }

  factory CarryForwardResult.error(String errorMessage) {
    return CarryForwardResult._(
      success: false,
      errorMessage: errorMessage,
    );
  }
}

class AccountBalance {
  final String accountId;
  final String accountCode;
  final String accountName;
  final String accountType;
  final String normalBalance;
  double balance;
  final String? currencyCode;

  AccountBalance({
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    required this.accountType,
    required this.normalBalance,
    required this.balance,
    this.currencyCode,
  });
}
