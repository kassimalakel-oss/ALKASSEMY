// lib/models/ledger_entry.dart
import 'party_model.dart';
import 'currency_model.dart';

import 'package:easy_localization/easy_localization.dart';
class LedgerEntry {
  // ✅ الحقول الأساسية
  final bool isOpening;
  final String? entryId;
  final String? entryType;

  final DateTime date;
  final String description;
  final String? reference;
  final double debit;
  final double credit;
  final double balance;

  // ✅ الأبعاد التحليلية للجهات
  final String? partyId;
  final String? partyType; // 'customer', 'supplier', 'employee'
  final PartyModel? party;

  // ✅ الأبعاد التحليلية الأخرى
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;

  // ✅ دعم العملات
  final String? currencyCode;
  final double? exchangeRate;
  final String? originalCurrencyCode;
  final double? originalAmount;
  final CurrencyModel? currency;

  LedgerEntry({
    this.isOpening = false,
    this.entryId,
    this.entryType,
    required this.date,
    required this.description,
    this.reference,
    required this.debit,
    required this.credit,
    required this.balance,
    this.partyId,
    this.partyType,
    this.party,
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
    this.currencyCode,
    this.exchangeRate,
    this.originalCurrencyCode,
    this.originalAmount,
    this.currency,
  });

  // ============================================================
  // 🏗️ Factory from JSON (مُحدّث)
  // ============================================================
  factory LedgerEntry.fromJson(Map<String, dynamic> json) {
    final currency = json['currency'] as Map<String, dynamic>?;

    return LedgerEntry(
      isOpening: json['is_opening'] ?? false,
      entryId: json['entry_id']?.toString(),
      entryType: json['entry_type']?.toString() ?? json['type']?.toString(),
      date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      description: json['description'] ?? '',
      reference: json['reference'],
      debit: (json['debit'] ?? 0).toDouble(),
      credit: (json['credit'] ?? 0).toDouble(),
      balance: (json['balance'] ?? json['running_balance'] ?? 0).toDouble(),
      partyId: json['party_id'],
      partyType: json['party_type'],
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      cashBoxId: json['cash_box_id'],
      branchId: json['branch_id'],
      costCenterId: json['cost_center_id'],
      currencyCode: json['currency_code'] ?? currency?['code'],
      exchangeRate: (json['exchange_rate'] as num?)?.toDouble(),
      originalCurrencyCode: json['original_currency_code'],
      originalAmount: (json['original_amount'] as num?)?.toDouble(),
      currency: currency != null ? CurrencyModel.fromJson(currency) : null,
    );
  }

  // ============================================================
  // 📤 تحويل إلى JSON
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      'is_opening': isOpening,
      if (entryId != null) 'entry_id': entryId,
      if (entryType != null) 'entry_type': entryType,
      'date': date.toIso8601String(),
      'description': description,
      'reference': reference,
      'debit': debit,
      'credit': credit,
      'balance': balance,
      'party_id': partyId,
      if (partyType != null) 'party_type': partyType,
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
      if (branchId != null) 'branch_id': branchId,
      if (costCenterId != null) 'cost_center_id': costCenterId,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (exchangeRate != null) 'exchange_rate': exchangeRate,
      if (originalCurrencyCode != null)
        'original_currency_code': originalCurrencyCode,
      if (originalAmount != null) 'original_amount': originalAmount,
    };
  }

  // ============================================================
  // ✨ خصائص مساعدة
  // ============================================================

  /// هل هذا سطر رصيد افتتاحي؟
  bool get isOpeningEntry => isOpening;

  /// هل لديه معرف قيد؟
  bool get hasEntryId => entryId != null && entryId!.isNotEmpty;

  /// هل لديه جهة مرتبطة؟
  bool get hasParty => partyId != null && partyId!.isNotEmpty;

  /// هل لديه عملة محددة؟
  bool get hasCurrency => currencyCode != null && currencyCode!.isNotEmpty;

  /// هل العملة مختلفة عن العملة الأساسية؟
  bool get isDifferentCurrency =>
      originalCurrencyCode != null && originalCurrencyCode != currencyCode;

  /// ✅ هل له صندوق محدد؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// ✅ هل هذه الحركة نقدية؟
  bool get isCashTransaction => hasCashBox;

  /// ✅ هل هذه الحركة غير نقدية؟
  bool get isNonCashTransaction => !hasCashBox;

  /// اسم الجهة للعرض
  String get displayPartyName => party?.displayName ?? 'not_specified'.tr();

  /// نوع الجهة بالعربية
  String get partyTypeDisplay {
    switch (partyType) {
      case 'customer':
        return '_pdf_fragment_0148'.tr();
      case 'supplier':
        return '_pdf_fragment_0195'.tr();
      case 'employee':
        return 'tr_local_841e1a'.tr();
      default:
        return partyType ?? 'not_specified'.tr();
    }
  }

  /// رمز العملة للعرض (الافتراضي YER)
  String get displayCurrencyCode => currencyCode ?? 'YER';

  /// رمز العملة مع السعر
  String get displayCurrencyInfo {
    if (!hasCurrency) return 'YER';
    if (isDifferentCurrency && exchangeRate != null) {
      return '$currencyCode (${exchangeRate!.toStringAsFixed(4)})';
    }
    return currencyCode!;
  }

  /// هل الحركة مدين؟
  bool get isDebit => debit > 0;

  /// هل الحركة دائن؟
  bool get isCredit => credit > 0;

  /// نوع الحركة (نص)
  String get typeText {
    if (isDebit && isCredit) return 'tr_local_a63c72'.tr();
    if (isDebit) return '_pdf_dynamic_label_0319'.tr();
    if (isCredit) return '_pdf_fragment_0127'.tr();
    return '--';
  }

  /// المبلغ الفعلي
  double get amount => isDebit ? debit : credit;

  String get formattedDate {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String get formattedDebit => debit > 0 ? debit.toStringAsFixed(2) : '';
  String get formattedCredit => credit > 0 ? credit.toStringAsFixed(2) : '';
  String get formattedBalance => balance.toStringAsFixed(2);

  // ============================================================
  // 💰 تنسيق المبالغ (مع دعم العملات)
  // ============================================================

  /// المبلغ المنسق مع رمز العملة
  String get formattedAmount {
    if (currency != null) {
      return currency!.format(amount);
    }
    return '${amount.toStringAsFixed(2)} ${currencyCode ?? 'YER'}';
  }

  /// المبلغ المنسق بدون رمز العملة
  String get formattedAmountOnly => amount.toStringAsFixed(2);

  /// المبلغ المدين المنسق
  String get formattedDebitAmount {
    if (debit == 0) return '';
    if (currency != null) {
      return currency!.format(debit);
    }
    return '${debit.toStringAsFixed(2)} ${currencyCode ?? 'YER'}';
  }

  /// المبلغ الدائن المنسق
  String get formattedCreditAmount {
    if (credit == 0) return '';
    if (currency != null) {
      return currency!.format(credit);
    }
    return '${credit.toStringAsFixed(2)} ${currencyCode ?? 'YER'}';
  }

  /// المبلغ الأصلي المنسق (إذا كان مختلفاً)
  String get formattedOriginalAmount {
    if (originalAmount != null && originalCurrencyCode != null) {
      return '${originalAmount!.toStringAsFixed(2)} $originalCurrencyCode';
    }
    return formattedAmount;
  }

  /// وصف مع اسم الجهة
  String get fullDescription {
    if (hasParty) {
      return '$description - $displayPartyName';
    }
    return description;
  }

  /// وصف مع العملة
  String get descriptionWithCurrency {
    if (hasCurrency) {
      return '$description ($displayCurrencyCode)';
    }
    return description;
  }

  /// وصف كامل مع الجهة والعملة
  String get fullDescriptionWithCurrency {
    String result = description;
    if (hasCurrency) {
      result += ' ($displayCurrencyCode)';
    }
    if (hasParty) {
      result += ' - $displayPartyName';
    }
    return result;
  }

  // ============================================================
  // 📝 نسخة معدلة
  // ============================================================
  LedgerEntry copyWith({
    bool? isOpening,
    String? entryId,
    String? entryType,
    DateTime? date,
    String? description,
    String? reference,
    double? debit,
    double? credit,
    double? balance,
    String? partyId,
    String? partyType,
    PartyModel? party,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    String? currencyCode,
    double? exchangeRate,
    String? originalCurrencyCode,
    double? originalAmount,
    CurrencyModel? currency,
  }) {
    return LedgerEntry(
      isOpening: isOpening ?? this.isOpening,
      entryId: entryId ?? this.entryId,
      entryType: entryType ?? this.entryType,
      date: date ?? this.date,
      description: description ?? this.description,
      reference: reference ?? this.reference,
      debit: debit ?? this.debit,
      credit: credit ?? this.credit,
      balance: balance ?? this.balance,
      partyId: partyId ?? this.partyId,
      partyType: partyType ?? this.partyType,
      party: party ?? this.party,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      branchId: branchId ?? this.branchId,
      costCenterId: costCenterId ?? this.costCenterId,
      currencyCode: currencyCode ?? this.currencyCode,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      originalCurrencyCode: originalCurrencyCode ?? this.originalCurrencyCode,
      originalAmount: originalAmount ?? this.originalAmount,
      currency: currency ?? this.currency,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================
  Map<String, dynamic> toDisplayMap() {
    return {
      'isOpening': isOpening,
      'entryId': entryId,
      'entryType': entryType,
      'date': formattedDate,
      'description': description,
      'reference': reference ?? '',
      'debit': formattedDebit,
      'credit': formattedCredit,
      'balance': formattedBalance,
      'type': typeText,
      'amount': formattedAmount,
      'amountOnly': formattedAmountOnly,
      'partyName': displayPartyName,
      'partyType': partyType,
      'partyTypeDisplay': partyTypeDisplay,
      'hasParty': hasParty,
      // ✅ محسّن
      'cashBoxId': cashBoxId,
      'hasCashBox': hasCashBox,
      'isCashTransaction': isCashTransaction,
      'isNonCashTransaction': isNonCashTransaction,
      'branchId': branchId,
      'costCenterId': costCenterId,
      'currencyCode': currencyCode ?? 'YER',
      'hasCurrency': hasCurrency,
      'isDifferentCurrency': isDifferentCurrency,
      'originalAmount': formattedOriginalAmount,
      'fullDescription': fullDescription,
      'fullDescriptionWithCurrency': fullDescriptionWithCurrency,
    };
  }

  // ============================================================
  // 📊 التحويل إلى JSON للتخزين المحلي
  // ============================================================
  Map<String, dynamic> toLocalJson() {
    return {
      ...toJson(),
      'party': party?.toJson(),
      'currency': currency?.toJson(),
    };
  }

  // ============================================================
  // 🧮 عمليات حسابية
  // ============================================================

  /// حساب صافي الحركة (مدين - دائن)
  double get netAmount => debit - credit;

  /// هل الحركة متوازنة؟
  bool get isBalanced => debit == credit;

  /// حساب الرصيد التراكمي
  LedgerEntry applyBalance(double previousBalance) {
    final newBalance = previousBalance + debit - credit;
    return copyWith(balance: newBalance);
  }

  // ============================================================
  // 🔍 مقارنة بين حركتين
  // ============================================================

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LedgerEntry &&
          runtimeType == other.runtimeType &&
          date == other.date &&
          description == other.description &&
          reference == other.reference &&
          debit == other.debit &&
          credit == other.credit;

  @override
  int get hashCode => Object.hash(date, description, reference, debit, credit);

  @override
  String toString() {
    return 'LedgerEntry(isOpening: $isOpening, entryId: $entryId, entryType: $entryType, '
        'date: $formattedDate, description: $description, '
        'debit: $debit, credit: $credit, balance: $balance, '
        'currency: $currencyCode, partyId: $partyId, partyType: $partyType, cashBoxId: $cashBoxId)';
  }
}

// ============================================================
// 📊 ملحق: مجموعة من العمليات على قائمة الحركات
// ============================================================
extension LedgerEntryListExtension on List<LedgerEntry> {
  /// مجموع المدين
  double get totalDebit => fold(0, (sum, entry) => sum + entry.debit);

  /// مجموع الدائن
  double get totalCredit => fold(0, (sum, entry) => sum + entry.credit);

  /// صافي المجموع
  double get netTotal => totalDebit - totalCredit;

  /// الرصيد النهائي
  double get finalBalance => isEmpty ? 0 : last.balance;

  /// الرصيد الافتتاحي (أول سطر)
  double get openingBalance {
    if (isEmpty) return 0;
    final openingEntries = where((entry) => entry.isOpening);
    if (openingEntries.isNotEmpty) return openingEntries.first.balance;

    final firstMovement = first;
    return firstMovement.balance -
        firstMovement.debit +
        firstMovement.credit;
  }

  /// الحصول على حركات الرصيد الافتتاحي
  List<LedgerEntry> get openingEntries {
    return where((entry) => entry.isOpening).toList();
  }

  /// الحصول على حركات الفترة (غير الافتتاحية)
  List<LedgerEntry> get periodEntries {
    return where((entry) => !entry.isOpening).toList();
  }

  /// فلترة حسب التاريخ
  List<LedgerEntry> filterByDate(DateTime start, DateTime end) {
    return where((entry) =>
        entry.date.isAfter(start.subtract(const Duration(days: 1))) &&
        entry.date.isBefore(end.add(const Duration(days: 1)))).toList();
  }

  /// فلترة حسب نوع الحركة
  List<LedgerEntry> filterByType({bool? isDebit}) {
    if (isDebit == null) return this;
    return where((entry) => isDebit ? entry.isDebit : entry.isCredit).toList();
  }

  /// فلترة حسب العملة
  List<LedgerEntry> filterByCurrency(String currencyCode) {
    return where((entry) => entry.currencyCode == currencyCode).toList();
  }

  /// فلترة حسب الجهة
  List<LedgerEntry> filterByParty(String partyId) {
    return where((entry) => entry.partyId == partyId).toList();
  }

  /// ✅ فلترة حسب الصندوق
  List<LedgerEntry> filterByCashBox(String cashBoxId) {
    return where((entry) => entry.cashBoxId == cashBoxId).toList();
  }

  /// ✅ فلترة حسب نوع الجهة (عميل، مورد، موظف)
  List<LedgerEntry> filterByPartyType(String partyType) {
    return where((entry) => entry.partyType == partyType).toList();
  }

  /// ✅ فلترة الحركات النقدية فقط
  List<LedgerEntry> get cashTransactions {
    return where((entry) => entry.isCashTransaction).toList();
  }

  /// ✅ فلترة الحركات غير النقدية فقط
  List<LedgerEntry> get nonCashTransactions {
    return where((entry) => entry.isNonCashTransaction).toList();
  }

  /// ✅ إجمالي الحركات النقدية
  double get totalCashAmount {
    return cashTransactions.fold(0, (sum, entry) => sum + entry.amount);
  }

  /// ✅ إجمالي الحركات غير النقدية
  double get totalNonCashAmount {
    return nonCashTransactions.fold(0, (sum, entry) => sum + entry.amount);
  }

  /// حساب مجموع المبالغ حسب العملة
  Map<String, double> get totalsByCurrency {
    final result = <String, double>{};
    for (final entry in this) {
      final currency = entry.currencyCode ?? 'YER';
      result[currency] = (result[currency] ?? 0) + entry.amount;
    }
    return result;
  }

  /// حساب صافي المبالغ حسب العملة
  Map<String, double> get netByCurrency {
    final result = <String, double>{};
    for (final entry in this) {
      final currency = entry.currencyCode ?? 'YER';
      result[currency] = (result[currency] ?? 0) + entry.debit - entry.credit;
    }
    return result;
  }

  /// الحصول على قائمة العملات المستخدمة
  List<String> get usedCurrencies {
    return map((entry) => entry.currencyCode ?? 'YER').toSet().toList();
  }

  /// ✅ الحصول على قائمة الصناديق المستخدمة
  List<String> get usedCashBoxes {
    return where((entry) => entry.hasCashBox)
        .map((entry) => entry.cashBoxId!)
        .toSet()
        .toList();
  }
}
