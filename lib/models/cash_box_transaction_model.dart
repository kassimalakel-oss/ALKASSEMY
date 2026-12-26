// lib/models/cash_box_transaction_model.dart

import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
// ============================================================
// 📊 نموذج حركة الصندوق
// ============================================================
//
// ملاحظات معمارية:
//
// 1) cash_box_transactions هو سجل تشغيلي للحركات.
//
// 2) balance_before و balance_after عبارة عن Snapshot
//    وقت إنشاء الحركة، وليسا المصدر الرسمي لرصيد الصندوق.
//
// 3) الرصيد الرسمي يأتي من:
//    cash_box_summary.current_balance
//
// 4) cash_box_summary يحسب الرصيد من:
//    opening_balance + حركة القيود المحاسبية المرحلة.
//
// 5) journal_entry_id يربط الحركة بالقيد المحاسبي.
// ============================================================

class CashBoxTransactionModel {
  final String? id;

  final String cashBoxId;

  // receipt
  // payment
  // transfer_in
  // transfer_out
  final String transactionType;

  final double amount;

  // Snapshot فقط.
  final double balanceBefore;

  // Snapshot فقط.
  final double balanceAfter;

  final double? baseCurrencyAmount;

  final String? referenceType;
  final String? referenceId;
  final String? referenceNumber;
  final String? description;

  final String currencyCode;
  final double? exchangeRate;

  final String? periodId;
  final String? createdBy;
  final DateTime createdAt;
  final String companyId;

  // ============================================================
  // الربط المحاسبي
  // ============================================================

  final String? journalEntryId;

  // manual
  // pos
  // sales_invoice
  // purchase_invoice
  // payment
  // receipt
  // transfer
  // salary
  final String? transactionSource;

  // ============================================================
  // التسوية
  // ============================================================

  final bool isReconciled;
  final DateTime? reconciledAt;
  final String? reconciledBy;

  final String? notes;

  // ============================================================
  // بيانات إضافية من العلاقات
  // ============================================================

  final String? cashBoxName;
  final String? cashBoxCode;
  final String? createdByName;
  final String? periodName;
  final String? referenceNumberDisplay;

  CashBoxTransactionModel({
    this.id,
    required this.cashBoxId,
    required this.transactionType,
    required this.amount,
    required this.balanceBefore,
    required this.balanceAfter,
    this.baseCurrencyAmount,
    this.referenceType,
    this.referenceId,
    this.referenceNumber,
    this.description,
    this.currencyCode = 'YER',
    this.exchangeRate = 1.0,
    this.periodId,
    this.createdBy,
    required this.createdAt,
    required this.companyId,
    this.journalEntryId,
    this.transactionSource = 'manual',
    this.isReconciled = false,
    this.reconciledAt,
    this.reconciledBy,
    this.notes,
    this.cashBoxName,
    this.cashBoxCode,
    this.createdByName,
    this.periodName,
    this.referenceNumberDisplay,
  });

  // ============================================================
  // 🏷️ أنواع الحركات
  // ============================================================

  bool get isReceipt => transactionType == 'receipt';

  bool get isPayment => transactionType == 'payment';

  bool get isTransferIn => transactionType == 'transfer_in';

  bool get isTransferOut => transactionType == 'transfer_out';

  bool get isIncome => isReceipt || isTransferIn;

  bool get isExpense => isPayment || isTransferOut;

  // ============================================================
  // 🏷️ خصائص إضافية
  // ============================================================

  bool get hasReference => referenceId != null && referenceId!.isNotEmpty;

  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  bool get hasDescription => description != null && description!.isNotEmpty;

  bool get hasExchangeRate => exchangeRate != null && exchangeRate != 1.0;

  bool get hasJournalEntry =>
      journalEntryId != null && journalEntryId!.isNotEmpty;

  bool get hasNotes => notes != null && notes!.isNotEmpty;

  bool get isReconciledStatus => isReconciled;

  // ============================================================
  // 🏷️ اسم نوع الحركة
  // ============================================================

  String get transactionTypeName {
    switch (transactionType) {
      case 'receipt':
        return 'tr_local_c19626'.tr();

      case 'payment':
        return 'tr_local_d58f46'.tr();

      case 'transfer_in':
        return '_pdf_dynamic_label_0174'.tr();

      case 'transfer_out':
        return '_pdf_dynamic_label_0173'.tr();

      default:
        return transactionType;
    }
  }

  String get displayTransactionType {
    switch (transactionType) {
      case 'receipt':
        return 'tr_local_edfc9b'.tr();

      case 'payment':
        return 'tr_local_f4bbd3'.tr();

      case 'transfer_in':
        return '_pdf_dynamic_label_0174'.tr();

      case 'transfer_out':
        return '_pdf_dynamic_label_0173'.tr();

      default:
        return transactionType;
    }
  }

  // ============================================================
  // 🎨 لون الحركة
  // ============================================================

  Color get transactionTypeColor {
    switch (transactionType) {
      case 'receipt':
        return Colors.green;

      case 'payment':
        return Colors.red;

      case 'transfer_in':
        return Colors.blue;

      case 'transfer_out':
        return Colors.orange;

      default:
        return Colors.grey;
    }
  }

  // ============================================================
  // 🎨 أيقونة الحركة
  // ============================================================

  IconData get transactionTypeIcon {
    switch (transactionType) {
      case 'receipt':
        return Icons.arrow_downward;

      case 'payment':
        return Icons.arrow_upward;

      case 'transfer_in':
        return Icons.call_received;

      case 'transfer_out':
        return Icons.call_made;

      default:
        return Icons.swap_horiz;
    }
  }

  // ============================================================
  // 🏷️ مصدر الحركة
  // ============================================================

  String get displayTransactionSource {
    switch (transactionSource) {
      case 'manual':
        return 'tr_local_dbf301'.tr();

      case 'pos':
        return '_pdf_fragment_0199'.tr();

      case 'sales_invoice':
        return 'tr_local_97ee58'.tr();

      case 'purchase_invoice':
        return '_pdf_fragment_0152'.tr();

      case 'payment':
        return '_pdf_dynamic_label_0250'.tr();

      case 'receipt':
        return '_pdf_dynamic_label_0251'.tr();

      case 'transfer':
        return '_pdf_fragment_0084'.tr();

      case 'salary':
        return 'tr_local_bd14e8'.tr();

      default:
        return transactionSource ?? 'tr_local_dbf301'.tr();
    }
  }

  // ============================================================
  // ✅ التسوية
  // ============================================================

  String get reconciliationStatus {
    if (isReconciled) {
      return 'tr_local_01c2d4'.tr();
    }

    return 'tr_local_fb13ed'.tr();
  }

  Color get reconciliationColor => isReconciled ? Colors.green : Colors.orange;

  // ============================================================
  // 💰 تنسيق المبالغ
  // ============================================================

  String get formattedAmount => amount.toStringAsFixed(2);

  /*
   * هذه القيمة Snapshot وليست
   * الرصيد الرسمي الحالي للصندوق.
   */
  String get formattedBalance => balanceAfter.toStringAsFixed(2);

  String get formattedBalanceBefore => balanceBefore.toStringAsFixed(2);

  String get displayAmountWithCurrency => '$formattedAmount $currencyCode';

  String get displayBalanceWithCurrency => '$formattedBalance $currencyCode';

  // ============================================================
  // 🔗 المرجع
  // ============================================================

  String get displayReference {
    if (referenceNumberDisplay != null && referenceNumberDisplay!.isNotEmpty) {
      return referenceNumberDisplay!;
    }

    if (referenceNumber != null && referenceNumber!.isNotEmpty) {
      return referenceNumber!;
    }

    if (referenceType != null && referenceType!.isNotEmpty) {
      return referenceType!;
    }

    return '---';
  }

  String get displayReferenceType {
    switch (referenceType) {
      case 'invoice':
        return '_pdf_fragment_0151'.tr();

      case 'payment':
        return 'tr_local_d6137f'.tr();

      case 'purchase':
        return '_pdf_fragment_0152'.tr();

      case 'sales_return':
        return 'tr_local_7bc1fa'.tr();

      case 'purchase_return':
        return 'tr_local_538c45'.tr();

      case 'salary':
        return 'tr_local_bd14e8'.tr();

      case 'expense':
        return 'expense'.tr();

      case 'transfer':
        return '_pdf_fragment_0084'.tr();

      default:
        return referenceType ?? '---';
    }
  }

  // ============================================================
  // 📥 fromJson
  // ============================================================

  factory CashBoxTransactionModel.fromJson(
    Map<String, dynamic> json,
  ) {
    final cashBoxRaw = json['cash_box'];

    final createdByUserRaw = json['created_by_user'];

    final periodRaw = json['period'];

    final journalEntryRaw = json['journal_entry'];

    final Map<String, dynamic>? cashBox = cashBoxRaw is Map
        ? Map<String, dynamic>.from(
            cashBoxRaw,
          )
        : null;

    final Map<String, dynamic>? createdByUser = createdByUserRaw is Map
        ? Map<String, dynamic>.from(
            createdByUserRaw,
          )
        : null;

    final Map<String, dynamic>? period = periodRaw is Map
        ? Map<String, dynamic>.from(
            periodRaw,
          )
        : null;

    final Map<String, dynamic>? journalEntry = journalEntryRaw is Map
        ? Map<String, dynamic>.from(
            journalEntryRaw,
          )
        : null;

    final cashBoxNameAr = cashBox?['name_ar']?.toString();

    final cashBoxName = cashBoxNameAr != null && cashBoxNameAr.isNotEmpty
        ? cashBoxNameAr
        : cashBox?['name']?.toString();

    return CashBoxTransactionModel(
      id: json['id']?.toString(),
      cashBoxId: json['cash_box_id']?.toString() ?? '',
      transactionType: json['transaction_type']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,

      /*
       * Snapshot تشغيلي فقط.
       * لا يستخدم كرصد رسمي للصندوق.
       */
      balanceBefore: (json['balance_before'] as num?)?.toDouble() ?? 0.0,

      /*
       * Snapshot تشغيلي فقط.
       * الرصيد الرسمي من cash_box_summary.
       */
      balanceAfter: (json['balance_after'] as num?)?.toDouble() ?? 0.0,
      baseCurrencyAmount: (json['base_currency_amount'] as num?)?.toDouble(),
      referenceType: json['reference_type']?.toString(),
      referenceId: json['reference_id']?.toString(),
      referenceNumber: json['reference_number']?.toString(),
      description: json['description']?.toString(),
      currencyCode: json['currency_code']?.toString() ?? 'YER',
      exchangeRate: (json['exchange_rate'] as num?)?.toDouble() ?? 1.0,
      periodId: json['period_id']?.toString(),
      createdBy: json['created_by']?.toString(),
      createdAt: DateTime.tryParse(
            json['created_at']?.toString() ?? '',
          ) ??
          DateTime.now(),
      companyId: json['company_id']?.toString() ?? '',
      journalEntryId: json['journal_entry_id']?.toString() ??
          journalEntry?['id']?.toString(),
      transactionSource: json['transaction_source']?.toString() ?? 'manual',
      isReconciled: json['is_reconciled'] as bool? ?? false,
      reconciledAt: json['reconciled_at'] != null
          ? DateTime.tryParse(
              json['reconciled_at'].toString(),
            )
          : null,
      reconciledBy: json['reconciled_by']?.toString(),
      notes: json['notes']?.toString(),
      cashBoxName: cashBoxName,
      cashBoxCode: cashBox?['code']?.toString(),
      createdByName: createdByUser?['full_name']?.toString(),
      periodName: period?['period_name']?.toString(),
      referenceNumberDisplay: json['reference_number_display']?.toString(),
    );
  }

  // ============================================================
  // 📤 toJson
  // ============================================================
  //
  // لا يوجد هنا أي تحديث لـ cash_boxes.current_balance.
  //
  // balance_before و balance_after يتم حفظهما فقط
  // إذا كان جدول cash_box_transactions يحتوي عليهما.
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'cash_box_id': cashBoxId,
      'transaction_type': transactionType,
      'amount': amount,
      'balance_before': balanceBefore,
      'balance_after': balanceAfter,
      if (baseCurrencyAmount != null)
        'base_currency_amount': baseCurrencyAmount,
      if (referenceType != null) 'reference_type': referenceType,
      if (referenceId != null) 'reference_id': referenceId,
      if (referenceNumber != null) 'reference_number': referenceNumber,
      if (description != null) 'description': description,
      'currency_code': currencyCode,
      if (exchangeRate != null) 'exchange_rate': exchangeRate,
      if (periodId != null) 'period_id': periodId,
      if (createdBy != null) 'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
      'company_id': companyId,
      if (journalEntryId != null) 'journal_entry_id': journalEntryId,
      if (transactionSource != null) 'transaction_source': transactionSource,
      'is_reconciled': isReconciled,
      if (reconciledAt != null)
        'reconciled_at': reconciledAt!.toIso8601String(),
      if (reconciledBy != null) 'reconciled_by': reconciledBy,
      if (notes != null) 'notes': notes,
    };
  }

  // ============================================================
  // 📋 copyWith
  // ============================================================

  CashBoxTransactionModel copyWith({
    String? id,
    String? cashBoxId,
    String? transactionType,
    double? amount,
    double? balanceBefore,
    double? balanceAfter,
    double? baseCurrencyAmount,
    String? referenceType,
    String? referenceId,
    String? referenceNumber,
    String? description,
    String? currencyCode,
    double? exchangeRate,
    String? periodId,
    String? createdBy,
    DateTime? createdAt,
    String? companyId,
    String? cashBoxName,
    String? cashBoxCode,
    String? createdByName,
    String? periodName,
    String? referenceNumberDisplay,
    String? journalEntryId,
    String? transactionSource,
    bool? isReconciled,
    DateTime? reconciledAt,
    String? reconciledBy,
    String? notes,
  }) {
    return CashBoxTransactionModel(
      id: id ?? this.id,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      transactionType: transactionType ?? this.transactionType,
      amount: amount ?? this.amount,
      balanceBefore: balanceBefore ?? this.balanceBefore,
      balanceAfter: balanceAfter ?? this.balanceAfter,
      baseCurrencyAmount: baseCurrencyAmount ?? this.baseCurrencyAmount,
      referenceType: referenceType ?? this.referenceType,
      referenceId: referenceId ?? this.referenceId,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      description: description ?? this.description,
      currencyCode: currencyCode ?? this.currencyCode,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      periodId: periodId ?? this.periodId,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      companyId: companyId ?? this.companyId,
      cashBoxName: cashBoxName ?? this.cashBoxName,
      cashBoxCode: cashBoxCode ?? this.cashBoxCode,
      createdByName: createdByName ?? this.createdByName,
      periodName: periodName ?? this.periodName,
      referenceNumberDisplay:
          referenceNumberDisplay ?? this.referenceNumberDisplay,
      journalEntryId: journalEntryId ?? this.journalEntryId,
      transactionSource: transactionSource ?? this.transactionSource,
      isReconciled: isReconciled ?? this.isReconciled,
      reconciledAt: reconciledAt ?? this.reconciledAt,
      reconciledBy: reconciledBy ?? this.reconciledBy,
      notes: notes ?? this.notes,
    );
  }

  // ============================================================
  // 📊 Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'type': transactionTypeName,
      'typeColor': transactionTypeColor.toARGB32(),
      'typeIcon': transactionTypeIcon.codePoint,
      'amount': formattedAmount,
      'currency': currencyCode,

      /*
       * balance هو Snapshot وقت الحركة،
       * وليس current_balance الحالي.
       */
      'balance': formattedBalance,
      'reference': displayReference,
      'referenceType': displayReferenceType,
      'description': description ?? '',
      'date': formattedDate,
      'time': formattedTime,
      'cashBox': cashBoxName ?? '',
      'createdBy': createdByName ?? '',
      'isIncome': isIncome,
      'isExpense': isExpense,
      'source': displayTransactionSource,
      'sourceRaw': transactionSource ?? 'manual',
      'isReconciled': isReconciled,
      'reconciliationStatus': reconciliationStatus,
      'reconciliationColor': reconciliationColor.toARGB32(),
      'hasJournalEntry': hasJournalEntry,
      'journalEntryId': journalEntryId,
      'notes': notes ?? '',
    };
  }

  // ============================================================
  // 🎨 المبلغ
  // ============================================================

  Color get amountColor => isIncome ? Colors.green : Colors.red;

  String get amountSign => isIncome ? '+' : '-';

  String get amountDisplay => '$amountSign '
      '$formattedAmount '
      '$currencyCode';

  // ============================================================
  // 📅 التاريخ
  // ============================================================

  String get formattedDate {
    return '${createdAt.year}/'
        '${createdAt.month.toString().padLeft(2, '0')}/'
        '${createdAt.day.toString().padLeft(2, '0')}';
  }

  String get formattedTime {
    return '${createdAt.hour.toString().padLeft(2, '0')}:'
        '${createdAt.minute.toString().padLeft(2, '0')}';
  }

  String get formattedDateTime => '$formattedDate $formattedTime';

  String get formattedReconciledAt {
    if (reconciledAt == null) {
      return 'tr_local_28e7db'.tr();
    }

    return '${reconciledAt!.year}/'
        '${reconciledAt!.month.toString().padLeft(2, '0')}/'
        '${reconciledAt!.day.toString().padLeft(2, '0')} '
        '${reconciledAt!.hour.toString().padLeft(2, '0')}:'
        '${reconciledAt!.minute.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // ✅ مقارنة
  // ============================================================

  @override
  bool operator ==(
    Object other,
  ) {
    if (identical(
      this,
      other,
    )) {
      return true;
    }

    return other is CashBoxTransactionModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'CashBoxTransactionModel('
        'id: $id, '
        'type: $transactionType, '
        'amount: $amount, '
        'balanceSnapshot: $balanceAfter, '
        'currency: $currencyCode, '
        'source: $transactionSource, '
        'journalEntryId: $journalEntryId, '
        'reconciled: $isReconciled'
        ')';
  }
}

// ============================================================
// 📦 نموذج ملخص حركات الصندوق
// ============================================================
//
// تنبيه:
// هذا الملخص مبني على cash_box_transactions.
//
// لذلك netMovement و closingBalance هنا ملخصان
// تشغيليان للحركات المعروضة.
//
// الرصيد المحاسبي الرسمي يجب أخذه من
// cash_box_summary.current_balance.
// ============================================================

class CashBoxTransactionSummary {
  final String cashBoxId;
  final String cashBoxName;
  final String currencyCode;

  final DateTime startDate;
  final DateTime endDate;

  final int totalTransactions;

  final double totalReceipts;
  final double totalPayments;
  final double totalTransfersIn;
  final double totalTransfersOut;

  final double netMovement;

  // قيمة التقرير للفترة وليست بالضرورة
  // opening_balance الأصلي للصندوق.
  final double openingBalance;

  // رصيد تشغيلي محسوب من الحركات المعروضة.
  final double closingBalance;

  final List<CashBoxTransactionModel> transactions;

  final Map<String, double> totalsByType;

  final int reconciledCount;
  final int unreconciledCount;

  CashBoxTransactionSummary({
    required this.cashBoxId,
    required this.cashBoxName,
    required this.currencyCode,
    required this.startDate,
    required this.endDate,
    required this.totalTransactions,
    required this.totalReceipts,
    required this.totalPayments,
    required this.totalTransfersIn,
    required this.totalTransfersOut,
    required this.netMovement,
    required this.openingBalance,
    required this.closingBalance,
    required this.transactions,
    required this.totalsByType,
    this.reconciledCount = 0,
    this.unreconciledCount = 0,
  });

  String get formattedNetMovement => '${netMovement >= 0 ? '+' : ''}'
      '${netMovement.toStringAsFixed(2)} '
      '$currencyCode';

  String get formattedOpeningBalance => '${openingBalance.toStringAsFixed(2)} '
      '$currencyCode';

  String get formattedClosingBalance => '${closingBalance.toStringAsFixed(2)} '
      '$currencyCode';

  bool get isPositive => netMovement >= 0;

  Color get netMovementColor => isPositive ? Colors.green : Colors.red;

  factory CashBoxTransactionSummary.fromTransactions({
    required List<CashBoxTransactionModel> transactions,
    required String cashBoxId,
    required String cashBoxName,
    required String currencyCode,
    required DateTime startDate,
    required DateTime endDate,
    double openingBalance = 0,
  }) {
    double totalReceipts = 0.0;
    double totalPayments = 0.0;
    double totalTransfersIn = 0.0;
    double totalTransfersOut = 0.0;

    int reconciledCount = 0;
    int unreconciledCount = 0;

    final Map<String, double> totalsByType = {};

    for (final transaction in transactions) {
      totalsByType[transaction.transactionType] =
          (totalsByType[transaction.transactionType] ?? 0.0) +
              transaction.amount;

      if (transaction.isReconciled) {
        reconciledCount++;
      } else {
        unreconciledCount++;
      }

      switch (transaction.transactionType) {
        case 'receipt':
          totalReceipts += transaction.amount;
          break;

        case 'payment':
          totalPayments += transaction.amount;
          break;

        case 'transfer_in':
          totalTransfersIn += transaction.amount;
          break;

        case 'transfer_out':
          totalTransfersOut += transaction.amount;
          break;
      }
    }

    final netMovement =
        totalReceipts + totalTransfersIn - totalPayments - totalTransfersOut;

    final closingBalance = openingBalance + netMovement;

    return CashBoxTransactionSummary(
      cashBoxId: cashBoxId,
      cashBoxName: cashBoxName,
      currencyCode: currencyCode,
      startDate: startDate,
      endDate: endDate,
      totalTransactions: transactions.length,
      totalReceipts: totalReceipts,
      totalPayments: totalPayments,
      totalTransfersIn: totalTransfersIn,
      totalTransfersOut: totalTransfersOut,
      netMovement: netMovement,
      openingBalance: openingBalance,
      closingBalance: closingBalance,
      transactions: transactions,
      totalsByType: totalsByType,
      reconciledCount: reconciledCount,
      unreconciledCount: unreconciledCount,
    );
  }
}

// ============================================================
// 📊 نموذج تقرير حركات الصندوق
// ============================================================

class CashBoxTransactionReport {
  final String reportTitle;
  final DateTime generatedAt;

  final String companyName;
  final String branchName;
  final String periodName;

  final CashBoxTransactionSummary summary;

  final Map<String, dynamic> additionalData;

  CashBoxTransactionReport({
    required this.reportTitle,
    required this.generatedAt,
    required this.companyName,
    required this.branchName,
    required this.periodName,
    required this.summary,
    this.additionalData = const {},
  });

  String get formattedGeneratedAt {
    return '${generatedAt.year}/'
        '${generatedAt.month.toString().padLeft(2, '0')}/'
        '${generatedAt.day.toString().padLeft(2, '0')} '
        '${generatedAt.hour.toString().padLeft(2, '0')}:'
        '${generatedAt.minute.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() {
    return {
      'report_title': reportTitle,
      'generated_at': generatedAt.toIso8601String(),
      'company_name': companyName,
      'branch_name': branchName,
      'period_name': periodName,
      'summary': {
        'cash_box_id': summary.cashBoxId,
        'cash_box_name': summary.cashBoxName,
        'currency_code': summary.currencyCode,
        'start_date': summary.startDate.toIso8601String(),
        'end_date': summary.endDate.toIso8601String(),
        'total_transactions': summary.totalTransactions,
        'total_receipts': summary.totalReceipts,
        'total_payments': summary.totalPayments,
        'total_transfers_in': summary.totalTransfersIn,
        'total_transfers_out': summary.totalTransfersOut,
        'net_movement': summary.netMovement,

        /*
         * هذان رقمان خاصان بتقرير
         * cash_box_transactions.
         * ليسا بديلاً عن الرصيد الرسمي
         * في cash_box_summary.
         */
        'opening_balance': summary.openingBalance,
        'closing_balance': summary.closingBalance,
        'totals_by_type': summary.totalsByType,
        'reconciled_count': summary.reconciledCount,
        'unreconciled_count': summary.unreconciledCount,
      },
      'additional_data': additionalData,
    };
  }
}
