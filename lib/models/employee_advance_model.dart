import 'package:easy_localization/easy_localization.dart';
// lib/models/employee_advance_model.dart

class EmployeeAdvanceModel {
  final String? id;
  final String companyId;
  final String? employeeId; // مؤقتاً للتوافق مع النظام القديم
  final String? partyId; // 🆕 الربط مع جدول parties (الجهات الموحدة)
  final String type; // 'advance', 'purchase', 'deduction'
  final double amount;
  final double remainingAmount;
  final int? installmentsCount;
  final double? installmentAmount;
  final DateTime? dueDate;
  final String status;
  final String? description;
  final bool isAccrued;
  final DateTime? accruedDate;
  final String? salesInvoiceId;
  final String? journalEntryId;
  final String? approvedBy;
  final DateTime? approvedAt;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  // بيانات إضافية للعرض
  final String? employeeName;
  final String? employeeCode;
  final String? partyName; // 🆕 اسم الجهة
  final List<EmployeeAdvanceInstallmentModel>? installments;

  EmployeeAdvanceModel({
    this.id,
    required this.companyId,
    this.employeeId, // مؤقتاً
    this.partyId, // 🆕
    required this.type,
    required this.amount,
    required this.remainingAmount,
    this.installmentsCount,
    this.installmentAmount,
    this.dueDate,
    this.status = 'pending',
    this.description,
    this.isAccrued = false,
    this.accruedDate,
    this.salesInvoiceId,
    this.journalEntryId,
    this.approvedBy,
    this.approvedAt,
    required this.createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.employeeName,
    this.employeeCode,
    this.partyName, // 🆕
    this.installments,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  // ============================================================
  // 🏭 Factory from JSON
  // ============================================================
  factory EmployeeAdvanceModel.fromJson(Map<String, dynamic> json) {
    return EmployeeAdvanceModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      employeeId: json['employee_id'], // مؤقتاً
      partyId: json['party_id'], // 🆕
      type: json['type'] ?? 'advance',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      remainingAmount: (json['remaining_amount'] as num?)?.toDouble() ?? 0,
      installmentsCount: json['installments_count'],
      installmentAmount: (json['installment_amount'] as num?)?.toDouble(),
      dueDate:
          json['due_date'] != null ? DateTime.tryParse(json['due_date']) : null,
      status: json['status'] ?? 'pending',
      description: json['description'],
      isAccrued: json['is_accrued'] ?? false,
      accruedDate: json['accrued_date'] != null
          ? DateTime.tryParse(json['accrued_date'])
          : null,
      salesInvoiceId: json['sales_invoice_id'],
      journalEntryId: json['journal_entry_id'],
      approvedBy: json['approved_by'],
      approvedAt: json['approved_at'] != null
          ? DateTime.tryParse(json['approved_at'])
          : null,
      createdBy: json['created_by'] ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'])
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'])
          : null,
      employeeName: json['employee_name'],
      employeeCode: json['employee_code'],
      partyName: json['party_name'] ?? json['party']?['full_name'], // 🆕
      installments: json['installments'] != null
          ? (json['installments'] as List)
              .map((i) => EmployeeAdvanceInstallmentModel.fromJson(i))
              .toList()
          : null,
    );
  }

  // ============================================================
  // 📦 To JSON
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'company_id': companyId,
      'employee_id': employeeId, // مؤقتاً
      'party_id': partyId, // 🆕
      'type': type,
      'amount': amount,
      'remaining_amount': remainingAmount,
      'installments_count': installmentsCount,
      'installment_amount': installmentAmount,
      'due_date': dueDate?.toIso8601String(),
      'status': status,
      'description': description,
      'is_accrued': isAccrued,
      'accrued_date': accruedDate?.toIso8601String(),
      'sales_invoice_id': salesInvoiceId,
      'journal_entry_id': journalEntryId,
      'approved_by': approvedBy,
      'approved_at': approvedAt?.toIso8601String(),
      'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  // ============================================================
  // ✨ خصائص مساعدة
  // ============================================================
  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isPartiallyPaid => status == 'partially_paid';
  bool get isFullyPaid => status == 'paid';
  bool get isRejected => status == 'rejected';
  bool get isAdvance => type == 'advance';
  bool get isPurchase => type == 'purchase';
  bool get isDeduction => type == 'deduction';

  /// 🆕 هل لديه جهة مرتبطة في parties؟
  bool get hasParty => partyId != null && partyId!.isNotEmpty;

  /// 🆕 اسم الجهة للعرض
  String get displayPartyName => partyName ?? employeeName ?? 'not_specified'.tr();

  double get paidAmount => amount - remainingAmount;
  double get paidPercentage => amount > 0 ? (paidAmount / amount) * 100 : 0;

  String get typeNameAr {
    switch (type) {
      case 'advance':
        return '_pdf_fragment_0135'.tr();
      case 'purchase':
        return 'tr_local_706ed0'.tr();
      case 'deduction':
        return 'tr_local_35b0c8'.tr();
      default:
        return type;
    }
  }

  String get statusNameAr {
    switch (status) {
      case 'pending':
        return 'tr_local_2be101'.tr();
      case 'approved':
        return '_pdf_fragment_0174'.tr();
      case 'partially_paid':
        return '_pdf_fragment_0172'.tr();
      case 'paid':
        return '_pdf_fragment_0171'.tr();
      case 'rejected':
        return '_pdf_fragment_0169'.tr();
      default:
        return status;
    }
  }

  String get formattedAmount => amount.toStringAsFixed(2);
  String get formattedRemaining => remainingAmount.toStringAsFixed(2);
  String get formattedPaidAmount => paidAmount.toStringAsFixed(2);
}

// ============================================================
// 📦 نموذج أقساط السلف
// ============================================================
class EmployeeAdvanceInstallmentModel {
  final String? id;
  final String advanceId;
  final int installmentNumber;
  final double amount;
  final DateTime dueDate;
  final double paidAmount;
  final String status;
  final DateTime? paidDate;
  final String? journalEntryId;
  final DateTime createdAt;

  EmployeeAdvanceInstallmentModel({
    this.id,
    required this.advanceId,
    required this.installmentNumber,
    required this.amount,
    required this.dueDate,
    this.paidAmount = 0,
    this.status = 'pending',
    this.paidDate,
    this.journalEntryId,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  factory EmployeeAdvanceInstallmentModel.fromJson(Map<String, dynamic> json) {
    return EmployeeAdvanceInstallmentModel(
      id: json['id'],
      advanceId: json['advance_id'] ?? '',
      installmentNumber: json['installment_number'] ?? 0,
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      dueDate: DateTime.tryParse(json['due_date'] ?? '') ?? DateTime.now(),
      paidAmount: (json['paid_amount'] as num?)?.toDouble() ?? 0,
      status: json['status'] ?? 'pending',
      paidDate: json['paid_date'] != null
          ? DateTime.tryParse(json['paid_date'])
          : null,
      journalEntryId: json['journal_entry_id'],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'advance_id': advanceId,
      'installment_number': installmentNumber,
      'amount': amount,
      'due_date': dueDate.toIso8601String(),
      'paid_amount': paidAmount,
      'status': status,
      'paid_date': paidDate?.toIso8601String(),
      'journal_entry_id': journalEntryId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  bool get isPaid => status == 'paid';
  bool get isPending => status == 'pending';
  bool get isOverdue => !isPaid && dueDate.isBefore(DateTime.now());

  String get formattedAmount => amount.toStringAsFixed(2);
  String get formattedDueDate =>
      '${dueDate.year}/${dueDate.month.toString().padLeft(2, '0')}/${dueDate.day.toString().padLeft(2, '0')}';
}
