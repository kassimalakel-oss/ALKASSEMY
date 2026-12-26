// lib/models/transaction_model.dart
// ============================================================
// 📝 نموذج المعاملة (Transaction)
// ============================================================
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class TransactionModel {
  final String? id;
  final String companyId;
  final String? branchId;
  final String? cashBoxId;
  final String? periodId;
  final String? costCenterId;
  final String transactionNumber;
  final DateTime transactionDate;
  final String
      transactionType; // sale, purchase, expense, income, transfer, adjustment, receipt, payment
  final String? referenceNumber;
  final String? referenceId;
  final String? contactId;
  final String? contactName;
  final String? contactType; // customer, supplier, employee, other
  final double amount;
  final double? amountInBaseCurrency;
  final String currencyCode;
  final double? exchangeRate;
  final String? description;
  final String? notes;
  final String status; // draft, posted, approved, cancelled, voided
  final String? createdBy;
  final String? approvedBy;
  final DateTime? approvedAt;
  final String? postedBy;
  final DateTime? postedAt;
  final String? cancelledBy;
  final DateTime? cancelledAt;
  final String? cancellationReason;
  final bool isVoided;
  final String? voidedBy;
  final DateTime? voidedAt;
  final String? voidReason;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
  final DateTime? deletedAt;
  final String? deletedBy;

  // بيانات إضافية من العلاقات
  final String? branchName;
  final String? cashBoxName;
  final String? periodName;
  final String? costCenterName;
  final String? createdByName;
  final String? approvedByName;
  final List<TransactionItemModel>? items;

  TransactionModel({
    this.id,
    required this.companyId,
    this.branchId,
    this.cashBoxId,
    this.periodId,
    this.costCenterId,
    required this.transactionNumber,
    required this.transactionDate,
    required this.transactionType,
    this.referenceNumber,
    this.referenceId,
    this.contactId,
    this.contactName,
    this.contactType,
    required this.amount,
    this.amountInBaseCurrency,
    required this.currencyCode,
    this.exchangeRate,
    this.description,
    this.notes,
    this.status = 'draft',
    this.createdBy,
    this.approvedBy,
    this.approvedAt,
    this.postedBy,
    this.postedAt,
    this.cancelledBy,
    this.cancelledAt,
    this.cancellationReason,
    this.isVoided = false,
    this.voidedBy,
    this.voidedAt,
    this.voidReason,
    this.metadata,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
    this.deletedAt,
    this.deletedBy,
    this.branchName,
    this.cashBoxName,
    this.periodName,
    this.costCenterName,
    this.createdByName,
    this.approvedByName,
    this.items,
  });

  // ============================================================
  // 🏷️ Getters
  // ============================================================

  bool get isDraft => status == 'draft';
  bool get isPosted => status == 'posted';
  bool get isApproved => status == 'approved';
  bool get isCancelled => status == 'cancelled';
  bool get isVoidedStatus => status == 'voided' || isVoided;
  bool get isActive => !isCancelled && !isVoidedStatus && !isDeleted;

  bool get isSale => transactionType == 'sale';
  bool get isPurchase => transactionType == 'purchase';
  bool get isExpense => transactionType == 'expense';
  bool get isIncome => transactionType == 'income';
  bool get isTransfer => transactionType == 'transfer';
  bool get isAdjustment => transactionType == 'adjustment';
  bool get isReceipt => transactionType == 'receipt';
  bool get isPayment => transactionType == 'payment';

  String get transactionTypeName {
    switch (transactionType) {
      case 'sale':
        return 'tr_local_035b54'.tr();
      case 'purchase':
        return '_pdf_fragment_0173'.tr();
      case 'expense':
        return 'expense'.tr();
      case 'income':
        return 'revenue'.tr();
      case 'transfer':
        return '_pdf_fragment_0084'.tr();
      case 'adjustment':
        return 'tr_local_31faf5'.tr();
      case 'receipt':
        return 'tr_local_c19626'.tr();
      case 'payment':
        return 'tr_local_d58f46'.tr();
      default:
        return transactionType;
    }
  }

  String get statusName {
    switch (status) {
      case 'draft':
        return '_pdf_dynamic_label_0327'.tr();
      case 'posted':
        return '_pdf_dynamic_label_0322'.tr();
      case 'approved':
        return 'tr_local_2bf0e1'.tr();
      case 'cancelled':
        return '_pdf_fragment_0191'.tr();
      case 'voided':
        return 'tr_local_598750'.tr();
      default:
        return status;
    }
  }

  Color get statusColor {
    switch (status) {
      case 'draft':
        return Colors.grey;
      case 'posted':
        return Colors.blue;
      case 'approved':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      case 'voided':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  bool get hasBranch => branchId != null && branchId!.isNotEmpty;
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  bool get hasCostCenter => costCenterId != null && costCenterId!.isNotEmpty;
  bool get hasContact => contactId != null && contactId!.isNotEmpty;
  bool get hasItems => items != null && items!.isNotEmpty;

  String get formattedAmount {
    return '${amount.toStringAsFixed(2)} $currencyCode';
  }

  // ============================================================
  // 📥 fromJson / 📤 toJson
  // ============================================================

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    // معالجة العناصر إذا وجدت
    List<TransactionItemModel>? parsedItems;
    if (json['items'] != null && json['items'] is List) {
      parsedItems = (json['items'] as List)
          .map((item) => TransactionItemModel.fromJson(item))
          .toList();
    }

    return TransactionModel(
      id: json['id'] as String?,
      companyId: json['company_id'] as String? ?? '',
      branchId: json['branch_id'] as String?,
      cashBoxId: json['cash_box_id'] as String?,
      periodId: json['period_id'] as String?,
      costCenterId: json['cost_center_id'] as String?,
      transactionNumber: json['transaction_number'] as String? ?? '',
      transactionDate:
          DateTime.tryParse(json['transaction_date'] ?? '') ?? DateTime.now(),
      transactionType: json['transaction_type'] as String? ?? '',
      referenceNumber: json['reference_number'] as String?,
      referenceId: json['reference_id'] as String?,
      contactId: json['contact_id'] as String?,
      contactName: json['contact_name'] as String?,
      contactType: json['contact_type'] as String?,
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      amountInBaseCurrency:
          (json['amount_in_base_currency'] as num?)?.toDouble(),
      currencyCode: json['currency_code'] as String? ?? 'YER',
      exchangeRate: (json['exchange_rate'] as num?)?.toDouble(),
      description: json['description'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String? ?? 'draft',
      createdBy: json['created_by'] as String?,
      approvedBy: json['approved_by'] as String?,
      approvedAt: json['approved_at'] != null
          ? DateTime.tryParse(json['approved_at'])
          : null,
      postedBy: json['posted_by'] as String?,
      postedAt: json['posted_at'] != null
          ? DateTime.tryParse(json['posted_at'])
          : null,
      cancelledBy: json['cancelled_by'] as String?,
      cancelledAt: json['cancelled_at'] != null
          ? DateTime.tryParse(json['cancelled_at'])
          : null,
      cancellationReason: json['cancellation_reason'] as String?,
      isVoided: json['is_voided'] ?? false,
      voidedBy: json['voided_by'] as String?,
      voidedAt: json['voided_at'] != null
          ? DateTime.tryParse(json['voided_at'])
          : null,
      voidReason: json['void_reason'] as String?,
      metadata: json['metadata'] != null
          ? Map<String, dynamic>.from(json['metadata'])
          : null,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      isDeleted: json['is_deleted'] ?? false,
      deletedAt: json['deleted_at'] != null
          ? DateTime.tryParse(json['deleted_at'])
          : null,
      deletedBy: json['deleted_by'] as String?,
      branchName: json['branch_name'] as String?,
      cashBoxName: json['cash_box_name'] as String?,
      periodName: json['period_name'] as String?,
      costCenterName: json['cost_center_name'] as String?,
      createdByName: json['created_by_name'] as String?,
      approvedByName: json['approved_by_name'] as String?,
      items: parsedItems,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'company_id': companyId,
      if (branchId != null) 'branch_id': branchId,
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      if (periodId != null) 'period_id': periodId,
      if (costCenterId != null) 'cost_center_id': costCenterId,
      'transaction_number': transactionNumber,
      'transaction_date': transactionDate.toIso8601String(),
      'transaction_type': transactionType,
      if (referenceNumber != null) 'reference_number': referenceNumber,
      if (referenceId != null) 'reference_id': referenceId,
      if (contactId != null) 'contact_id': contactId,
      if (contactName != null) 'contact_name': contactName,
      if (contactType != null) 'contact_type': contactType,
      'amount': amount,
      if (amountInBaseCurrency != null)
        'amount_in_base_currency': amountInBaseCurrency,
      'currency_code': currencyCode,
      if (exchangeRate != null) 'exchange_rate': exchangeRate,
      if (description != null) 'description': description,
      if (notes != null) 'notes': notes,
      'status': status,
      if (createdBy != null) 'created_by': createdBy,
      if (approvedBy != null) 'approved_by': approvedBy,
      if (approvedAt != null) 'approved_at': approvedAt?.toIso8601String(),
      if (postedBy != null) 'posted_by': postedBy,
      if (postedAt != null) 'posted_at': postedAt?.toIso8601String(),
      if (cancelledBy != null) 'cancelled_by': cancelledBy,
      if (cancelledAt != null) 'cancelled_at': cancelledAt?.toIso8601String(),
      if (cancellationReason != null) 'cancellation_reason': cancellationReason,
      'is_voided': isVoided,
      if (voidedBy != null) 'voided_by': voidedBy,
      if (voidedAt != null) 'voided_at': voidedAt?.toIso8601String(),
      if (voidReason != null) 'void_reason': voidReason,
      if (metadata != null) 'metadata': metadata,
      'created_at': createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
      'is_deleted': isDeleted,
      if (deletedAt != null) 'deleted_at': deletedAt?.toIso8601String(),
      if (deletedBy != null) 'deleted_by': deletedBy,
    };
  }

  // ============================================================
  // 📋 نسخة معدلة
  // ============================================================

  TransactionModel copyWith({
    String? id,
    String? companyId,
    String? branchId,
    String? cashBoxId,
    String? periodId,
    String? costCenterId,
    String? transactionNumber,
    DateTime? transactionDate,
    String? transactionType,
    String? referenceNumber,
    String? referenceId,
    String? contactId,
    String? contactName,
    String? contactType,
    double? amount,
    double? amountInBaseCurrency,
    String? currencyCode,
    double? exchangeRate,
    String? description,
    String? notes,
    String? status,
    String? createdBy,
    String? approvedBy,
    DateTime? approvedAt,
    String? postedBy,
    DateTime? postedAt,
    String? cancelledBy,
    DateTime? cancelledAt,
    String? cancellationReason,
    bool? isVoided,
    String? voidedBy,
    DateTime? voidedAt,
    String? voidReason,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    DateTime? deletedAt,
    String? deletedBy,
    String? branchName,
    String? cashBoxName,
    String? periodName,
    String? costCenterName,
    String? createdByName,
    String? approvedByName,
    List<TransactionItemModel>? items,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      branchId: branchId ?? this.branchId,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      periodId: periodId ?? this.periodId,
      costCenterId: costCenterId ?? this.costCenterId,
      transactionNumber: transactionNumber ?? this.transactionNumber,
      transactionDate: transactionDate ?? this.transactionDate,
      transactionType: transactionType ?? this.transactionType,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      referenceId: referenceId ?? this.referenceId,
      contactId: contactId ?? this.contactId,
      contactName: contactName ?? this.contactName,
      contactType: contactType ?? this.contactType,
      amount: amount ?? this.amount,
      amountInBaseCurrency: amountInBaseCurrency ?? this.amountInBaseCurrency,
      currencyCode: currencyCode ?? this.currencyCode,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      approvedBy: approvedBy ?? this.approvedBy,
      approvedAt: approvedAt ?? this.approvedAt,
      postedBy: postedBy ?? this.postedBy,
      postedAt: postedAt ?? this.postedAt,
      cancelledBy: cancelledBy ?? this.cancelledBy,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      isVoided: isVoided ?? this.isVoided,
      voidedBy: voidedBy ?? this.voidedBy,
      voidedAt: voidedAt ?? this.voidedAt,
      voidReason: voidReason ?? this.voidReason,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      deletedBy: deletedBy ?? this.deletedBy,
      branchName: branchName ?? this.branchName,
      cashBoxName: cashBoxName ?? this.cashBoxName,
      periodName: periodName ?? this.periodName,
      costCenterName: costCenterName ?? this.costCenterName,
      createdByName: createdByName ?? this.createdByName,
      approvedByName: approvedByName ?? this.approvedByName,
      items: items ?? this.items,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'number': transactionNumber,
      'date': transactionDate.toString(),
      'type': transactionTypeName,
      'status': statusName,
      'amount': amount,
      'currency': currencyCode,
      'branch': branchName ?? 'not_specified'.tr(),
      'cashBox': cashBoxName ?? 'not_specified'.tr(),
      'period': periodName ?? 'not_specified'.tr(),
      'costCenter': costCenterName ?? 'not_specified'.tr(),
      'contact': contactName ?? 'not_specified'.tr(),
      'description': description ?? '',
      'hasItems': hasItems,
      'itemCount': items?.length ?? 0,
    };
  }

  // ============================================================
  // ✅ مقارنة
  // ============================================================

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TransactionModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'TransactionModel(id: $id, number: $transactionNumber, type: $transactionType, amount: $amount $currencyCode)';
  }
}

// ============================================================
// 📦 نموذج عناصر المعاملة
// ============================================================

class TransactionItemModel {
  final String? id;
  final String transactionId;
  final String? productId;
  final String? productCode;
  final String? productName;
  final String? productNameAr;
  final int quantity;
  final double unitPrice;
  final double totalPrice;
  final double? discount;
  final double? taxRate;
  final double? taxAmount;
  final String? unitOfMeasure;
  final String? description;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;
  final DateTime updatedAt;

  TransactionItemModel({
    this.id,
    required this.transactionId,
    this.productId,
    this.productCode,
    this.productName,
    this.productNameAr,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    this.discount,
    this.taxRate,
    this.taxAmount,
    this.unitOfMeasure,
    this.description,
    this.metadata,
    required this.createdAt,
    required this.updatedAt,
  });

  String get productDisplayName => productNameAr?.isNotEmpty == true
      ? productNameAr!
      : productName ?? 'not_specified'.tr();
  double get subtotal => unitPrice * quantity;
  double get totalAfterDiscount => totalPrice - (discount ?? 0);
  double get totalWithTax => totalAfterDiscount + (taxAmount ?? 0);

  factory TransactionItemModel.fromJson(Map<String, dynamic> json) {
    return TransactionItemModel(
      id: json['id'] as String?,
      transactionId: json['transaction_id'] as String? ?? '',
      productId: json['product_id'] as String?,
      productCode: json['product_code'] as String?,
      productName: json['product_name'] as String?,
      productNameAr: json['product_name_ar'] as String?,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      unitPrice: (json['unit_price'] as num?)?.toDouble() ?? 0,
      totalPrice: (json['total_price'] as num?)?.toDouble() ?? 0,
      discount: (json['discount'] as num?)?.toDouble(),
      taxRate: (json['tax_rate'] as num?)?.toDouble(),
      taxAmount: (json['tax_amount'] as num?)?.toDouble(),
      unitOfMeasure: json['unit_of_measure'] as String?,
      description: json['description'] as String?,
      metadata: json['metadata'] != null
          ? Map<String, dynamic>.from(json['metadata'])
          : null,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'transaction_id': transactionId,
      if (productId != null) 'product_id': productId,
      if (productCode != null) 'product_code': productCode,
      if (productName != null) 'product_name': productName,
      if (productNameAr != null) 'product_name_ar': productNameAr,
      'quantity': quantity,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      if (discount != null) 'discount': discount,
      if (taxRate != null) 'tax_rate': taxRate,
      if (taxAmount != null) 'tax_amount': taxAmount,
      if (unitOfMeasure != null) 'unit_of_measure': unitOfMeasure,
      if (description != null) 'description': description,
      if (metadata != null) 'metadata': metadata,
      'created_at': createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  TransactionItemModel copyWith({
    String? id,
    String? transactionId,
    String? productId,
    String? productCode,
    String? productName,
    String? productNameAr,
    int? quantity,
    double? unitPrice,
    double? totalPrice,
    double? discount,
    double? taxRate,
    double? taxAmount,
    String? unitOfMeasure,
    String? description,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TransactionItemModel(
      id: id ?? this.id,
      transactionId: transactionId ?? this.transactionId,
      productId: productId ?? this.productId,
      productCode: productCode ?? this.productCode,
      productName: productName ?? this.productName,
      productNameAr: productNameAr ?? this.productNameAr,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      totalPrice: totalPrice ?? this.totalPrice,
      discount: discount ?? this.discount,
      taxRate: taxRate ?? this.taxRate,
      taxAmount: taxAmount ?? this.taxAmount,
      unitOfMeasure: unitOfMeasure ?? this.unitOfMeasure,
      description: description ?? this.description,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

// ============================================================
// 📊 نموذج ملخص المعاملات
// ============================================================

class TransactionSummaryModel {
  final int totalTransactions;
  final double totalAmount;
  final int draftCount;
  final int postedCount;
  final int approvedCount;
  final int cancelledCount;
  final int voidedCount;
  final Map<String, double> amountByType;
  final Map<String, int> countByType;
  final Map<String, double> amountByBranch;
  final Map<String, double> amountByCashBox;
  final Map<String, double> amountByPeriod;
  final Map<String, double> amountByCostCenter;
  final DateTime? fromDate;
  final DateTime? toDate;

  TransactionSummaryModel({
    this.totalTransactions = 0,
    this.totalAmount = 0,
    this.draftCount = 0,
    this.postedCount = 0,
    this.approvedCount = 0,
    this.cancelledCount = 0,
    this.voidedCount = 0,
    this.amountByType = const {},
    this.countByType = const {},
    this.amountByBranch = const {},
    this.amountByCashBox = const {},
    this.amountByPeriod = const {},
    this.amountByCostCenter = const {},
    this.fromDate,
    this.toDate,
  });

  factory TransactionSummaryModel.fromJson(Map<String, dynamic> json) {
    return TransactionSummaryModel(
      totalTransactions: (json['total_transactions'] as num?)?.toInt() ?? 0,
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0,
      draftCount: (json['draft_count'] as num?)?.toInt() ?? 0,
      postedCount: (json['posted_count'] as num?)?.toInt() ?? 0,
      approvedCount: (json['approved_count'] as num?)?.toInt() ?? 0,
      cancelledCount: (json['cancelled_count'] as num?)?.toInt() ?? 0,
      voidedCount: (json['voided_count'] as num?)?.toInt() ?? 0,
      amountByType: Map<String, double>.from(json['amount_by_type'] ?? {}),
      countByType: Map<String, int>.from(json['count_by_type'] ?? {}),
      amountByBranch: Map<String, double>.from(json['amount_by_branch'] ?? {}),
      amountByCashBox:
          Map<String, double>.from(json['amount_by_cash_box'] ?? {}),
      amountByPeriod: Map<String, double>.from(json['amount_by_period'] ?? {}),
      amountByCostCenter:
          Map<String, double>.from(json['amount_by_cost_center'] ?? {}),
      fromDate: json['from_date'] != null
          ? DateTime.tryParse(json['from_date'])
          : null,
      toDate:
          json['to_date'] != null ? DateTime.tryParse(json['to_date']) : null,
    );
  }
}
