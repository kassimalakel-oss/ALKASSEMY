// lib/services/subscription_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/subscription_plan_model.dart';

import 'package:easy_localization/easy_localization.dart';
class SubscriptionService {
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
  // 📋 جلب خطط الاشتراك
  // ============================================================
  Future<List<SubscriptionPlanModel>> getPlans() async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSubscriptionPlans)
          .select()
          .eq('is_active', true)
          .order('sort_order');

      return response
          .map((json) => SubscriptionPlanModel.fromJson(json))
          .toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching plans: $e');
      return [];
    }
  }

// ============================================================
// 📋 جلب اشتراك الشركة الحالي (نشط أو تجريبي)
// ============================================================
  Future<Map<String, dynamic>?> getCurrentSubscription(String companyId) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return null;
      }

      final response = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('*, plan:plan_id(*)')
          .eq('company_id', companyId)
          .inFilter('status', ['active', 'trial'])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      return response;
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching subscription: $e');
      }
      return null;
    }
  }

  // ============================================================
  // 🔍 التحقق من صلاحية الاشتراك
  // ============================================================
  Future<bool> isSubscriptionValid(String companyId) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return true;
      }

      final sub = await getCurrentSubscription(companyId);
      if (sub == null) return false;

      final endDate = sub['end_date'];
      if (endDate == null) return true;

      final end = DateTime.parse(endDate as String);
      return end.isAfter(DateTime.now());
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // 🔍 التحقق من الفترة التجريبية
  // ============================================================
  Future<bool> isTrialActive(String companyId) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return false;
      }

      final company = await _supabase
          .from(SupabaseConfig.tableCompanies)
          .select('subscription_status, trial_ends_at')
          .eq('id', companyId)
          .maybeSingle();

      if (company == null) return false;

      final status = company['subscription_status'] as String?;
      if (status == 'trial') {
        final trialEnds = company['trial_ends_at'];
        if (trialEnds != null) {
          final end = DateTime.parse(trialEnds as String);
          return end.isAfter(DateTime.now());
        }
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // 🆕 طلب اشتراك عبر المحفظة
  // ============================================================
  Future<WalletSubscriptionResult> requestWalletSubscription({
    required String companyId,
    required String planId,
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

      final currentSub = await getCurrentSubscription(companyId);
      if (currentSub != null && await isSubscriptionValid(companyId)) {
        return WalletSubscriptionResult(
          success: false,
          message: 'tr_local_491b02'.tr(),
          code: 'ACTIVE_SUBSCRIPTION',
        );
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
        'amount_paid': plan.price,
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
        return WalletSubscriptionResult(
          success: false,
          message: 'tr_local_9a32ef'.tr(),
        );
      }

      final walletPaymentData = {
        'subscription_id': subscriptionResult['id'],
        'company_id': companyId,
        'user_id': userId,
        'wallet_account_id': walletAccountId,
        'amount': plan.price,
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

        return WalletSubscriptionResult(
          success: false,
          message: 'tr_local_578039'.tr(),
        );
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
            'طلب اشتراك عبر المحفظة - المبلغ: ${plan.price} ${plan.currency} - رقم العملية: $transactionReference',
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
      if (kDebugMode) print('Error requesting subscription: $e');
      return WalletSubscriptionResult(
        success: false,
        message: 'حدث خطأ أثناء طلب الاشتراك: $e',
      );
    }
  }

  // ============================================================
  // ✅ اعتماد طلب الدفع وتفعيل الاشتراك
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
      final planId = paymentResponse['subscription']['plan_id'] as String;
      final amount = (paymentResponse['amount'] as num).toDouble();

      final planResponse = await _supabase
          .from(SupabaseConfig.tableSubscriptionPlans)
          .select()
          .eq('id', planId)
          .maybeSingle();

      if (planResponse == null) {
        return SubscriptionActivationResult(
          success: false,
          message: 'tr_local_a9e8b5'.tr(),
        );
      }

      final plan = SubscriptionPlanModel.fromJson(planResponse);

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
        'to_plan_id': planId,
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
  // ❌ رفض طلب الدفع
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
  // 🆓 بدء الفترة التجريبية
  // ============================================================
  Future<TrialResult> startTrial({
    required String companyId,
    required String planId,
    required String userId,
  }) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return TrialResult(
          success: true,
          message: 'tr_local_acc2bc'.tr(),
          code: 'SYSTEM_OWNER',
        );
      }

      final currentSub = await getCurrentSubscription(companyId);
      if (currentSub != null && await isSubscriptionValid(companyId)) {
        return TrialResult(
          success: false,
          message: 'tr_local_491b02'.tr(),
          code: 'ACTIVE_SUBSCRIPTION',
        );
      }

      final hasUsedTrial = await _hasUsedTrial(companyId);
      if (hasUsedTrial) {
        return TrialResult(
          success: false,
          message: 'tr_local_7d1f51'.tr(),
          code: 'TRIAL_USED',
        );
      }

      final planResponse = await _supabase
          .from(SupabaseConfig.tableSubscriptionPlans)
          .select()
          .eq('id', planId)
          .maybeSingle();

      if (planResponse == null) {
        return TrialResult(
          success: false,
          message: 'tr_local_a9e8b5'.tr(),
          code: 'PLAN_NOT_FOUND',
        );
      }

      final plan = SubscriptionPlanModel.fromJson(planResponse);

      if (plan.trialDays <= 0) {
        return TrialResult(
          success: false,
          message: 'no_trial_support'.tr(),
          code: 'TRIAL_NOT_SUPPORTED',
        );
      }

      final trialEndDate = DateTime.now().add(Duration(days: plan.trialDays));

      final subscription = {
        'company_id': companyId,
        'plan_id': planId,
        'status': 'trial',
        'start_date': DateTime.now().toIso8601String().split('T').first,
        'end_date': trialEndDate.toIso8601String().split('T').first,
        'auto_renew': false,
        'payment_method': 'trial',
        'payment_reference': null,
        'amount_paid': 0,
        'notes': 'فترة تجريبية - ${plan.trialDays} يوم',
        'created_by': userId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final result = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .insert(subscription)
          .select()
          .maybeSingle();

      if (result == null) {
        return TrialResult(
          success: false,
          message: 'tr_local_200f4b'.tr(),
          code: 'CREATION_FAILED',
        );
      }

      await _supabase.from('companies').update({
        'subscription_status': 'trial',
        'trial_ends_at': trialEndDate.toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', companyId);

      await _supabase.from(SupabaseConfig.tableSubscriptionHistory).insert({
        'company_id': companyId,
        'action': 'trial_started',
        'to_plan_id': planId,
        'notes': 'بدء الفترة التجريبية - ${plan.trialDays} يوم',
        'performed_by': userId,
        'created_at': DateTime.now().toIso8601String(),
      });

      return TrialResult(
        success: true,
        message: 'تم بدء الفترة التجريبية بنجاح لمدة ${plan.trialDays} يوم',
        subscriptionId: result['id'],
        plan: plan,
        trialEndDate: trialEndDate,
        trialDays: plan.trialDays,
      );
    } catch (e) {
      return TrialResult(
        success: false,
        message: 'حدث خطأ أثناء بدء الفترة التجريبية: $e',
        code: 'ERROR',
      );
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

      return await requestWalletSubscription(
        companyId: companyId,
        planId: planId,
        userId: userId,
        walletAccountId: walletAccountId,
        senderName: senderName,
        senderPhone: senderPhone,
        transactionReference: transactionReference,
        notes: notes ?? 'tr_local_edb140'.tr(),
      );
    } catch (e) {
      return WalletSubscriptionResult(
        success: false,
        message: 'حدث خطأ أثناء التحويل: $e',
      );
    }
  }

  // ============================================================
  // 📊 دوال إضافية (✅ تم إصلاح المشكلة هنا)
  // ============================================================

  Future<Map<String, dynamic>?> getCurrentLimits(String companyId) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return {
          'max_users': -1,
          'max_products': -1,
          'max_invoices': -1,
          'users_used': 0,
          'products_used': 0,
          'invoices_used': 0,
          'is_system_owner': true,
        };
      }

      final sub = await getCurrentSubscription(companyId);
      Map<String, dynamic>? plan;

      if (sub != null) {
        plan = sub['plan'] as Map<String, dynamic>?;
      }

      final startOfMonth =
          DateTime(DateTime.now().year, DateTime.now().month, 1);
      final startOfMonthStr = startOfMonth.toIso8601String().split('T').first;

      final invoicesResponse = await _supabase
          .from('sales_invoices')
          .select('id')
          .eq('company_id', companyId)
          .gte('date', startOfMonthStr);
      final invoicesCount = invoicesResponse.length;

      final productsResponse = await _supabase
          .from(SupabaseConfig.tableProducts)
          .select('id')
          .eq('company_id', companyId);
      final productsCount = productsResponse.length;

      final usersResponse = await _supabase
          .from(SupabaseConfig.tableUserProfiles)
          .select('id')
          .eq('company_id', companyId);
      final usersCount = usersResponse.length;

      // ✅ التعديل: إذا كان sub فارغاً، نضع 500 كقيمة افتراضية بدلاً من إعادة Null
      return {
        'max_users': (plan?['max_users'] ?? 1),
        'max_products': (plan?['max_products'] ?? 100),
        'max_invoices': (plan?['max_invoices'] ?? 500),
        'users_used': usersCount,
        'products_used': productsCount,
        'invoices_used': invoicesCount,
        'is_system_owner': false,
      };
    } catch (e) {
      if (kDebugMode) print('Error getting limits: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> getSubscriptionStats() async {
    try {
      final activeResponse = await _supabase
          .from('companies')
          .select('id')
          .eq('subscription_status', 'active');
      final activeCompanies = activeResponse.length;

      final trialResponse = await _supabase
          .from('companies')
          .select('id')
          .eq('subscription_status', 'trial');
      final trialCompanies = trialResponse.length;

      final pendingResponse = await _supabase
          .from('companies')
          .select('id')
          .eq('subscription_status', 'pending');
      final pendingCompanies = pendingResponse.length;

      final startOfMonth =
          DateTime(DateTime.now().year, DateTime.now().month, 1);
      final paymentsResponse = await _supabase
          .from('wallet_payments')
          .select('amount')
          .eq('status', 'approved')
          .gte('approved_at', startOfMonth.toIso8601String());

      double monthlyRevenue = 0;
      for (var payment in paymentsResponse) {
        monthlyRevenue += (payment['amount'] as num).toDouble();
      }

      return {
        'active_companies': activeCompanies,
        'trial_companies': trialCompanies,
        'pending_companies': pendingCompanies,
        'monthly_revenue': monthlyRevenue,
        'total_payments': paymentsResponse.length,
      };
    } catch (e) {
      return {
        'active_companies': 0,
        'trial_companies': 0,
        'pending_companies': 0,
        'monthly_revenue': 0,
        'total_payments': 0,
      };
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
  // 🔍 دوال مساعدة
  // ============================================================

  Future<bool> _hasUsedTrial(String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('id')
          .eq('company_id', companyId)
          .eq('status', 'trial')
          .maybeSingle();

      return response != null;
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

  Future<Map<String, dynamic>?> getPlanById(String planId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableSubscriptionPlans)
          .select()
          .eq('id', planId)
          .maybeSingle();
      return response;
    } catch (e) {
      if (kDebugMode) print('Error fetching plan by id: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getSubscriptionById(
      String subscriptionId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('*, company:company_id(*)')
          .eq('id', subscriptionId)
          .maybeSingle();
      return response;
    } catch (e) {
      if (kDebugMode) print('Error fetching subscription by id: $e');
      return null;
    }
  }

  // ============================================================
  // 🛑 التحقق من إمكانية إنشاء فاتورة (✅ هنا كان الخطأ وتم إصلاحه)
  // ============================================================
  Future<bool> canCreateInvoice(String companyId) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return true;
      }

      final sub = await getCurrentSubscription(companyId);

      // ✅ التعديل: إعطاء 500 فاتورة كحد افتراضي للفترات التجريبية حتى لو لم يكن هناك سجل
      int maxInvoices = 500;

      if (sub != null) {
        final plan = sub['plan'] as Map<String, dynamic>?;
        if (plan != null && plan['max_invoices'] != null) {
          maxInvoices = int.tryParse(plan['max_invoices'].toString()) ?? 500;
        }
      }

      // ✅ التعديل: إذا كان العدد غير محدود (-1)
      if (maxInvoices < 0) return true;

      final startOfMonth =
          DateTime(DateTime.now().year, DateTime.now().month, 1);
      final response = await _supabase
          .from('sales_invoices')
          .select('id')
          .eq('company_id', companyId)
          .gte('date', startOfMonth.toIso8601String().split('T').first);

      final count = response.length;
      return count < maxInvoices;
    } catch (e) {
      if (kDebugMode) print('Error checking invoice limit: $e');
      // ✅ التعديل: السماح بمرور العملية في حال كان هناك فشل طارئ لتجنب حظر المستخدم نهائياً
      return true;
    }
  }

  Future<List<Map<String, dynamic>>> getSubscriptionHistory(
      String companyId) async {
    try {
      if (await isSystemOwnerCompany(companyId)) {
        return [];
      }

      final response = await _supabase
          .from(SupabaseConfig.tableSubscriptionHistory)
          .select('*, from_plan:from_plan_id(*), to_plan:to_plan_id(*)')
          .eq('company_id', companyId)
          .order('created_at', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getExpiringTrials() async {
    try {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final tomorrowStr = tomorrow.toIso8601String().split('T').first;

      final response = await _supabase
          .from(SupabaseConfig.tableCompanySubscriptions)
          .select('*, companies(*)')
          .eq('status', 'trial')
          .lte('end_date', tomorrowStr);

      final filtered = <Map<String, dynamic>>[];
      for (var item in response) {
        final company = item['companies'] as Map<String, dynamic>?;
        if (company != null) {
          final email = company['email']?.toString() ??
              '';
          if (!await isSystemOwner(email)) {
            filtered.add(item);
          }
        }
      }

      return filtered;
    } catch (e) {
      return [];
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

class TrialResult {
  final bool success;
  final String message;
  final String? code;
  final String? subscriptionId;
  final SubscriptionPlanModel? plan;
  final DateTime? trialEndDate;
  final int? trialDays;

  TrialResult({
    required this.success,
    required this.message,
    this.code,
    this.subscriptionId,
    this.plan,
    this.trialEndDate,
    this.trialDays,
  });
}
