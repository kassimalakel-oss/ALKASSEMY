// lib/models/pos_session_model.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'period_model.dart'; // ✅ إضافة
import 'cash_box_model.dart'; // 🆕 إضافة

class PosSessionModel {
  final String? id;
  final String companyId;
  final String branchId;
  final String warehouseId;
  final String cashierId;
  final String sessionNumber;
  final DateTime openedAt;
  final DateTime? closedAt;
  final String? closedBy;
  final double openingBalance;
  final double closingBalance;
  final double expectedCash;
  final double actualCash;
  final double cashDifference;
  final double totalSales;
  final double totalCash;
  final double totalCard;
  final double totalTransfer;
  final double totalWallet;
  final int totalTransactions;
  final String status;
  final String? notes;
  final String? closingNotes;
  final bool cashDifferenceEntryCreated;
  final DateTime createdAt;

  // حقول العلاقات (للتقارير - تأتي من join في الاستعلام)
  final String? cashierName;
  final String? warehouseName;
  final String? branchName;

  // ✅ ربط الفترة المالية
  final String? periodId;
  final PeriodModel? period;
  final String? periodName;

  // 🆕 ربط الصندوق
  final String? cashBoxId;
  final CashBoxModel? cashBox;
  final String? cashBoxName;

  PosSessionModel({
    this.id,
    required this.companyId,
    required this.branchId,
    required this.warehouseId,
    required this.cashierId,
    required this.sessionNumber,
    required this.openedAt,
    this.closedAt,
    this.closedBy,
    this.openingBalance = 0,
    this.closingBalance = 0,
    this.expectedCash = 0,
    this.actualCash = 0,
    this.cashDifference = 0,
    this.totalSales = 0,
    this.totalCash = 0,
    this.totalCard = 0,
    this.totalTransfer = 0,
    this.totalWallet = 0,
    this.totalTransactions = 0,
    this.status = 'open',
    this.notes,
    this.closingNotes,
    this.cashDifferenceEntryCreated = false,
    required this.createdAt,
    this.cashierName,
    this.warehouseName,
    this.branchName,
    // ✅ الفترة
    this.periodId,
    this.period,
    this.periodName,
    // 🆕 الصندوق
    this.cashBoxId,
    this.cashBox,
    this.cashBoxName,
  });

  bool get isOpen => status == 'open';
  bool get isClosed => status == 'closed';

  String get statusText => isOpen ? 'مفتوحة' : 'filter_closed'.tr();
  Color get statusColor => isOpen ? Colors.green : Colors.red;

  // ✅ خصائص الفترة
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  String get displayPeriodName {
    if (period != null) return period!.fullName;
    if (periodName != null && periodName!.isNotEmpty) return periodName!;
    return 'lbl_بدون_فترة'.tr();
  }

  // 🆕 خصائص الصندوق
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  String get displayCashBoxName {
    if (cashBox != null) return cashBox!.displayName;
    if (cashBoxName != null && cashBoxName!.isNotEmpty) return cashBoxName!;
    return 'not_specified'.tr();
  }

  factory PosSessionModel.fromJson(Map<String, dynamic> json) {
    // دعم العلاقات
    String? cashierName;
    if (json['cashier'] != null && json['cashier'] is Map) {
      cashierName = json['cashier']['full_name'] ?? json['cashier']['email'];
    } else if (json['cashier_name'] != null) {
      cashierName = json['cashier_name'];
    }

    String? warehouseName;
    if (json['warehouse'] != null && json['warehouse'] is Map) {
      warehouseName = json['warehouse']['name'];
    } else if (json['warehouse_name'] != null) {
      warehouseName = json['warehouse_name'];
    }

    String? branchName;
    if (json['branch'] != null && json['branch'] is Map) {
      branchName = json['branch']['name'] ?? json['branch']['name_ar'];
    } else if (json['branch_name'] != null) {
      branchName = json['branch_name'];
    }

    // ✅ استخراج معلومات الفترة
    final period = json['period'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات الصندوق
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    return PosSessionModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      branchId: json['branch_id'] ?? '',
      warehouseId: json['warehouse_id'] ?? '',
      cashierId: json['cashier_id'] ?? '',
      sessionNumber: json['session_number'] ?? '',
      openedAt: DateTime.tryParse(json['opened_at'] ?? '') ?? DateTime.now(),
      closedAt: json['closed_at'] != null
          ? DateTime.tryParse(json['closed_at'])
          : null,
      closedBy: json['closed_by'],
      openingBalance: (json['opening_balance'] ?? 0).toDouble(),
      closingBalance: (json['closing_balance'] ?? 0).toDouble(),
      expectedCash: (json['expected_cash'] ?? 0).toDouble(),
      actualCash: (json['actual_cash'] ?? 0).toDouble(),
      cashDifference: (json['cash_difference'] ?? 0).toDouble(),
      totalSales: (json['total_sales'] ?? 0).toDouble(),
      totalCash: (json['total_cash'] ?? 0).toDouble(),
      totalCard: (json['total_card'] ?? 0).toDouble(),
      totalTransfer: (json['total_transfer'] ?? 0).toDouble(),
      totalWallet: (json['total_wallet'] ?? 0).toDouble(),
      totalTransactions: json['total_transactions'] ?? 0,
      status: json['status'] ?? 'open',
      notes: json['notes'],
      closingNotes: json['closing_notes'],
      cashDifferenceEntryCreated:
          json['cash_difference_entry_created'] ?? false,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      cashierName: cashierName,
      warehouseName: warehouseName,
      branchName: branchName,
      // ✅ الفترة
      periodId: json['period_id'] ?? period?['id'],
      period: period != null ? PeriodModel.fromJson(period) : null,
      periodName: json['period_name'] ?? period?['period_name'],
      // 🆕 الصندوق
      cashBoxId: json['cash_box_id'] ?? cashBox?['id'],
      cashBoxName: cashBox?['name_ar'] ?? cashBox?['name'],
      cashBox: cashBox != null ? CashBoxModel.fromJson(cashBox) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'cashier_id': cashierId,
      'opening_balance': openingBalance,
      'closing_balance': closingBalance,
      'expected_cash': expectedCash,
      'actual_cash': actualCash,
      'cash_difference': cashDifference,
      'total_sales': totalSales,
      'total_cash': totalCash,
      'total_card': totalCard,
      'total_transfer': totalTransfer,
      'total_wallet': totalWallet,
      'total_transactions': totalTransactions,
      'status': status,
      'notes': notes,
      'closing_notes': closingNotes,
      'closed_by': closedBy,
      'cash_difference_entry_created': cashDifferenceEntryCreated,
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  /// نسخة معدلة من النموذج
  PosSessionModel copyWith({
    String? id,
    String? companyId,
    String? branchId,
    String? warehouseId,
    String? cashierId,
    String? sessionNumber,
    DateTime? openedAt,
    DateTime? closedAt,
    String? closedBy,
    double? openingBalance,
    double? closingBalance,
    double? expectedCash,
    double? actualCash,
    double? cashDifference,
    double? totalSales,
    double? totalCash,
    double? totalCard,
    double? totalTransfer,
    double? totalWallet,
    int? totalTransactions,
    String? status,
    String? notes,
    String? closingNotes,
    bool? cashDifferenceEntryCreated,
    DateTime? createdAt,
    String? cashierName,
    String? warehouseName,
    String? branchName,
    // ✅ الفترة
    String? periodId,
    PeriodModel? period,
    String? periodName,
    // 🆕 الصندوق
    String? cashBoxId,
    CashBoxModel? cashBox,
    String? cashBoxName,
  }) {
    return PosSessionModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      branchId: branchId ?? this.branchId,
      warehouseId: warehouseId ?? this.warehouseId,
      cashierId: cashierId ?? this.cashierId,
      sessionNumber: sessionNumber ?? this.sessionNumber,
      openedAt: openedAt ?? this.openedAt,
      closedAt: closedAt ?? this.closedAt,
      closedBy: closedBy ?? this.closedBy,
      openingBalance: openingBalance ?? this.openingBalance,
      closingBalance: closingBalance ?? this.closingBalance,
      expectedCash: expectedCash ?? this.expectedCash,
      actualCash: actualCash ?? this.actualCash,
      cashDifference: cashDifference ?? this.cashDifference,
      totalSales: totalSales ?? this.totalSales,
      totalCash: totalCash ?? this.totalCash,
      totalCard: totalCard ?? this.totalCard,
      totalTransfer: totalTransfer ?? this.totalTransfer,
      totalWallet: totalWallet ?? this.totalWallet,
      totalTransactions: totalTransactions ?? this.totalTransactions,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      closingNotes: closingNotes ?? this.closingNotes,
      cashDifferenceEntryCreated:
          cashDifferenceEntryCreated ?? this.cashDifferenceEntryCreated,
      createdAt: createdAt ?? this.createdAt,
      cashierName: cashierName ?? this.cashierName,
      warehouseName: warehouseName ?? this.warehouseName,
      branchName: branchName ?? this.branchName,
      periodId: periodId ?? this.periodId,
      period: period ?? this.period,
      periodName: periodName ?? this.periodName,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      cashBox: cashBox ?? this.cashBox,
      cashBoxName: cashBoxName ?? this.cashBoxName,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'sessionNumber': sessionNumber,
      'cashierName': cashierName ?? 'not_specified'.tr(),
      'branchName': branchName ?? 'not_specified'.tr(),
      'openedAt': openedAt.toIso8601String(),
      'closedAt': closedAt?.toIso8601String(),
      'status': statusText,
      'statusColor': statusColor.toARGB32(),
      'isOpen': isOpen,
      'isClosed': isClosed,
      'openingBalance': openingBalance,
      'closingBalance': closingBalance,
      'totalSales': totalSales,
      'cashDifference': cashDifference,
      'totalTransactions': totalTransactions,
      // ✅ الفترة
      'periodName': displayPeriodName,
      'hasPeriod': hasPeriod,
      // 🆕 الصندوق
      'cashBoxId': cashBoxId,
      'cashBoxName': displayCashBoxName,
      'hasCashBox': hasCashBox,
    };
  }

  @override
  String toString() {
    return 'PosSessionModel(id: $id, number: $sessionNumber, status: $status, cashierId: $cashierId, periodId: $periodId, cashBoxId: $cashBoxId)';
  }
}
