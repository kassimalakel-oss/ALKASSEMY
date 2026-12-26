// lib/services/wallet_subscription_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/subscription_plan_model.dart';

import 'package:easy_localization/easy_localization.dart';
class WalletSubscriptionService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 🔑 مالك النظام (لا يخضع للاشتراك)
  // ============================================================
  static const String systemOwnerEmail = 'alakelalakel341@gmail.com';

  Future<bool> isSystemOwner(String userEmail) async {
    return userEmail.trim().toLowerCase() == systemOwnerEmail.toLowerCase();
  }

  Future<bool> isSystemOwnerCompany(String companyId) async {
    try {
      final company = await _supabase
          .from(SupabaseConfig.tableCompanies)
          .select('email')
          .eq('id', companyId)
          .maybeSingle();

      if (company == null) return false;

      final email = company['email']?.toString() ??
          '';
      return await isSystemOwner(email);
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // ✅ 1. إنشاء طلب اشتراك عبر المحفظة
  // ============================================================
  Future<WalletSubscriptionResult> createWalletSubscriptionRequest({
    required String companyId,
    required String planId,
    required String userId,
    required String walletAccountId,
    required double amount,
    required String senderName,
    required String senderPhone,
    required String transactionReference,
    String? notes,
  }) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return WalletSubscriptionResult(
          success: true,
          message: 'tr_local_acc2bc'.tr(),
          isSystemOwner: true,
        );
      }

      final planResponse = await _supabase
          .from(SupabaseConfig.tableSubscriptionPlans)
          .select()
          .eq('id', planId)
          .maybeSingle();

      if (planResponse == null) {
        throw Exception('tr_local_a9e8b5'.tr());
      }

      final plan = SubscriptionPlanModel.fromJson(planResponse);

      final currentSub = await _getCurrentSubscription(companyId);
      if (currentSub != null && await _isSubscriptionValid(currentSub)) {
        throw Exception('tr_local_491b02'.tr());
      }

      final subscriptionData = {
        'company_id': companyId,
        'plan_id': planId,
        'status': 'pending',
        'start_date': null,
        'end_date': null,
        'auto_renew': false,
        'payment_method': 'wallet_transfer',
        'payment_reference': transactionReference,
        'amount_paid': amount,
        'notes': notes ?? 'tr_local_a77af8'.tr(),
        'created_by': userId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final subscriptionResult = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .insert(subscriptionData)
          .select()
          .maybeSingle();

      if (subscriptionResult == null) {
        throw Exception('tr_local_9a32ef'.tr());
      }

      final walletPaymentData = {
        'subscription_id': subscriptionResult['id'],
        'company_id': companyId,
        'user_id': userId,
        'wallet_account_id': walletAccountId,
        'amount': amount,
        'currency': plan.currency,
        'sender_name': senderName,
        'sender_phone': senderPhone,
        'transaction_reference': transactionReference,
        'notes': notes,
        'status': 'pending',
        'payment_type': 'subscription',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final paymentResult = await _supabase
          .from('wallet_payments')
          .insert(walletPaymentData)
          .select()
          .maybeSingle();

      if (paymentResult == null) {
        await _supabase
            .from(SupabaseConfig.tableCompanySubscriptions)
            .delete()
            .eq('id', subscriptionResult['id']);
        throw Exception('tr_local_578039'.tr());
      }

      await _supabase.from('companies').update({
        'subscription_status': 'pending',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', companyId);

      await _supabase.from(SupabaseConfig.tableSubscriptionHistory).insert({
        'company_id': companyId,
        'action': 'subscription_requested',
        'to_plan_id': planId,
        'notes':
            'طلب اشتراك عبر المحفظة - المبلغ: $amount - رقم العملية: $transactionReference',
        'performed_by': userId,
        'created_at': DateTime.now().toIso8601String(),
      });

      return WalletSubscriptionResult(
        success: true,
        message: 'tr_local_81a46e'.tr(),
        subscriptionId: subscriptionResult['id'],
        paymentId: paymentResult['id'],
        plan: plan,
        isPending: true,
      );
    } catch (e) {
      if (kDebugMode) print('Error creating wallet subscription request: $e');
      return WalletSubscriptionResult(
        success: false,
        message: 'فشل إنشاء طلب الاشتراك: $e',
      );
    }
  }

  // ============================================================
  // ✅ 2. اعتماد الدفع وتفعيل الاشتراك (للمشرفين)
  // ============================================================
  Future<SubscriptionActivationResult> approveWalletPayment({
    required String paymentId,
    required String adminId,
    String? notes,
  }) async {
    try {
      final paymentResponse = await _supabase
          .from('wallet_payments')
          .select('*, subscription:subscription_id(*)')
          .eq('id', paymentId)
          .maybeSingle();

      if (paymentResponse == null) {
        return SubscriptionActivationResult(
          success: false,
          message: 'tr_local_7096f4'.tr(),
        );
      }

      if (paymentResponse['status'] != 'pending') {
        return SubscriptionActivationResult(
          success: false,
          message: 'tr_local_495d79'.tr(),
        );
      }

      final subscriptionId = paymentResponse['subscription_id'] as String;
      final companyId = paymentResponse['company_id'] as String;
      final amount = (paymentResponse['amount'] as num).toDouble();

      final subscriptionResponse = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('*, plan:plan_id(*)')
          .eq('id', subscriptionId)
          .maybeSingle();

      if (subscriptionResponse == null) {
        return SubscriptionActivationResult(
          success: false,
          message: 'tr_local_71d788'.tr(),
        );
      }

      final planData = subscriptionResponse['plan'] as Map<String, dynamic>;
      final plan = SubscriptionPlanModel.fromJson(planData);

      DateTime? endDate;
      if (!plan.isLifetime) {
        final startDate = DateTime.now();
        endDate = plan.type == 'yearly'
            ? DateTime(startDate.year + 1, startDate.month, startDate.day)
            : DateTime(startDate.year, startDate.month + 1, startDate.day);
      }

      await _supabase.from(SupabaseConfig.tableCompanySubscriptions).update({
        'status': 'active',
        'start_date': DateTime.now().toIso8601String().split('T').first,
        'end_date': endDate?.toIso8601String().split('T').first,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', subscriptionId);

      await _supabase.from('wallet_payments').update({
        'status': 'approved',
        'approved_at': DateTime.now().toIso8601String(),
        'approved_by': adminId,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', paymentId);

      // wallet_payments is the canonical subscription payment/receipt
      // record; the production schema has no payment_receipts relation.

      await _supabase.from('companies').update({
        'subscription_status': 'active',
        'trial_ends_at': null,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', companyId);

      await _supabase.from(SupabaseConfig.tableSubscriptionHistory).insert({
        'company_id': companyId,
        'action': 'subscription_activated',
        'to_plan_id': plan.id,
        'notes': 'تم تفعيل الاشتراك بعد اعتماد الدفع - المبلغ: $amount',
        'performed_by': adminId,
        'created_at': DateTime.now().toIso8601String(),
      });

      return SubscriptionActivationResult(
        success: true,
        message: 'tr_local_60adcc'.tr(),
        subscriptionId: subscriptionId,
        paymentId: paymentId,
        endDate: endDate,
        plan: plan,
      );
    } catch (e) {
      if (kDebugMode) print('Error approving payment: $e');
      return SubscriptionActivationResult(
        success: false,
        message: 'حدث خطأ أثناء اعتماد الدفع: $e',
      );
    }
  }

  // ============================================================
  // ✅ 3. رفض طلب الدفع (للمشرفين)
  // ============================================================
  Future<bool> rejectWalletPayment({
    required String paymentId,
    required String adminId,
    required String reason,
  }) async {
    try {
      final paymentResponse = await _supabase
          .from('wallet_payments')
          .select('subscription_id, company_id')
          .eq('id', paymentId)
          .maybeSingle();

      if (paymentResponse == null) return false;

      final subscriptionId = paymentResponse['subscription_id'] as String;
      final companyId = paymentResponse['company_id'] as String;

      await _supabase.from('wallet_payments').update({
        'status': 'rejected',
        'rejection_reason': reason,
        'rejected_at': DateTime.now().toIso8601String(),
        'rejected_by': adminId,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', paymentId);

      await _supabase.from(SupabaseConfig.tableCompanySubscriptions).update({
        'status': 'cancelled',
        'updated_at': DateTime.now().toIso8601String(),
        'notes': 'تم الرفض: $reason',
      }).eq('id', subscriptionId);

      await _supabase.from('companies').update({
        'subscription_status': 'rejected',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', companyId);

      await _supabase.from(SupabaseConfig.tableSubscriptionHistory).insert({
        'company_id': companyId,
        'action': 'subscription_rejected',
        'notes': 'تم رفض طلب الاشتراك: $reason',
        'performed_by': adminId,
        'created_at': DateTime.now().toIso8601String(),
      });

      return true;
    } catch (e) {
      if (kDebugMode) print('Error rejecting payment: $e');
      return false;
    }
  }

  // ============================================================
  // 🔄 تحويل الفترة التجريبية إلى اشتراك مدفوع
  // ============================================================
  Future<WalletSubscriptionResult> convertTrialToPaid({
    required String companyId,
    required String userId,
    required String walletAccountId,
    required String senderName,
    required String senderPhone,
    required String transactionReference,
    String? notes,
  }) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return WalletSubscriptionResult(
          success: true,
          message: 'tr_local_acc2bc'.tr(),
          isSystemOwner: true,
        );
      }

      final trialSub = await _getCurrentTrialSubscription(companyId);
      if (trialSub == null) {
        return WalletSubscriptionResult(
          success: false,
          message: 'tr_local_f10919'.tr(),
        );
      }

      final endDate = trialSub['end_date'];
      if (endDate != null) {
        final end = DateTime.parse(endDate as String);
        if (end.isBefore(DateTime.now())) {
          return WalletSubscriptionResult(
            success: false,
            message: 'tr_local_b6a0c7'.tr(),
          );
        }
      }

      final planId = trialSub['plan_id'] as String;

      final planResponse = await _supabase
          .from(SupabaseConfig.tableSubscriptionPlans)
          .select()
          .eq('id', planId)
          .maybeSingle();

      if (planResponse == null) {
        return WalletSubscriptionResult(
          success: false,
          message: 'tr_local_a9e8b5'.tr(),
        );
      }

      final plan = SubscriptionPlanModel.fromJson(planResponse);

      return await createWalletSubscriptionRequest(
        companyId: companyId,
        planId: planId,
        userId: userId,
        walletAccountId: walletAccountId,
        amount: plan.price,
        senderName: senderName,
        senderPhone: senderPhone,
        transactionReference: transactionReference,
        notes: notes ?? 'tr_local_edb140'.tr(),
      );
    } catch (e) {
      if (kDebugMode) print('Error converting trial to paid: $e');
      return WalletSubscriptionResult(
        success: false,
        message: 'حدث خطأ أثناء التحويل: $e',
      );
    }
  }

  // ============================================================
  // 📋 جلب طلبات الدفع
  // ============================================================
  Future<List<Map<String, dynamic>>> getPendingWalletPayments() async {
    try {
      final response = await _supabase
          .from('wallet_payments')
          .select(
              '*, subscription:subscription_id(*, plan:plan_id(*)), company:company_id(*)')
          .eq('status', 'pending')
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching pending payments: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getCompanyWalletPayments(
      String companyId) async {
    try {
      final response = await _supabase
          .from('wallet_payments')
          .select('*, subscription:subscription_id(*, plan:plan_id(*))')
          .eq('company_id', companyId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching company payments: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getAllWalletPayments() async {
    try {
      final response = await _supabase
          .from('wallet_payments')
          .select(
              '*, subscription:subscription_id(*, plan:plan_id(*)), company:company_id(*)')
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching all wallet payments: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> getWalletPaymentStats() async {
    try {
      final response =
          await _supabase.from('wallet_payments').select('amount, status');

      double totalRevenue = 0;
      int pending = 0;
      int approved = 0;
      int rejected = 0;

      for (var p in response) {
        final status = p['status'] as String;
        final amount = (p['amount'] as num).toDouble();
        switch (status) {
          case 'approved':
            totalRevenue += amount;
            approved++;
            break;
          case 'pending':
            pending++;
            break;
          case 'rejected':
            rejected++;
            break;
        }
      }

      return {
        'total_revenue': totalRevenue,
        'pending': pending,
        'approved': approved,
        'rejected': rejected,
      };
    } catch (e) {
      if (kDebugMode) print('Error getting wallet payment stats: $e');
      return {
        'total_revenue': 0,
        'pending': 0,
        'approved': 0,
        'rejected': 0,
      };
    }
  }

  // ============================================================
  // 🔍 دوال مساعدة خاصة
  // ============================================================

  Future<Map<String, dynamic>?> _getCurrentSubscription(
      String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('*, plan:plan_id(*)')
          .eq('company_id', companyId)
          .eq('status', 'active')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return response;
    } catch (e) {
      return null;
    }
  }

  Future<bool> _isSubscriptionValid(Map<String, dynamic> subscription) async {
    try {
      final endDate = subscription['end_date'];
      if (endDate == null) return true;
      final end = DateTime.parse(endDate as String);
      return end.isAfter(DateTime.now());
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> _getCurrentTrialSubscription(
      String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select()
          .eq('company_id', companyId)
          .eq('status', 'trial')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return response;
    } catch (e) {
      return null;
    }
  }
}

// ============================================================
// 📦 نماذج النتائج
// ============================================================

class WalletSubscriptionResult {
  final bool success;
  final String message;
  final String? code;
  final String? subscriptionId;
  final String? paymentId;
  final SubscriptionPlanModel? plan;
  final bool isPending;
  final bool isSystemOwner;

  WalletSubscriptionResult({
    required this.success,
    required this.message,
    this.code,
    this.subscriptionId,
    this.paymentId,
    this.plan,
    this.isPending = false,
    this.isSystemOwner = false,
  });
}

class SubscriptionActivationResult {
  final bool success;
  final String message;
  final String? subscriptionId;
  final String? paymentId;
  final DateTime? endDate;
  final SubscriptionPlanModel? plan;

  SubscriptionActivationResult({
    required this.success,
    required this.message,
    this.subscriptionId,
    this.paymentId,
    this.endDate,
    this.plan,
  });
}
