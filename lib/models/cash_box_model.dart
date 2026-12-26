// lib/models/cash_box_model.dart

import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class CashBoxModel {
  final String? id;
  final String companyId;
  final String? branchId;
  final String code;
  final String name;
  final String nameAr;
  final String boxType;

  // الرصيد الافتتاحي مخزن في cash_boxes.
  final double openingBalance;

  // ✅ الرصيد الحالي — يُقرأ من base_currency_balance
  // الذي يُحدَّث من RPC sync_cash_box_balance_v2
  final double currentBalance;

  final String currencyCode;
  final double? baseCurrencyBalance;
  final double? exchangeRate;
  final String? periodId;
  final bool isActive;
  final bool isDefault;
  final bool isClosed;
  final DateTime? closedAt;
  final String? closedBy;
  final String? description;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
  final DateTime? deletedAt;
  final String? deletedBy;
  final String? accountId;
  final String? branchName;
  final String? periodName;
  final String? closedByName;
  final String? companyCurrencyCode;
  final DateTime? lastTransactionAt;
  final String? openedBy;
  final DateTime? openedAt;

  CashBoxModel({
    this.id,
    required this.companyId,
    this.branchId,
    required this.code,
    required this.name,
    required this.nameAr,
    this.boxType = 'main',
    this.openingBalance = 0,
    this.currentBalance = 0,
    this.currencyCode = 'YER',
    this.baseCurrencyBalance,
    this.exchangeRate = 1.0,
    this.periodId,
    this.isActive = true,
    this.isDefault = false,
    this.isClosed = false,
    this.closedAt,
    this.closedBy,
    this.description,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
    this.deletedAt,
    this.deletedBy,
    this.accountId,
    this.branchName,
    this.periodName,
    this.closedByName,
    this.companyCurrencyCode,
    this.lastTransactionAt,
    this.openedBy,
    this.openedAt,
  });

  String get displayName => nameAr.isNotEmpty ? nameAr : name;

  String get displayCode => code;

  String get boxTypeName {
    switch (boxType) {
      case 'main':
        return 'tr_local_cc80f9'.tr();
      case 'secondary':
        return 'tr_local_2e9cd7'.tr();
      case 'pos':
        return 'tr_local_2c00fc'.tr();
      case 'petty':
        return 'tr_local_46e829'.tr();
      default:
        return boxType;
    }
  }

  Color get boxTypeColor {
    switch (boxType) {
      case 'main':
        return Colors.blue;
      case 'secondary':
        return Colors.green;
      case 'pos':
        return Colors.orange;
      case 'petty':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  IconData get boxTypeIcon {
    switch (boxType) {
      case 'main':
        return Icons.account_balance;
      case 'secondary':
        return Icons.account_balance_wallet;
      case 'pos':
        return Icons.point_of_sale;
      case 'petty':
        return Icons.money;
      default:
        return Icons.account_balance;
    }
  }

  bool get isMainBox => boxType == 'main';
  bool get isSecondaryBox => boxType == 'secondary';
  bool get isPosBox => boxType == 'pos';
  bool get isPettyBox => boxType == 'petty';
  bool get hasBranch => branchId != null && branchId!.isNotEmpty;
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  bool get hasAccount => accountId != null && accountId!.isNotEmpty;
  bool get hasLastTransaction => lastTransactionAt != null;
  bool get isOpened => openedAt != null;

  String get statusName => isClosed ? 'مغلق' : (isActive ? 'نشط' : 'filter_inactive'.tr());

  Color get statusColor =>
      isClosed ? Colors.red : (isActive ? Colors.green : Colors.grey);

  String get formattedLastTransaction {
    if (lastTransactionAt == null) {
      return '_pdf_dynamic_label_0305'.tr();
    }

    final date = lastTransactionAt!;

    return '${date.year}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // JSON -> Model
  // ============================================================
  // ✅ current_balance يُقرأ من base_currency_balance
  //    (المصدر الرسمي بعد إزالة cash_box_summary)
  // ============================================================

  factory CashBoxModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return CashBoxModel(
      id: json['id'] as String?,
      companyId: json['company_id'] as String? ?? '',
      branchId: json['branch_id'] as String?,
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      nameAr: json['name_ar'] as String? ?? '',
      boxType: json['box_type'] as String? ?? 'main',
      openingBalance: (json['opening_balance'] as num?)?.toDouble() ?? 0.0,

      // ✅ current_balance — نقرأه من base_currency_balance
      //    مع احتياطي current_balance (للتوافق)
      currentBalance: (json['current_balance'] as num?)?.toDouble() ??
          (json['base_currency_balance'] as num?)?.toDouble() ??
          0.0,

      currencyCode: json['currency_code'] as String? ?? 'YER',
      baseCurrencyBalance: (json['base_currency_balance'] as num?)?.toDouble(),
      exchangeRate: (json['exchange_rate'] as num?)?.toDouble() ?? 1.0,
      periodId: json['period_id'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      isDefault: json['is_default'] as bool? ?? false,
      isClosed: json['is_closed'] as bool? ?? false,
      closedAt: json['closed_at'] != null
          ? DateTime.tryParse(
              json['closed_at'].toString(),
            )
          : null,
      closedBy: json['closed_by'] as String?,
      description: json['description'] as String?,
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.tryParse(
            json['created_at']?.toString() ?? '',
          ) ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(
            json['updated_at']?.toString() ?? '',
          ) ??
          DateTime.now(),
      isDeleted: json['is_deleted'] as bool? ?? false,
      deletedAt: json['deleted_at'] != null
          ? DateTime.tryParse(
              json['deleted_at'].toString(),
            )
          : null,
      deletedBy: json['deleted_by'] as String?,
      accountId: json['account_id'] as String?,
      branchName: json['branch_name'] as String?,
      periodName: json['period_name'] as String?,
      closedByName: json['closed_by_name'] as String?,
      companyCurrencyCode: json['company_currency_code'] as String?,
      lastTransactionAt: json['last_transaction_at'] != null
          ? DateTime.tryParse(
              json['last_transaction_at'].toString(),
            )
          : null,
      openedBy: json['opened_by'] as String?,
      openedAt: json['opened_at'] != null
          ? DateTime.tryParse(
              json['opened_at'].toString(),
            )
          : null,
    );
  }

  // ============================================================
  // Model -> JSON
  // ============================================================
  // current_balance غير موجود هنا — يُحسب من journal_details
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'company_id': companyId,
      if (branchId != null) 'branch_id': branchId,
      'code': code,
      'name': name,
      'name_ar': nameAr,
      'box_type': boxType,
      'opening_balance': openingBalance,
      'currency_code': currencyCode,
      if (baseCurrencyBalance != null)
        'base_currency_balance': baseCurrencyBalance,
      if (exchangeRate != null) 'exchange_rate': exchangeRate,
      if (periodId != null) 'period_id': periodId,
      'is_active': isActive,
      'is_default': isDefault,
      'is_closed': isClosed,
      if (closedAt != null) 'closed_at': closedAt!.toIso8601String(),
      if (closedBy != null) 'closed_by': closedBy,
      if (description != null) 'description': description,
      if (createdBy != null) 'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'is_deleted': isDeleted,
      if (deletedAt != null) 'deleted_at': deletedAt!.toIso8601String(),
      if (deletedBy != null) 'deleted_by': deletedBy,
      if (accountId != null) 'account_id': accountId,
      if (companyCurrencyCode != null)
        'company_currency_code': companyCurrencyCode,
      if (lastTransactionAt != null)
        'last_transaction_at': lastTransactionAt!.toIso8601String(),
      if (openedBy != null) 'opened_by': openedBy,
      if (openedAt != null) 'opened_at': openedAt!.toIso8601String(),
    };
  }

  CashBoxModel copyWith({
    String? id,
    String? companyId,
    String? branchId,
    String? code,
    String? name,
    String? nameAr,
    String? boxType,
    double? openingBalance,
    double? currentBalance,
    String? currencyCode,
    double? baseCurrencyBalance,
    double? exchangeRate,
    String? periodId,
    bool? isActive,
    bool? isDefault,
    bool? isClosed,
    DateTime? closedAt,
    String? closedBy,
    String? description,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    DateTime? deletedAt,
    String? deletedBy,
    String? accountId,
    String? branchName,
    String? periodName,
    String? closedByName,
    String? companyCurrencyCode,
    DateTime? lastTransactionAt,
    String? openedBy,
    DateTime? openedAt,
  }) {
    return CashBoxModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      branchId: branchId ?? this.branchId,
      code: code ?? this.code,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      boxType: boxType ?? this.boxType,
      openingBalance: openingBalance ?? this.openingBalance,
      currentBalance: currentBalance ?? this.currentBalance,
      currencyCode: currencyCode ?? this.currencyCode,
      baseCurrencyBalance: baseCurrencyBalance ?? this.baseCurrencyBalance,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      periodId: periodId ?? this.periodId,
      isActive: isActive ?? this.isActive,
      isDefault: isDefault ?? this.isDefault,
      isClosed: isClosed ?? this.isClosed,
      closedAt: closedAt ?? this.closedAt,
      closedBy: closedBy ?? this.closedBy,
      description: description ?? this.description,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      deletedBy: deletedBy ?? this.deletedBy,
      accountId: accountId ?? this.accountId,
      branchName: branchName ?? this.branchName,
      periodName: periodName ?? this.periodName,
      closedByName: closedByName ?? this.closedByName,
      companyCurrencyCode: companyCurrencyCode ?? this.companyCurrencyCode,
      lastTransactionAt: lastTransactionAt ?? this.lastTransactionAt,
      openedBy: openedBy ?? this.openedBy,
      openedAt: openedAt ?? this.openedAt,
    );
  }

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'code': code,
      'name': displayName,
      'type': boxTypeName,
      'typeColor': boxTypeColor.toARGB32(),
      'currentBalance': currentBalance,
      'openingBalance': openingBalance,
      'currency': currencyCode,
      'branch': branchName ?? 'not_specified'.tr(),
      'status': statusName,
      'isDefault': isDefault,
      'isClosed': isClosed,
      'description': description ?? '',
      'accountId': accountId,
      'hasAccount': hasAccount,
      'lastTransaction': formattedLastTransaction,
      'hasLastTransaction': hasLastTransaction,
      'isOpened': isOpened,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is CashBoxModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'CashBoxModel('
        'id: $id, '
        'code: $code, '
        'name: $displayName, '
        'type: $boxType, '
        'currentBalance: $currentBalance $currencyCode, '
        'accountId: $accountId'
        ')';
  }
}

// ============================================================
// إغلاق الصندوق
// ============================================================

class CashBoxClosingModel {
  final String? id;
  final String cashBoxId;
  final DateTime closingDate;
  final double openingBalance;
  final double expectedBalance;
  final double actualBalance;
  final double difference;
  final double totalReceipts;
  final double totalPayments;
  final double totalTransfers;
  final String? notes;
  final String? closedBy;
  final DateTime createdAt;
  final String companyId;
  final String? periodId;
  final String? cashBoxName;
  final String? closedByName;
  final String? periodName;

  CashBoxClosingModel({
    this.id,
    required this.cashBoxId,
    required this.closingDate,
    required this.openingBalance,
    required this.expectedBalance,
    required this.actualBalance,
    required this.difference,
    this.totalReceipts = 0,
    this.totalPayments = 0,
    this.totalTransfers = 0,
    this.notes,
    this.closedBy,
    required this.createdAt,
    required this.companyId,
    this.periodId,
    this.cashBoxName,
    this.closedByName,
    this.periodName,
  });

  bool get isBalanced => difference.abs() < 0.001;
  bool get isPositiveDiff => difference > 0;
  bool get isNegativeDiff => difference < 0;

  String get differenceStatus {
    if (isBalanced) return '_pdf_fragment_0166'.tr();
    if (isPositiveDiff) return 'tr_local_6a8330'.tr();
    return 'tr_local_d3978b'.tr();
  }

  Color get differenceColor {
    if (isBalanced) return Colors.green;
    if (isPositiveDiff) return Colors.orange;
    return Colors.red;
  }

  String get formattedOpeningBalance => openingBalance.toStringAsFixed(2);
  String get formattedExpectedBalance => expectedBalance.toStringAsFixed(2);
  String get formattedActualBalance => actualBalance.toStringAsFixed(2);
  String get formattedDifference => difference.abs().toStringAsFixed(2);

  factory CashBoxClosingModel.fromJson(Map<String, dynamic> json) {
    return CashBoxClosingModel(
      id: json['id'] as String?,
      cashBoxId: json['cash_box_id'] as String? ?? '',
      closingDate: DateTime.tryParse(
            json['closing_date']?.toString() ?? '',
          ) ??
          DateTime.now(),
      openingBalance: (json['opening_balance'] as num?)?.toDouble() ?? 0.0,
      expectedBalance: (json['expected_balance'] as num?)?.toDouble() ?? 0.0,
      actualBalance: (json['actual_balance'] as num?)?.toDouble() ?? 0.0,
      difference: (json['difference'] as num?)?.toDouble() ?? 0.0,
      totalReceipts: (json['total_receipts'] as num?)?.toDouble() ?? 0.0,
      totalPayments: (json['total_payments'] as num?)?.toDouble() ?? 0.0,
      totalTransfers: (json['total_transfers'] as num?)?.toDouble() ?? 0.0,
      notes: json['notes'] as String?,
      closedBy: json['closed_by'] as String?,
      createdAt: DateTime.tryParse(
            json['created_at']?.toString() ?? '',
          ) ??
          DateTime.now(),
      companyId: json['company_id'] as String? ?? '',
      periodId: json['period_id'] as String?,
      cashBoxName: json['cash_box_name'] as String?,
      closedByName: json['closed_by_name'] as String?,
      periodName: json['period_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'cash_box_id': cashBoxId,
      'closing_date': closingDate.toIso8601String().split('T').first,
      'opening_balance': openingBalance,
      'expected_balance': expectedBalance,
      'actual_balance': actualBalance,
      'difference': difference,
      'total_receipts': totalReceipts,
      'total_payments': totalPayments,
      'total_transfers': totalTransfers,
      if (notes != null) 'notes': notes,
      if (closedBy != null) 'closed_by': closedBy,
      'created_at': createdAt.toIso8601String(),
      'company_id': companyId,
      if (periodId != null) 'period_id': periodId,
    };
  }

  CashBoxClosingModel copyWith({
    String? id,
    String? cashBoxId,
    DateTime? closingDate,
    double? openingBalance,
    double? expectedBalance,
    double? actualBalance,
    double? difference,
    double? totalReceipts,
    double? totalPayments,
    double? totalTransfers,
    String? notes,
    String? closedBy,
    DateTime? createdAt,
    String? companyId,
    String? periodId,
    String? cashBoxName,
    String? closedByName,
    String? periodName,
  }) {
    return CashBoxClosingModel(
      id: id ?? this.id,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      closingDate: closingDate ?? this.closingDate,
      openingBalance: openingBalance ?? this.openingBalance,
      expectedBalance: expectedBalance ?? this.expectedBalance,
      actualBalance: actualBalance ?? this.actualBalance,
      difference: difference ?? this.difference,
      totalReceipts: totalReceipts ?? this.totalReceipts,
      totalPayments: totalPayments ?? this.totalPayments,
      totalTransfers: totalTransfers ?? this.totalTransfers,
      notes: notes ?? this.notes,
      closedBy: closedBy ?? this.closedBy,
      createdAt: createdAt ?? this.createdAt,
      companyId: companyId ?? this.companyId,
      periodId: periodId ?? this.periodId,
      cashBoxName: cashBoxName ?? this.cashBoxName,
      closedByName: closedByName ?? this.closedByName,
      periodName: periodName ?? this.periodName,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CashBoxClosingModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'CashBoxClosingModel('
        'id: $id, '
        'boxId: $cashBoxId, '
        'date: $closingDate, '
        'diff: $difference'
        ')';
  }
}

// ============================================================
// ملخص الصندوق
// ============================================================

class CashBoxSummaryModel {
  final String id;
  final String code;
  final String name;
  final String boxType;

  // ✅ الرصيد الحالي — يُقرأ من base_currency_balance
  final double currentBalance;

  final String currencyCode;
  final String? branchId;
  final String? branchName;
  final int transactionCount;
  final double totalReceipts;
  final double totalPayments;
  final double totalTransfersIn;
  final double totalTransfersOut;
  final DateTime? lastTransactionAt;
  final String? accountId;

  CashBoxSummaryModel({
    required this.id,
    required this.code,
    required this.name,
    required this.boxType,
    required this.currentBalance,
    required this.currencyCode,
    this.branchId,
    this.branchName,
    this.transactionCount = 0,
    this.totalReceipts = 0,
    this.totalPayments = 0,
    this.totalTransfersIn = 0,
    this.totalTransfersOut = 0,
    this.lastTransactionAt,
    this.accountId,
  });

  double get netMovement =>
      totalReceipts + totalTransfersIn - totalPayments - totalTransfersOut;

  String get boxTypeName => CashBoxModel(
        boxType: boxType,
        name: '',
        nameAr: '',
        companyId: '',
        code: '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ).boxTypeName;

  factory CashBoxSummaryModel.fromJson(Map<String, dynamic> json) {
    return CashBoxSummaryModel(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      name: json['name_ar'] as String? ?? json['name'] as String? ?? '',
      boxType: json['box_type'] as String? ?? 'main',

      // ✅ current_balance من base_currency_balance
      currentBalance: (json['current_balance'] as num?)?.toDouble() ??
          (json['base_currency_balance'] as num?)?.toDouble() ??
          0.0,

      currencyCode: json['currency_code'] as String? ?? 'YER',
      branchId: json['branch_id'] as String?,
      branchName: json['branch_name'] as String?,
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      totalReceipts: (json['total_receipts'] as num?)?.toDouble() ?? 0.0,
      totalPayments: (json['total_payments'] as num?)?.toDouble() ?? 0.0,
      totalTransfersIn: (json['total_transfers_in'] as num?)?.toDouble() ?? 0.0,
      totalTransfersOut:
          (json['total_transfers_out'] as num?)?.toDouble() ?? 0.0,
      lastTransactionAt: json['last_transaction_at'] != null
          ? DateTime.tryParse(json['last_transaction_at'].toString())
          : null,
      accountId: json['account_id'] as String?,
    );
  }
}
