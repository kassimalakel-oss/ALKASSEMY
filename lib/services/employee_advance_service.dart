// lib/services/employee_advance_service.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/employee_advance_model.dart';
import '../models/journal_detail_model.dart';
import '../data/offline/offline_cache_repository.dart';
import 'accounting_service.dart';

import 'package:easy_localization/easy_localization.dart';
class EmployeeAdvanceService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final AccountingService _accountingService = AccountingService();

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String? error) {
    _error = error;
    if (error != null) debugPrint('❌ EmployeeAdvanceService: $error');
    notifyListeners();
  }

  // ============================================================
  // 🆕 إنشاء سلفة جديدة
  // ============================================================
  Future<Map<String, dynamic>> createAdvance({
    required String companyId,
    required String employeeId,
    required String type,
    required double amount,
    required String createdBy,
    String? description,
    int? installmentsCount,
    String? salesInvoiceId,
    String? employeeAdvanceAccountId, // حساب سلف الموظف في شجرة الحسابات
  }) async {
    try {
      _setLoading(true);

      // التحقق من وجود سلف سابقة غير مسددة
      final existingAdvances = await _supabase
          .from('employee_advances')
          .select()
          .eq('employee_id', employeeId)
          .inFilter('status', ['approved', 'partially_paid']).gt(
              'remaining_amount', 0);

      if ((existingAdvances as List).isNotEmpty) {
        final totalExisting = existingAdvances.fold<double>(
            0, (sum, a) => sum + (a['remaining_amount'] as num).toDouble());
        return {
          'success': false,
          'error':
              'يوجد سلف سابقة غير مسددة بقيمة: ${totalExisting.toStringAsFixed(2)}'
        };
      }

      // حساب القسط الشهري
      double installmentAmount = amount;
      if (installmentsCount != null && installmentsCount > 1) {
        installmentAmount = amount / installmentsCount;
      }

      // إنشاء السلفة
      final advance = EmployeeAdvanceModel(
        companyId: companyId,
        employeeId: employeeId,
        type: type,
        amount: amount,
        remainingAmount: amount,
        installmentsCount: installmentsCount,
        installmentAmount: installmentAmount,
        dueDate: DateTime.now().add(const Duration(days: 30)),
        status: type == 'purchase' ? 'approved' : 'pending',
        description: description,
        salesInvoiceId: salesInvoiceId,
        createdBy: createdBy,
      );

      final response = await _supabase
          .from('employee_advances')
          .insert(advance.toJson())
          .select()
          .single();

      final advanceId = response['id'];

      // إنشاء الأقساط
      if (installmentsCount != null && installmentsCount > 1) {
        await _createInstallments(advanceId, amount, installmentsCount);
      }

      // تسجيل القيد المحاسبي إذا كانت سلفة نقدية ومعتمدة
      if (type == 'advance' && employeeAdvanceAccountId != null) {
        await _recordAdvanceJournal(
          companyId: companyId,
          employeeId: employeeId,
          amount: amount,
          advanceId: advanceId,
          employeeAdvanceAccountId: employeeAdvanceAccountId,
          createdBy: createdBy,
        );
      }

      _setLoading(false);
      return {
        'success': true,
        'advance_id': advanceId,
        'data': EmployeeAdvanceModel.fromJson(response),
      };
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 💰 خصم السلف من الراتب أثناء الترحيل
  // ============================================================
  Future<Map<String, dynamic>> deductAdvanceFromSalary({
    required String employeeId,
    required double monthlySalary,
    required DateTime date,
    required String userId,
    String? employeeAdvanceAccountId,
  }) async {
    try {
      // جلب السلف المستحقة
      final pendingAdvances = await _supabase
          .from('employee_advances')
          .select()
          .eq('employee_id', employeeId)
          .inFilter('status', ['approved', 'partially_paid'])
          .gt('remaining_amount', 0)
          .order('created_at');

      if ((pendingAdvances as List).isEmpty) {
        return {'has_deductions': false, 'total_deduction': 0, 'details': []};
      }

      double totalDeduction = 0;
      List<Map<String, dynamic>> deductionDetails = [];
      double maxDeductionPercentage = 0.25; // الحد الأقصى 25% من الراتب
      double remainingAllowedDeduction = monthlySalary * maxDeductionPercentage;

      for (var advance in pendingAdvances as List) {
        if (remainingAllowedDeduction <= 0) break;

        final remainingAmount = (advance['remaining_amount'] as num).toDouble();
        double deductionAmount;

        if (advance['installment_amount'] != null) {
          deductionAmount = (advance['installment_amount'] as num).toDouble();
        } else {
          deductionAmount = remainingAmount;
        }

        // التقيد بالحد الأقصى
        deductionAmount = deductionAmount.clamp(0, remainingAllowedDeduction);
        deductionAmount = deductionAmount.clamp(0, remainingAmount);

        if (deductionAmount <= 0) continue;

        totalDeduction += deductionAmount;
        remainingAllowedDeduction -= deductionAmount;

        // تحديث السلفة
        final newRemaining = remainingAmount - deductionAmount;
        final newStatus = newRemaining <= 0 ? 'paid' : 'partially_paid';

        await _supabase.from('employee_advances').update({
          'remaining_amount': newRemaining,
          'status': newStatus,
          'is_accrued': true,
          'accrued_date': date.toIso8601String().split('T')[0],
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', advance['id']);

        // تحديث القسط
        if (advance['installments_count'] != null) {
          await _updateInstallment(advance['id'], date, deductionAmount);
        }

        deductionDetails.add({
          'advance_id': advance['id'],
          'type': advance['type'],
          'description': advance['description'],
          'total_amount': advance['amount'],
          'deduction_amount': deductionAmount,
          'remaining_after': newRemaining,
        });
      }

      return {
        'has_deductions': totalDeduction > 0,
        'total_deduction': totalDeduction,
        'details': deductionDetails,
      };
    } catch (e) {
      return {
        'has_deductions': false,
        'total_deduction': 0,
        'details': [],
        'error': e.toString()
      };
    }
  }

  // ============================================================
  // 📋 جلب سلف الموظف
  // ============================================================
  Future<List<EmployeeAdvanceModel>> getEmployeeAdvances(
      String employeeId) async {
    try {
      final response = await _supabase
          .from('employee_advances')
          .select()
          .eq('employee_id', employeeId)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => EmployeeAdvanceModel.fromJson(json))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Company-scoped employee advances for global search. The encrypted
  /// offline cache is isolated by the authenticated user and company.
  Future<List<EmployeeAdvanceModel>> getCompanyEmployeeAdvances(
    String companyId, {
    int limit = 500,
  }) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('employee_advances')
          .select()
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(limit);
      final rows = List<Map<String, dynamic>>.from(response);
      try {
        await cache.replaceScope(
          companyId: companyId,
          entityType: 'employee_advances',
          records: rows.where((row) => row['id'] != null).map((row) =>
            OfflineCacheRecord(
              companyId: companyId,
              entityType: 'employee_advances',
              entityId: row['id'].toString(),
              payload: row,
              fetchedAt: DateTime.now().toUtc(),
            )),
        );
      } catch (cacheError) {
        debugPrint('Unable to refresh encrypted employee advance cache: $cacheError');
      }
      return rows.map(EmployeeAdvanceModel.fromJson).toList();
    } catch (e) {
      debugPrint('Error fetching company employee advances: $e');
      try {
        final cached = await cache.getAll(
          companyId: companyId,
          entityType: 'employee_advances',
        );
        return cached.map((record) =>
          EmployeeAdvanceModel.fromJson(record.payload)).toList();
      } catch (cacheError) {
        debugPrint('Unable to read encrypted employee advance cache: $cacheError');
        return [];
      }
    }
  }

  // ============================================================
  // ✅ موافقة على سلفة
  // ============================================================
  Future<bool> approveAdvance({
    required String advanceId,
    required String approvedBy,
    String? employeeAdvanceAccountId,
  }) async {
    try {
      final advance = await _supabase
          .from('employee_advances')
          .select()
          .eq('id', advanceId)
          .single();

      await _supabase.from('employee_advances').update({
        'status': 'approved',
        'approved_by': approvedBy,
        'approved_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', advanceId);

      // تسجيل قيد محاسبي إذا كانت سلفة نقدية
      if (advance['type'] == 'advance' && employeeAdvanceAccountId != null) {
        await _recordAdvanceJournal(
          companyId: advance['company_id'],
          employeeId: advance['employee_id'],
          amount: (advance['amount'] as num).toDouble(),
          advanceId: advanceId,
          employeeAdvanceAccountId: employeeAdvanceAccountId,
          createdBy: approvedBy,
        );
      }

      notifyListeners();
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  // ============================================================
  // ❌ رفض سلفة
  // ============================================================
  Future<bool> rejectAdvance(String advanceId, String rejectedBy) async {
    try {
      await _supabase.from('employee_advances').update({
        'status': 'rejected',
        'approved_by': rejectedBy,
        'approved_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', advanceId);

      notifyListeners();
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  // ============================================================
  // 🏪 إنشاء فاتورة مشتريات للموظف
  // ============================================================
  Future<Map<String, dynamic>> createEmployeePurchase({
    required String companyId,
    required String employeeId,
    required double amount,
    required String createdBy,
    required String employeeAdvanceAccountId,
    String? description,
  }) async {
    try {
      // إنشاء فاتورة مبيعات للموظف
      final invoiceResponse = await _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .insert({
            'company_id': companyId,
            'customer_type': 'employee',
            'employee_id': employeeId,
            'total_amount': amount,
            'payment_type': 'credit',
            'status': 'pending',
            'notes': description ?? 'tr_local_6987cb'.tr(),
            'created_by': createdBy,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      // إنشاء سلفة نوع purchase
      return await createAdvance(
        companyId: companyId,
        employeeId: employeeId,
        type: 'purchase',
        amount: amount,
        createdBy: createdBy,
        description: 'مشتريات آجلة - فاتورة رقم: ${invoiceResponse['id']}',
        salesInvoiceId: invoiceResponse['id'],
      );
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 📊 إحصائيات سلف الموظفين
  // ============================================================
  Future<Map<String, dynamic>> getAdvancesStats(String companyId) async {
    try {
      final response = await _supabase
          .from('employee_advances')
          .select()
          .eq('company_id', companyId);

      final advances = response as List;
      return {
        'total_count': advances.length,
        'total_amount': advances.fold<double>(
            0, (sum, a) => sum + (a['amount'] as num).toDouble()),
        'total_remaining': advances
            .where((a) => a['status'] != 'paid' && a['status'] != 'rejected')
            .fold<double>(
                0, (sum, a) => sum + (a['remaining_amount'] as num).toDouble()),
        'pending': advances.where((a) => a['status'] == 'pending').length,
        'approved': advances.where((a) => a['status'] == 'approved').length,
        'partially_paid':
            advances.where((a) => a['status'] == 'partially_paid').length,
        'paid': advances.where((a) => a['status'] == 'paid').length,
      };
    } catch (e) {
      return {'total_count': 0, 'total_amount': 0, 'total_remaining': 0};
    }
  }

  // ============================================================
  // 🔧 دوال مساعدة داخلية
  // ============================================================
  Future<void> _createInstallments(
      String advanceId, double amount, int count) async {
    final installmentAmount = amount / count;
    final installments = List.generate(
        count,
        (i) => {
              'advance_id': advanceId,
              'installment_number': i + 1,
              'amount': installmentAmount,
              'due_date': DateTime.now()
                  .add(Duration(days: 30 * (i + 1)))
                  .toIso8601String(),
              'status': 'pending',
            });

    await _supabase.from('employee_advance_installments').insert(installments);
  }

  Future<void> _updateInstallment(
      String advanceId, DateTime paidDate, double amount) async {
    final pendingInstallment = await _supabase
        .from('employee_advance_installments')
        .select()
        .eq('advance_id', advanceId)
        .eq('status', 'pending')
        .order('installment_number')
        .limit(1)
        .maybeSingle();

    if (pendingInstallment != null) {
      await _supabase.from('employee_advance_installments').update({
        'status': 'paid',
        'paid_amount': amount,
        'paid_date': paidDate.toIso8601String().split('T')[0],
      }).eq('id', pendingInstallment['id']);
    }
  }

  Future<Map<String, dynamic>> _recordAdvanceJournal({
    required String companyId,
    required String employeeId,
    required double amount,
    required String advanceId,
    required String employeeAdvanceAccountId,
    required String createdBy,
  }) async {
    try {
      final details = [
        JournalDetailModel(
          entryId: '',
          accountId: employeeAdvanceAccountId, // حساب سلف الموظف (مدين)
          debit: amount,
          credit: 0,
          description: 'tr_local_84ed2a'.tr(),
        ),
        JournalDetailModel(
          entryId: '',
          accountId: '1100', // حساب الصندوق (دائن) - سنبحث عنه
          debit: 0,
          credit: amount,
          description: 'tr_local_d06124'.tr(),
        ),
      ];

      // البحث عن حساب الصندوق
      final cashAccount = await _supabase
          .from(SupabaseConfig.tableChartOfAccounts)
          .select('id')
          .eq('company_id', companyId)
          .eq('code', '1100')
          .maybeSingle();

      if (cashAccount != null) {
        details[1] = JournalDetailModel(
          entryId: '',
          accountId: cashAccount['id'],
          debit: 0,
          credit: amount,
          description: 'tr_local_d06124'.tr(),
        );
      }

      return await _accountingService.postJournalEntry(
        companyId: companyId,
        date: DateTime.now(),
        description: 'tr_local_84ed2a'.tr(),
        reference: 'ADV-$advanceId',
        createdBy: createdBy,
        details: details,
      );
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

}
