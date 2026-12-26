// lib/services/employee_account_service.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/account_model.dart';
import '../models/employee_model.dart';

import 'package:easy_localization/easy_localization.dart';
class EmployeeAccountService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  // ============================================================
  // 🆕 إنشاء حسابات فرعية للموظف في شجرة الحسابات
  // ============================================================
  Future<Map<String, dynamic>> createEmployeeAccounts({
    required String companyId,
    required EmployeeModel employee,
  }) async {
    try {
      _isLoading = true;
      notifyListeners();

      // 1. البحث عن الحسابات الرئيسية
      final salaryParent = await _findOrCreateSalaryParent(companyId);
      final advanceParent = await _findOrCreateAdvanceParent(companyId);
      final payableParent = await _findOrCreatePayableParent(companyId);

      if (salaryParent == null ||
          advanceParent == null ||
          payableParent == null) {
        _isLoading = false;
        notifyListeners();
        return {'success': false, 'error': 'tr_local_feeac9'.tr()};
      }

      final employeeCode = employee.code;
      final employeeName = '${employee.firstName} ${employee.lastName}';

      // 2. إنشاء حساب الراتب للموظف
      final salaryAccount = await _createSubAccount(
        parentAccount: salaryParent,
        code: '${salaryParent.code}$employeeCode',
        name: 'Salary - $employeeName',
        nameAr: 'راتب - $employeeName',
        type: 'expense',
        companyId: companyId,
      );

      if (salaryAccount == null) {
        _isLoading = false;
        notifyListeners();
        return {'success': false, 'error': 'tr_local_2768f7'.tr()};
      }

      // 3. إنشاء حساب السلف للموظف
      final advanceAccount = await _createSubAccount(
        parentAccount: advanceParent,
        code: '${advanceParent.code}$employeeCode',
        name: 'Advance - $employeeName',
        nameAr: 'سلف - $employeeName',
        type: 'asset',
        companyId: companyId,
      );

      if (advanceAccount == null) {
        _isLoading = false;
        notifyListeners();
        return {'success': false, 'error': 'tr_local_eab80b'.tr()};
      }

      // 4. إنشاء حساب المستحقات للموظف
      final payableAccount = await _createSubAccount(
        parentAccount: payableParent,
        code: '${payableParent.code}$employeeCode',
        name: 'Payable - $employeeName',
        nameAr: 'مستحقات - $employeeName',
        type: 'liability',
        companyId: companyId,
      );

      if (payableAccount == null) {
        _isLoading = false;
        notifyListeners();
        return {'success': false, 'error': 'tr_local_bc4ade'.tr()};
      }

      // 5. تحديث الموظف بالحسابات الجديدة
      await _supabase.from(SupabaseConfig.tableEmployees).update({
        'salary_account_id': salaryAccount.id,
        'advance_account_id': advanceAccount.id,
        'payable_account_id': payableAccount.id,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', employee.id!);

      _isLoading = false;
      notifyListeners();

      return {
        'success': true,
        'salary_account': salaryAccount,
        'advance_account': advanceAccount,
        'payable_account': payableAccount,
      };
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 🔍 البحث عن الحسابات الرئيسية أو إنشائها
  // ============================================================
  Future<AccountModel?> _findOrCreateSalaryParent(String companyId) async {
    var account = await _findAccountByCode(companyId, '5110');
    if (account != null) return account;

    final parent = await _findAccountByCode(companyId, '5100');
    if (parent == null) return null;

    return await _createSubAccount(
      parentAccount: parent,
      code: '5110',
      name: 'Employee Salaries',
      nameAr: 'tr_local_55d7f3'.tr(),
      type: 'expense',
      companyId: companyId,
    );
  }

  Future<AccountModel?> _findOrCreateAdvanceParent(String companyId) async {
    var account = await _findAccountByCode(companyId, '1310');
    if (account != null) return account;

    final parent = await _findAccountByCode(companyId, '1300');
    if (parent == null) return null;

    return await _createSubAccount(
      parentAccount: parent,
      code: '1310',
      name: 'Employee Advances',
      nameAr: 'tr_local_a22531'.tr(),
      type: 'asset',
      companyId: companyId,
    );
  }

  Future<AccountModel?> _findOrCreatePayableParent(String companyId) async {
    return await _findAccountByCode(companyId, '2130');
  }

  // ============================================================
  // 🔧 دوال مساعدة
  // ============================================================
  Future<AccountModel?> _findAccountByCode(
      String companyId, String code) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .select()
          .eq('company_id', companyId)
          .eq('code', code)
          .maybeSingle();

      if (response == null) return null;
      return AccountModel.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  Future<AccountModel?> _createSubAccount({
    required AccountModel parentAccount,
    required String code,
    required String name,
    required String nameAr,
    required String type,
    required String companyId,
  }) async {
    try {
      final existing = await _findAccountByCode(companyId, code);
      if (existing != null) return existing;

      final account = AccountModel(
        code: code,
        name: name,
        nameAr: nameAr,
        type: type,
        parentId: parentAccount.id,
        companyId: companyId,
        isParent: false,
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final response = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .insert(account.toJson())
          .select()
          .single();

      return AccountModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ _createSubAccount($code): $e');
      return null;
    }
  }

  // ============================================================
  // 📊 كشف حساب موظف
  // ============================================================
  Future<Map<String, dynamic>> getEmployeeAccountStatement({
    required String employeeId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .select(
              'id, code, first_name, last_name, salary_account_id, advance_account_id, payable_account_id')
          .eq('id', employeeId)
          .maybeSingle();

      if (response == null) {
        return {'error': 'tr_local_d2307c'.tr()};
      }

      final employee = response;

      double totalSalaries = 0.0;
      double totalAdvances = 0.0;
      double totalPaid = 0.0;
      List<Map<String, dynamic>> salaryTransactions = [];
      List<Map<String, dynamic>> advanceTransactions = [];

      // جلب حركات حساب الراتب
      if (employee['salary_account_id'] != null) {
        salaryTransactions = await _getAccountTransactions(
          employee['salary_account_id'] as String,
          startDate,
          endDate,
        );

        totalSalaries = salaryTransactions.fold<double>(
          0.0,
          (sum, t) => sum + ((t['debit'] as num?)?.toDouble() ?? 0),
        );
      }

      // جلب حركات حساب السلف
      if (employee['advance_account_id'] != null) {
        advanceTransactions = await _getAccountTransactions(
          employee['advance_account_id'] as String,
          startDate,
          endDate,
        );

        totalAdvances = advanceTransactions.fold<double>(
          0.0,
          (sum, t) =>
              sum +
              ((t['debit'] as num?)?.toDouble() ?? 0) -
              ((t['credit'] as num?)?.toDouble() ?? 0),
        );
      }

      // جلب حركات حساب المستحقات
      if (employee['payable_account_id'] != null) {
        final payableTransactions = await _getAccountTransactions(
          employee['payable_account_id'] as String,
          startDate,
          endDate,
        );

        totalPaid = payableTransactions.fold<double>(
          0.0,
          (sum, t) => sum + ((t['debit'] as num?)?.toDouble() ?? 0),
        );
      }

      final netBalance = totalSalaries - totalPaid;

      return {
        'employee': employee,
        'salary_transactions': salaryTransactions,
        'advance_transactions': advanceTransactions,
        'total_salaries': totalSalaries,
        'total_advances': totalAdvances,
        'total_paid': totalPaid,
        'net_balance': netBalance,
      };
    } catch (e) {
      debugPrint('❌ getEmployeeAccountStatement: $e');
      return {'error': e.toString()};
    }
  }

  // ============================================================
  // 🔧 جلب حركات حساب معين
  // ============================================================
  Future<List<Map<String, dynamic>>> _getAccountTransactions(
    String accountId,
    DateTime? startDate,
    DateTime? endDate,
  ) async {
    try {
      // 🔧 استخدام dynamic لتجنب مشكلة توافق الأنواع
      dynamic query = _supabase
          .from(SupabaseConfig.tableJournalDetails)
          .select('*, journal_entries!inner(date, description, entry_number)')
          .eq('account_id', accountId);

      // تطبيق فلتر التاريخ إذا كان موجوداً
      if (startDate != null) {
        query = query.filter(
          'journal_entries.date',
          'gte',
          startDate.toIso8601String().split('T')[0],
        );
      }
      if (endDate != null) {
        query = query.filter(
          'journal_entries.date',
          'lte',
          endDate.toIso8601String().split('T')[0],
        );
      }

      // ترتيب حسب تاريخ الإنشاء
      query = query.order('created_at', ascending: true);

      final response = await query;

      if (response == null || (response as List).isEmpty) {
        return [];
      }

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('❌ _getAccountTransactions($accountId): $e');
      return [];
    }
  }

  // ============================================================
  // 📊 جلب رصيد حساب معين
  // ============================================================
  Future<double> getAccountBalance({
    required String accountId,
    DateTime? asOfDate,
  }) async {
    try {
      if (asOfDate == null) {
        final result = await _supabase.rpc('get_account_balance', params: {
          'p_account_id': accountId,
          'p_as_of_date': null,
        });
        return (result ?? 0).toDouble();
      }

      final transactions = await _getAccountTransactions(
        accountId,
        null,
        asOfDate,
      );

      double balance = 0.0;
      for (var t in transactions) {
        balance += ((t['debit'] as num?)?.toDouble() ?? 0);
        balance -= ((t['credit'] as num?)?.toDouble() ?? 0);
      }

      return balance;
    } catch (e) {
      debugPrint('❌ getAccountBalance: $e');
      return 0.0;
    }
  }

}
