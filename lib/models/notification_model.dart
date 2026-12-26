// lib/models/notification_model.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class AppNotification {
  final String? id;
  final String companyId;
  final String userId;
  final String? creatorId;
  final String type;
  final String title;
  final String message;
  final Map<String, dynamic>? data;
  final bool isRead;
  final bool isSent;
  final DateTime createdAt;
  final DateTime? readAt;

  // 🆕 دعم العملة في الإشعارات
  final String? currency;
  final String? currencySymbol;

  AppNotification({
    this.id,
    required this.companyId,
    required this.userId,
    this.creatorId,
    required this.type,
    required this.title,
    required this.message,
    this.data,
    this.isRead = false,
    this.isSent = false,
    required this.createdAt,
    this.readAt,
    this.currency,
    this.currencySymbol,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    // ✅ استخراج العملة من البيانات إذا وجدت
    final data =
        json['data'] != null ? Map<String, dynamic>.from(json['data']) : null;

    final currency = data?['currency'] ?? json['currency'];
    final currencySymbol = data?['currency_symbol'] ?? json['currency_symbol'];

    return AppNotification(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      userId: json['user_id'] ?? '',
      creatorId: json['creator_id'],
      type: json['type'] ?? '',
      title: json['title'] ?? '',
      message: json['message'] ?? '',
      data: data,
      isRead: json['is_read'] ?? false,
      isSent: json['is_sent'] ?? false,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      readAt:
          json['read_at'] != null ? DateTime.tryParse(json['read_at']) : null,
      currency: currency,
      currencySymbol: currencySymbol,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'company_id': companyId,
      'user_id': userId,
      if (creatorId != null) 'creator_id': creatorId,
      'type': type,
      'title': title,
      'message': message,
      'data': data ?? {},
      'is_read': isRead,
      'is_sent': isSent,
      'created_at': createdAt.toIso8601String(),
      if (readAt != null) 'read_at': readAt?.toIso8601String(),
      if (currency != null) 'currency': currency,
      if (currencySymbol != null) 'currency_symbol': currencySymbol,
    };
  }

  // ============================================================
  // 🆕 دالة مساعدة لتنسيق المبلغ مع العملة
  // ============================================================
  String formatAmount(double amount, {String? customCurrency}) {
    final sym = customCurrency ?? currencySymbol ?? '_pdf_fragment_0130'.tr();
    return '${amount.toStringAsFixed(2)} $sym';
  }

  String get formattedAmount {
    if (data == null || data!['amount'] == null) return '';
    final amount = (data!['amount'] as num).toDouble();
    return formatAmount(amount);
  }

  // ============================================================
  // 🎨 أنواع الإشعارات
  // ============================================================
  String get typeAr {
    switch (type) {
      case 'stock_alert':
      case 'low_stock':
        return 'lbl_مخزون_منخفض'.tr();
      case 'invoice_created':
        return 'tr_local_bce692'.tr();
      case 'payment_reminder':
      case 'payment_received':
        return 'tr_local_45053d'.tr();
      case 'system':
        return 'tr_local_f3894b'.tr();
      case 'invoice_overdue':
        return 'tr_local_1c8dab'.tr();
      case 'journal_posted':
        return 'lbl_قيد_مرحل'.tr();
      case 'subscription':
        return 'tr_local_ff58c2'.tr();
      case 'expiry_alert':
        return 'tr_local_7a965a'.tr();
      case 'voucher_receipt':
        return 'tr_local_2e394d'.tr();
      case 'voucher_payment':
        return 'tr_local_069731'.tr();
      case 'voucher_cancelled':
        return 'tr_local_4d866f'.tr();
      case 'exchange_rates_updated':
        return 'lbl_تحديث_أسعار_الصرف'.tr();
      case 'currency_changed':
        return 'lbl_تبديل_العملة'.tr();
      case 'pos_sale':
        return 'tr_local_12c164'.tr();
      case 'pos_return':
        return 'tr_local_f2738b'.tr();
      case 'pos_session':
        return 'tr_local_ba2054'.tr();
      default:
        return '🔔 $type';
    }
  }

  Color get typeColor {
    switch (type) {
      case 'stock_alert':
      case 'low_stock':
        return Colors.orange.shade700;
      case 'invoice_created':
        return Colors.green.shade600;
      case 'payment_reminder':
      case 'payment_received':
        return Colors.blue.shade600;
      case 'system':
        return Colors.blueGrey;
      case 'invoice_overdue':
        return Colors.red.shade600;
      case 'journal_posted':
        return Colors.teal;
      case 'subscription':
        return Colors.purple.shade600;
      case 'expiry_alert':
        return Colors.amber.shade700;
      case 'voucher_receipt':
        return Colors.green.shade700;
      case 'voucher_payment':
        return Colors.orange.shade700;
      case 'voucher_cancelled':
        return Colors.red.shade700;
      case 'exchange_rates_updated':
        return Colors.indigo.shade600;
      case 'currency_changed':
        return Colors.cyan.shade700;
      case 'pos_sale':
        return Colors.blue.shade700;
      case 'pos_return':
        return Colors.purple.shade700;
      case 'pos_session':
        return Colors.teal.shade700;
      default:
        return Colors.grey.shade600;
    }
  }

  IconData get typeIcon {
    switch (type) {
      case 'stock_alert':
      case 'low_stock':
        return Icons.inventory_2_outlined;
      case 'invoice_created':
        return Icons.receipt_long_outlined;
      case 'payment_reminder':
      case 'payment_received':
        return Icons.payments_outlined;
      case 'system':
        return Icons.settings_outlined;
      case 'invoice_overdue':
        return Icons.hourglass_bottom;
      case 'journal_posted':
        return Icons.book_outlined;
      case 'subscription':
        return Icons.workspace_premium;
      case 'expiry_alert':
        return Icons.warning_amber_rounded;
      case 'voucher_receipt':
        return Icons.download_outlined;
      case 'voucher_payment':
        return Icons.upload_outlined;
      case 'voucher_cancelled':
        return Icons.cancel_outlined;
      case 'exchange_rates_updated':
        return Icons.currency_exchange;
      case 'currency_changed':
        return Icons.currency_exchange;
      case 'pos_sale':
        return Icons.shopping_cart_outlined;
      case 'pos_return':
        return Icons.undo_outlined;
      case 'pos_session':
        return Icons.point_of_sale;
      default:
        return Icons.notifications_outlined;
    }
  }

  // ============================================================
  // 🆕 الحصول على رسالة منسقة مع العملة
  // ============================================================
  String get formattedMessage {
    if (data == null) return message;

    final amount = data!['amount'] as num?;
    final currencySymbol =
        data!['currency_symbol'] as String? ?? this.currencySymbol;

    if (amount != null && currencySymbol != null) {
      final formattedAmount = '${amount.toStringAsFixed(2)} $currencySymbol';
      return message.replaceAll(RegExp(r'\d+\.?\d*'), formattedAmount);
    }

    return message;
  }

  // ============================================================
  // ➕ خصائص مساعدة
  // ============================================================
  bool get isUnread => !isRead;

  String get timeAgo {
    final difference = DateTime.now().difference(createdAt);
    if (difference.inMinutes < 1) return 'now'.tr();
    if (difference.inHours < 1) return 'منذ ${difference.inMinutes} دقيقة';
    if (difference.inDays < 1) return 'منذ ${difference.inHours} ساعة';
    if (difference.inDays < 7) return 'منذ ${difference.inDays} يوم';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }

  // ============================================================
  // 🆕 إنشاء إشعار مخصص للدفع مع العملة
  // ============================================================
  factory AppNotification.paymentReceived({
    required String companyId,
    required String userId,
    required double amount,
    required String customerName,
    required String paymentId,
    String? currency,
    String? currencySymbol,
    String? creatorId,
  }) {
    final sym = currencySymbol ?? _getCurrencySymbol(currency ?? 'YER');

    return AppNotification(
      companyId: companyId,
      userId: userId,
      creatorId: creatorId,
      type: 'payment_received',
      title: 'receive_payment'.tr(),
      message:
          'تم استلام دفعة بقيمة ${amount.toStringAsFixed(2)} $sym من $customerName',
      data: {
        'payment_id': paymentId,
        'amount': amount,
        'customer_name': customerName,
        'currency': currency ?? 'YER',
        'currency_symbol': sym,
      },
      createdAt: DateTime.now(),
      currency: currency ?? 'YER',
      currencySymbol: sym,
    );
  }

  // ============================================================
  // 🆕 مساعد للحصول على رمز العملة
  // ============================================================
  static String _getCurrencySymbol(String code) {
    switch (code) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'KWD':
        return 'tr_local_e560a3'.tr();
      default:
        return code;
    }
  }

  // ============================================================
  // ✅ نسخة معدلة (للتحديثات)
  // ============================================================
  AppNotification copyWith({
    String? id,
    String? companyId,
    String? userId,
    String? creatorId,
    String? type,
    String? title,
    String? message,
    Map<String, dynamic>? data,
    bool? isRead,
    bool? isSent,
    DateTime? createdAt,
    DateTime? readAt,
    String? currency,
    String? currencySymbol,
  }) {
    return AppNotification(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      userId: userId ?? this.userId,
      creatorId: creatorId ?? this.creatorId,
      type: type ?? this.type,
      title: title ?? this.title,
      message: message ?? this.message,
      data: data ?? this.data,
      isRead: isRead ?? this.isRead,
      isSent: isSent ?? this.isSent,
      createdAt: createdAt ?? this.createdAt,
      readAt: readAt ?? this.readAt,
      currency: currency ?? this.currency,
      currencySymbol: currencySymbol ?? this.currencySymbol,
    );
  }

  @override
  String toString() {
    return 'AppNotification(id: $id, type: $type, title: $title, read: $isRead, currency: $currency)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppNotification && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
