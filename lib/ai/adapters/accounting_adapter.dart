// lib/ai/adapters/accounting_adapter.dart

import '../../services/accounting_service.dart';
import '../../models/ledger_entry.dart';
import '../../models/account_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة المحاسبة
class AccountingAdapter {
  final AccountingService _accountingService;

  AccountingAdapter({
    AccountingService? accountingService,
  }) : _accountingService = accountingService ?? AccountingService();

  // ============================================================
  // 🧾 إنشاء حساب في شجرة الحسابات
  // ============================================================
  Future<Map<String, dynamic>> createAccount(
    Map<String, dynamic> params,
  ) async {
    try {
      final companyId = params['companyId'] as String?;
      final code = (params['code'] as String?)?.trim();
      final name = (params['name'] as String?)?.trim();
      final type = (params['type'] as String?)?.trim();
      if (companyId == null ||
          companyId.isEmpty ||
          code == null ||
          code.isEmpty ||
          name == null ||
          name.isEmpty ||
          type == null ||
          !AccountModel.accountTypes.contains(type)) {
        return {
          'success': false,
          'message': 'بيانات الحساب غير مكتملة أو نوع الحساب غير صالح.',
        };
      }

      final parentId = params['parentId'] as String?;
      if (parentId != null && parentId.isNotEmpty) {
        final parent = await _accountingService.getAccountById(parentId);
        if (parent == null ||
            parent.companyId != companyId ||
            !parent.isParent ||
            parent.type != type) {
          return {
            'success': false,
            'message':
                'الحساب الأب غير صالح أو لا ينتمي إلى الشركة أو نوع الحساب مختلف.',
          };
        }
      }

      final isContra = params['isContra'] as bool? ?? false;
      final defaultDebit = type == 'asset' || type == 'expense';
      final normalBalance = params['normalBalance'] as String? ??
          ((isContra ? !defaultDebit : defaultDebit) ? 'debit' : 'credit');
      if (normalBalance != 'debit' && normalBalance != 'credit') {
        return {
          'success': false,
          'message': 'طبيعة الحساب يجب أن تكون مدين أو دائن.',
        };
      }

      final now = DateTime.now();
      final account = AccountModel(
        code: code,
        name: name,
        nameAr: (params['nameAr'] as String?)?.trim().isNotEmpty == true
            ? (params['nameAr'] as String).trim()
            : name,
        type: type,
        parentId: parentId,
        companyId: companyId,
        userId: params['userId'] as String?,
        isParent: params['isParent'] as bool? ?? false,
        isContra: isContra,
        balance: 0,
        isActive: true,
        createdAt: now,
        updatedAt: now,
        normalBalance: normalBalance,
      );

      final created = await _accountingService.createAccount(account);
      if (created == null) {
        return {
          'success': false,
          'message': _accountingService.error ?? 'تعذر إنشاء الحساب.',
        };
      }

      return {
        'success': true,
        'message': 'تم إنشاء الحساب بنجاح.',
        'data': {
          'id': created.id,
          'code': created.code,
          'name': created.name,
          'nameAr': created.nameAr,
          'type': created.type,
          'parentId': created.parentId,
          'normalBalance': created.normalBalance,
          'isParent': created.isParent,
        },
        'command': 'create_account',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'تعذر إنشاء الحساب: $e',
      };
    }
  }

  // ============================================================
  // 📊 الميزانية العمومية
  // ============================================================
  Future<Map<String, dynamic>> getTrialBalance(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final asOfDate = params['asOfDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      final trialBalance = await _accountingService.getTrialBalance(
        companyId: companyId,
        asOfDate: asOfDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );

      double totalDebit = 0;
      double totalCredit = 0;

      for (final entry in trialBalance) {
        totalDebit += (entry['debit'] ?? 0).toDouble();
        totalCredit += (entry['credit'] ?? 0).toDouble();
      }

      return {
        'success': true,
        'message': 'tr_local_b5d749'.tr(),
        'data': {
          'totalEntries': trialBalance.length,
          'totalDebit': totalDebit,
          'totalCredit': totalCredit,
          'difference': (totalDebit - totalCredit).abs(),
          'isBalanced': (totalDebit - totalCredit).abs() < 0.01,
          'entries': trialBalance
              .map((entry) => ({
                    'accountCode': entry['account_code'],
                    'accountName': entry['account_name'],
                    'debit': entry['debit'],
                    'credit': entry['credit'],
                    'balance': (entry['debit'] ?? 0).toDouble() -
                        (entry['credit'] ?? 0).toDouble(),
                  }))
              .toList(),
        },
        'command': 'get_trial_balance',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب ميزان المراجعة: $e',
      };
    }
  }

  // ============================================================
  // 📊 قائمة الدخل
  // ============================================================
  Future<Map<String, dynamic>> getIncomeStatement(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final fromDate = params['fromDate'] as DateTime?;
      if (fromDate == null) {
        return {
          'success': false,
          'message': 'tr_local_0497e7'.tr(),
        };
      }

      final toDate = params['toDate'] as DateTime?;
      if (toDate == null) {
        return {
          'success': false,
          'message': 'tr_local_908111'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;

      // جلب إيرادات المبيعات
      final salesAccount = await _accountingService.getSalesAccount(companyId);
      double totalRevenue = 0;

      if (salesAccount != null) {
        totalRevenue = await _accountingService.getAccountBalance(
          accountId: salesAccount.id!,
          asOfDate: toDate,
          periodId: periodId,
        );
      }

      // جلب تكلفة البضاعة المباعة
      final cogsAccount = await _accountingService.getCOGSAccount(companyId);
      double totalCOGS = 0;

      if (cogsAccount != null) {
        totalCOGS = await _accountingService.getAccountBalance(
          accountId: cogsAccount.id!,
          asOfDate: toDate,
          periodId: periodId,
        );
      }

      final grossProfit = totalRevenue - totalCOGS;

      // ✅ جلب المصروفات التشغيلية - استخدام طريقة مختلفة
      double totalExpenses = 0;

      // ✅ محاولة جلب جميع الحسابات من نوع expense
      try {
        final allAccounts = await _accountingService.getAccounts(companyId);
        final expenseAccounts =
            allAccounts.where((a) => a.type == 'expense').toList();

        for (final account in expenseAccounts) {
          // استثناء تكلفة البضاعة المباعة (COGS) من المصروفات التشغيلية
          if (cogsAccount == null || account.id != cogsAccount.id) {
            final balance = await _accountingService.getAccountBalance(
              accountId: account.id!,
              asOfDate: toDate,
              periodId: periodId,
            );
            totalExpenses += balance;
          }
        }
      } catch (_) {
        // إذا فشل، نستخدم قيمة افتراضية
        totalExpenses = 0;
      }

      final netIncome = grossProfit - totalExpenses;

      return {
        'success': true,
        'message': 'tr_local_6e7177'.tr(),
        'data': {
          'period': {
            'from': fromDate.toString(),
            'to': toDate.toString(),
          },
          'revenue': {
            'sales': totalRevenue,
            'total': totalRevenue,
          },
          'costOfGoodsSold': totalCOGS,
          'grossProfit': grossProfit,
          'grossMargin':
              totalRevenue > 0 ? (grossProfit / totalRevenue * 100) : 0,
          'expenses': totalExpenses,
          'netIncome': netIncome,
          'netMargin': totalRevenue > 0 ? (netIncome / totalRevenue * 100) : 0,
          'periodId': periodId,
        },
        'command': 'get_income_statement',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب قائمة الدخل: $e',
      };
    }
  }

  // ============================================================
  // 📊 التدفقات النقدية
  // ============================================================
  Future<Map<String, dynamic>> getCashFlow(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final fromDate = params['fromDate'] as DateTime?;
      if (fromDate == null) {
        return {
          'success': false,
          'message': 'tr_local_0497e7'.tr(),
        };
      }

      final toDate = params['toDate'] as DateTime?;
      if (toDate == null) {
        return {
          'success': false,
          'message': 'tr_local_908111'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;

      // جلب أرصدة الصندوق والبنك
      final cashAccount = await _accountingService.getCashAccount(companyId);
      final bankAccount = await _accountingService.getBankAccount(companyId);

      double openingCash = 0;
      double closingCash = 0;

      if (cashAccount != null) {
        final cashOpening = await _accountingService.getAccountBalance(
          accountId: cashAccount.id!,
          asOfDate: fromDate,
          periodId: periodId,
        );
        final cashClosing = await _accountingService.getAccountBalance(
          accountId: cashAccount.id!,
          asOfDate: toDate,
          periodId: periodId,
        );
        openingCash += cashOpening;
        closingCash += cashClosing;
      }

      if (bankAccount != null) {
        final bankOpening = await _accountingService.getAccountBalance(
          accountId: bankAccount.id!,
          asOfDate: fromDate,
          periodId: periodId,
        );
        final bankClosing = await _accountingService.getAccountBalance(
          accountId: bankAccount.id!,
          asOfDate: toDate,
          periodId: periodId,
        );
        openingCash += bankOpening;
        closingCash += bankClosing;
      }

      final netChange = closingCash - openingCash;

      // ✅ الحصول على اسم الحساب للعرض
      final cashAccountName = cashAccount != null
          ? (cashAccount.nameAr.isNotEmpty
              ? cashAccount.nameAr
              : cashAccount.name)
          : null;
      final bankAccountName = bankAccount != null
          ? (bankAccount.nameAr.isNotEmpty
              ? bankAccount.nameAr
              : bankAccount.name)
          : null;

      return {
        'success': true,
        'message': 'tr_local_1b146f'.tr(),
        'data': {
          'period': {
            'from': fromDate.toString(),
            'to': toDate.toString(),
          },
          'openingBalance': openingCash,
          'closingBalance': closingCash,
          'netChange': netChange,
          'cashAccounts': {
            'cash': cashAccount != null
                ? {
                    'id': cashAccount.id,
                    'name': cashAccountName,
                    'opening': openingCash,
                    'closing': closingCash,
                  }
                : null,
            'bank': bankAccount != null
                ? {
                    'id': bankAccount.id,
                    'name': bankAccountName,
                    'opening': 0,
                    'closing': 0,
                  }
                : null,
          },
          'periodId': periodId,
        },
        'command': 'get_cash_flow',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب التدفقات النقدية: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب القيود المحاسبية
  // ============================================================
  Future<Map<String, dynamic>> getJournalEntries(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final limit = params['limit'] as int? ?? 50;

      final entries = await _accountingService.getJournalEntries(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        limit: limit,
      );

      // ✅ حساب الإجماليات من خلال استدعاء خدمة منفصلة
      // أو استخدام دالة مساعدة
      double totalDebit = 0;
      double totalCredit = 0;

      // ✅ محاولة جلب تفاصيل كل قيد
      for (final entry in entries) {
        try {
          // ✅ محاولة جلب تفاصيل القيد
          final completeEntry =
              await _accountingService.getCompleteJournalEntry(
            entry.id!,
          );
          if (completeEntry != null) {
            totalDebit += completeEntry.totalDebit;
            totalCredit += completeEntry.totalCredit;
          }
        } catch (_) {
          // إذا فشل، تخطي هذا القيد
        }
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${entries.length} قيد محاسبي',
        'data': {
          'count': entries.length,
          'totalDebit': totalDebit,
          'totalCredit': totalCredit,
          'entries': entries
              .map((entry) => ({
                    'id': entry.id,
                    'entryNumber': entry.displayNumber,
                    'date': entry.formattedDate,
                    'description': entry.description,
                    'reference': entry.reference,
                    'isPosted': entry.isPosted,
                    'periodId': entry.periodId,
                    'cashBoxId': entry.cashBoxId,
                    'currency': entry.currency,
                    'entryType': entry.entryType,
                  }))
              .toList(),
        },
        'command': 'get_journal_entries',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب القيود المحاسبية: $e',
      };
    }
  }

  // ============================================================
  // 💰 رصيد حساب محدد
  // ============================================================
  Future<Map<String, dynamic>> getAccountBalance(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final accountCode = params['accountCode'] as String?;
      if (accountCode == null || accountCode.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_224bbe'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;
      final asOfDate = params['asOfDate'] as DateTime?;
      final cashBoxId = params['cashBoxId'] as String?;
      final branchId = params['branchId'] as String?;
      final costCenterId = params['costCenterId'] as String?;

      final account =
          await _accountingService.getAccountByCode(companyId, accountCode);
      if (account == null) {
        return {
          'success': false,
          'message': '❌ الحساب غير موجود: $accountCode',
        };
      }

      final balance = await _accountingService.getAccountBalance(
        accountId: account.id!,
        asOfDate: asOfDate,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      // ✅ حساب isDebitNature يدوياً
      final isDebitNature = account.isDebitNormal;

      // ✅ الحصول على اسم الحساب للعرض
      final accountName =
          account.nameAr.isNotEmpty ? account.nameAr : account.name;

      return {
        'success': true,
        'message': 'tr_local_142664'.tr(),
        'data': {
          'accountCode': account.code,
          'accountName': accountName,
          'accountType': account.type,
          'balance': balance,
          'isDebit': isDebitNature,
          'formattedBalance':
              '${balance.toStringAsFixed(2)} ${isDebitNature ? 'مدين' : '_pdf_fragment_0127'.tr()}',
          'periodId': periodId,
        },
        'command': 'get_account_balance',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب رصيد الحساب: $e',
      };
    }
  }

  // ============================================================
  // 📊 لوحة التحكم المالية
  // ============================================================
  Future<Map<String, dynamic>> getDashboardSummary(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;

      final summary = await _accountingService.getDashboardSummary(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );

      return {
        'success': true,
        'message': 'tr_local_8466c0'.tr(),
        'data': summary,
        'command': 'get_dashboard_summary',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب ملخص لوحة التحكم: $e',
      };
    }
  }

  // ============================================================
  // 📊 الأستاذ العام لحساب
  // ============================================================
  Future<Map<String, dynamic>> getAccountLedger(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final accountCode = params['accountCode'] as String?;
      if (accountCode == null || accountCode.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_224bbe'.tr(),
        };
      }

      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final branchId = params['branchId'] as String?;
      final costCenterId = params['costCenterId'] as String?;

      final account =
          await _accountingService.getAccountByCode(companyId, accountCode);
      if (account == null) {
        return {
          'success': false,
          'message': '❌ الحساب غير موجود: $accountCode',
        };
      }

      final ledger = await _accountingService.getAccountLedger(
        accountId: account.id!,
        startDate: fromDate,
        endDate: toDate,
        periodId: periodId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      // ✅ الحصول على اسم الحساب للعرض
      final accountName =
          account.nameAr.isNotEmpty ? account.nameAr : account.name;

      // استبعاد صف الرصيد الافتتاحي من إجماليات حركات الفترة.
      final periodEntries = ledger.periodEntries;
      final totalDebit =
          periodEntries.fold<double>(0, (sum, entry) => sum + entry.debit);
      final totalCredit =
          periodEntries.fold<double>(0, (sum, entry) => sum + entry.credit);

      return {
        'success': true,
        'message': '✅ تم جلب ${periodEntries.length} حركة للحساب',
        'data': {
          'accountCode': account.code,
          'accountName': accountName,
          'accountType': account.type,
          'totalEntries': periodEntries.length,
          'totalDebit': totalDebit,
          'totalCredit': totalCredit,
          'openingBalance': ledger.openingBalance,
          'closingBalance':
              ledger.isNotEmpty ? ledger.last.balance : ledger.openingBalance,
          'entries': ledger
              .map((entry) => ({
                    'date': entry.date.toString(),
                    'description': entry.description,
                    'reference': entry.reference,
                    'debit': entry.debit,
                    'credit': entry.credit,
                    'balance': entry.balance,
                  }))
              .toList(),
        },
        'command': 'get_account_ledger',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الأستاذ: $e',
      };
    }
  }
}
