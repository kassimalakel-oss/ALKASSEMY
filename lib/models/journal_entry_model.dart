// lib/models/journal_entry_model.dart
// ============================================================
// 📝 نموذج القيد المحاسبي مع ربط الفترة المالية والعملة والصندوق والفرع ومركز التكلفة
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'journal_detail_model.dart';
import 'party_model.dart';
import 'fiscal_period_model.dart';
import 'cash_box_model.dart';

import 'package:easy_localization/easy_localization.dart';
// ============================================================
// 📝 نموذج القيد اليومي - النسخة المُكتملة
// ============================================================
class JournalEntryModel {
  final String? id;
  final int? entryNumber;
  final DateTime date;
  final String description;
  final String? reference;
  final String? partyId; // ربط القيد بجهة
  final String? companyId;
  final String? createdBy;
  final DateTime createdAt;
  final bool isPosted;
  final DateTime? postedAt;
  final bool isDeleted;

  // ✅ ربط الفترة المالية
  final String? periodId;
  final String? entryType; // 'MANUAL', 'OPENING', 'CLOSING', 'ADJUSTMENT'
  final String? periodName; // اسم الفترة للعرض

  // 🆕 حقول العملة
  final String currency;
  final double exchangeRate;

  // 🆕 حقول الصندوق
  final String? cashBoxId;
  final String? cashBoxName;

  // 🆕 حقول الفرع ومركز التكلفة
  final String? branchId;
  final String? costCenterId;

  // 🆕 حقل منع التكرار
  final String? idempotencyKey;

  // بيانات إضافية من العلاقات
  final PartyModel? party;
  final FiscalPeriodModel? period;
  final CashBoxModel? cashBox;
  final dynamic branch; // يمكنك إضافة نموذج BranchModel لاحقاً
  final dynamic costCenter; // يمكنك إضافة نموذج CostCenterModel لاحقاً

  JournalEntryModel({
    this.id,
    this.entryNumber,
    required this.date,
    required this.description,
    this.reference,
    this.partyId,
    this.companyId,
    this.createdBy,
    DateTime? createdAt,
    this.isPosted = false,
    this.postedAt,
    this.isDeleted = false,
    this.party,
    this.periodId,
    this.entryType,
    this.periodName,
    this.period,
    this.currency = 'YER',
    this.exchangeRate = 1.0,
    // 🆕 حقول الصندوق
    this.cashBoxId,
    this.cashBoxName,
    this.cashBox,
    // 🆕 حقول الفرع ومركز التكلفة
    this.branchId,
    this.costCenterId,
    this.branch,
    this.costCenter,
    // 🆕 حقل منع التكرار
    this.idempotencyKey,
  }) : createdAt = createdAt ?? DateTime.now();

  // ============================================================
  // 📥 من JSON
  // ============================================================

  factory JournalEntryModel.fromJson(Map<String, dynamic> json) {
    // استخراج بيانات العلاقات
    final cashBox = json['cash_box'] as Map<String, dynamic>?;
    final period = json['period'] as Map<String, dynamic>?;
    final branch = json['branch'] as Map<String, dynamic>?;
    final costCenter = json['cost_center'] as Map<String, dynamic>?;

    return JournalEntryModel(
      id: json['id'],
      entryNumber: json['entry_number'],
      date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      description: json['description'] ?? '',
      reference: json['reference'],
      partyId: json['party_id'],
      companyId: json['company_id'],
      createdBy: json['created_by'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      isPosted: json['is_posted'] ?? false,
      postedAt: DateTime.tryParse(json['posted_at'] ?? ''),
      isDeleted: json['is_deleted'] ?? false,
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      periodId: json['period_id'],
      entryType: json['entry_type'],
      periodName: json['period_name'],
      period: period != null ? FiscalPeriodModel.fromJson(period) : null,
      currency: json['currency'] ?? 'YER',
      exchangeRate: (json['exchange_rate'] ?? 1.0).toDouble(),
      // 🆕 حقول الصندوق
      cashBoxId: json['cash_box_id'] ?? cashBox?['id'],
      cashBoxName: cashBox?['name_ar'] ?? cashBox?['name'],
      cashBox: cashBox != null ? CashBoxModel.fromJson(cashBox) : null,
      // 🆕 حقول الفرع ومركز التكلفة
      branchId: json['branch_id'] ?? branch?['id'],
      costCenterId: json['cost_center_id'] ?? costCenter?['id'],
      branch: branch,
      costCenter: costCenter,
      // 🆕 حقل منع التكرار
      idempotencyKey: json['idempotency_key'],
    );
  }

  // ============================================================
  // 📤 إلى JSON
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      if (entryNumber != null) 'entry_number': entryNumber,
      'date': date.toIso8601String().split('T').first,
      'description': description,
      if (reference != null) 'reference': reference,
      if (partyId != null) 'party_id': partyId,
      'company_id': companyId,
      'created_by': createdBy,
      'is_posted': isPosted,
      'is_deleted': isDeleted,
      if (periodId != null) 'period_id': periodId,
      if (entryType != null) 'entry_type': entryType,
      'currency': currency,
      'exchange_rate': exchangeRate,
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      // 🆕 حقول الفرع ومركز التكلفة
      if (branchId != null) 'branch_id': branchId,
      if (costCenterId != null) 'cost_center_id': costCenterId,
      // 🆕 حقل منع التكرار
      if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
    };
  }

  // ============================================================
  // 📋 نسخة للتحديث
  // ============================================================

  Map<String, dynamic> toUpdateJson() {
    return {
      'date': date.toIso8601String().split('T').first,
      'description': description,
      if (reference != null) 'reference': reference,
      if (partyId != null) 'party_id': partyId,
      'is_posted': isPosted,
      if (postedAt != null) 'posted_at': postedAt?.toIso8601String(),
      'is_deleted': isDeleted,
      if (periodId != null) 'period_id': periodId,
      if (entryType != null) 'entry_type': entryType,
      'currency': currency,
      'exchange_rate': exchangeRate,
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      // 🆕 حقول الفرع ومركز التكلفة
      if (branchId != null) 'branch_id': branchId,
      if (costCenterId != null) 'cost_center_id': costCenterId,
      // 🆕 حقل منع التكرار
      if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
    };
  }

  // ============================================================
  // ✨ خصائص مساعدة
  // ============================================================

  /// هل لديه جهة مرتبطة؟
  bool get hasParty => partyId != null && partyId!.isNotEmpty;

  /// هل لديه فترة مرتبطة؟
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  /// هل لديه صندوق مرتبط؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// هل لديه فرع مرتبط؟
  bool get hasBranch => branchId != null && branchId!.isNotEmpty;

  /// هل لديه مركز تكلفة مرتبط؟
  bool get hasCostCenter => costCenterId != null && costCenterId!.isNotEmpty;

  /// هل العملة هي العملة الأساسية؟
  bool get isBaseCurrency => currency == 'YER';

  /// اسم الصندوق للعرض
  String get displayCashBoxName {
    if (cashBox != null) return cashBox!.displayName;
    if (cashBoxName != null && cashBoxName!.isNotEmpty) return cashBoxName!;
    return 'not_specified'.tr();
  }

  /// اسم الجهة للعرض
  String get displayPartyName => party?.displayName ?? 'not_specified'.tr();

  /// اسم الفترة للعرض
  String get displayPeriodName {
    if (period != null) return period!.fullName;
    if (periodName != null) return periodName!;
    return 'not_specified'.tr();
  }

  /// نوع القيد للعرض
  String get displayEntryType {
    switch (entryType) {
      case 'OPENING':
        return 'tr_local_55c6fc'.tr();
      case 'CLOSING':
        return 'tr_local_1a321f'.tr();
      case 'ADJUSTMENT':
        return 'tr_local_31faf5'.tr();
      case 'MANUAL':
      default:
        return 'tr_local_dbf301'.tr();
    }
  }

  /// لون نوع القيد
  Color get entryTypeColor {
    switch (entryType) {
      case 'OPENING':
        return Colors.blue;
      case 'CLOSING':
        return Colors.red;
      case 'ADJUSTMENT':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  /// تنسيق التاريخ
  String get formattedDate {
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  /// رقم القيد للعرض
  String get displayNumber {
    if (entryNumber != null) return entryNumber.toString();
    return id?.substring(0, 8) ?? '';
  }

  /// حالة القيد
  String get statusName {
    if (isDeleted) return 'tr_local_4528d8'.tr();
    if (isPosted) return '_pdf_dynamic_label_0322'.tr();
    return '_pdf_dynamic_label_0327'.tr();
  }

  Color get statusColor {
    if (isDeleted) return Colors.red;
    if (isPosted) return Colors.green;
    return Colors.orange;
  }

  bool get isDraft => !isPosted && !isDeleted;
  bool get isActive => !isDeleted;

  bool get isOpening => entryType == 'OPENING';
  bool get isClosing => entryType == 'CLOSING';
  bool get isAdjustment => entryType == 'ADJUSTMENT';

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
      default:
        return currency;
    }
  }

  // ============================================================
  // 📝 نسخة من القيد
  // ============================================================

  JournalEntryModel copyWith({
    String? id,
    int? entryNumber,
    DateTime? date,
    String? description,
    String? reference,
    String? partyId,
    String? companyId,
    String? createdBy,
    DateTime? createdAt,
    bool? isPosted,
    DateTime? postedAt,
    bool? isDeleted,
    PartyModel? party,
    String? periodId,
    String? entryType,
    String? periodName,
    FiscalPeriodModel? period,
    String? currency,
    double? exchangeRate,
    // 🆕 حقول الصندوق
    String? cashBoxId,
    String? cashBoxName,
    CashBoxModel? cashBox,
    // 🆕 حقول الفرع ومركز التكلفة
    String? branchId,
    String? costCenterId,
    dynamic branch,
    dynamic costCenter,
    // 🆕 حقل منع التكرار
    String? idempotencyKey,
  }) {
    return JournalEntryModel(
      id: id ?? this.id,
      entryNumber: entryNumber ?? this.entryNumber,
      date: date ?? this.date,
      description: description ?? this.description,
      reference: reference ?? this.reference,
      partyId: partyId ?? this.partyId,
      companyId: companyId ?? this.companyId,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      isPosted: isPosted ?? this.isPosted,
      postedAt: postedAt ?? this.postedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      party: party ?? this.party,
      periodId: periodId ?? this.periodId,
      entryType: entryType ?? this.entryType,
      periodName: periodName ?? this.periodName,
      period: period ?? this.period,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      cashBoxName: cashBoxName ?? this.cashBoxName,
      cashBox: cashBox ?? this.cashBox,
      branchId: branchId ?? this.branchId,
      costCenterId: costCenterId ?? this.costCenterId,
      branch: branch ?? this.branch,
      costCenter: costCenter ?? this.costCenter,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'entryNumber': displayNumber,
      'date': formattedDate,
      'description': description,
      'reference': reference ?? '',
      'entryType': displayEntryType,
      'entryTypeColor': entryTypeColor.toARGB32(),
      'partyName': displayPartyName,
      'hasParty': hasParty,
      'periodName': displayPeriodName,
      'hasPeriod': hasPeriod,
      'cashBoxName': displayCashBoxName,
      'hasCashBox': hasCashBox,
      'currency': currency,
      'currencySymbol': currencySymbol,
      'exchangeRate': exchangeRate,
      'status': statusName,
      'statusColor': statusColor.toARGB32(),
      'isPosted': isPosted,
      'isDraft': isDraft,
      'isDeleted': isDeleted,
      'isActive': isActive,
      // 🆕 حقول الفرع ومركز التكلفة
      'hasBranch': hasBranch,
      'branchId': branchId,
      'hasCostCenter': hasCostCenter,
      'costCenterId': costCenterId,
    };
  }

  @override
  String toString() {
    return 'JournalEntryModel(id: $id, entryNumber: $entryNumber, date: $formattedDate, description: $description, currency: $currency, cashBoxId: $cashBoxId, branchId: $branchId, costCenterId: $costCenterId, idempotencyKey: $idempotencyKey)';
  }
}

// ============================================================
// 📝 نموذج القيد الكامل
// ============================================================

class CompleteJournalEntry {
  final JournalEntryModel entry;
  final List<JournalDetailModel> details;

  CompleteJournalEntry({
    required this.entry,
    required this.details,
  });

  // ============================================================
  // التحقق من التوازن
  // ============================================================

  bool get isBalanced {
    double totalDebit = details.fold(0, (sum, d) => sum + d.debit);
    double totalCredit = details.fold(0, (sum, d) => sum + d.credit);
    return (totalDebit - totalCredit).abs() < 0.001;
  }

  double get totalDebit => details.fold(0, (sum, d) => sum + d.debit);
  double get totalCredit => details.fold(0, (sum, d) => sum + d.credit);
  double get difference => (totalDebit - totalCredit).abs();

  // 🆕 المبالغ بالعملة الأساسية
  double get totalDebitBase =>
      entry.isBaseCurrency ? totalDebit : totalDebit / entry.exchangeRate;
  double get totalCreditBase =>
      entry.isBaseCurrency ? totalCredit : totalCredit / entry.exchangeRate;

  // ============================================================
  // تنسيق المبالغ
  // ============================================================

  String get formattedTotalDebit => totalDebit.toStringAsFixed(2);
  String get formattedTotalCredit => totalCredit.toStringAsFixed(2);
  String get formattedDifference => difference.toStringAsFixed(2);

  String get formattedTotalDebitBase => totalDebitBase.toStringAsFixed(2);
  String get formattedTotalCreditBase => totalCreditBase.toStringAsFixed(2);

  // ============================================================
  // التحقق من صحة القيد
  // ============================================================

  bool get isValid {
    return details.isNotEmpty &&
        totalDebit > 0 &&
        totalCredit > 0 &&
        isBalanced;
  }

  bool get hasParty => entry.hasParty;
  bool get hasPeriod => entry.hasPeriod;
  bool get hasCashBox => entry.hasCashBox;
  bool get hasBranch => entry.hasBranch;
  bool get hasCostCenter => entry.hasCostCenter;

  String get partyName => entry.displayPartyName;
  String get periodName => entry.displayPeriodName;
  String get cashBoxName => entry.displayCashBoxName;
  String get entryType => entry.displayEntryType;

  // ============================================================
  // 🆕 دوال خاصة بالصندوق
  // ============================================================

  /// الحصول على الـ cashBoxId الفعلي (من رأس القيد أو من التفاصيل)
  String? get effectiveCashBoxId {
    // إذا كان في رأس القيد
    if (entry.cashBoxId != null) return entry.cashBoxId;

    // وإلا جربه من التفاصيل (أول سطر له cashBoxId)
    for (var detail in details) {
      if (detail.cashBoxId != null) return detail.cashBoxId;
    }
    return null;
  }

  /// هل القيد له صندوق محدد؟
  bool get hasEffectiveCashBox => effectiveCashBoxId != null;

  /// هل القيد يحتوي على أي تفصيل له cashBoxId؟
  bool get isCashTransaction {
    return details.any((d) => d.cashBoxId != null);
  }

  /// الحصول على جميع تفاصيل الصندوق في القيد
  List<JournalDetailModel> get cashDetails {
    return details.where((d) => d.cashBoxId != null).toList();
  }

  /// الحصول على جميع تفاصيل غير الصندوق
  List<JournalDetailModel> get nonCashDetails {
    return details.where((d) => d.cashBoxId == null).toList();
  }

  /// هل القيد متوازن بالعملة الأساسية؟
  bool get isBalancedInBaseCurrency {
    if (entry.isBaseCurrency) return isBalanced;

    double totalDebitBase = 0;
    double totalCreditBase = 0;

    for (var d in details) {
      totalDebitBase += d.debit / entry.exchangeRate;
      totalCreditBase += d.credit / entry.exchangeRate;
    }

    return (totalDebitBase - totalCreditBase).abs() < 0.001;
  }

  /// المبلغ النقدي الصافي في القيد (مدين - دائن)
  double get netCashAmount {
    double totalCashDebit = 0;
    double totalCashCredit = 0;

    for (var d in cashDetails) {
      totalCashDebit += d.debit;
      totalCashCredit += d.credit;
    }

    return totalCashDebit - totalCashCredit;
  }

  /// هل القيد يزيد رصيد الصندوق؟
  bool get isCashIncrease => netCashAmount > 0;

  /// هل القيد ينقص رصيد الصندوق؟
  bool get isCashDecrease => netCashAmount < 0;

  /// هل القيد ليس له تأثير على الصندوق؟
  bool get isCashNeutral => netCashAmount == 0;

  // ============================================================
  // 📝 ملخص القيد
  // ============================================================

  String get summary {
    return '${entry.displayNumber} - ${entry.description} | مدين: $formattedTotalDebit | دائن: $formattedTotalCredit'
        '${hasParty ? ' | جهة: $partyName' : ''}'
        '${hasPeriod ? ' | فترة: $periodName' : ''}'
        '${hasEffectiveCashBox ? ' | صندوق: $cashBoxName' : ''}'
        '${hasBranch ? ' | فرع: ${entry.branchId}' : ''}'
        '${hasCostCenter ? ' | مركز تكلفة: ${entry.costCenterId}' : ''}';
  }

  String get cashSummary {
    if (!isCashTransaction) return 'tr_local_ca3eac'.tr();
    return 'التفاصيل النقدية: ${cashDetails.length} سطر | صافي: ${netCashAmount.toStringAsFixed(2)} ${entry.currency}';
  }

  // ============================================================
  // 📝 نسخة من القيد
  // ============================================================

  CompleteJournalEntry copyWith({
    JournalEntryModel? entry,
    List<JournalDetailModel>? details,
  }) {
    return CompleteJournalEntry(
      entry: entry ?? this.entry,
      details: details ?? this.details,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      ...entry.toDisplayMap(),
      'totalDebit': formattedTotalDebit,
      'totalCredit': formattedTotalCredit,
      'isBalanced': isBalanced,
      'difference': formattedDifference,
      'detailsCount': details.length,
      'isValid': isValid,
      'summary': summary,
      // 🆕 حقول الصندوق الموسعة
      'effectiveCashBoxId': effectiveCashBoxId,
      'hasEffectiveCashBox': hasEffectiveCashBox,
      'isCashTransaction': isCashTransaction,
      'cashDetailsCount': cashDetails.length,
      'nonCashDetailsCount': nonCashDetails.length,
      'netCashAmount': netCashAmount,
      'isCashIncrease': isCashIncrease,
      'isCashDecrease': isCashDecrease,
      'isCashNeutral': isCashNeutral,
      'cashSummary': cashSummary,
    };
  }

  @override
  String toString() {
    return 'CompleteJournalEntry(entry: ${entry.entryNumber}, details: ${details.length} rows, balanced: $isBalanced, currency: ${entry.currency}, cashBox: ${entry.cashBoxId}, effectiveCashBoxId: $effectiveCashBoxId, netCash: $netCashAmount)';
  }
}
