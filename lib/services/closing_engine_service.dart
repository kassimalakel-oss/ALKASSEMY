import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/period_service.dart';
import '../services/accounting_service.dart';
import '../../models/journal_entry_model.dart';
import '../../models/journal_detail_model.dart';

import 'package:easy_localization/easy_localization.dart';
class ClosingEngineService {
  final SupabaseClient _supabase = Supabase.instance.client;
  final AccountingService _accountingService = AccountingService();
  final PeriodService _periodService = PeriodService();

  // ============================================================
  // 🔥 تنفيذ الإقفال المالي الكامل
  // ============================================================
  Future<ClosingResult> executeFullClosing({
    required String companyId,
    required String periodId,
    required String executedBy,
    bool dryRun = false,
  }) async {
    try {
      // 1️⃣ التحقق من الفترة
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        return ClosingResult.error('tr_local_ad632b'.tr());
      }

      if (period.isClosed) {
        return ClosingResult.error('tr_local_51800f'.tr());
      }

      // 2️⃣ جلب الحسابات النظامية أو إنشاؤها
      final systemAccounts = await _ensureSystemAccounts(companyId);
      if (systemAccounts['RETAINED_EARNINGS'] == null) {
        return ClosingResult.error('tr_local_fa8df1'.tr());
      }
      if (systemAccounts['INCOME_SUMMARY'] == null) {
        return ClosingResult.error('tr_local_651dc1'.tr());
      }

      // 3️⃣ بدء عملية الإقفال
      if (!dryRun) {
        await _updatePeriodStatus(periodId, 'CLOSING');
      }

      List<ClosingOperation> operations = [];
      List<JournalEntryModel> closingEntries = [];

      // 📝 الخطوة 1: إقفال حسابات الإيرادات
      if (kDebugMode) print('🔄 1. إقفال الإيرادات...');
      final revenueResult = await _closeRevenueAccounts(
        companyId: companyId,
        periodId: periodId,
        systemAccounts: systemAccounts,
        executedBy: executedBy,
        dryRun: dryRun,
      );

      if (!revenueResult.success) {
        throw Exception('فشل إقفال الإيرادات: ${revenueResult.errorMessage}');
      }
      operations.addAll(revenueResult.operations!);
      closingEntries.addAll(revenueResult.entries!);

      // 📝 الخطوة 2: إقفال حسابات المصروفات
      if (kDebugMode) print('🔄 2. إقفال المصروفات...');
      final expenseResult = await _closeExpenseAccounts(
        companyId: companyId,
        periodId: periodId,
        systemAccounts: systemAccounts,
        executedBy: executedBy,
        dryRun: dryRun,
      );

      if (!expenseResult.success) {
        throw Exception('فشل إقفال المصروفات: ${expenseResult.errorMessage}');
      }
      operations.addAll(expenseResult.operations!);
      closingEntries.addAll(expenseResult.entries!);

      // 📝 الخطوة 3: حساب صافي الربح/الخسارة
      if (kDebugMode) print('🔄 3. حساب صافي الربح/الخسارة...');
      final incomeSummaryResult = await _closeIncomeSummary(
        companyId: companyId,
        periodId: periodId,
        systemAccounts: systemAccounts,
        executedBy: executedBy,
        dryRun: dryRun,
      );

      if (!incomeSummaryResult.success) {
        throw Exception(
            'فشل حساب صافي الربح: ${incomeSummaryResult.errorMessage}');
      }
      operations.addAll(incomeSummaryResult.operations!);
      closingEntries.addAll(incomeSummaryResult.entries!);

      // 📝 الخطوة 4: ترحيل الأرباح إلى الأرباح المرحلة
      if (kDebugMode) print('🔄 4. ترحيل الأرباح المرحلة...');
      final retainedEarningsResult = await _closeToRetainedEarnings(
        companyId: companyId,
        periodId: periodId,
        systemAccounts: systemAccounts,
        executedBy: executedBy,
        dryRun: dryRun,
      );

      if (!retainedEarningsResult.success) {
        throw Exception(
            'فشل ترحيل الأرباح المرحلة: ${retainedEarningsResult.errorMessage}');
      }
      operations.addAll(retainedEarningsResult.operations!);
      closingEntries.addAll(retainedEarningsResult.entries!);

      // 4️⃣ إتمام الإقفال
      if (!dryRun) {
        await _completeClosing(
          periodId: periodId,
          operations: operations,
          executedBy: executedBy,
        );
      }

      return ClosingResult.success(
        message: 'tr_local_c3174b'.tr(),
        operations: operations,
        closingEntries: closingEntries,
        netIncome: retainedEarningsResult.netIncome ?? 0,
        dryRun: dryRun,
      );
    } catch (e) {
      // 🔴 في حالة الفشل، إعادة الفترة إلى حالة OPEN
      if (!dryRun) {
        await _updatePeriodStatus(periodId, 'OPEN');
      }

      return ClosingResult.error('فشل عملية الإقفال: $e');
    }
  }

  // ============================================================
  // 📈 1. إقفال حسابات الإيرادات
  // ============================================================
  Future<ClosingStepResult> _closeRevenueAccounts({
    required String companyId,
    required String periodId,
    required Map<String, String> systemAccounts,
    required String executedBy,
    bool dryRun = false,
  }) async {
    // جلب جميع حسابات الإيرادات
    final revenueAccounts = await _supabase
        .from('chart_of_accounts')
        .select()
        .eq('company_id', companyId)
        .eq('type', 'revenue')
        .eq('is_active', true);

    if (revenueAccounts.isEmpty) {
      return ClosingStepResult.success(
        message: 'tr_local_96f171'.tr(),
        operations: [],
        entries: [],
      );
    }

    // حساب أرصدة الإيرادات
    List<AccountBalance> revenueBalances = [];
    for (var account in revenueAccounts) {
      final balance = await _getAccountBalance(
        companyId: companyId,
        periodId: periodId,
        accountId: account['id'],
      );

      if (balance != 0) {
        revenueBalances.add(AccountBalance(
          accountId: account['id'],
          accountCode: account['code'],
          accountName: account['name_ar'],
          balance: balance,
        ));
      }
    }

    if (revenueBalances.isEmpty) {
      return ClosingStepResult.success(
        message: 'tr_local_7634cd'.tr(),
        operations: [],
        entries: [],
      );
    }

    // إنشاء قيد إقفال الإيرادات
    final totalRevenue = revenueBalances.fold(0.0, (sum, b) => sum + b.balance);
    final details = <JournalDetailModel>[];

    // ✅ دائن حساب ملخص الدخل
    details.add(JournalDetailModel(
      entryId: '',
      accountId: systemAccounts['INCOME_SUMMARY']!,
      debit: 0,
      credit: totalRevenue,
      description: 'tr_local_f6dd68'.tr(),
    ));

    // ✅ مدين كل حساب إيراد على حدة
    for (var b in revenueBalances) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: b.accountId,
        debit: b.balance,
        credit: 0,
        description: 'إقفال حساب ${b.accountName}',
      ));
    }

    final operation = ClosingOperation(
      operationType: 'REVENUE_CLOSING',
      description:
          'إقفال ${revenueBalances.length} حسابات إيرادات بقيمة ${totalRevenue.toStringAsFixed(2)}',
      sequenceNumber: 1,
    );

    String? entryId;
    if (!dryRun) {
      // ترحيل القيد باستخدام AccountingService
      final result = await _accountingService.postJournalEntry(
        companyId: companyId,
        date: DateTime.now(),
        description: 'close_revenue_accounts'.tr(),
        reference: 'REV-CLOSE-${DateTime.now().millisecondsSinceEpoch}',
        createdBy: executedBy,
        details: details,
        entryType: 'CLOSING',
        periodId: periodId,
      );

      if (!result['success']) {
        return ClosingStepResult.error(result['error'] ?? 'فشل ترحيل القيد');
      }
      entryId = result['entry_id'];
      operation.journalEntryId = entryId;
    }

    return ClosingStepResult.success(
      message: 'tr_local_1e730c'.tr(),
      operations: [operation],
      entries: [],
    );
  }

  // ============================================================
  // 📉 2. إقفال حسابات المصروفات
  // ============================================================
  Future<ClosingStepResult> _closeExpenseAccounts({
    required String companyId,
    required String periodId,
    required Map<String, String> systemAccounts,
    required String executedBy,
    bool dryRun = false,
  }) async {
    // جلب جميع حسابات المصروفات
    final expenseAccounts = await _supabase
        .from('chart_of_accounts')
        .select()
        .eq('company_id', companyId)
        .eq('type', 'expense')
        .eq('is_active', true);

    if (expenseAccounts.isEmpty) {
      return ClosingStepResult.success(
        message: 'tr_local_6db515'.tr(),
        operations: [],
        entries: [],
      );
    }

    // حساب أرصدة المصروفات
    List<AccountBalance> expenseBalances = [];
    for (var account in expenseAccounts) {
      final balance = await _getAccountBalance(
        companyId: companyId,
        periodId: periodId,
        accountId: account['id'],
      );

      if (balance != 0) {
        expenseBalances.add(AccountBalance(
          accountId: account['id'],
          accountCode: account['code'],
          accountName: account['name_ar'],
          balance: balance,
        ));
      }
    }

    if (expenseBalances.isEmpty) {
      return ClosingStepResult.success(
        message: 'tr_local_b5b83b'.tr(),
        operations: [],
        entries: [],
      );
    }

    // إنشاء قيد إقفال المصروفات
    final totalExpenses =
        expenseBalances.fold(0.0, (sum, b) => sum + b.balance);
    final details = <JournalDetailModel>[];

    // ✅ مدين حساب ملخص الدخل
    details.add(JournalDetailModel(
      entryId: '',
      accountId: systemAccounts['INCOME_SUMMARY']!,
      debit: totalExpenses,
      credit: 0,
      description: 'tr_local_210ae1'.tr(),
    ));

    // ✅ دائن كل حساب مصروف على حدة
    for (var b in expenseBalances) {
      details.add(JournalDetailModel(
        entryId: '',
        accountId: b.accountId,
        debit: 0,
        credit: b.balance,
        description: 'إقفال حساب ${b.accountName}',
      ));
    }

    final operation = ClosingOperation(
      operationType: 'EXPENSE_CLOSING',
      description:
          'إقفال ${expenseBalances.length} حسابات مصروفات بقيمة ${totalExpenses.toStringAsFixed(2)}',
      sequenceNumber: 2,
    );

    String? entryId;
    if (!dryRun) {
      final result = await _accountingService.postJournalEntry(
        companyId: companyId,
        date: DateTime.now(),
        description: 'close_expense_accounts'.tr(),
        reference: 'EXP-CLOSE-${DateTime.now().millisecondsSinceEpoch}',
        createdBy: executedBy,
        details: details,
        entryType: 'CLOSING',
        periodId: periodId,
      );

      if (!result['success']) {
        return ClosingStepResult.error(result['error'] ?? 'فشل ترحيل القيد');
      }
      entryId = result['entry_id'];
      operation.journalEntryId = entryId;
    }

    return ClosingStepResult.success(
      message: 'tr_local_e1f0b9'.tr(),
      operations: [operation],
      entries: [],
    );
  }

  // ============================================================
  // 📊 3. حساب صافي الربح/الخسارة (Income Summary)
  // ============================================================
  Future<ClosingStepResult> _closeIncomeSummary({
    required String companyId,
    required String periodId,
    required Map<String, String> systemAccounts,
    required String executedBy,
    bool dryRun = false,
  }) async {
    // حساب رصيد حساب ملخص الدخل
    final incomeSummaryBalance = await _getAccountBalance(
      companyId: companyId,
      periodId: periodId,
      accountId: systemAccounts['INCOME_SUMMARY']!,
    );

    if (incomeSummaryBalance == 0) {
      return ClosingStepResult.success(
        message: 'tr_local_29c39d'.tr(),
        operations: [],
        entries: [],
        netIncome: 0,
      );
    }

    // تحديد نوع الربح/الخسارة
    final isProfit = incomeSummaryBalance > 0;
    final netIncome = incomeSummaryBalance.abs();

    // إنشاء قيد تحويل ملخص الدخل
    final details = <JournalDetailModel>[];

    if (isProfit) {
      // ✅ مدين ملخص الدخل
      details.add(JournalDetailModel(
        entryId: '',
        accountId: systemAccounts['INCOME_SUMMARY']!,
        debit: netIncome,
        credit: 0,
        description: 'tr_local_b72505'.tr(),
      ));
      // ✅ دائن الأرباح المرحلة
      details.add(JournalDetailModel(
        entryId: '',
        accountId: systemAccounts['RETAINED_EARNINGS']!,
        debit: 0,
        credit: netIncome,
        description: 'tr_local_bc41c7'.tr(),
      ));
    } else {
      // ✅ مدين الأرباح المرحلة (خسارة)
      details.add(JournalDetailModel(
        entryId: '',
        accountId: systemAccounts['RETAINED_EARNINGS']!,
        debit: netIncome,
        credit: 0,
        description: 'tr_local_20e871'.tr(),
      ));
      // ✅ دائن ملخص الدخل
      details.add(JournalDetailModel(
        entryId: '',
        accountId: systemAccounts['INCOME_SUMMARY']!,
        debit: 0,
        credit: netIncome,
        description: 'tr_local_650064'.tr(),
      ));
    }

    final operation = ClosingOperation(
      operationType: 'INCOME_SUMMARY',
      description:
          'تحويل صافي ${isProfit ? 'الربح' : 'tr_local_13faaa'.tr()} بقيمة ${netIncome.toStringAsFixed(2)}',
      sequenceNumber: 3,
    );

    String? entryId;
    if (!dryRun) {
      final result = await _accountingService.postJournalEntry(
        companyId: companyId,
        date: DateTime.now(),
        description: isProfit
            ? 'tr_local_eaef28'.tr()
            : 'tr_local_645320'.tr(),
        reference: 'INC-SUM-${DateTime.now().millisecondsSinceEpoch}',
        createdBy: executedBy,
        details: details,
        entryType: 'CLOSING',
        periodId: periodId,
      );

      if (!result['success']) {
        return ClosingStepResult.error(result['error'] ?? 'فشل ترحيل القيد');
      }
      entryId = result['entry_id'];
      operation.journalEntryId = entryId;
    }

    return ClosingStepResult.success(
      message: 'تم تحويل صافي ${isProfit ? 'الربح' : 'tr_local_13faaa'.tr()} بنجاح',
      operations: [operation],
      entries: [],
      netIncome: isProfit ? netIncome : -netIncome,
    );
  }

  // ============================================================
  // 💰 4. ترحيل الأرباح المرحلة (Retained Earnings)
  // ============================================================
  Future<ClosingStepResult> _closeToRetainedEarnings({
    required String companyId,
    required String periodId,
    required Map<String, String> systemAccounts,
    required String executedBy,
    bool dryRun = false,
  }) async {
    final operation = ClosingOperation(
      operationType: 'RETAINED_EARNINGS',
      description: 'tr_local_1403ce'.tr(),
      sequenceNumber: 4,
    );

    return ClosingStepResult.success(
      message: 'tr_local_db58cb'.tr(),
      operations: [operation],
      entries: [],
    );
  }

  // ============================================================
  // 🧮 حساب رصيد حساب معين من القيود
  // ============================================================
  Future<double> _getAccountBalance({
    required String companyId,
    required String periodId,
    required String accountId,
  }) async {
    final period = await _periodService.getPeriodById(periodId);
    if (period == null) return 0;

    // جلب جميع القيود في الفترة لهذا الحساب
    final entries = await _supabase
        .from('journal_entries')
        .select('''
          journal_details!inner (
            debit,
            credit
          )
        ''')
        .eq('company_id', companyId)
        .eq('period_id', periodId)
        .eq('is_posted', true)
        .eq('journal_details.account_id', accountId)
        .neq('entry_type', 'CLOSING');

    double balance = 0;

    // معرفة طبيعة الحساب
    final account = await _supabase
        .from('chart_of_accounts')
        .select('normal_balance')
        .eq('id', accountId)
        .maybeSingle();

    final normalBalance = account?['normal_balance'] ?? 'debit';

    for (var entry in entries) {
      final details = entry['journal_details'] as List? ?? [];
      for (var line in details) {
        final debit = (line['debit'] ?? 0).toDouble();
        final credit = (line['credit'] ?? 0).toDouble();

        if (normalBalance == 'debit') {
          balance += debit - credit;
        } else {
          balance += credit - debit;
        }
      }
    }

    return balance;
  }

  // ============================================================
  // 🔄 تحديث حالة الفترة
  // ============================================================
  Future<void> _updatePeriodStatus(String periodId, String status) async {
    // fiscal_periods has no workflow-status column. The only persisted
    // lifecycle flag is is_closed; CLOSING remains an in-process state.
    if (status == 'OPEN') {
      await _supabase.from('fiscal_periods').update({
        'is_closed': false,
      }).eq('id', periodId);
    }
  }

  // ============================================================
  // ✅ إتمام الإقفال
  // ============================================================
  Future<void> _completeClosing({
    required String periodId,
    required List<ClosingOperation> operations,
    required String executedBy,
  }) async {
    final now = DateTime.now();
    final update = <String, dynamic>{
      'is_closed': true,
      'closed_by': executedBy,
      'closed_at': now.toIso8601String(),
    };
    final closingEntryIds = operations
        .map((operation) => operation.journalEntryId)
        .whereType<String>()
        .toList();
    if (closingEntryIds.isNotEmpty) {
      update['closing_entry_id'] = closingEntryIds.last;
    }
    // The closing audit is represented by the posted CLOSING journal entries;
    // the production schema has no closing_operations table.
    await _supabase.from('fiscal_periods').update(update).eq('id', periodId);
  }

  // ============================================================
  // 📋 جلب الحسابات النظامية أو إنشاؤها تلقائياً
  // ============================================================
  Future<Map<String, String>> _ensureSystemAccounts(String companyId) async {
    Map<String, String> accounts = {};

    try {
      // ✅ محاولة جلب من system_accounts
      final response = await _supabase
          .from('system_accounts')
          .select()
          .eq('company_id', companyId);

      for (var row in response) {
        accounts[row['account_type']] = row['account_id'];
      }
    } catch (e) {
      if (kDebugMode) print('⚠️ system_accounts not found, creating...');
    }

    // ✅ إذا لم يتم العثور على RETAINED_EARNINGS
    if (accounts['RETAINED_EARNINGS'] == null) {
      final retained =
          await _accountingService.getAccountByCode(companyId, '3200');
      if (retained != null) {
        accounts['RETAINED_EARNINGS'] = retained.id!;
        await _saveSystemAccount(companyId, 'RETAINED_EARNINGS', retained.id!);
      } else {
        if (kDebugMode) print('⚠️ حساب الأرباح المرحلة (3200) غير موجود');
      }
    }

    // ✅ إذا لم يتم العثور على INCOME_SUMMARY
    if (accounts['INCOME_SUMMARY'] == null) {
      final incomeSummary =
          await _accountingService.getAccountByCode(companyId, '3500');
      if (incomeSummary != null) {
        accounts['INCOME_SUMMARY'] = incomeSummary.id!;
        await _saveSystemAccount(
            companyId, 'INCOME_SUMMARY', incomeSummary.id!);
      } else {
        if (kDebugMode) print('⚠️ حساب ملخص الدخل (3500) غير موجود');
      }
    }

    // ✅ إذا لم يتم العثور على CAPITAL
    if (accounts['CAPITAL'] == null) {
      final capital =
          await _accountingService.getAccountByCode(companyId, '3100');
      if (capital != null) {
        accounts['CAPITAL'] = capital.id!;
        await _saveSystemAccount(companyId, 'CAPITAL', capital.id!);
      }
    }

    return accounts;
  }

  // ============================================================
  // 💾 حفظ حساب نظامي (النسخة المعدلة)
  // ============================================================
  Future<void> _saveSystemAccount(
    String companyId,
    String accountType,
    String accountId,
  ) async {
    try {
      // ✅ التحقق من وجود السجل مسبقاً
      final existing = await _supabase
          .from('system_accounts')
          .select()
          .eq('company_id', companyId)
          .eq('account_type', accountType)
          .maybeSingle();

      if (existing != null) {
        // ✅ تحديث السجل الموجود
        await _supabase.from('system_accounts').update({
          'account_id': accountId,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', existing['id']);
        if (kDebugMode) print('✅ تم تحديث حساب $accountType');
      } else {
        // ✅ إدراج سجل جديد
        await _supabase.from('system_accounts').insert({
          'company_id': companyId,
          'account_type': accountType,
          'account_id': accountId,
          'is_mandatory': true,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        if (kDebugMode) print('✅ تم إضافة حساب $accountType');
      }
    } catch (e) {
      if (kDebugMode) print('⚠️ فشل حفظ حساب $accountType: $e');
    }
  }
}

// ============================================================
// 📦 النماذج
// ============================================================

class ClosingOperation {
  String operationType;
  String description;
  int sequenceNumber;
  String? journalEntryId;

  ClosingOperation({
    required this.operationType,
    required this.description,
    required this.sequenceNumber,
    this.journalEntryId,
  });
}

class ClosingStepResult {
  final bool success;
  final String? message;
  final String? errorMessage;
  final List<ClosingOperation>? operations;
  final List<JournalEntryModel>? entries;
  final double? netIncome;

  ClosingStepResult._({
    required this.success,
    this.message,
    this.errorMessage,
    this.operations,
    this.entries,
    this.netIncome,
  });

  factory ClosingStepResult.success({
    required String message,
    List<ClosingOperation>? operations,
    List<JournalEntryModel>? entries,
    double? netIncome,
  }) {
    return ClosingStepResult._(
      success: true,
      message: message,
      operations: operations ?? [],
      entries: entries ?? [],
      netIncome: netIncome,
    );
  }

  factory ClosingStepResult.error(String errorMessage) {
    return ClosingStepResult._(
      success: false,
      errorMessage: errorMessage,
    );
  }
}

class ClosingResult {
  final bool success;
  final String? message;
  final String? errorMessage;
  final List<ClosingOperation>? operations;
  final List<JournalEntryModel>? closingEntries;
  final double? netIncome;
  final bool dryRun;

  ClosingResult._({
    required this.success,
    this.message,
    this.errorMessage,
    this.operations,
    this.closingEntries,
    this.netIncome,
    this.dryRun = false,
  });

  factory ClosingResult.success({
    required String message,
    required List<ClosingOperation> operations,
    required List<JournalEntryModel> closingEntries,
    required double netIncome,
    bool dryRun = false,
  }) {
    return ClosingResult._(
      success: true,
      message: message,
      operations: operations,
      closingEntries: closingEntries,
      netIncome: netIncome,
      dryRun: dryRun,
    );
  }

  factory ClosingResult.error(String errorMessage) {
    return ClosingResult._(
      success: false,
      errorMessage: errorMessage,
    );
  }
}

class AccountBalance {
  final String accountId;
  final String accountCode;
  final String accountName;
  final double balance;

  AccountBalance({
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    required this.balance,
  });
}
