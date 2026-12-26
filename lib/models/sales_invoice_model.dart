// lib/models/sales_invoice_model.dart
import 'party_model.dart';
import 'warehouse_model.dart';
import 'period_model.dart';
import 'cash_box_model.dart';
import 'cost_center_model.dart'; // ✅ إضافة
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
import '../utils/exchange_rate_math.dart';
class SalesInvoiceModel {
  final String? id;
  final String invoiceNumber;
  final DateTime date;
  final DateTime? dueDate;
  final String? partyId;
  final String? branchId;
  final String? warehouseId;
  final double subtotal;
  final double discountAmount;
  final double discountPercent;
  final double bonusAmount;
  final double bonusPercent;
  final double taxAmount;
  final double taxRate;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;

  // 🆕 دعم العملات
  final String currency;
  final double exchangeRate;
  final String? baseCurrencyCode;

  final String status;
  final String paymentStatus;
  final String paymentMethod;
  final String? checkNumber;
  final String? bankName;
  final String? notes;
  final String? createdBy;
  final String? companyId;
  final DateTime createdAt;
  final DateTime updatedAt;
  /// Monotonic server revision used by atomic update commands.
  final int documentVersion;

  // بيانات إضافية من العلاقات
  final PartyModel? party;
  final WarehouseModel? warehouse;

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

  SalesInvoiceModel({
    this.id,
    required this.invoiceNumber,
    required this.date,
    this.dueDate,
    this.partyId,
    this.branchId,
    this.warehouseId,
    this.subtotal = 0,
    this.discountAmount = 0,
    this.discountPercent = 0,
    this.bonusAmount = 0,
    this.bonusPercent = 0,
    this.taxAmount = 0,
    this.taxRate = 0,
    this.totalAmount = 0,
    this.paidAmount = 0,
    this.remainingAmount = 0,
    this.currency = 'YER',
    this.exchangeRate = 1.0,
    this.baseCurrencyCode,
    this.status = 'draft',
    this.paymentStatus = 'unpaid',
    this.paymentMethod = 'credit',
    this.checkNumber,
    this.bankName,
    this.notes,
    this.createdBy,
    this.companyId,
    required this.createdAt,
    required this.updatedAt,
    this.documentVersion = 1,
    this.party,
    this.warehouse,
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

  // ============================================================
  // 🏗️ fromJson
  // ============================================================

  factory SalesInvoiceModel.fromJson(Map<String, dynamic> json) {
    final period = json['period'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات الصندوق
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات مركز التكلفة
    final costCenter = json['cost_center'] as Map<String, dynamic>?;

    return SalesInvoiceModel(
      id: json['id'],
      invoiceNumber: json['invoice_number'] ?? '',
      date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      dueDate:
          json['due_date'] != null ? DateTime.tryParse(json['due_date']) : null,
      partyId: json['party_id'],
      branchId: json['branch_id'],
      warehouseId: json['warehouse_id'],
      subtotal: (json['subtotal'] ?? 0).toDouble(),
      discountAmount: (json['discount_amount'] ?? 0).toDouble(),
      discountPercent: (json['discount_percent'] ?? 0).toDouble(),
      bonusAmount: (json['bonus_amount'] ?? 0).toDouble(),
      bonusPercent: (json['bonus_percent'] ?? 0).toDouble(),
      taxAmount: (json['tax_amount'] ?? 0).toDouble(),
      taxRate: (json['tax_rate'] ?? 0).toDouble(),
      totalAmount: (json['total_amount'] ?? 0).toDouble(),
      paidAmount: (json['paid_amount'] ?? 0).toDouble(),
      remainingAmount: (json['remaining_amount'] ?? 0).toDouble(),
      currency: json['currency'] ?? 'YER',
      exchangeRate: (json['exchange_rate'] ?? 1.0).toDouble(),
      baseCurrencyCode: json['base_currency_code'] as String?,
      status: json['status'] ?? 'draft',
      paymentStatus: json['payment_status'] ?? 'unpaid',
      paymentMethod: json['payment_method'] ?? 'credit',
      checkNumber: json['check_number'],
      bankName: json['bank_name'],
      notes: json['notes'],
      createdBy: json['created_by'],
      companyId: json['company_id'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      documentVersion: (json['document_version'] as num?)?.toInt() ?? 1,
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      warehouse: json['warehouse'] != null
          ? WarehouseModel.fromJson(json['warehouse'])
          : null,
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

  // ============================================================
  // 📦 toJson
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      'invoice_number': invoiceNumber,
      'date': date.toIso8601String().split('T').first,
      if (dueDate != null)
        'due_date': dueDate!.toIso8601String().split('T').first,
      'party_id': partyId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'discount_percent': discountPercent,
      'bonus_amount': bonusAmount,
      'bonus_percent': bonusPercent,
      'tax_amount': taxAmount,
      'tax_rate': taxRate,
      'total_amount': totalAmount,
      'paid_amount': paidAmount,
      'remaining_amount': remainingAmount,
      'currency': currency,
      'exchange_rate': exchangeRate,
      if (baseCurrencyCode != null) 'base_currency_code': baseCurrencyCode,
      'status': status,
      'payment_status': paymentStatus,
      'payment_method': paymentMethod,
      'check_number': checkNumber,
      'bank_name': bankName,
      'notes': notes,
      'created_by': createdBy,
      'company_id': companyId,
      'updated_at': DateTime.now().toIso8601String(),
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
      'date': date.toIso8601String().split('T').first,
      if (dueDate != null)
        'due_date': dueDate!.toIso8601String().split('T').first,
      'party_id': partyId,
      'warehouse_id': warehouseId,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'discount_percent': discountPercent,
      'bonus_amount': bonusAmount,
      'bonus_percent': bonusPercent,
      'tax_amount': taxAmount,
      'tax_rate': taxRate,
      'total_amount': totalAmount,
      'paid_amount': paidAmount,
      'remaining_amount': remainingAmount,
      'currency': currency,
      'exchange_rate': exchangeRate,
      if (baseCurrencyCode != null) 'base_currency_code': baseCurrencyCode,
      'status': status,
      'payment_status': paymentStatus,
      'payment_method': paymentMethod,
      'check_number': checkNumber,
      'bank_name': bankName,
      'notes': notes,
      'updated_at': DateTime.now().toIso8601String(),
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      // 🆕 مركز التكلفة
      if (costCenterId != null) 'cost_center_id': costCenterId,
    };
  }

  // ============================================================
  // 📊 خصائص محسوبة
  // ============================================================

  /// المجموع بعد الخصم وقبل البونص
  double get afterDiscount => subtotal - discountAmount;

  /// المجموع بعد الخصم والبونص (المبلغ الخاضع للضريبة)
  double get afterBonus => afterDiscount - bonusAmount;

  /// exchangeRate is quoted as transaction-currency units per one base-currency unit.
  /// Therefore transaction amounts are divided by this snapshot to obtain base currency.
  double get baseAmount => ExchangeRateMath.toBase(totalAmount, exchangeRate);

  /// المبلغ المتبقي بالعملة الأساسية
  double get baseRemainingAmount =>
      ExchangeRateMath.toBase(remainingAmount, exchangeRate);

  /// المبلغ المدفوع بالعملة الأساسية
  double get basePaidAmount =>
      ExchangeRateMath.toBase(paidAmount, exchangeRate);

  /// هل لديه فترة مرتبطة؟
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  /// 🆕 هل لديه صندوق مرتبط؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// 🆕 هل لديه مركز تكلفة مرتبط؟
  bool get hasCostCenter => costCenterId != null && costCenterId!.isNotEmpty;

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

  // ============================================================
  // 🆕 خصائص العملة
  // ============================================================

  /// هل العملة تطابق العملة الأساسية المسجلة للشركة؟
  bool get isBaseCurrency => baseCurrencyCode != null && currency.trim().toUpperCase() == baseCurrencyCode!.trim().toUpperCase();

  /// هل العملة مدعومة؟
  bool get isSupportedCurrency =>
      supportedCurrencies.any((c) => c['code'] == currency);

  /// رمز العملة
  String get currencySymbol => getCurrencySymbol(currency);

  /// اسم العملة
  String get currencyName => getCurrencyName(currency);

  // ============================================================
  // حالات الفاتورة
  // ============================================================

  static const String statusDraft = 'draft';
  static const String statusConfirmed = 'confirmed';
  static const String statusCompleted = 'completed';
  static const String statusCancelled = 'cancelled';

  // حالات الدفع
  static const String paymentUnpaid = 'unpaid';
  static const String paymentPartial = 'partial';
  static const String paymentPaid = 'paid';

  // طرق الدفع
  static const String methodCash = 'cash';
  static const String methodCredit = 'credit';
  static const String methodBank = 'bank';
  static const String methodCheck = 'check';

  // ============================================================
  // 🏷️ أسماء العملات الشائعة
  // ============================================================

  static const String currencyYER = 'YER';
  static const String currencySAR = 'SAR';
  static const String currencyUSD = 'USD';
  static const String currencyEUR = 'EUR';
  static const String currencyAED = 'AED';
  static const String currencyGBP = 'GBP';
  static const String currencyKWD = 'KWD';

  /// قائمة العملات المدعومة.
  /// تُبنى عند الطلب حتى لا تُترجم مفاتيح كل العملات عند تحميل الصنف
  /// أو أثناء اختبارات لا تهيّئ EasyLocalization.
  /// قائمة العملات المدعومة. تُبنى عند الطلب لتجنب الترجمة المبكرة.
  static List<Map<String, String>> get supportedCurrencies => [
        {'code': currencyYER, 'name': 'tr_local_c52e48'.tr(), 'symbol': '﷼'},
        {'code': currencySAR, 'name': 'tr_local_69582c'.tr(), 'symbol': 'ر.س'},
        {'code': currencyUSD, 'name': 'tr_local_8f18ae'.tr(), 'symbol': r'$'},
        {'code': currencyEUR, 'name': 'tr_local_a3e54b'.tr(), 'symbol': '€'},
        {'code': currencyAED, 'name': 'tr_local_e8b3c7'.tr(), 'symbol': 'د.إ'},
        {'code': currencyGBP, 'name': 'tr_local_cd7b59'.tr(), 'symbol': '£'},
        {'code': currencyKWD, 'name': 'tr_local_6fa9aa'.tr(), 'symbol': 'د.ك'},
      ];

  /// إرجاع رمز العملة دون الاعتماد على تهيئة EasyLocalization.
  static String getCurrencySymbol(String code) {
    switch (code.toUpperCase()) {
      case currencyYER:
        return '﷼';
      case currencySAR:
        return 'ر.س';
      case currencyUSD:
        return r'$';
      case currencyEUR:
        return '€';
      case currencyAED:
        return 'د.إ';
      case currencyGBP:
        return '£';
      case currencyKWD:
        return 'د.ك';
      default:
        return code;
    }
  }

  /// اسم العملة للعرض؛ تبقى الترجمة مؤجلة حتى استدعاء الدالة.
  static String getCurrencyName(String code) {
    switch (code.toUpperCase()) {
      case currencyYER:
        return 'tr_local_c52e48'.tr();
      case currencySAR:
        return 'tr_local_69582c'.tr();
      case currencyUSD:
        return 'tr_local_8f18ae'.tr();
      case currencyEUR:
        return 'tr_local_a3e54b'.tr();
      case currencyAED:
        return 'tr_local_e8b3c7'.tr();
      case currencyGBP:
        return 'tr_local_cd7b59'.tr();
      case currencyKWD:
        return 'tr_local_6fa9aa'.tr();
      default:
        return code;
    }
  }

  // ============================================================
  // 🏷️ أسماء الحالات
  // ============================================================

  String get statusName {
    switch (status) {
      case statusDraft:
        return '_pdf_dynamic_label_0327'.tr();
      case statusConfirmed:
        return '_pdf_fragment_0163'.tr();
      case statusCompleted:
        return '_pdf_fragment_0185'.tr();
      case statusCancelled:
        return '_pdf_fragment_0191'.tr();
      default:
        return status;
    }
  }

  Color get statusColor {
    switch (status) {
      case statusDraft:
        return Colors.orange;
      case statusConfirmed:
        return Colors.blue;
      case statusCompleted:
        return Colors.green;
      case statusCancelled:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String get paymentStatusName {
    switch (paymentStatus) {
      case paymentUnpaid:
        return '_pdf_dynamic_label_0278'.tr();
      case paymentPartial:
        return '_pdf_dynamic_label_0316'.tr();
      case paymentPaid:
        return '_pdf_dynamic_label_0315'.tr();
      default:
        return paymentStatus;
    }
  }

  Color get paymentStatusColor {
    switch (paymentStatus) {
      case paymentUnpaid:
        return Colors.red;
      case paymentPartial:
        return Colors.orange;
      case paymentPaid:
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  String get paymentMethodName {
    switch (paymentMethod) {
      case methodCash:
        return '_pdf_dynamic_label_0365'.tr();
      case methodCredit:
        return '_pdf_dynamic_label_0011'.tr();
      case methodBank:
        return '_pdf_dynamic_label_0172'.tr();
      case methodCheck:
        return '_pdf_dynamic_label_0254'.tr();
      default:
        return paymentMethod;
    }
  }

  IconData get paymentMethodIcon {
    switch (paymentMethod) {
      case methodCash:
        return Icons.money;
      case methodCredit:
        return Icons.calendar_month;
      case methodBank:
        return Icons.account_balance;
      case methodCheck:
        return Icons.receipt;
      default:
        return Icons.payment;
    }
  }

  // ============================================================
  // ✅ دوال التحقق
  // ============================================================

  bool get isFullyPaid => paymentStatus == paymentPaid;
  bool get isDraft => status == statusDraft;
  bool get isConfirmed => status == statusConfirmed;
  bool get isCredit => paymentMethod == methodCredit;

  bool get isOverdue {
    if (dueDate == null) return false;
    return DateTime.now().isAfter(dueDate!) && !isFullyPaid;
  }

  /// هل يوجد بونص؟
  bool get hasBonus => bonusAmount > 0;

  // ============================================================
  // 💰 تنسيق المبالغ للعرض
  // ============================================================

  String get formattedTotal =>
      '${totalAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedPaid =>
      '${paidAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedRemaining =>
      '${remainingAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedSubtotal =>
      '${subtotal.toStringAsFixed(2)} $currencySymbol';
  String get formattedDiscount =>
      '${discountAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedBonus =>
      '${bonusAmount.toStringAsFixed(2)} $currencySymbol';
  String get formattedTax => '${taxAmount.toStringAsFixed(2)} $currencySymbol';

  /// عرض المبلغ بالعملة الأساسية (للتقارير)
  String get formattedBaseAmount =>
      '${baseAmount.toStringAsFixed(2)} ${baseCurrencyCode == null ? 'BASE' : getCurrencySymbol(baseCurrencyCode!)}';

  /// عرض المبلغ المتبقي بالعملة الأساسية
  String get formattedBaseRemainingAmount =>
      '${baseRemainingAmount.toStringAsFixed(2)} ${baseCurrencyCode == null ? 'BASE' : getCurrencySymbol(baseCurrencyCode!)}';

  // ============================================================
  // 📅 تنسيق التاريخ
  // ============================================================

  String get formattedDueDate {
    if (dueDate == null) return '-';
    return '${dueDate!.year}-${dueDate!.month.toString().padLeft(2, '0')}-${dueDate!.day.toString().padLeft(2, '0')}';
  }

  String get formattedDate {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// تنسيق التاريخ حسب اللغة
  String formatDate(BuildContext context) {
    final locale = Localizations.localeOf(context);
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(),
        'tr_local_00c75a'.tr(),
        'tr_local_1b4c6e'.tr(),
        'tr_local_be5752'.tr(),
        'tr_local_12b6fc'.tr(),
        'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(),
        'tr_local_ad5310'.tr(),
        'tr_local_827210'.tr(),
        'tr_local_be1964'.tr(),
        'tr_local_4f4173'.tr(),
        'tr_local_fcbc1f'.tr()
      ];
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    }
    return formattedDate;
  }

  // ============================================================
  // 📝 نسخة من الفاتورة
  // ============================================================

  SalesInvoiceModel copyWith({
    String? id,
    String? invoiceNumber,
    DateTime? date,
    DateTime? dueDate,
    String? partyId,
    String? branchId,
    String? warehouseId,
    double? subtotal,
    double? discountAmount,
    double? discountPercent,
    double? bonusAmount,
    double? bonusPercent,
    double? taxAmount,
    double? taxRate,
    double? totalAmount,
    double? paidAmount,
    double? remainingAmount,
    String? currency,
    double? exchangeRate,
    String? status,
    String? paymentStatus,
    String? paymentMethod,
    String? checkNumber,
    String? bankName,
    String? notes,
    String? createdBy,
    String? companyId,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? documentVersion,
    PartyModel? party,
    WarehouseModel? warehouse,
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
    return SalesInvoiceModel(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      date: date ?? this.date,
      dueDate: dueDate ?? this.dueDate,
      partyId: partyId ?? this.partyId,
      branchId: branchId ?? this.branchId,
      warehouseId: warehouseId ?? this.warehouseId,
      subtotal: subtotal ?? this.subtotal,
      discountAmount: discountAmount ?? this.discountAmount,
      discountPercent: discountPercent ?? this.discountPercent,
      bonusAmount: bonusAmount ?? this.bonusAmount,
      bonusPercent: bonusPercent ?? this.bonusPercent,
      taxAmount: taxAmount ?? this.taxAmount,
      taxRate: taxRate ?? this.taxRate,
      totalAmount: totalAmount ?? this.totalAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      remainingAmount: remainingAmount ?? this.remainingAmount,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      status: status ?? this.status,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      checkNumber: checkNumber ?? this.checkNumber,
      bankName: bankName ?? this.bankName,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      companyId: companyId ?? this.companyId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      documentVersion: documentVersion ?? this.documentVersion,
      party: party ?? this.party,
      warehouse: warehouse ?? this.warehouse,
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
      'invoiceNumber': invoiceNumber,
      'date': formattedDate,
      'dueDate': formattedDueDate,
      'partyName': party?.displayName ?? 'not_specified'.tr(),
      'totalAmount': formattedTotal,
      'paidAmount': formattedPaid,
      'remainingAmount': formattedRemaining,
      'status': statusName,
      'paymentStatus': paymentStatusName,
      'paymentMethod': paymentMethodName,
      'currency': currency,
      'currencySymbol': currencySymbol,
      'baseAmount': formattedBaseAmount,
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
      'isOverdue': isOverdue,
      'isBaseCurrency': isBaseCurrency,
    };
  }

  // ============================================================
  // 📊 للطباعة والتقارير
  // ============================================================

  /// الحصول على جميع المبالغ كخريطة (للاستخدام في التقارير)
  Map<String, double> getAmounts() {
    return {
      'subtotal': subtotal,
      'discountAmount': discountAmount,
      'bonusAmount': bonusAmount,
      'afterDiscount': afterDiscount,
      'afterBonus': afterBonus,
      'taxAmount': taxAmount,
      'totalAmount': totalAmount,
      'paidAmount': paidAmount,
      'remainingAmount': remainingAmount,
      'baseAmount': baseAmount,
      'baseRemainingAmount': baseRemainingAmount,
      'basePaidAmount': basePaidAmount,
    };
  }

  /// التحقق من صحة الفاتورة
  bool get isValid {
    return invoiceNumber.isNotEmpty &&
        partyId != null &&
        partyId!.isNotEmpty &&
        totalAmount > 0 &&
        (totalAmount - (subtotal - discountAmount + bonusAmount + taxAmount))
                .abs() <
            0.01;
  }

  @override
  String toString() {
    return 'SalesInvoiceModel(id: $id, number: $invoiceNumber, partyId: $partyId, '
        'total: $totalAmount $currency, status: $status, periodId: $periodId, '
        'cashBoxId: $cashBoxId, costCenterId: $costCenterId)';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SalesInvoiceModel &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          invoiceNumber == other.invoiceNumber;

  @override
  int get hashCode => id.hashCode ^ invoiceNumber.hashCode;
}
