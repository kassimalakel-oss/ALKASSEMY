// lib/services/customer_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/customer_model.dart';
import 'notification_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CustomerService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final NotificationService _notificationService = NotificationService();

  // ============================================================
  // 📋 جلب جميع العملاء لشركة معينة
  // ============================================================
  Future<List<CustomerModel>> getCustomers(String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCustomers)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('name');

      return response.map((json) => CustomerModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching customers: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب جميع العملاء مع أرصدتهم (للتقارير)
  // ============================================================
  Future<List<CustomerModel>> getCustomersWithBalance(String companyId) async {
    try {
      final customers = await getCustomers(companyId);

      // تحديث رصيد كل عميل قبل الجلب
      for (var customer in customers) {
        if (customer.id != null) {
          await updateCustomerBalance(customer.id!);
        }
      }

      // إعادة الجلب بعد التحديث
      final updatedResponse = await _supabase
          .from(SupabaseConfig.tableCustomers)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('name');

      return updatedResponse
          .map((json) => CustomerModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching customers with balance: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب عملاء عليهم أرصدة مستحقة
  // ============================================================
  Future<List<CustomerModel>> getCustomersWithOutstandingBalance(
      String companyId) async {
    try {
      final customers = await getCustomers(companyId);
      final List<CustomerModel> result = [];

      for (var customer in customers) {
        if (customer.id != null) {
          final balance = await calculateBalanceFromInvoices(customer.id!);
          if (balance > 0) {
            result.add(customer);
          }
        }
      }

      return result;
    } catch (e) {
      if (kDebugMode) print('Error fetching customers with outstanding: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب عميل بالمعرف
  // ============================================================
  Future<CustomerModel?> getCustomerById(String id) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCustomers)
          .select()
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return CustomerModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching customer by id: $e');
      return null;
    }
  }

  // ============================================================
  // 📋 جلب عميل بالكود
  // ============================================================
  Future<CustomerModel?> getCustomerByCode(
      String companyId, String code) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCustomers)
          .select()
          .eq('company_id', companyId)
          .eq('code', code)
          .maybeSingle();

      if (response == null) return null;
      return CustomerModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching customer by code: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ إنشاء عميل جديد مع إشعار
  // ============================================================
  Future<CustomerModel?> createCustomer(CustomerModel customer) async {
    try {
      final existing =
          await getCustomerByCode(customer.companyId, customer.code);
      if (existing != null) {
        throw Exception('عميل بنفس الرقم ${customer.code} موجود مسبقاً');
      }

      final response = await _supabase
          .from(SupabaseConfig.tableCustomers)
          .insert(customer.toJson())
          .select()
          .single();

      final createdCustomer = CustomerModel.fromJson(response);

      // ✅ إشعار إضافة عميل جديد
      await _notificationService.notifyAllCompanyUsers(
        companyId: customer.companyId,
        type: 'customer_created',
        title: 'lbl_عميل_جديد'.tr(),
        message:
            'تم إضافة العميل "${createdCustomer.name}"${createdCustomer.phone != null ? " - ${createdCustomer.phone}" : ""}',
        data: {'customer_id': createdCustomer.id},
      );

      return createdCustomer;
    } catch (e) {
      if (kDebugMode) print('Error creating customer: $e');
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث عميل
  // ============================================================
  Future<CustomerModel?> updateCustomer(
      String id, Map<String, dynamic> data) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCustomers)
          .update(data)
          .eq('id', id)
          .select()
          .single();

      return CustomerModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error updating customer: $e');
      return null;
    }
  }

  // ============================================================
  // 🗑️ حذف عميل (تعطيل فقط) مع إشعار
  // ============================================================
  Future<bool> deleteCustomer(String id) async {
    try {
      final customer = await getCustomerById(id);

      await _supabase
          .from(SupabaseConfig.tableCustomers)
          .update({'is_active': false}).eq('id', id);

      // ✅ إشعار تعطيل عميل
      if (customer != null) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: customer.companyId,
          type: 'customer_deleted',
          title: 'lbl_تعطيل_عميل'.tr(),
          message: 'تم تعطيل العميل "${customer.name}"',
          data: {'customer_id': id},
        );
      }

      return true;
    } catch (e) {
      if (kDebugMode) print('Error deleting customer: $e');
      return false;
    }
  }

  // ============================================================
  // 🔍 البحث عن عملاء
  // ============================================================
  Future<List<CustomerModel>> searchCustomers(
      String companyId, String query) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCustomers)
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .or('name.ilike.%$query%,code.ilike.%$query%,phone.ilike.%$query%')
          .limit(20);

      return response.map((json) => CustomerModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error searching customers: $e');
      return [];
    }
  }

  // ============================================================
  // 💰 حساب رصيد العميل من الفواتير (الذمم المدينة)
  // ============================================================

  /// حساب رصيد العميل من فواتير المبيعات غير المسددة
  Future<double> calculateBalanceFromInvoices(String customerId) async {
    try {
      final response = await _supabase
          .from('sales_invoices')
          .select('total_amount, paid_amount')
          .eq('customer_id', customerId)
          .inFilter('payment_status', ['unpaid', 'partial']);

      double totalBalance = 0;
      for (var invoice in response) {
        final total = (invoice['total_amount'] ?? 0).toDouble();
        final paid = (invoice['paid_amount'] ?? 0).toDouble();
        totalBalance += total - paid;
      }

      if (kDebugMode) {
        print('💰 Customer balance calculated: $customerId -> $totalBalance');
      }
      return totalBalance;
    } catch (e) {
      debugPrint('❌ Error calculating customer balance: $e');
      return 0;
    }
  }

  /// تحديث رصيد العميل في جدول العملاء
  Future<void> updateCustomerBalance(String customerId) async {
    try {
      final balance = await calculateBalanceFromInvoices(customerId);
      await _supabase.from(SupabaseConfig.tableCustomers).update({
        'current_balance': balance,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', customerId);

      if (kDebugMode) {
        print('✅ Customer balance updated: $customerId -> $balance');
      }
    } catch (e) {
      debugPrint('❌ Error updating customer balance: $e');
    }
  }

  /// تحديث أرصدة جميع العملاء (للمزامنة الدورية)
  Future<void> updateAllCustomersBalances(String companyId) async {
    try {
      final customers = await getCustomers(companyId);
      for (var customer in customers) {
        if (customer.id != null) {
          await updateCustomerBalance(customer.id!);
        }
      }
      if (kDebugMode) {
        print('✅ All customers balances updated for company: $companyId');
      }
    } catch (e) {
      debugPrint('❌ Error updating all customers balances: $e');
    }
  }

  /// جمل رصيد العميل المستحق (الذمم المدينة)
  Future<double> getCustomerOutstandingBalance(String customerId) async {
    return await calculateBalanceFromInvoices(customerId);
  }

  /// ✅ جلب ملخص رصيد عميل محدد (للعرض في شاشة الدفع)
  /// هذه هي الدالة المهمة التي ستحل المشكلة
  Future<Map<String, dynamic>> getCustomerPaymentSummary(
      String customerId) async {
    try {
      final outstandingBalance =
          await getCustomerOutstandingBalance(customerId);

      // جلب آخر فاتورة غير مدفوعة
      final lastInvoice = await _supabase
          .from('sales_invoices')
          .select('id, invoice_number, remaining_amount, due_date')
          .eq('customer_id', customerId)
          .inFilter('payment_status', ['unpaid', 'partial'])
          .order('date', ascending: false)
          .limit(1)
          .maybeSingle();

      return {
        'outstandingBalance': outstandingBalance,
        'hasOutstanding': outstandingBalance > 0,
        'lastInvoiceId': lastInvoice?['id'],
        'lastInvoiceNumber': lastInvoice?['invoice_number'],
        'lastInvoiceAmount': lastInvoice?['remaining_amount'] ?? 0,
        'lastInvoiceDueDate': lastInvoice?['due_date'],
      };
    } catch (e) {
      debugPrint('❌ Error getting customer payment summary: $e');
      return {
        'outstandingBalance': 0,
        'hasOutstanding': false,
      };
    }
  }

  /// جمل إجمالي الذمم المدينة لجميع العملاء
  Future<double> getTotalAccountsReceivable(String companyId) async {
    try {
      final customers = await getCustomers(companyId);
      double total = 0;

      for (var customer in customers) {
        if (customer.id != null) {
          final balance = await calculateBalanceFromInvoices(customer.id!);
          total += balance;
        }
      }

      return total;
    } catch (e) {
      debugPrint('❌ Error calculating total accounts receivable: $e');
      return 0;
    }
  }

  // ============================================================
  // 📊 إحصائيات العملاء
  // ============================================================
  Future<Map<String, dynamic>> getCustomerStats(String companyId) async {
    try {
      final customers = await getCustomers(companyId);

      double totalOutstanding = 0;
      int customersWithBalance = 0;

      for (var customer in customers) {
        if (customer.id != null) {
          final balance = await calculateBalanceFromInvoices(customer.id!);
          totalOutstanding += balance;
          if (balance > 0) {
            customersWithBalance++;
          }
        }
      }

      return {
        'total': customers.length,
        'active': customers.where((c) => c.isActive).length,
        'hasBalance': customersWithBalance,
        'totalOutstanding': totalOutstanding,
      };
    } catch (e) {
      if (kDebugMode) print('Error getting customer stats: $e');
      return {
        'total': 0,
        'active': 0,
        'hasBalance': 0,
        'totalOutstanding': 0.0
      };
    }
  }

  // ============================================================
  // 📊 تقرير تقادم المستحقات (Aging Report)
  // ============================================================
  Future<Map<String, double>> getAgingReport(String companyId) async {
    try {
      final now = DateTime.now();
      final customers = await getCustomers(companyId);

      Map<String, double> aging = {
        '0_30': 0,
        '31_60': 0,
        '61_90': 0,
        '90_plus': 0,
      };

      for (var customer in customers) {
        if (customer.id == null) continue;

        final invoices = await _supabase
            .from('sales_invoices')
            .select('total_amount, paid_amount, due_date')
            .eq('customer_id', customer.id!)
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
      debugPrint('❌ Error generating aging report: $e');
      return {'0_30': 0, '31_60': 0, '61_90': 0, '90_plus': 0};
    }
  }
}
