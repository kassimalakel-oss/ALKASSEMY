// lib/models/payment_model.dart
import 'party_model.dart';
import 'sales_invoice_model.dart';
import 'purchase_model.dart';
import 'period_model.dart';
import 'currency_model.dart';
import 'cash_box_model.dart';
import 'cost_center_model.dart'; // ✅ إضافة
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class PaymentModel {
  final String? id;
  final String paymentNumber;
  final DateTime paymentDate;
  final String? paymentType;
  final String? invoiceId;
  final String? purchaseId;
  final String? partyId;
  final double amount;
  final String? paymentMethod;
  final String? referenceNumber;
  final String? bankName;
  final String? notes;
  final String? createdBy;
  final String? companyId;
  final String? branchId;
  final DateTime createdAt;

  // ✅ دعم العملات
  final String? currencyCode;
  final double? exchangeRate;
  final double? originalAmount;
  final String? originalCurrencyCode;
  final double? originalExchangeRate;

  // ✅ ربط الفترة المالية
  final String? periodId;
  final PeriodModel? period;
  final String? periodName;

  // 🆕 ربط الصندوق
  final String? cashBoxId;
  final CashBoxModel? cashBox;
  final String? cashBoxName;

  // 🆕 ربط مركز التكلفة
  final String? costCenterId;
  final CostCenterModel? costCenter;
  final String? costCenterName;

  // بيانات إضافية من العلاقات
  final PartyModel? party;
  final SalesInvoiceModel? invoice;
  final PurchaseModel? purchase;
  final CurrencyModel? currency;

  PaymentModel({
    this.id,
    required this.paymentNumber,
    required this.paymentDate,
    this.paymentType,
    this.invoiceId,
    this.purchaseId,
    this.partyId,
    required this.amount,
    this.paymentMethod,
    this.referenceNumber,
    this.bankName,
    this.notes,
    this.createdBy,
    this.companyId,
    this.branchId,
    required this.createdAt,
    this.party,
    this.invoice,
    this.purchase,
    // ✅ دعم العملات
    this.currencyCode,
    this.exchangeRate,
    this.originalAmount,
    this.originalCurrencyCode,
    this.originalExchangeRate,
    this.currency,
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
  });

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    // ✅ استخراج معلومات الفترة
    final period = json['period'] as Map<String, dynamic>?;

    // ✅ استخراج معلومات العملة
    final currency = json['currency'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات الصندوق
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات مركز التكلفة
    final costCenter = json['cost_center'] as Map<String, dynamic>?;

    return PaymentModel(
      id: json['id'],
      paymentNumber: json['payment_number'] ?? '',
      paymentDate:
          DateTime.tryParse(json['payment_date'] ?? '') ?? DateTime.now(),
      paymentType: json['payment_type'],
      invoiceId: json['invoice_id'],
      purchaseId: json['purchase_id'],
      partyId: json['party_id'],
      amount: (json['amount'] ?? 0).toDouble(),
      paymentMethod: json['payment_method'],
      referenceNumber: json['reference_number'],
      bankName: json['bank_name'],
      notes: json['notes'],
      createdBy: json['created_by'],
      companyId: json['company_id'],
      branchId: json['branch_id'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      invoice: json['invoice'] != null
          ? SalesInvoiceModel.fromJson(json['invoice'])
          : null,
      purchase: json['purchase'] != null
          ? PurchaseModel.fromJson(json['purchase'])
          : null,
      // ✅ دعم العملات
      currencyCode: json['currency_code'] ?? currency?['code'],
      exchangeRate: (json['exchange_rate'] as num?)?.toDouble(),
      originalAmount: (json['original_amount'] as num?)?.toDouble(),
      originalCurrencyCode: json['original_currency_code'],
      originalExchangeRate: (json['original_exchange_rate'] as num?)?.toDouble(),
      currency: currency != null ? CurrencyModel.fromJson(currency) : null,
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
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'payment_number': paymentNumber,
      'payment_date': paymentDate.toIso8601String().split('T').first,
      'payment_type': paymentType,
      'invoice_id': invoiceId,
      'purchase_id': purchaseId,
      'party_id': partyId,
      'amount': amount,
      'payment_method': paymentMethod,
      'reference_number': referenceNumber,
      'bank_name': bankName,
      'notes': notes,
      'created_by': createdBy,
      'company_id': companyId,
      'branch_id': branchId,
      // ✅ دعم العملات
      if (currencyCode != null) 'currency_code': currencyCode,
      if (exchangeRate != null) 'exchange_rate': exchangeRate,
      if (originalAmount != null) 'original_amount': originalAmount,
      if (originalCurrencyCode != null)
        'original_currency_code': originalCurrencyCode,
      if (originalExchangeRate != null)
        'original_exchange_rate': originalExchangeRate,
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      // 🆕 مركز التكلفة
      if (costCenterId != null) 'cost_center_id': costCenterId,
    };
  }

  // ============================================================
  // 📋 نسخة للتحديث
  // ============================================================

  Map<String, dynamic> toUpdateJson() {
    return {
      'payment_date': paymentDate.toIso8601String().split('T').first,
      'payment_type': paymentType,
      'invoice_id': invoiceId,
      'purchase_id': purchaseId,
      'party_id': partyId,
      'amount': amount,
      'payment_method': paymentMethod,
      'reference_number': referenceNumber,
      'bank_name': bankName,
      'notes': notes,
      'updated_at': DateTime.now().toIso8601String(),
      // ✅ دعم العملات
      if (currencyCode != null) 'currency_code': currencyCode,
      if (exchangeRate != null) 'exchange_rate': exchangeRate,
      if (originalAmount != null) 'original_amount': originalAmount,
      if (originalCurrencyCode != null)
        'original_currency_code': originalCurrencyCode,
      if (originalExchangeRate != null)
        'original_exchange_rate': originalExchangeRate,
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      // 🆕 مركز التكلفة
      if (costCenterId != null) 'cost_center_id': costCenterId,
    };
  }

  // ============================================================
  // ✨ خصائص مساعدة
  // ============================================================

  /// هل لديه جهة مرتبطة؟
  bool get hasParty => partyId != null && partyId!.isNotEmpty;

  /// هل لديه فترة مرتبطة؟
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  /// هل لديه عملة محددة؟
  bool get hasCurrency => currencyCode != null && currencyCode!.isNotEmpty;

  /// 🆕 هل لديه صندوق مرتبط؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// 🆕 هل لديه مركز تكلفة مرتبط؟
  bool get hasCostCenter => costCenterId != null && costCenterId!.isNotEmpty;

  /// هل العملة مختلفة عن العملة الأساسية؟
  bool get isDifferentCurrency =>
      originalCurrencyCode != null && originalCurrencyCode != currencyCode;

  /// اسم الجهة للعرض
  String get displayPartyName => party?.displayName ?? 'not_specified'.tr();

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

  /// رقم الفترة للعرض
  String get displayPeriodNumber {
    if (period != null) return period!.periodNumber.toString();
    return '-';
  }

  /// رمز العملة للعرض
  String get displayCurrencyCode => currencyCode ?? 'USD';

  /// رمز العملة مع السعر
  String get displayCurrencyInfo {
    if (!hasCurrency) return 'USD';
    if (isDifferentCurrency && exchangeRate != null) {
      return '$currencyCode (${exchangeRate!.toStringAsFixed(4)})';
    }
    return currencyCode!;
  }

  /// المبلغ الأصلي مع العملة الأصلية
  String get displayOriginalAmount {
    if (originalAmount != null && originalCurrencyCode != null) {
      return '${originalAmount!.toStringAsFixed(2)} $originalCurrencyCode';
    }
    return '${amount.toStringAsFixed(2)} $currencyCode';
  }

  /// هل السند من نوع قبض؟
  bool get isReceipt => paymentType == typeReceipt;

  /// هل السند من نوع صرف؟
  bool get isPayment => paymentType == typePayment;

  // أنواع الدفع
  static const String typeReceipt = 'receipt'; // سند قبض (من عميل)
  static const String typePayment = 'payment'; // سند صرف (لمورد)

  // طرق الدفع
  static const String methodCash = 'cash';
  static const String methodBankTransfer = 'bank_transfer';
  static const String methodCheck = 'check';
  static const String methodCreditCard = 'credit_card';

  String get paymentTypeName {
    switch (paymentType) {
      case typeReceipt:
        return '_pdf_dynamic_label_0251'.tr();
      case typePayment:
        return '_pdf_dynamic_label_0250'.tr();
      default:
        return paymentType ?? 'not_specified'.tr();
    }
  }

  Color get paymentTypeColor {
    switch (paymentType) {
      case typeReceipt:
        return Colors.green;
      case typePayment:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String get paymentMethodName {
    switch (paymentMethod) {
      case methodCash:
        return 'cash'.tr();
      case methodBankTransfer:
        return '_pdf_dynamic_label_0172'.tr();
      case methodCheck:
        return '_pdf_dynamic_label_0254'.tr();
      case methodCreditCard:
        return 'creditCard'.tr();
      default:
        return paymentMethod ?? 'not_specified'.tr();
    }
  }

  IconData get paymentMethodIcon {
    switch (paymentMethod) {
      case methodCash:
        return Icons.money;
      case methodBankTransfer:
        return Icons.account_balance;
      case methodCheck:
        return Icons.receipt;
      case methodCreditCard:
        return Icons.credit_card;
      default:
        return Icons.payment;
    }
  }

  // ============================================================
  // 💰 تنسيق المبالغ (مع دعم العملات)
  // ============================================================

  /// المبلغ المنسق مع رمز العملة
  String get formattedAmount {
    if (currency != null) {
      return currency!.format(amount);
    }
    return '${amount.toStringAsFixed(2)} ${currencyCode ?? 'USD'}';
  }

  /// المبلغ المنسق بدون رمز العملة
  String get formattedAmountOnly => amount.toStringAsFixed(2);

  /// المبلغ الأصلي المنسق
  String get formattedOriginalAmount {
    if (originalAmount != null) {
      return '${originalAmount!.toStringAsFixed(2)} ${originalCurrencyCode ?? currencyCode ?? 'BASE'}';
    }
    return formattedAmount;
  }

  // ============================================================
  // 📅 تنسيق التاريخ
  // ============================================================
  String get formattedDate {
    return '${paymentDate.year}-${paymentDate.month.toString().padLeft(2, '0')}-${paymentDate.day.toString().padLeft(2, '0')}';
  }

  String get formattedDateTime {
    return '$formattedDate ${paymentDate.hour.toString().padLeft(2, '0')}:${paymentDate.minute.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // 📝 نسخة من الدفعة
  // ============================================================

  PaymentModel copyWith({
    String? id,
    String? paymentNumber,
    DateTime? paymentDate,
    String? paymentType,
    String? invoiceId,
    String? purchaseId,
    String? partyId,
    double? amount,
    String? paymentMethod,
    String? referenceNumber,
    String? bankName,
    String? notes,
    String? createdBy,
    String? companyId,
    String? branchId,
    DateTime? createdAt,
    PartyModel? party,
    SalesInvoiceModel? invoice,
    PurchaseModel? purchase,
    // ✅ دعم العملات
    String? currencyCode,
    double? exchangeRate,
    double? originalAmount,
    String? originalCurrencyCode,
    double? originalExchangeRate,
    CurrencyModel? currency,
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
    return PaymentModel(
      id: id ?? this.id,
      paymentNumber: paymentNumber ?? this.paymentNumber,
      paymentDate: paymentDate ?? this.paymentDate,
      paymentType: paymentType ?? this.paymentType,
      invoiceId: invoiceId ?? this.invoiceId,
      purchaseId: purchaseId ?? this.purchaseId,
      partyId: partyId ?? this.partyId,
      amount: amount ?? this.amount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      bankName: bankName ?? this.bankName,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      companyId: companyId ?? this.companyId,
      branchId: branchId ?? this.branchId,
      createdAt: createdAt ?? this.createdAt,
      party: party ?? this.party,
      invoice: invoice ?? this.invoice,
      purchase: purchase ?? this.purchase,
      currencyCode: currencyCode ?? this.currencyCode,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      originalAmount: originalAmount ?? this.originalAmount,
      originalCurrencyCode: originalCurrencyCode ?? this.originalCurrencyCode,
      originalExchangeRate: originalExchangeRate ?? this.originalExchangeRate,
      currency: currency ?? this.currency,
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
  // 📊 التحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'paymentNumber': paymentNumber,
      'paymentDate': formattedDate,
      'paymentType': paymentTypeName,
      'partyName': displayPartyName,
      'amount': formattedAmount,
      'amountOnly': formattedAmountOnly,
      'paymentMethod': paymentMethodName,
      'currencyCode': currencyCode ?? 'USD',
      'periodName': displayPeriodName,
      'hasPeriod': hasPeriod,
      'hasCurrency': hasCurrency,
      'isDifferentCurrency': isDifferentCurrency,
      'originalAmount': formattedOriginalAmount,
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

  // ============================================================
  // 📊 التحويل إلى JSON للتخزين المحلي
  // ============================================================

  Map<String, dynamic> toLocalJson() {
    return {
      ...toJson(),
      'id': id,
      'created_at': createdAt.toIso8601String(),
      'party': party?.toJson(),
      'invoice': invoice?.toJson(),
      'purchase': purchase?.toJson(),
      'currency': currency?.toJson(),
      'period': period?.toJson(),
      'cashBox': cashBox?.toJson(),
      'costCenter': costCenter?.toJson(), // 🆕
    };
  }

  // ============================================================
  // 🔍 مقارنة بين دفعتين
  // ============================================================

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PaymentModel &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'PaymentModel(id: $id, number: $paymentNumber, type: $paymentType, '
        'partyId: $partyId, amount: $amount, currency: $currencyCode, '
        'periodId: $periodId, cashBoxId: $cashBoxId, costCenterId: $costCenterId)';
  }
}
