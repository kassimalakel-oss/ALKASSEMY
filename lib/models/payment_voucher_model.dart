// lib/models/payment_voucher_model.dart
import 'package:material_ui/material_ui.dart';
import 'party_model.dart';
import 'period_model.dart';
import 'cash_box_model.dart';
import 'package:easy_localization/easy_localization.dart';
import 'cost_center_model.dart'; // ✅ إضافة

class PaymentVoucherModel {
  final String? id;
  final String voucherNumber;
  final DateTime date;
  final String? partyId;
  final String? partyName;
  final double amount;
  final String? paymentMethod;
  final String? referenceNumber;
  final String? bankName;
  final String? notes;
  final String? accountId;
  final String status;
  final String? createdBy;
  final String? companyId;
  final String? branchId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int documentVersion;

  // ✅ دعم العملات
  final String currency;
  final double exchangeRate;

  // ✅ ربط الفترة المالية
  final String? periodId;
  final PeriodModel? period;
  final String? periodName;

  // 🆕 ربط الصندوق
  final String? cashBoxId;
  final CashBoxModel? cashBox;
  final String? cashBoxName;

  // 🆕 ربط مركز التكلفة
  final String? costCenterId; // ✅ إضافة
  final CostCenterModel? costCenter; // ✅ إضافة
  final String? costCenterName; // ✅ إضافة

  /// Optional invoice link for installment vouchers.
  final String? sourceDocumentType;
  final String? sourceDocumentId;

  final PartyModel? party;

  PaymentVoucherModel({
    this.id,
    required this.voucherNumber,
    required this.date,
    this.partyId,
    this.partyName,
    required this.amount,
    this.paymentMethod,
    this.referenceNumber,
    this.bankName,
    this.notes,
    this.accountId,
    this.status = 'draft',
    this.createdBy,
    this.companyId,
    this.branchId,
    required this.createdAt,
    required this.updatedAt,
    this.documentVersion = 1,
    this.party,
    this.currency = 'YER',
    this.exchangeRate = 1.0,
    // ✅ الفترة
    this.periodId,
    this.period,
    this.periodName,
    // 🆕 الصندوق
    this.cashBoxId,
    this.cashBox,
    this.cashBoxName,
    // 🆕 مركز التكلفة
    this.costCenterId,
    this.costCenter,
    this.costCenterName,
    this.sourceDocumentType,
    this.sourceDocumentId,
  });

  factory PaymentVoucherModel.fromJson(Map<String, dynamic> json) {
    // ✅ استخراج معلومات الفترة
    final period = json['period'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات الصندوق
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات مركز التكلفة
    final costCenter = json['cost_center'] as Map<String, dynamic>?;

    return PaymentVoucherModel(
      id: json['id'],
      voucherNumber: json['voucher_number'] ?? '',
      date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      partyId: json['party_id'],
      partyName: json['party_name'],
      amount: (json['amount'] ?? 0).toDouble(),
      paymentMethod: json['payment_method'],
      referenceNumber: json['reference_number'],
      bankName: json['bank_name'],
      notes: json['notes'],
      accountId: json['account_id'],
      status: json['status'] ?? 'draft',
      createdBy: json['created_by'],
      companyId: json['company_id'],
      branchId: json['branch_id'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      documentVersion: (json['document_version'] as num?)?.toInt() ?? 1,
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      currency: json['currency'] ?? 'YER',
      exchangeRate: (json['exchange_rate'] ?? 1.0).toDouble(),
      // ✅ الفترة
      periodId: json['period_id'] ?? period?['id'],
      period: period != null ? PeriodModel.fromJson(period) : null,
      periodName: json['period_name'] ?? period?['period_name'],
      // 🆕 الصندوق
      cashBoxId: json['cash_box_id'] ?? cashBox?['id'],
      cashBoxName: cashBox?['name_ar'] ?? cashBox?['name'],
      cashBox: cashBox != null ? CashBoxModel.fromJson(cashBox) : null,
      // 🆕 مركز التكلفة
      costCenterId: json['cost_center_id'] ?? costCenter?['id'],
      costCenterName: costCenter?['name_ar'] ?? costCenter?['name'],
      costCenter:
          costCenter != null ? CostCenterModel.fromJson(costCenter) : null,
      sourceDocumentType: json['source_document_type'],
      sourceDocumentId: json['source_document_id'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'voucher_number': voucherNumber,
      'date': date.toIso8601String().split('T').first,
      'party_id': partyId,
      'party_name': partyName,
      'amount': amount,
      'payment_method': paymentMethod,
      'reference_number': referenceNumber,
      'bank_name': bankName,
      'notes': notes,
      'account_id': accountId,
      'status': status,
      'created_by': createdBy,
      'company_id': companyId,
      'branch_id': branchId,
      'created_at': createdAt.toIso8601String(), // ✅ إضافة
      'updated_at': updatedAt.toIso8601String(), // ✅ إضافة
      'currency': currency,
      'exchange_rate': exchangeRate,
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      // 🆕 مركز التكلفة
      if (costCenterId != null) 'cost_center_id': costCenterId,
      if (sourceDocumentType != null) 'source_document_type': sourceDocumentType,
      if (sourceDocumentId != null) 'source_document_id': sourceDocumentId,
    };
  }

  // ============================================================
  // ✨ خصائص مساعدة
  // ============================================================

  bool get hasParty => partyId != null && partyId!.isNotEmpty;

  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  /// 🆕 هل لديه صندوق مرتبط؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// 🆕 هل لديه مركز تكلفة مرتبط؟
  bool get hasCostCenter => costCenterId != null && costCenterId!.isNotEmpty;

  String get displayPartyName => partyName ?? party?.displayName ?? 'not_specified'.tr();

  /// اسم الفترة للعرض
  String get displayPeriodName {
    if (period != null) return period!.fullName;
    if (periodName != null && periodName!.isNotEmpty) return periodName!;
    return 'lbl_بدون_فترة'.tr();
  }

  /// 🆕 اسم الصندوق للعرض
  String get displayCashBoxName {
    if (cashBox != null) return cashBox!.displayName;
    if (cashBoxName != null && cashBoxName!.isNotEmpty) return cashBoxName!;
    return 'not_specified'.tr();
  }

  /// 🆕 اسم مركز التكلفة للعرض
  String get displayCostCenterName {
    if (costCenter != null) return costCenter!.displayName;
    if (costCenterName != null && costCenterName!.isNotEmpty) {
      return costCenterName!;
    }
    return 'not_specified'.tr();
  }

  String get formattedAmount => amount.toStringAsFixed(2);

  // ✅ خصائص العملة
  String get formattedAmountWithCurrency => '$formattedAmount $currency';
  bool get isBaseCurrency => currency == 'YER';
  double get baseAmount => isBaseCurrency ? amount : amount * exchangeRate;
  String get formattedBaseAmount => baseAmount.toStringAsFixed(2);

  String get currencySymbol {
    switch (currency) {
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
      case 'EGP':
        return 'tr_local_3c1111'.tr();
      default:
        return currency;
    }
  }

  String get paymentMethodName {
    switch (paymentMethod) {
      case 'cash':
        return '_pdf_dynamic_label_0365'.tr();
      case 'bank_transfer':
        return '_pdf_dynamic_label_0172'.tr();
      case 'check':
        return '_pdf_dynamic_label_0254'.tr();
      case 'credit_card':
        return 'creditCard'.tr();
      default:
        return paymentMethod ?? 'not_specified'.tr();
    }
  }

  String get statusName {
    switch (status) {
      case 'draft':
        return '_pdf_dynamic_label_0327'.tr();
      case 'posted':
        return '_pdf_dynamic_label_0322'.tr();
      case 'cancelled':
        return '_pdf_fragment_0191'.tr();
      default:
        return status;
    }
  }

  Color get statusColor {
    switch (status) {
      case 'draft':
        return Colors.orange;
      case 'posted':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  bool get isDraft => status == 'draft';
  bool get isPosted => status == 'posted';
  bool get isCancelled => status == 'cancelled';

  String get formattedDate {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // 📋 نسخة معدلة
  // ============================================================

  PaymentVoucherModel copyWith({
    String? id,
    String? voucherNumber,
    DateTime? date,
    String? partyId,
    String? partyName,
    double? amount,
    String? paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    String? accountId,
    String? status,
    String? createdBy,
    String? companyId,
    String? branchId,
    DateTime? createdAt,
    DateTime? updatedAt,
    PartyModel? party,
    String? currency,
    double? exchangeRate,
    // ✅ الفترة
    String? periodId,
    PeriodModel? period,
    String? periodName,
    // 🆕 الصندوق
    String? cashBoxId,
    CashBoxModel? cashBox,
    String? cashBoxName,
    // 🆕 مركز التكلفة
    String? costCenterId,
    CostCenterModel? costCenter,
    String? costCenterName,
  }) {
    return PaymentVoucherModel(
      id: id ?? this.id,
      voucherNumber: voucherNumber ?? this.voucherNumber,
      date: date ?? this.date,
      partyId: partyId ?? this.partyId,
      partyName: partyName ?? this.partyName,
      amount: amount ?? this.amount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      bankName: bankName ?? this.bankName,
      notes: notes ?? this.notes,
      accountId: accountId ?? this.accountId,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      companyId: companyId ?? this.companyId,
      branchId: branchId ?? this.branchId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      party: party ?? this.party,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      periodId: periodId ?? this.periodId,
      period: period ?? this.period,
      periodName: periodName ?? this.periodName,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      cashBox: cashBox ?? this.cashBox,
      cashBoxName: cashBoxName ?? this.cashBoxName,
      costCenterId: costCenterId ?? this.costCenterId,
      costCenter: costCenter ?? this.costCenter,
      costCenterName: costCenterName ?? this.costCenterName,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'voucherNumber': voucherNumber,
      'date': formattedDate,
      'partyName': displayPartyName,
      'partyId': partyId,
      'amount': formattedAmount,
      'amountWithCurrency': formattedAmountWithCurrency,
      'currency': currency,
      'currencySymbol': currencySymbol,
      'exchangeRate': exchangeRate,
      'isBaseCurrency': isBaseCurrency,
      'baseAmount': formattedBaseAmount,
      'paymentMethod': paymentMethodName,
      'status': statusName,
      'statusColor': statusColor.toARGB32(),
      'isDraft': isDraft,
      'isPosted': isPosted,
      'isCancelled': isCancelled,
      'periodName': displayPeriodName,
      'hasPeriod': hasPeriod,
      // 🆕 الصندوق
      'cashBoxId': cashBoxId,
      'cashBoxName': displayCashBoxName,
      'hasCashBox': hasCashBox,
      // 🆕 مركز التكلفة
      'costCenterId': costCenterId,
      'costCenterName': displayCostCenterName,
      'hasCostCenter': hasCostCenter,
    };
  }

  @override
  String toString() {
    return 'PaymentVoucherModel(id: $id, number: $voucherNumber, amount: $amount, currency: $currency, periodId: $periodId, cashBoxId: $cashBoxId, costCenterId: $costCenterId)';
  }
}
