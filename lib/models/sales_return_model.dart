// lib/models/sales_return_model.dart
import 'package:material_ui/material_ui.dart';
import 'party_model.dart';
import 'warehouse_model.dart';
import 'sales_invoice_model.dart';
import 'period_model.dart';
import 'package:easy_localization/easy_localization.dart';
import 'cash_box_model.dart'; // 🆕 إضافة

class SalesReturnModel {
  final String? id;
  final String returnNumber;
  final DateTime returnDate;
  final String? originalInvoiceId;
  final String? partyId;
  final String? branchId;
  final String? warehouseId;
  final double subtotal;
  final double discountAmount;
  final double bonusAmount;
  final double taxAmount;
  final double totalAmount;
  final String currency;
  final double exchangeRate;
  final String? reason;
  final String status;
  final String? createdBy;
  final String? companyId;
  final DateTime createdAt;
  final DateTime updatedAt;
  /// Monotonic server revision used by atomic update commands.
  final int documentVersion;

  // بيانات إضافية من العلاقات
  final PartyModel? party;
  final WarehouseModel? warehouse;
  final SalesInvoiceModel? originalInvoice;

  // ✅ ربط الفترة المالية
  final String? periodId;
  final PeriodModel? period;
  final String? periodName;

  // 🆕 ربط الصندوق
  final String? cashBoxId;
  final CashBoxModel? cashBox;
  final String? cashBoxName;

  SalesReturnModel({
    this.id,
    required this.returnNumber,
    required this.returnDate,
    this.originalInvoiceId,
    this.partyId,
    this.branchId,
    this.warehouseId,
    this.subtotal = 0,
    this.discountAmount = 0,
    this.bonusAmount = 0,
    this.taxAmount = 0,
    this.totalAmount = 0,
    this.currency = 'YER',
    this.exchangeRate = 1.0,
    this.reason,
    this.status = 'pending',
    this.createdBy,
    this.companyId,
    required this.createdAt,
    required this.updatedAt,
    this.documentVersion = 1,
    this.party,
    this.warehouse,
    this.originalInvoice,
    // ✅ الفترة
    this.periodId,
    this.period,
    this.periodName,
    // 🆕 الصندوق
    this.cashBoxId,
    this.cashBox,
    this.cashBoxName,
  });

  // ============================================================
  // 🏗️ fromJson
  // ============================================================

  factory SalesReturnModel.fromJson(Map<String, dynamic> json) {
    // ✅ استخراج معلومات الفترة
    final period = json['period'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات الصندوق
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    return SalesReturnModel(
      id: json['id'],
      returnNumber: json['return_number'] ?? '',
      returnDate:
          DateTime.tryParse(json['return_date'] ?? '') ?? DateTime.now(),
      originalInvoiceId: json['original_invoice_id'],
      partyId: json['party_id'],
      branchId: json['branch_id'],
      warehouseId: json['warehouse_id'],
      subtotal: (json['subtotal'] ?? 0).toDouble(),
      discountAmount: (json['discount_amount'] ?? 0).toDouble(),
      bonusAmount: (json['bonus_amount'] ?? 0).toDouble(),
      taxAmount: (json['tax_amount'] ?? 0).toDouble(),
      totalAmount: (json['total_amount'] ?? 0).toDouble(),
      currency: json['currency'] ?? 'YER',
      exchangeRate: (json['exchange_rate'] ?? 1.0).toDouble(),
      reason: json['reason'],
      status: json['status'] ?? 'pending',
      createdBy: json['created_by'],
      companyId: json['company_id'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      documentVersion: (json['document_version'] as num?)?.toInt() ?? 1,
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      warehouse: json['warehouse'] != null
          ? WarehouseModel.fromJson(json['warehouse'])
          : null,
      originalInvoice: json['original_invoice'] != null
          ? SalesInvoiceModel.fromJson(json['original_invoice'])
          : null,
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

  // ============================================================
  // 📦 toJson
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      'return_number': returnNumber,
      'return_date': returnDate.toIso8601String().split('T').first,
      'original_invoice_id': originalInvoiceId,
      'party_id': partyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'bonus_amount': bonusAmount,
      'tax_amount': taxAmount,
      'total_amount': totalAmount,
      'currency': currency,
      'exchange_rate': exchangeRate,
      'reason': reason,
      'status': status,
      'created_by': createdBy,
      'company_id': companyId,
      'updated_at': DateTime.now().toIso8601String(),
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  // ============================================================
  // 📋 نسخة للتحديث
  // ============================================================

  Map<String, dynamic> toUpdateJson() {
    return {
      'return_date': returnDate.toIso8601String().split('T').first,
      'original_invoice_id': originalInvoiceId,
      'party_id': partyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'bonus_amount': bonusAmount,
      'tax_amount': taxAmount,
      'total_amount': totalAmount,
      'currency': currency,
      'exchange_rate': exchangeRate,
      'reason': reason,
      'status': status,
      'updated_at': DateTime.now().toIso8601String(),
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  // ============================================================
  // 📊 خصائص محسوبة
  // ============================================================

  /// المجموع بعد الخصم وقبل البونص
  double get afterDiscount => subtotal - discountAmount;

  /// المجموع بعد الخصم والبونص
  double get afterBonus => afterDiscount - bonusAmount;

  /// المبلغ الإجمالي بالعملة الأساسية (YER)
  double get baseAmount => exchangeRate > 0 ? totalAmount / exchangeRate : 0;

  /// هل لديه فترة مرتبطة؟
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  /// 🆕 هل لديه صندوق مرتبط؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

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

  /// رقم الفترة للعرض
  String get displayPeriodNumber {
    if (period != null) return period!.periodNumber.toString();
    return '-';
  }

  // ============================================================
  // حالات المرتجع
  // ============================================================

  static const String statusPending = 'pending';
  static const String statusApproved = 'approved';
  static const String statusRejected = 'rejected';
  static const String statusCompleted = 'completed';
  static const String statusCancelled = 'cancelled';

  // ============================================================
  // 🏷️ أسماء العملات الشائعة
  // ============================================================

  static const String currencyYER = 'YER';
  static const String currencySAR = 'SAR';
  static const String currencyUSD = 'USD';
  static const String currencyEUR = 'EUR';
  static const String currencyAED = 'AED';

  /// قائمة العملات المدعومة
  static final List<Map<String, String>> supportedCurrencies = [
    {'code': 'YER', 'name': 'tr_local_c52e48'.tr(), 'symbol': '_pdf_fragment_0130'.tr()},
    {'code': 'SAR', 'name': 'tr_local_69582c'.tr(), 'symbol': '_pdf_fragment_0129'.tr()},
    {'code': 'USD', 'name': 'tr_local_8f18ae'.tr(), 'symbol': '\$'},
    {'code': 'EUR', 'name': 'tr_local_a3e54b'.tr(), 'symbol': '€'},
    {'code': 'AED', 'name': 'tr_local_e8b3c7'.tr(), 'symbol': 'tr_local_9f8d2c'.tr()},
  ];

  /// الحصول على رمز العملة
  static String getCurrencySymbol(String code) {
    final currency = supportedCurrencies.firstWhere(
      (c) => c['code'] == code,
      orElse: () => {'code': code, 'name': code, 'symbol': code},
    );
    return currency['symbol'] ?? code;
  }

  /// الحصول على اسم العملة
  static String getCurrencyName(String code) {
    final currency = supportedCurrencies.firstWhere(
      (c) => c['code'] == code,
      orElse: () => {'code': code, 'name': code, 'symbol': code},
    );
    return currency['name'] ?? code;
  }

  // ============================================================
  // 🏷️ أسماء الحالات
  // ============================================================

  String get statusName {
    switch (status) {
      case statusPending:
        return 'pending_review'.tr();
      case statusApproved:
        return 'approved'.tr();
      case statusRejected:
        return 'rejected'.tr();
      case statusCompleted:
        return '_pdf_fragment_0185'.tr();
      case statusCancelled:
        return 'cancelled'.tr();
      default:
        return status;
    }
  }

  Color get statusColor {
    switch (status) {
      case statusPending:
        return Colors.orange;
      case statusApproved:
        return Colors.blue;
      case statusRejected:
        return Colors.red;
      case statusCompleted:
        return Colors.green;
      case statusCancelled:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  // ============================================================
  // ✅ دوال التحقق
  // ============================================================

  /// هل العملة هي العملة الأساسية (YER)؟
  bool get isBaseCurrency => currency == currencyYER;

  /// هل يوجد بونص؟
  bool get hasBonus => bonusAmount > 0;

  // ============================================================
  // 💰 تنسيق المبالغ للعرض
  // ============================================================

  String get currencySymbol => getCurrencySymbol(currency);

  String get formattedTotal =>
      '${totalAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedSubtotal =>
      '${subtotal.toStringAsFixed(2)} $currencySymbol';
  String get formattedDiscount =>
      '${discountAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedBonus =>
      '${bonusAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedTax => '${taxAmount.toStringAsFixed(2)} $currencySymbol';

  /// عرض المبلغ بالعملة الأساسية (للتقارير)
  String get formattedBaseAmount => '${baseAmount.toStringAsFixed(2)} ر.ي';

  // ============================================================
  // 📅 تنسيق التاريخ
  // ============================================================

  String get formattedReturnDate {
    return '${returnDate.year}-${returnDate.month.toString().padLeft(2, '0')}-${returnDate.day.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // 📝 نسخة من المرتجع
  // ============================================================

  SalesReturnModel copyWith({
    String? id,
    String? returnNumber,
    DateTime? returnDate,
    String? originalInvoiceId,
    String? partyId,
    String? branchId,
    String? warehouseId,
    double? subtotal,
    double? discountAmount,
    double? bonusAmount,
    double? taxAmount,
    double? totalAmount,
    String? currency,
    double? exchangeRate,
    String? reason,
    String? status,
    String? createdBy,
    String? companyId,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? documentVersion,
    PartyModel? party,
    WarehouseModel? warehouse,
    SalesInvoiceModel? originalInvoice,
    // ✅ الفترة
    String? periodId,
    PeriodModel? period,
    String? periodName,
    // 🆕 الصندوق
    String? cashBoxId,
    CashBoxModel? cashBox,
    String? cashBoxName,
  }) {
    return SalesReturnModel(
      id: id ?? this.id,
      returnNumber: returnNumber ?? this.returnNumber,
      returnDate: returnDate ?? this.returnDate,
      originalInvoiceId: originalInvoiceId ?? this.originalInvoiceId,
      partyId: partyId ?? this.partyId,
      branchId: branchId ?? this.branchId,
      warehouseId: warehouseId ?? this.warehouseId,
      subtotal: subtotal ?? this.subtotal,
      discountAmount: discountAmount ?? this.discountAmount,
      bonusAmount: bonusAmount ?? this.bonusAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      totalAmount: totalAmount ?? this.totalAmount,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      reason: reason ?? this.reason,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      companyId: companyId ?? this.companyId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      documentVersion: documentVersion ?? this.documentVersion,
      party: party ?? this.party,
      warehouse: warehouse ?? this.warehouse,
      originalInvoice: originalInvoice ?? this.originalInvoice,
      periodId: periodId ?? this.periodId,
      period: period ?? this.period,
      periodName: periodName ?? this.periodName,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      cashBox: cashBox ?? this.cashBox,
      cashBoxName: cashBoxName ?? this.cashBoxName,
    );
  }

  // ============================================================
  // 📊 التحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'returnNumber': returnNumber,
      'returnDate': formattedReturnDate,
      'partyName': party?.displayName ?? 'not_specified'.tr(),
      'totalAmount': formattedTotal,
      'status': statusName,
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
    return 'SalesReturnModel(id: $id, number: $returnNumber, partyId: $partyId, total: $totalAmount, status: $status, periodId: $periodId, cashBoxId: $cashBoxId)';
  }
}
