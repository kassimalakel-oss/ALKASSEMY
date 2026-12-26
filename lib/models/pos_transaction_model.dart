// lib/models/pos_transaction_model.dart
// ============================================================
// 📦 نموذج فاتورة نقطة البيع مع دعم العملات والصندوق
// ============================================================

import 'pos_transaction_item_model.dart';
import 'package:easy_localization/easy_localization.dart';
import 'period_model.dart'; // ✅ إضافة
import 'cash_box_model.dart'; // 🆕 إضافة

class PosTransactionModel {
  final String? id;
  final String sessionId;
  final String companyId;
  final String? branchId; // 🆕 إضافة
  final String? customerId;
  final String? customerName;
  final String? invoiceId;
  final String transactionNumber;
  final double subtotal;
  final double discountPercent;
  final double discountAmount;
  final double taxRate;
  final double taxAmount;
  final double totalAmount;
  final String paymentMethod;
  final String paymentStatus;
  final int itemsCount;
  final String? notes;
  final String? createdBy;
  final DateTime createdAt;
  final List<PosTransactionItemModel> items;

  // 🆕 دعم العملات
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

  // ✅ date getter للتوافق مع التقارير
  DateTime get date => createdAt;

  // 🆕 رمز العملة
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
      case 'KWD':
        return 'tr_local_e560a3'.tr();
      default:
        return currency;
    }
  }

  // 🆕 هل العملة هي العملة الأساسية؟
  bool get isBaseCurrency => currency == 'YER';

  // 🆕 المبلغ بالعملة الأساسية
  double get baseAmount => totalAmount * exchangeRate;

  // 🆕 المبلغ منسق مع العملة
  String get formattedTotal =>
      '${totalAmount.toStringAsFixed(2)} $currencySymbol';

  // 🆕 المبلغ بالعملة الأساسية منسق
  String get formattedBaseAmount => '${baseAmount.toStringAsFixed(2)} ﷼';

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

  // 🆕 خصائص الفرع
  bool get hasBranch => branchId != null && branchId!.isNotEmpty;

  PosTransactionModel({
    this.id,
    required this.sessionId,
    required this.companyId,
    this.branchId, // 🆕
    this.customerId,
    this.customerName,
    this.invoiceId,
    required this.transactionNumber,
    this.subtotal = 0,
    this.discountPercent = 0,
    this.discountAmount = 0,
    this.taxRate = 0,
    this.taxAmount = 0,
    this.totalAmount = 0,
    this.paymentMethod = 'cash',
    this.paymentStatus = 'paid',
    this.itemsCount = 0,
    this.notes,
    this.createdBy,
    required this.createdAt,
    this.items = const [],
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
  });

  String get paymentMethodName {
    switch (paymentMethod) {
      case 'cash':
        return '_pdf_dynamic_label_0365'.tr();
      case 'card':
        return '_pdf_fragment_0078'.tr();
      case 'transfer':
        return '_pdf_fragment_0084'.tr();
      case 'wallet':
        return '_pdf_dynamic_label_0314'.tr();
      default:
        return paymentMethod;
    }
  }

  /// تحويل من JSON (يدوي)
  factory PosTransactionModel.fromJson(Map<String, dynamic> json) {
    // معالجة العناصر إذا كانت موجودة
    List<PosTransactionItemModel> itemsList = [];
    if (json['items'] != null && json['items'] is List) {
      itemsList = (json['items'] as List)
          .map((i) =>
              PosTransactionItemModel.fromJson(i as Map<String, dynamic>))
          .toList();
    }

    // ✅ استخراج معلومات الفترة
    final period = json['period'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات الصندوق
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    return PosTransactionModel(
      id: json['id'] as String?,
      sessionId: json['session_id'] as String? ?? '',
      companyId: json['company_id'] as String? ?? '',
      branchId: json['branch_id'] as String?, // 🆕
      customerId: json['customer_id'] as String?,
      customerName: json['customer_name'] as String?,
      invoiceId: json['invoice_id'] as String?,
      transactionNumber: json['transaction_number'] as String? ?? '',
      subtotal: (json['subtotal'] ?? 0).toDouble(),
      discountPercent: (json['discount_percent'] ?? 0).toDouble(),
      discountAmount: (json['discount_amount'] ?? 0).toDouble(),
      taxRate: (json['tax_rate'] ?? 0).toDouble(),
      taxAmount: (json['tax_amount'] ?? 0).toDouble(),
      totalAmount: (json['total_amount'] ?? 0).toDouble(),
      paymentMethod: json['payment_method'] as String? ?? 'cash',
      paymentStatus: json['payment_status'] as String? ?? 'paid',
      itemsCount: json['items_count'] as int? ?? 0,
      notes: json['notes'] as String?,
      createdBy: json['created_by'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at']) ?? DateTime.now()
          : DateTime.now(),
      items: itemsList,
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
    );
  }

  /// تحويل إلى JSON (يدوي)
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'session_id': sessionId,
      'company_id': companyId,
      if (branchId != null) 'branch_id': branchId, // 🆕
      'customer_id': customerId,
      'customer_name': customerName,
      'invoice_id': invoiceId,
      'transaction_number': transactionNumber,
      'subtotal': subtotal,
      'discount_percent': discountPercent,
      'discount_amount': discountAmount,
      'tax_rate': taxRate,
      'tax_amount': taxAmount,
      'total_amount': totalAmount,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      'items_count': itemsCount,
      'notes': notes,
      'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
      'currency': currency,
      'exchange_rate': exchangeRate,
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  /// نسخة معدلة
  PosTransactionModel copyWith({
    String? id,
    String? sessionId,
    String? companyId,
    String? branchId, // 🆕
    String? customerId,
    String? customerName,
    String? invoiceId,
    String? transactionNumber,
    double? subtotal,
    double? discountPercent,
    double? discountAmount,
    double? taxRate,
    double? taxAmount,
    double? totalAmount,
    String? paymentMethod,
    String? paymentStatus,
    int? itemsCount,
    String? notes,
    String? createdBy,
    DateTime? createdAt,
    List<PosTransactionItemModel>? items,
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
  }) {
    return PosTransactionModel(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      companyId: companyId ?? this.companyId,
      branchId: branchId ?? this.branchId,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      invoiceId: invoiceId ?? this.invoiceId,
      transactionNumber: transactionNumber ?? this.transactionNumber,
      subtotal: subtotal ?? this.subtotal,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      taxRate: taxRate ?? this.taxRate,
      taxAmount: taxAmount ?? this.taxAmount,
      totalAmount: totalAmount ?? this.totalAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      itemsCount: itemsCount ?? this.itemsCount,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      items: items ?? this.items,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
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
      'transactionNumber': transactionNumber,
      'date': createdAt.toIso8601String(),
      'customerName': customerName ?? 'cash_customer'.tr(),
      'totalAmount': formattedTotal,
      'baseAmount': formattedBaseAmount,
      'paymentMethod': paymentMethodName,
      'paymentStatus': paymentStatus,
      'itemsCount': itemsCount,
      'currency': currency,
      'currencySymbol': currencySymbol,
      'exchangeRate': exchangeRate,
      'isBaseCurrency': isBaseCurrency,
      // ✅ الفترة
      'periodName': displayPeriodName,
      'hasPeriod': hasPeriod,
      // 🆕 الصندوق
      'cashBoxId': cashBoxId,
      'cashBoxName': displayCashBoxName,
      'hasCashBox': hasCashBox,
      // 🆕 الفرع
      'branchId': branchId,
      'hasBranch': hasBranch,
    };
  }

  @override
  String toString() {
    return 'PosTransactionModel(transactionNumber: $transactionNumber, totalAmount: $totalAmount, currency: $currency, itemsCount: $itemsCount, periodId: $periodId, cashBoxId: $cashBoxId)';
  }
}
