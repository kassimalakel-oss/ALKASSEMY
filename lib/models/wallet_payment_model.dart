// lib/models/wallet_payment_model.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
/// حالة الدفع عبر المحفظة
enum WalletPaymentStatus {
  pending, // قيد المراجعة
  approved, // مقبول
  rejected, // مرفوض
  cancelled, // ملغي
}

/// نوع الدفع
enum PaymentType {
  subscription, // اشتراك جديد
  renewal, // تجديد
  upgrade, // ترقية
}

/// نموذج الدفع عبر المحفظة (متوافق مع Supabase)
class WalletPayment {
  final String id;
  final String subscriptionId;
  final String companyId;
  final String userId;
  final String walletAccountId;
  final double amount;
  final String currency; // 🆕 العملة
  final String senderName;
  final String senderPhone;
  final String transactionReference;
  final String? notes;
  final WalletPaymentStatus status;
  final PaymentType paymentType;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? approvedAt;
  final String? approvedBy;
  final String? rejectionReason;
  final DateTime? rejectedAt;
  final String? rejectedBy;

  WalletPayment({
    required this.id,
    required this.subscriptionId,
    required this.companyId,
    required this.userId,
    required this.walletAccountId,
    required this.amount,
    this.currency = 'YER', // العملة الافتراضية ريال يمني
    required this.senderName,
    required this.senderPhone,
    required this.transactionReference,
    this.notes,
    required this.status,
    required this.paymentType,
    required this.createdAt,
    required this.updatedAt,
    this.approvedAt,
    this.approvedBy,
    this.rejectionReason,
    this.rejectedAt,
    this.rejectedBy,
  });

  // ============================================================
  // 🔄 تحويل إلى Map (لإرسال إلى Supabase)
  // ============================================================
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'subscription_id': subscriptionId, // 🔑 Snake case للمطابقة مع Supabase
      'company_id': companyId,
      'user_id': userId,
      'wallet_account_id': walletAccountId,
      'amount': amount,
      'currency': currency,
      'sender_name': senderName,
      'sender_phone': senderPhone,
      'transaction_reference': transactionReference,
      'notes': notes,
      'status': status.name,
      'payment_type': paymentType.name,
      'created_at': createdAt.toIso8601String(), // 📅 تنسيق ISO 8601
      'updated_at': updatedAt.toIso8601String(),
      'approved_at': approvedAt?.toIso8601String(),
      'approved_by': approvedBy,
      'rejection_reason': rejectionReason,
      'rejected_at': rejectedAt?.toIso8601String(),
      'rejected_by': rejectedBy,
    };
  }

  // ============================================================
  // 📥 إنشاء من Map (استقبال من Supabase)
  // ============================================================
  factory WalletPayment.fromMap(Map<String, dynamic> map, {String? id}) {
    return WalletPayment(
      id: id ?? map['id'] ?? '',
      subscriptionId: map['subscription_id'] ?? map['subscriptionId'] ?? '',
      companyId: map['company_id'] ?? map['companyId'] ?? '',
      userId: map['user_id'] ?? map['userId'] ?? '',
      walletAccountId: map['wallet_account_id'] ?? map['walletAccountId'] ?? '',
      amount: (map['amount'] ?? 0).toDouble(),
      currency: map['currency'] ?? 'YER',
      senderName: map['sender_name'] ?? map['senderName'] ?? '',
      senderPhone: map['sender_phone'] ?? map['senderPhone'] ?? '',
      transactionReference:
          map['transaction_reference'] ?? map['transactionReference'] ?? '',
      notes: map['notes'],
      status: _parseStatus(map['status']),
      paymentType: _parsePaymentType(map['payment_type'] ?? map['paymentType']),
      createdAt: _parseDateTime(map['created_at'] ?? map['createdAt']),
      updatedAt: _parseDateTime(map['updated_at'] ?? map['updatedAt']),
      approvedAt:
          _parseDateTimeNullable(map['approved_at'] ?? map['approvedAt']),
      approvedBy: map['approved_by'] ?? map['approvedBy'],
      rejectionReason: map['rejection_reason'] ?? map['rejectionReason'],
      rejectedAt:
          _parseDateTimeNullable(map['rejected_at'] ?? map['rejectedAt']),
      rejectedBy: map['rejected_by'] ?? map['rejectedBy'],
    );
  }

  // ============================================================
  // 🔧 دوال مساعدة للتحليل
  // ============================================================

  static WalletPaymentStatus _parseStatus(dynamic value) {
    if (value == null) return WalletPaymentStatus.pending;
    final statusStr = value.toString();
    try {
      return WalletPaymentStatus.values.firstWhere(
        (e) => e.name == statusStr,
        orElse: () => WalletPaymentStatus.pending,
      );
    } catch (_) {
      return WalletPaymentStatus.pending;
    }
  }

  static PaymentType _parsePaymentType(dynamic value) {
    if (value == null) return PaymentType.subscription;
    final typeStr = value.toString();
    try {
      return PaymentType.values.firstWhere(
        (e) => e.name == typeStr,
        orElse: () => PaymentType.subscription,
      );
    } catch (_) {
      return PaymentType.subscription;
    }
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is DateTime) return value;
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return DateTime.now();
      }
    }
    return DateTime.now();
  }

  static DateTime? _parseDateTimeNullable(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  // ============================================================
  // 📋 نسخة معدلة (للupdate)
  // ============================================================
  WalletPayment copyWith({
    String? id,
    String? subscriptionId,
    String? companyId,
    String? userId,
    String? walletAccountId,
    double? amount,
    String? currency,
    String? senderName,
    String? senderPhone,
    String? transactionReference,
    String? notes,
    WalletPaymentStatus? status,
    PaymentType? paymentType,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? approvedAt,
    String? approvedBy,
    String? rejectionReason,
    DateTime? rejectedAt,
    String? rejectedBy,
  }) {
    return WalletPayment(
      id: id ?? this.id,
      subscriptionId: subscriptionId ?? this.subscriptionId,
      companyId: companyId ?? this.companyId,
      userId: userId ?? this.userId,
      walletAccountId: walletAccountId ?? this.walletAccountId,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      senderName: senderName ?? this.senderName,
      senderPhone: senderPhone ?? this.senderPhone,
      transactionReference: transactionReference ?? this.transactionReference,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      paymentType: paymentType ?? this.paymentType,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      approvedAt: approvedAt ?? this.approvedAt,
      approvedBy: approvedBy ?? this.approvedBy,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      rejectedAt: rejectedAt ?? this.rejectedAt,
      rejectedBy: rejectedBy ?? this.rejectedBy,
    );
  }

  // ============================================================
  // 📊 Getters مفيدة
  // ============================================================

  bool get isPending => status == WalletPaymentStatus.pending;
  bool get isApproved => status == WalletPaymentStatus.approved;
  bool get isRejected => status == WalletPaymentStatus.rejected;
  bool get isCancelled => status == WalletPaymentStatus.cancelled;

  String get statusDisplayName {
    switch (status) {
      case WalletPaymentStatus.pending:
        return 'pending_review'.tr();
      case WalletPaymentStatus.approved:
        return 'tr_local_ef9a10'.tr();
      case WalletPaymentStatus.rejected:
        return '_pdf_fragment_0169'.tr();
      case WalletPaymentStatus.cancelled:
        return 'tr_local_0da046'.tr();
    }
  }

  String get paymentTypeDisplayName {
    switch (paymentType) {
      case PaymentType.subscription:
        return 'tr_local_404211'.tr();
      case PaymentType.renewal:
        return 'renew'.tr();
      case PaymentType.upgrade:
        return 'upgrade'.tr();
    }
  }

  // ============================================================
  // 🎨 دوال للواجهة
  // ============================================================

  Color get statusColor {
    switch (status) {
      case WalletPaymentStatus.pending:
        return Colors.orange;
      case WalletPaymentStatus.approved:
        return Colors.green;
      case WalletPaymentStatus.rejected:
        return Colors.red;
      case WalletPaymentStatus.cancelled:
        return Colors.grey;
    }
  }

  IconData get statusIcon {
    switch (status) {
      case WalletPaymentStatus.pending:
        return Icons.pending;
      case WalletPaymentStatus.approved:
        return Icons.check_circle;
      case WalletPaymentStatus.rejected:
        return Icons.cancel;
      case WalletPaymentStatus.cancelled:
        return Icons.remove_circle;
    }
  }
}

// ============================================================
// 📦 نموذج للاستعلامات (Filter/Query)
// ============================================================

class WalletPaymentFilter {
  String? companyId;
  String? userId;
  String? status;
  String? paymentType;
  DateTime? fromDate;
  DateTime? toDate;
  double? minAmount;
  double? maxAmount;
  String? searchQuery; // للبحث في sender_name, transaction_reference

  WalletPaymentFilter({
    this.companyId,
    this.userId,
    this.status,
    this.paymentType,
    this.fromDate,
    this.toDate,
    this.minAmount,
    this.maxAmount,
    this.searchQuery,
  });

  Map<String, dynamic> toQueryParams() {
    final params = <String, dynamic>{};

    if (companyId != null) params['company_id'] = companyId;
    if (userId != null) params['user_id'] = userId;
    if (status != null) params['status'] = status;
    if (paymentType != null) params['payment_type'] = paymentType;
    if (fromDate != null) params['from_date'] = fromDate!.toIso8601String();
    if (toDate != null) params['to_date'] = toDate!.toIso8601String();
    if (minAmount != null) params['min_amount'] = minAmount;
    if (maxAmount != null) params['max_amount'] = maxAmount;

    return params;
  }

  bool get hasFilters {
    return companyId != null ||
        userId != null ||
        status != null ||
        paymentType != null ||
        fromDate != null ||
        toDate != null ||
        minAmount != null ||
        maxAmount != null ||
        searchQuery != null;
  }
}

// ============================================================
// 📊 نموذج إحصائيات الدفعات
// ============================================================

class WalletPaymentStats {
  final int total;
  final int pending;
  final int approved;
  final int rejected;
  final int cancelled;
  final double totalAmount;
  final double pendingAmount;
  final double approvedAmount;
  final double rejectedAmount;

  WalletPaymentStats({
    required this.total,
    required this.pending,
    required this.approved,
    required this.rejected,
    required this.cancelled,
    required this.totalAmount,
    required this.pendingAmount,
    required this.approvedAmount,
    required this.rejectedAmount,
  });

  factory WalletPaymentStats.fromPayments(List<WalletPayment> payments) {
    int pending = 0;
    int approved = 0;
    int rejected = 0;
    int cancelled = 0;
    double pendingAmount = 0;
    double approvedAmount = 0;
    double rejectedAmount = 0;

    for (var p in payments) {
      switch (p.status) {
        case WalletPaymentStatus.pending:
          pending++;
          pendingAmount += p.amount;
          break;
        case WalletPaymentStatus.approved:
          approved++;
          approvedAmount += p.amount;
          break;
        case WalletPaymentStatus.rejected:
          rejected++;
          rejectedAmount += p.amount;
          break;
        case WalletPaymentStatus.cancelled:
          cancelled++;
          break;
      }
    }

    return WalletPaymentStats(
      total: payments.length,
      pending: pending,
      approved: approved,
      rejected: rejected,
      cancelled: cancelled,
      totalAmount: pendingAmount + approvedAmount + rejectedAmount,
      pendingAmount: pendingAmount,
      approvedAmount: approvedAmount,
      rejectedAmount: rejectedAmount,
    );
  }
}
