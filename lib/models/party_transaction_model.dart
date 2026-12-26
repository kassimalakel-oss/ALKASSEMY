// lib/models/party_transaction_model.dart
import 'package:material_ui/material_ui.dart';
import 'party_model.dart';

import 'package:easy_localization/easy_localization.dart';
class PartyTransactionModel {
  final String? id;
  final String partyId;
  final String referenceId;
  final String referenceType;
  final String? referenceNumber;
  final double amount;
  final String type; // 'credit'tr_local_5938c0'.tr()debit' (مدين - علينا له)
  final DateTime transactionDate;
  final String? description;
  final bool isPosted;
  final DateTime? postedAt;
  final String? postedBy;
  final String? companyId;
  final DateTime createdAt;
  final DateTime updatedAt;

  // بيانات إضافية من العلاقات
  final PartyModel? party;

  // رصيد تراكمي (للحساب في كشف الحساب)
  final double? runningBalance;

  PartyTransactionModel({
    this.id,
    required this.partyId,
    required this.referenceId,
    required this.referenceType,
    this.referenceNumber,
    required this.amount,
    required this.type,
    required this.transactionDate,
    this.description,
    this.isPosted = true,
    this.postedAt,
    this.postedBy,
    this.companyId,
    required this.createdAt,
    required this.updatedAt,
    this.party,
    this.runningBalance,
  });

  // ============================================================
  // 🏗️ fromJson
  // ============================================================

  factory PartyTransactionModel.fromJson(Map<String, dynamic> json) {
    return PartyTransactionModel(
      id: json['id'],
      partyId: json['party_id'] ?? '',
      referenceId: json['reference_id'] ?? '',
      referenceType: json['reference_type'] ?? '',
      referenceNumber: json['reference_number'],
      amount: (json['amount'] ?? 0).toDouble(),
      type: json['type'] ?? 'credit',
      transactionDate:
          DateTime.tryParse(json['transaction_date'] ?? '') ?? DateTime.now(),
      description: json['description'],
      isPosted: json['is_posted'] ?? true,
      postedAt: json['posted_at'] != null
          ? DateTime.tryParse(json['posted_at'])
          : null,
      postedBy: json['posted_by'],
      companyId: json['company_id'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      runningBalance: json['running_balance'] != null
          ? (json['running_balance'] as num).toDouble()
          : null,
    );
  }

  // ============================================================
  // 📦 toJson
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      'party_id': partyId,
      'reference_id': referenceId,
      'reference_type': referenceType,
      'reference_number': referenceNumber,
      'amount': amount,
      'type': type,
      'transaction_date': transactionDate.toIso8601String().split('T').first,
      'description': description,
      'is_posted': isPosted,
      if (postedAt != null) 'posted_at': postedAt!.toIso8601String(),
      'posted_by': postedBy,
      'company_id': companyId,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  // ============================================================
  // 📋 نسخة للتحديث
  // ============================================================

  Map<String, dynamic> toUpdateJson() {
    return {
      'amount': amount,
      'type': type,
      'transaction_date': transactionDate.toIso8601String().split('T').first,
      'description': description,
      'is_posted': isPosted,
      if (postedAt != null) 'posted_at': postedAt!.toIso8601String(),
      'posted_by': postedBy,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // ============================================================
  // 🏷️ خصائص محسوبة
  // ============================================================

  /// هل الحركة دائنة (له علينا)؟
  bool get isCredit => type == 'credit';

  /// هل الحركة مدينة (علينا له)؟
  bool get isDebit => type == 'debit';

  /// اسم نوع الحركة للعرض
  String get typeName {
    switch (type) {
      case 'credit':
        return 'tr_local_99df11'.tr();
      case 'debit':
        return 'tr_local_0b8885'.tr();
      default:
        return type;
    }
  }

  /// لون نوع الحركة
  Color get typeColor {
    switch (type) {
      case 'credit':
        return Colors.green;
      case 'debit':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  /// أيقونة نوع الحركة
  IconData get typeIcon {
    switch (type) {
      case 'credit':
        return Icons.arrow_downward;
      case 'debit':
        return Icons.arrow_upward;
      default:
        return Icons.remove;
    }
  }

  /// اسم نوع المرجع للعرض
  String get referenceTypeName {
    switch (referenceType) {
      case 'purchase_invoice':
        return '_pdf_fragment_0152'.tr();
      case 'sales_invoice':
        return 'tr_local_97ee58'.tr();
      case 'payment':
        return 'tr_local_d6137f'.tr();
      case 'receipt':
        return 'tr_local_c19626'.tr();
      case 'return_purchase':
        return 'tr_local_290a47'.tr();
      case 'return_sales':
        return 'tr_local_7bc1fa'.tr();
      case 'opening_balance':
        return '_pdf_dynamic_label_0232'.tr();
      case 'adjustment':
        return 'tr_local_31faf5'.tr();
      default:
        return referenceType;
    }
  }

  /// أيقونة نوع المرجع
  IconData get referenceTypeIcon {
    switch (referenceType) {
      case 'purchase_invoice':
        return Icons.shopping_cart;
      case 'sales_invoice':
        return Icons.receipt_long;
      case 'payment':
        return Icons.payments;
      case 'receipt':
        return Icons.attach_money;
      case 'return_purchase':
        return Icons.undo;
      case 'return_sales':
        return Icons.undo;
      case 'opening_balance':
        return Icons.start;
      case 'adjustment':
        return Icons.adjust;
      default:
        return Icons.label;
    }
  }

  /// المبلغ المنسق للعرض مع الإشارة
  String get formattedAmount {
    final sign = isCredit ? '+' : '-';
    return '$sign ${amount.toStringAsFixed(2)}';
  }

  /// المبلغ المنسق للعرض بدون إشارة
  String get formattedAmountOnly {
    return amount.toStringAsFixed(2);
  }

  /// المبلغ بالعملة (إذا كانت العملة معروفة)
  String get formattedAmountWithCurrency {
    // يمكن تمرير العملة من الخارج، هنا نستخدم افتراضي
    return '${amount.toStringAsFixed(2)} ر.ي';
  }

  /// التاريخ المنسق
  String get formattedDate {
    return '${transactionDate.year}-${transactionDate.month.toString().padLeft(2, '0')}-${transactionDate.day.toString().padLeft(2, '0')}';
  }

  /// التاريخ المنسق مع الوقت
  String get formattedDateTime {
    return '$formattedDate ${transactionDate.hour.toString().padLeft(2, '0')}:${transactionDate.minute.toString().padLeft(2, '0')}';
  }

  /// الرصيد التراكمي المنسق
  String get formattedRunningBalance {
    if (runningBalance == null) return '-';
    return runningBalance!.toStringAsFixed(2);
  }

  /// هل الحركة مرحلة؟
  bool get isPostedStatus => isPosted;

  /// اسم حالة الترحيل
  String get postedStatusName {
    return isPosted ? 'مرحلة' : 'tr_local_06b377'.tr();
  }

  /// لون حالة الترحيل
  Color get postedStatusColor {
    return isPosted ? Colors.green : Colors.orange;
  }

  // ============================================================
  // 📝 نسخة من الحركة
  // ============================================================

  PartyTransactionModel copyWith({
    String? id,
    String? partyId,
    String? referenceId,
    String? referenceType,
    String? referenceNumber,
    double? amount,
    String? type,
    DateTime? transactionDate,
    String? description,
    bool? isPosted,
    DateTime? postedAt,
    String? postedBy,
    String? companyId,
    DateTime? createdAt,
    DateTime? updatedAt,
    PartyModel? party,
    double? runningBalance,
  }) {
    return PartyTransactionModel(
      id: id ?? this.id,
      partyId: partyId ?? this.partyId,
      referenceId: referenceId ?? this.referenceId,
      referenceType: referenceType ?? this.referenceType,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      transactionDate: transactionDate ?? this.transactionDate,
      description: description ?? this.description,
      isPosted: isPosted ?? this.isPosted,
      postedAt: postedAt ?? this.postedAt,
      postedBy: postedBy ?? this.postedBy,
      companyId: companyId ?? this.companyId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      party: party ?? this.party,
      runningBalance: runningBalance ?? this.runningBalance,
    );
  }

  // ============================================================
  // 🏷️ دوال مساعدة
  // ============================================================

  /// التحقق من أن الحركة من نوع فاتورة شراء
  bool get isPurchaseInvoice => referenceType == 'purchase_invoice';

  /// التحقق من أن الحركة من نوع فاتورة مبيعات
  bool get isSalesInvoice => referenceType == 'sales_invoice';

  /// التحقق من أن الحركة من نوع دفعة
  bool get isPayment => referenceType == 'payment';

  /// التحقق من أن الحركة من نوع قبض
  bool get isReceipt => referenceType == 'receipt';

  /// التحقق من أن الحركة من نوع مرتجع شراء
  bool get isPurchaseReturn => referenceType == 'return_purchase';

  /// التحقق من أن الحركة من نوع مرتجع مبيعات
  bool get isSalesReturn => referenceType == 'return_sales';

  /// التحقق من أن الحركة من نوع رصيد افتتاحي
  bool get isOpeningBalance => referenceType == 'opening_balance';

  /// التحقق من أن الحركة من نوع تسوية
  bool get isAdjustment => referenceType == 'adjustment';

  // ============================================================
  // 📊 التحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'partyId': partyId,
      'partyName': party?.displayName ?? 'not_specified'.tr(),
      'referenceId': referenceId,
      'referenceType': referenceTypeName,
      'referenceNumber': referenceNumber ?? '-',
      'amount': amount,
      'formattedAmount': formattedAmount,
      'type': typeName,
      'typeColor': typeColor.toARGB32(),
      'date': formattedDate,
      'description': description ?? '-',
      'isPosted': isPosted,
      'postedStatus': postedStatusName,
      'runningBalance': runningBalance,
      'formattedRunningBalance': formattedRunningBalance,
    };
  }

  @override
  String toString() {
    return 'PartyTransactionModel(id: $id, partyId: $partyId, referenceType: $referenceType, amount: $amount, type: $type, date: $formattedDate)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PartyTransactionModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
