// lib/middleware/subscription_middleware.dart
import 'package:flutter/foundation.dart';
import '../services/subscription_service.dart';
import '../models/subscription_plan_model.dart';

import 'package:easy_localization/easy_localization.dart';
class SubscriptionMiddleware {
  final SubscriptionService _service = SubscriptionService();

  // ============================================================
  // 🔍 التحقق الكامل من الاشتراك
  // ============================================================
  Future<SubscriptionCheckResult> checkSubscription(String companyId) async {
    try {
      final sub = await _service.getCurrentSubscription(companyId);

      // لا يوجد اشتراك نهائياً
      if (sub == null) {
        final isTrial = await _service.isTrialActive(companyId);
        if (isTrial) {
          return SubscriptionCheckResult(
            status: SubscriptionStatus.trial,
            message: 'tr_local_38e5b2'.tr(),
          );
        }
        return SubscriptionCheckResult(
          status: SubscriptionStatus.noSubscription,
          message: 'no_active_subscription'.tr(),
        );
      }

      final planJson = sub['plan'] as Map<String, dynamic>?;
      final endDate = sub['end_date'];
      final status = sub['status'] as String?;

      SubscriptionPlanModel? plan;
      if (planJson != null) {
        plan = SubscriptionPlanModel.fromJson(planJson);
      }

      // منتهي الصلاحية
      if (endDate != null) {
        final end = DateTime.parse(endDate.toString());
        final now = DateTime.now();

        if (end.isBefore(now)) {
          return SubscriptionCheckResult(
            status: SubscriptionStatus.expired,
            message: 'tr_local_dcfcc1'.tr(),
            plan: plan,
          );
        }

        final daysRemaining = end.difference(now).inDays;

        // تحذير قبل الانتهاء بـ 7 أيام
        if (daysRemaining <= 7) {
          return SubscriptionCheckResult(
            status: SubscriptionStatus.expiringSoon,
            message: 'سينتهي اشتراكك خلال $daysRemaining أيام',
            plan: plan,
            daysRemaining: daysRemaining,
          );
        }

        // نشط
        return SubscriptionCheckResult(
          status: SubscriptionStatus.active,
          message: 'tr_local_0c7c48'.tr(),
          plan: plan,
          daysRemaining: daysRemaining,
        );
      }

      // مدى الحياة - لا يوجد end_date
      if (endDate == null && status == 'active') {
        return SubscriptionCheckResult(
          status: SubscriptionStatus.active,
          message: 'subscription_lifetime'.tr(),
          plan: plan,
        );
      }

      // معلق
      if (status == 'suspended') {
        return SubscriptionCheckResult(
          status: SubscriptionStatus.suspended,
          message: 'tr_local_d8f82b'.tr(),
          plan: plan,
        );
      }

      // ملغي
      if (status == 'cancelled') {
        return SubscriptionCheckResult(
          status: SubscriptionStatus.cancelled,
          message: 'tr_local_7c7605'.tr(),
          plan: plan,
        );
      }

      // افتراضي
      return SubscriptionCheckResult(
        status: SubscriptionStatus.active,
        message: 'tr_local_0c7c48'.tr(),
        plan: plan,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error checking subscription: $e');
      return SubscriptionCheckResult(
        status: SubscriptionStatus.error,
        message: 'tr_local_1fd3d2'.tr(),
      );
    }
  }

  // ============================================================
  // 🔍 التحقق من تجاوز الحدود
  // ============================================================
  Future<LimitsCheckResult> checkLimits(String companyId) async {
    try {
      final limitsData = await _service.getCurrentLimits(companyId);
      if (limitsData == null) {
        return LimitsCheckResult(allGood: false);
      }

      final limits = SubscriptionLimits.fromJson(limitsData);
      final warnings = <String>[];

      // التحقق من الفواتير
      if (limits.maxInvoices > 0 && limits.invoicesUsed >= limits.maxInvoices) {
        warnings.add(
            '🚫 وصلت للحد الأقصى للفواتير (${limits.invoicesUsed}/${limits.maxInvoices})');
      } else if (limits.maxInvoices > 0 &&
          limits.invoicesUsed >= limits.maxInvoices * 0.8) {
        warnings.add(
            '⚠️ اقتربت من الحد الأقصى للفواتير (${limits.invoicesUsed}/${limits.maxInvoices})');
      }

      // التحقق من المنتجات
      if (limits.maxProducts > 0 && limits.productsUsed >= limits.maxProducts) {
        warnings.add(
            '🚫 وصلت للحد الأقصى للمنتجات (${limits.productsUsed}/${limits.maxProducts})');
      } else if (limits.maxProducts > 0 &&
          limits.productsUsed >= limits.maxProducts * 0.8) {
        warnings.add(
            '⚠️ اقتربت من الحد الأقصى للمنتجات (${limits.productsUsed}/${limits.maxProducts})');
      }

      // التحقق من المستخدمين
      if (limits.maxUsers > 0 && limits.usersUsed >= limits.maxUsers) {
        warnings.add(
            '🚫 وصلت للحد الأقصى للمستخدمين (${limits.usersUsed}/${limits.maxUsers})');
      } else if (limits.maxUsers > 0 &&
          limits.usersUsed >= limits.maxUsers * 0.8) {
        warnings.add(
            '⚠️ اقتربت من الحد الأقصى للمستخدمين (${limits.usersUsed}/${limits.maxUsers})');
      }

      return LimitsCheckResult(
        allGood: warnings.isEmpty,
        warnings: warnings,
        limits: limits,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error checking limits: $e');
      return LimitsCheckResult(allGood: false);
    }
  }
}

// ============================================================
// 📦 نماذج النتائج
// ============================================================
enum SubscriptionStatus {
  active,
  trial,
  expiringSoon,
  expired,
  suspended,
  cancelled,
  noSubscription,
  error,
}

class SubscriptionCheckResult {
  final SubscriptionStatus status;
  final String message;
  final SubscriptionPlanModel? plan;
  final int? daysRemaining;

  SubscriptionCheckResult({
    required this.status,
    required this.message,
    this.plan,
    this.daysRemaining,
  });

  bool get needsAttention =>
      status == SubscriptionStatus.expired ||
      status == SubscriptionStatus.suspended ||
      status == SubscriptionStatus.cancelled ||
      status == SubscriptionStatus.noSubscription;

  bool get isWarning => status == SubscriptionStatus.expiringSoon;

  bool get isActive => status == SubscriptionStatus.active;

  bool get isTrial => status == SubscriptionStatus.trial;
}

class LimitsCheckResult {
  final bool allGood;
  final List<String> warnings;
  final SubscriptionLimits? limits;

  LimitsCheckResult({
    required this.allGood,
    this.warnings = const [],
    this.limits,
  });
}

class SubscriptionLimits {
  final int maxUsers;
  final int maxProducts;
  final int maxInvoices;
  final int usersUsed;
  final int productsUsed;
  final int invoicesUsed;

  SubscriptionLimits({
    required this.maxUsers,
    required this.maxProducts,
    required this.maxInvoices,
    required this.usersUsed,
    required this.productsUsed,
    required this.invoicesUsed,
  });

  factory SubscriptionLimits.fromJson(Map<String, dynamic> json) {
    return SubscriptionLimits(
      maxUsers: (json['max_users'] ?? 1) as int,
      maxProducts: (json['max_products'] ?? 100) as int,
      maxInvoices: (json['max_invoices'] ?? 500) as int,
      usersUsed: (json['users_used'] ?? 0) as int,
      productsUsed: (json['products_used'] ?? 0) as int,
      invoicesUsed: (json['invoices_used'] ?? 0) as int,
    );
  }
}
