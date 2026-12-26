// lib/services/supplier_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/supplier_model.dart';
import 'notification_service.dart';

import 'package:easy_localization/easy_localization.dart';
class SupplierService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final NotificationService _notificationService = NotificationService();

  // ============================================================
  // 📋 جلب جميع الموردين لشركة معينة
  // ============================================================
  Future<List<SupplierModel>> getSuppliers(String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('name');

      return response.map((json) => SupplierModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching suppliers: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب جميع الموردين مع أرصدتهم (للتقارير)
  // ============================================================
  Future<List<SupplierModel>> getSuppliersWithBalance(String companyId) async {
    try {
      final suppliers = await getSuppliers(companyId);

      // تحديث رصيد كل مورد قبل الجلب
      for (var supplier in suppliers) {
        if (supplier.id != null) {
          await updateSupplierBalance(supplier.id!);
        }
      }

      // إعادة الجلب بعد التحديث
      final updatedResponse = await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('name');

      return updatedResponse
          .map((json) => SupplierModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching suppliers with balance: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب موردين عليهم أرصدة مستحقة (ذمم دائنة)
  // ============================================================
  Future<List<SupplierModel>> getSuppliersWithOutstandingBalance(
      String companyId) async {
    try {
      final suppliers = await getSuppliers(companyId);
      final List<SupplierModel> result = [];

      for (var supplier in suppliers) {
        if (supplier.id != null) {
          final balance = await calculateBalanceFromInvoices(supplier.id!);
          if (balance > 0) {
            result.add(supplier);
          }
        }
      }

      return result;
    } catch (e) {
      if (kDebugMode) print('Error fetching suppliers with outstanding: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب مورد بالمعرف
  // ============================================================
  Future<SupplierModel?> getSupplierById(String id) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .select()
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return SupplierModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching supplier by id: $e');
      return null;
    }
  }

  // ============================================================
  // 📋 جلب مورد بالكود
  // ============================================================
  Future<SupplierModel?> getSupplierByCode(
      String companyId, String code) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .select()
          .eq('company_id', companyId)
          .eq('code', code)
          .maybeSingle();

      if (response == null) return null;
      return SupplierModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching supplier by code: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ إنشاء مورد جديد مع إشعار
  // ============================================================
  Future<SupplierModel?> createSupplier(SupplierModel supplier) async {
    try {
      final existing =
          await getSupplierByCode(supplier.companyId, supplier.code);
      if (existing != null) {
        throw Exception('مورد بنفس الرقم ${supplier.code} موجود مسبقاً');
      }

      final response = await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .insert(supplier.toJson())
          .select()
          .single();

      final createdSupplier = SupplierModel.fromJson(response);

      // ✅ إشعار إضافة مورد جديد
      await _notificationService.notifyAllCompanyUsers(
        companyId: supplier.companyId,
        type: 'supplier_created',
        title: 'lbl_مورد_جديد'.tr(),
        message:
            'تم إضافة المورد "${createdSupplier.name}"${createdSupplier.phone != null ? " - ${createdSupplier.phone}" : ""}',
        data: {'supplier_id': createdSupplier.id},
      );

      return createdSupplier;
    } catch (e) {
      if (kDebugMode) print('Error creating supplier: $e');
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث مورد
  // ============================================================
  Future<SupplierModel?> updateSupplier(
      String id, Map<String, dynamic> data) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .update(data)
          .eq('id', id)
          .select()
          .single();

      return SupplierModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error updating supplier: $e');
      return null;
    }
  }

  // ============================================================
  // 🗑️ حذف مورد (تعطيل فقط) مع إشعار
  // ============================================================
  Future<bool> deleteSupplier(String id) async {
    try {
      final supplier = await getSupplierById(id);

      await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .update({'is_active': false}).eq('id', id);

      // ✅ إشعار تعطيل مورد
      if (supplier != null) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: supplier.companyId,
          type: 'supplier_deleted',
          title: 'lbl_تعطيل_مورد'.tr(),
          message: 'تم تعطيل المورد "${supplier.name}"',
          data: {'supplier_id': id},
        );
      }

      return true;
    } catch (e) {
      if (kDebugMode) print('Error deleting supplier: $e');
      return false;
    }
  }

  // ============================================================
  // 🔍 البحث عن موردين
  // ============================================================
  Future<List<SupplierModel>> searchSuppliers(
      String companyId, String query) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSuppliers)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .or('name.ilike.%$query%,code.ilike.%$query%,phone.ilike.%$query%')
          .limit(20);

      return response.map((json) => SupplierModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error searching suppliers: $e');
      return [];
    }
  }

  // ============================================================
  // 💰 حساب رصيد المورد من الفواتير (الذمم الدائنة)
  // ============================================================

  /// حساب رصيد المورد من فواتير الشراء غير المسددة
  Future<double> calculateBalanceFromInvoices(String supplierId) async {
    try {
      final response = await _supabase
          .from('purchases')
          .select('total_amount, paid_amount')
          .eq('supplier_id', supplierId)
          .inFilter('payment_status', ['unpaid', 'partial']);

      double totalBalance = 0;
      for (var invoice in response) {
        final total = (invoice['total_amount'] ?? 0).toDouble();
        final paid = (invoice['paid_amount'] ?? 0).toDouble();
        totalBalance += total - paid;
      }

      if (kDebugMode) {
        print('💰 Supplier balance calculated: $supplierId -> $totalBalance');
      }
      return totalBalance;
    } catch (e) {
      debugPrint('❌ Error calculating supplier balance: $e');
      return 0;
    }
  }

  /// تحديث رصيد المورد في جدول الموردين
  Future<void> updateSupplierBalance(String supplierId) async {
    try {
      final balance = await calculateBalanceFromInvoices(supplierId);
      await _supabase.from(SupabaseConfig.tableSuppliers).update({
        'current_balance': balance,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', supplierId);

      if (kDebugMode) {
        print('✅ Supplier balance updated: $supplierId -> $balance');
      }
    } catch (e) {
      debugPrint('❌ Error updating supplier balance: $e');
    }
  }

  /// تحديث أرصدة جميع الموردين (للمزامنة الدورية)
  Future<void> updateAllSuppliersBalances(String companyId) async {
    try {
      final suppliers = await getSuppliers(companyId);
      for (var supplier in suppliers) {
        if (supplier.id != null) {
          await updateSupplierBalance(supplier.id!);
        }
      }
      if (kDebugMode) {
        print('✅ All suppliers balances updated for company: $companyId');
      }
    } catch (e) {
      debugPrint('❌ Error updating all suppliers balances: $e');
    }
  }

  /// جمل رصيد المورد المستحق (الذمم الدائنة)
  Future<double> getSupplierOutstandingBalance(String supplierId) async {
    return await calculateBalanceFromInvoices(supplierId);
  }

  /// ✅ جلب ملخص رصيد مورد محدد (للعرض في شاشة الدفع)
  /// هذه هي الدالة المهمة التي ستحل المشكلة
  Future<Map<String, dynamic>> getSupplierPaymentSummary(
      String supplierId) async {
    try {
      final outstandingBalance =
          await getSupplierOutstandingBalance(supplierId);

      // جلب آخر فاتورة شراء غير مدفوعة
      final lastPurchase = await _supabase
          .from('purchases')
          .select('id, purchase_number, remaining_amount, due_date')
          .eq('supplier_id', supplierId)
          .inFilter('payment_status', ['unpaid', 'partial'])
          .order('date', ascending: false)
          .limit(1)
          .maybeSingle();

      return {
        'outstandingBalance': outstandingBalance,
        'hasOutstanding': outstandingBalance > 0,
        'lastPurchaseId': lastPurchase?['id'],
        'lastPurchaseNumber': lastPurchase?['purchase_number'],
        'lastPurchaseAmount': lastPurchase?['remaining_amount'] ?? 0,
        'lastPurchaseDueDate': lastPurchase?['due_date'],
      };
    } catch (e) {
      debugPrint('❌ Error getting supplier payment summary: $e');
      return {
        'outstandingBalance': 0,
        'hasOutstanding': false,
      };
    }
  }

  /// جمل إجمالي الذمم الدائنة لجميع الموردين
  Future<double> getTotalAccountsPayable(String companyId) async {
    try {
      final suppliers = await getSuppliers(companyId);
      double total = 0;

      for (var supplier in suppliers) {
        if (supplier.id != null) {
          final balance = await calculateBalanceFromInvoices(supplier.id!);
          total += balance;
        }
      }

      return total;
    } catch (e) {
      debugPrint('❌ Error calculating total accounts payable: $e');
      return 0;
    }
  }

  // ============================================================
  // 📊 إحصائيات الموردين
  // ============================================================
  Future<Map<String, dynamic>> getSupplierStats(String companyId) async {
    try {
      final suppliers = await getSuppliers(companyId);

      double totalOutstanding = 0;
      int suppliersWithBalance = 0;

      for (var supplier in suppliers) {
        if (supplier.id != null) {
          final balance = await calculateBalanceFromInvoices(supplier.id!);
          totalOutstanding += balance;
          if (balance > 0) {
            suppliersWithBalance++;
          }
        }
      }

      return {
        'total': suppliers.length,
        'active': suppliers.where((s) => s.isActive).length,
        'hasBalance': suppliersWithBalance,
        'totalOutstanding': totalOutstanding,
      };
    } catch (e) {
      if (kDebugMode) print('Error getting supplier stats: $e');
      return {
        'total': 0,
        'active': 0,
        'hasBalance': 0,
        'totalOutstanding': 0.0
      };
    }
  }

  // ============================================================
  // 📊 تقرير تقادم المستحقات للموردين (Aging Report)
  // ============================================================
  Future<Map<String, double>> getAgingReport(String companyId) async {
    try {
      final now = DateTime.now();
      final suppliers = await getSuppliers(companyId);

      Map<String, double> aging = {
        '0_30': 0,
        '31_60': 0,
        '61_90': 0,
        '90_plus': 0,
      };

      for (var supplier in suppliers) {
        if (supplier.id == null) continue;

        final invoices = await _supabase
            .from('purchases')
            .select('total_amount, paid_amount, due_date')
            .eq('supplier_id', supplier.id!)
            .inFilter('payment_status', ['unpaid', 'partial']);

        for (var invoice in invoices) {
          final total = (invoice['total_amount'] ?? 0).toDouble();
          final paid = (invoice['paid_amount'] ?? 0).toDouble();
          final dueDate = invoice['due_date'] != null
              ? DateTime.tryParse(invoice['due_date'])
              : null;

          final remaining = total - paid;
          if (remaining <= 0) continue;

          if (dueDate == null) {
            aging['0_30'] = (aging['0_30'] ?? 0) + remaining;
          } else {
            final daysOverdue = now.difference(dueDate).inDays;

            if (daysOverdue <= 30) {
              aging['0_30'] = (aging['0_30'] ?? 0) + remaining;
            } else if (daysOverdue <= 60) {
              aging['31_60'] = (aging['31_60'] ?? 0) + remaining;
            } else if (daysOverdue <= 90) {
              aging['61_90'] = (aging['61_90'] ?? 0) + remaining;
            } else {
              aging['90_plus'] = (aging['90_plus'] ?? 0) + remaining;
            }
          }
        }
      }

      return aging;
    } catch (e) {
      debugPrint('❌ Error generating supplier aging report: $e');
      return {'0_30': 0, '31_60': 0, '61_90': 0, '90_plus': 0};
    }
  }

  // ============================================================
  // 📊 تقرير الفواتير المستحقة قريباً
  // ============================================================
  Future<List<Map<String, dynamic>>> getUpcomingDueInvoices(String companyId,
      {int days = 7}) async {
    try {
      final now = DateTime.now();
      final futureDate = now.add(Duration(days: days));

      final response = await _supabase
          .from('purchases')
          .select('''
            *,
            supplier:supplier_id(id, name, code, phone)
          ''')
          .eq('company_id', companyId)
          .inFilter('payment_status', ['unpaid', 'partial'])
          .gte('due_date', now.toIso8601String().split('T').first)
          .lte('due_date', futureDate.toIso8601String().split('T').first)
          .order('due_date', ascending: true);

      final List<Map<String, dynamic>> result = [];
      for (var invoice in response) {
        final total = (invoice['total_amount'] ?? 0).toDouble();
        final paid = (invoice['paid_amount'] ?? 0).toDouble();
        final remaining = total - paid;

        if (remaining > 0) {
          result.add({
            'id': invoice['id'],
            'purchase_number': invoice['purchase_number'],
            'supplier_name': invoice['supplier']?['name'] ?? 'غير محدد',
            'supplier_code': invoice['supplier']?['code'] ?? '',
            'total_amount': total,
            'paid_amount': paid,
            'remaining_amount': remaining,
            'due_date': invoice['due_date'],
            'days_until_due': now
                .difference(DateTime.parse(invoice['due_date']))
                .inDays
                .abs(),
          });
        }
      }

      return result;
    } catch (e) {
      debugPrint('❌ Error fetching upcoming due invoices: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 تقرير الفواتير المتأخرة
  // ============================================================
  Future<List<Map<String, dynamic>>> getOverdueInvoices(
      String companyId) async {
    try {
      final now = DateTime.now();

      final response = await _supabase
          .from('purchases')
          .select('''
            *,
            supplier:supplier_id(id, name, code, phone)
          ''')
          .eq('company_id', companyId)
          .inFilter('payment_status', ['unpaid', 'partial'])
          .lt('due_date', now.toIso8601String().split('T').first)
          .order('due_date', ascending: true);

      final List<Map<String, dynamic>> result = [];
      for (var invoice in response) {
        final total = (invoice['total_amount'] ?? 0).toDouble();
        final paid = (invoice['paid_amount'] ?? 0).toDouble();
        final remaining = total - paid;

        if (remaining > 0) {
          final dueDate = DateTime.parse(invoice['due_date']);
          result.add({
            'id': invoice['id'],
            'purchase_number': invoice['purchase_number'],
            'supplier_name': invoice['supplier']?['name'] ?? 'غير محدد',
            'supplier_code': invoice['supplier']?['code'] ?? '',
            'total_amount': total,
            'paid_amount': paid,
            'remaining_amount': remaining,
            'due_date': invoice['due_date'],
            'days_overdue': now.difference(dueDate).inDays,
          });
        }
      }

      return result;
    } catch (e) {
      debugPrint('❌ Error fetching overdue invoices: $e');
      return [];
    }
  }
}
