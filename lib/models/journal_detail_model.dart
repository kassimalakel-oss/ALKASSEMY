// lib/models/journal_detail_model.dart
// ============================================================
// 📦 نموذج تفاصيل القيد المحاسبي
// تاريخ التعديل: 2026-08-03
// التعديلات: إضافة partyType لدعم العملاء والموردين والموظفين
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'account_model.dart';
import 'party_model.dart';
import 'currency_model.dart';

import 'package:easy_localization/easy_localization.dart';
class JournalDetailModel {
  // ============================================================
  // 📌 الحقول الأساسية
  // ============================================================

  final String? id;
  final String entryId;
  final String accountId;
  final String? partyId;
  final String? partyType; // ✅ 'customer', 'supplier', 'employee'
  final double debit;
  final double credit;
  final String? description;
  final DateTime? createdAt;
  final String? currencyCode;
  final double? exchangeRate;
  final double? originalAmount;
  final String? originalCurrencyCode;
  final String? cashBoxId; // ✅ ربط التفاصيل بالصندوق

  // ============================================================
  // 📌 الكائنات المرتبطة (للقراءة فقط)
  // ============================================================

  AccountModel? account;
  PartyModel? party;
  CurrencyModel? currency;

  // ============================================================
  // 🏗️ الكونستركتور
  // ============================================================

  JournalDetailModel({
    this.id,
    this.entryId = '', // ✅ قيمة افتراضية
    required this.accountId,
    this.partyId,
    this.partyType, // ✅ إضافة
    this.debit = 0,
    this.credit = 0,
    this.description,
    this.createdAt,
    this.account,
    this.party,
    this.currencyCode,
    this.exchangeRate,
    this.originalAmount,
    this.originalCurrencyCode,
    this.currency,
    this.cashBoxId,
  });

  // ============================================================
  // 🔄 fromJson / toJson
  // ============================================================

  factory JournalDetailModel.fromJson(Map<String, dynamic> json) {
    final currency = json['currency'] as Map<String, dynamic>?;

    return JournalDetailModel(
      id: json['id'],
      entryId: json['entry_id'] ?? '',
      accountId: json['account_id'] ?? '',
      partyId: json['party_id'],
      partyType: json['party_type'], // ✅ قراءة party_type
      debit: _toDouble(json['debit']),
      credit: _toDouble(json['credit']),
      description: json['description'],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'])
          : null,
      account: json['account'] != null
          ? AccountModel.fromJson(json['account'])
          : null,
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      currencyCode: json['currency_code'] ?? currency?['code'],
      exchangeRate: (json['exchange_rate'] as num?)?.toDouble(),
      originalAmount: (json['original_amount'] as num?)?.toDouble(),
      originalCurrencyCode: json['original_currency_code'],
      currency: currency != null ? CurrencyModel.fromJson(currency) : null,
      cashBoxId: json['cash_box_id'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'entry_id': entryId,
      'account_id': accountId,
      if (partyId != null) 'party_id': partyId,
      if (partyType != null) 'party_type': partyType, // ✅ كتابة party_type
      'debit': debit,
      'credit': credit,
      if (description != null && description!.isNotEmpty)
        'description': description,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (exchangeRate != null) 'exchange_rate': exchangeRate,
      if (originalAmount != null) 'original_amount': originalAmount,
      if (originalCurrencyCode != null)
        'original_currency_code': originalCurrencyCode,
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  // ✅ نسخة مخصصة لـ RPC post_journal_entry
  Map<String, dynamic> toJsonForRPC() {
    return {
      'account_id': accountId,
      'debit': debit,
      'credit': credit,
      'description': description,
      'cash_box_id': cashBoxId, // ✅ يرسل null إذا لم يكن موجوداً
      'party_id': partyId,
      'party_type': partyType,
    };
  }

  // ============================================================
  // 🛠️ دوال مساعدة
  // ============================================================

  static double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value.toDouble();
    if (value is double) return value;
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  // ============================================================
  // 📊 Getters الأساسية
  // ============================================================

  bool get isDebit => debit > 0;
  bool get isCredit => credit > 0;
  double get amount => isDebit ? debit : credit;

  // ============================================================
  // 👤 Getters الخاصة بالجهات (Party)
  // ============================================================

  bool get hasParty => partyId != null && partyId!.isNotEmpty;
  bool get hasPartyType => partyType != null && partyType!.isNotEmpty;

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

  bool get isCustomer => partyType == 'customer';
  bool get isSupplier => partyType == 'supplier';
  bool get isEmployee => partyType == 'employee';

  /// اسم الجهة
  String get displayPartyName => party?.displayName ?? 'not_specified'.tr();

  /// هل الجهة من نوع عميل أو مورد
  bool get isBusinessParty => isCustomer || isSupplier;

  // ============================================================
  // 💰 Getters الخاصة بالعملة
  // ============================================================

  bool get hasCurrency => currencyCode != null && currencyCode!.isNotEmpty;
  bool get isDifferentCurrency =>
      originalCurrencyCode != null && originalCurrencyCode != currencyCode;
  String get displayCurrencyCode => currencyCode ?? 'USD';

  // ============================================================
  // 🏦 Getters الخاصة بالصندوق
  // ============================================================

  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// ✅ هل هذا السطر يمثل طرف الصندوق النقدي؟
  bool get isCashSide => hasCashBox;

  /// ✅ هل هذا السطر يمثل طرف غير نقدي؟
  bool get isNonCashSide => !hasCashBox;

  /// ✅ اسم الصندوق (إذا كان متاحاً)
  String get displayCashBoxName =>
      hasCashBox ? 'صندوق: $cashBoxId' : 'tr_local_949783'.tr();

  // ============================================================
  // 📝 Getters الخاصة بالوصف والعرض
  // ============================================================

  String get typeText => isDebit ? 'مدين' : '_pdf_fragment_0127'.tr();
  Color get typeColor => isDebit ? Colors.green : Colors.red;
  IconData get typeIcon => isDebit ? Icons.add_circle : Icons.remove_circle;

  String get displayDescription {
    if (description != null && description!.isNotEmpty) {
      return description!;
    }
    if (account != null) {
      return account!.nameAr.isNotEmpty ? account!.nameAr : account!.name;
    }
    return isDebit ? 'مدين' : '_pdf_fragment_0127'.tr();
  }

  String get displayAccountCode => account?.code ?? '';
  String get displayAccountName {
    if (account != null) {
      return account!.nameAr.isNotEmpty ? account!.nameAr : account!.name;
    }
    return accountId;
  }

  // ============================================================
  // 💱 Getters الخاصة بالتنسيق
  // ============================================================

  String get formattedAmount {
    if (currency != null) {
      return currency!.format(amount);
    }
    return '${amount.toStringAsFixed(2)} ${currencyCode ?? 'USD'}';
  }

  String get formattedAmountOnly => amount.toStringAsFixed(2);

  String get formattedAmountWithSign {
    return isDebit ? formattedAmount : '($formattedAmount)';
  }

  String get formattedDebit {
    if (debit == 0) return '';
    if (currency != null) {
      return currency!.format(debit);
    }
    return '${debit.toStringAsFixed(2)} ${currencyCode ?? 'USD'}';
  }

  String get formattedCredit {
    if (credit == 0) return '';
    if (currency != null) {
      return currency!.format(credit);
    }
    return '${credit.toStringAsFixed(2)} ${currencyCode ?? 'USD'}';
  }

  String get formattedOriginalAmount {
    if (originalAmount != null && originalCurrencyCode != null) {
      return '${originalAmount!.toStringAsFixed(2)} $originalCurrencyCode';
    }
    return formattedAmount;
  }

  String get exchangeRateDisplay {
    if (exchangeRate != null && isDifferentCurrency) {
      return '1 $originalCurrencyCode = ${exchangeRate!.toStringAsFixed(4)} $currencyCode';
    }
    return '';
  }

  // ============================================================
  // 📅 Getters الخاصة بالوقت
  // ============================================================

  String get formattedCreatedAt {
    if (createdAt == null) return '';
    return '${createdAt!.year}/${createdAt!.month.toString().padLeft(2, '0')}/${createdAt!.day.toString().padLeft(2, '0')}';
  }

  String get formattedCreatedAtTime {
    if (createdAt == null) return '';
    return '$formattedCreatedAt ${createdAt!.hour.toString().padLeft(2, '0')}:${createdAt!.minute.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // 📋 التحقق من الصلاحية
  // ============================================================

  bool get isValid {
    return accountId.isNotEmpty &&
        ((debit > 0 && credit == 0) || (credit > 0 && debit == 0));
  }

  String? get validationError {
    if (accountId.isEmpty) return 'tr_local_be8588'.tr();
    if (debit == 0 && credit == 0) return 'tr_local_5e1e40'.tr();
    if (debit > 0 && credit > 0) return 'tr_local_a2e82f'.tr();
    return null;
  }

  // ============================================================
  // 🔄 copyWith
  // ============================================================

  JournalDetailModel copyWith({
    String? id,
    String? entryId,
    String? accountId,
    String? partyId,
    String? partyType, // ✅ إضافة
    double? debit,
    double? credit,
    String? description,
    DateTime? createdAt,
    AccountModel? account,
    PartyModel? party,
    String? currencyCode,
    double? exchangeRate,
    double? originalAmount,
    String? originalCurrencyCode,
    CurrencyModel? currency,
    String? cashBoxId,
  }) {
    return JournalDetailModel(
      id: id ?? this.id,
      entryId: entryId ?? this.entryId,
      accountId: accountId ?? this.accountId,
      partyId: partyId ?? this.partyId,
      partyType: partyType ?? this.partyType, // ✅ إضافة
      debit: debit ?? this.debit,
      credit: credit ?? this.credit,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      account: account ?? this.account,
      party: party ?? this.party,
      currencyCode: currencyCode ?? this.currencyCode,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      originalAmount: originalAmount ?? this.originalAmount,
      originalCurrencyCode: originalCurrencyCode ?? this.originalCurrencyCode,
      currency: currency ?? this.currency,
      cashBoxId: cashBoxId ?? this.cashBoxId,
    );
  }

  // ============================================================
  // 📊 toDisplayMap - للعرض في الواجهات
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      //基本信息
      'id': id,
      'entryId': entryId,

      // الحساب
      'accountId': accountId,
      'accountName': displayAccountName,
      'accountCode': displayAccountCode,

      // الجهة
      'partyId': partyId,
      'partyType': partyType,
      'partyTypeDisplay': partyTypeDisplay,
      'partyName': displayPartyName,
      'hasParty': hasParty,
      'isCustomer': isCustomer,
      'isSupplier': isSupplier,
      'isEmployee': isEmployee,
      'isBusinessParty': isBusinessParty,

      // المبالغ
      'debit': formattedDebit,
      'credit': formattedCredit,
      'amount': formattedAmount,
      'amountOnly': formattedAmountOnly,
      'amountWithSign': formattedAmountWithSign,

      // النوع
      'type': typeText,
      'typeColor': typeColor.toARGB32(),
      'typeIcon': typeIcon.codePoint,
      'isDebit': isDebit,
      'isCredit': isCredit,

      // الوصف
      'description': description,
      'displayDescription': displayDescription,

      // العملة
      'currencyCode': currencyCode ?? 'USD',
      'hasCurrency': hasCurrency,
      'isDifferentCurrency': isDifferentCurrency,
      'originalAmount': formattedOriginalAmount,
      'exchangeRate': exchangeRate,
      'exchangeRateDisplay': exchangeRateDisplay,

      // ✅ الصندوق - محسّن
      'cashBoxId': cashBoxId,
      'hasCashBox': hasCashBox,
      'isCashSide': isCashSide,
      'isNonCashSide': isNonCashSide,
      'displayCashBoxName': displayCashBoxName,

      // الوقت
      'createdAt': formattedCreatedAt,
      'createdAtTime': formattedCreatedAtTime,
    };
  }

  // ============================================================
  // 🧹 overrides
  // ============================================================

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is JournalDetailModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'JournalDetailModel('
        'id: $id, '
        'accountId: $accountId, '
        'partyId: $partyId, '
        'partyType: $partyType, '
        'debit: $debit, '
        'credit: $credit, '
        'currency: $currencyCode, '
        'cashBoxId: $cashBoxId, '
        'description: $description)';
  }
}

// ============================================================
// 📦 JournalDetailWithAccount - للتضمين مع الحساب
// ============================================================

class JournalDetailWithAccount {
  final JournalDetailModel detail;
  final AccountModel account;

  JournalDetailWithAccount({
    required this.detail,
    required this.account,
  });

  factory JournalDetailWithAccount.fromJson(Map<String, dynamic> json) {
    return JournalDetailWithAccount(
      detail: JournalDetailModel.fromJson(json),
      account: AccountModel.fromJson(json['account'] ?? {}),
    );
  }

  // ============================================================
  // 📊 تمرير الخصائص من التفصيل
  // ============================================================

  bool get isDebit => detail.isDebit;
  bool get isCredit => detail.isCredit;
  double get amount => detail.amount;
  String get typeText => detail.typeText;
  Color get typeColor => detail.typeColor;

  String get formattedAmount => detail.formattedAmount;
  String get formattedDebit => detail.formattedDebit;
  String get formattedCredit => detail.formattedCredit;
  String get formattedAmountWithCurrency => detail.formattedAmount;

  // ============================================================
  // 👤 خصائص الجهة
  // ============================================================

  bool get hasParty => detail.hasParty;
  String get displayPartyName => detail.displayPartyName;
  String? get partyType => detail.partyType;
  bool get isCustomer => detail.isCustomer;
  bool get isSupplier => detail.isSupplier;
  bool get isEmployee => detail.isEmployee;
  String get partyTypeDisplay => detail.partyTypeDisplay;
  bool get isBusinessParty => detail.isBusinessParty;

  // ============================================================
  // 💰 خصائص العملة
  // ============================================================

  bool get hasCurrency => detail.hasCurrency;
  String get displayCurrencyCode => detail.displayCurrencyCode;
  String get exchangeRateDisplay => detail.exchangeRateDisplay;

  // ============================================================
  // 🏦 خصائص الصندوق
  // ============================================================

  bool get hasCashBox => detail.hasCashBox;
  String? get cashBoxId => detail.cashBoxId;
  bool get isCashSide => detail.isCashSide;
  bool get isNonCashSide => detail.isNonCashSide;
}

// ============================================================
// 📦 JournalDetailListExtension - إضافات على القوائم
// ============================================================

extension JournalDetailListExtension on List<JournalDetailModel> {
  // ============================================================
  // 📊 إحصائيات أساسية
  // ============================================================

  double get totalDebit => fold(0, (sum, item) => sum + item.debit);
  double get totalCredit => fold(0, (sum, item) => sum + item.credit);
  double get netTotal => totalDebit - totalCredit;
  bool get isBalanced => netTotal.abs() < 0.01;

  // ============================================================
  // 🔍 فلاتر
  // ============================================================

  List<JournalDetailModel> filterByCurrency(String currencyCode) {
    return where((item) => item.currencyCode == currencyCode).toList();
  }

  List<JournalDetailModel> filterByParty(String partyId) {
    return where((item) => item.partyId == partyId).toList();
  }

  /// ✅ فلتر حسب نوع الجهة (customer, supplier, employee)
  List<JournalDetailModel> filterByPartyType(String partyType) {
    return where((item) => item.partyType == partyType).toList();
  }

  /// ✅ فلتر العملاء فقط
  List<JournalDetailModel> get customers {
    return where((item) => item.isCustomer).toList();
  }

  /// ✅ فلتر الموردين فقط
  List<JournalDetailModel> get suppliers {
    return where((item) => item.isSupplier).toList();
  }

  /// ✅ فلتر الموظفين فقط
  List<JournalDetailModel> get employees {
    return where((item) => item.isEmployee).toList();
  }

  /// ✅ فلتر الجهات التجارية (عملاء + موردين)
  List<JournalDetailModel> get businessParties {
    return where((item) => item.isBusinessParty).toList();
  }

  List<JournalDetailModel> filterByAccount(String accountId) {
    return where((item) => item.accountId == accountId).toList();
  }

  /// ✅ فلتر حسب الصندوق
  List<JournalDetailModel> filterByCashBox(String cashBoxId) {
    return where((item) => item.cashBoxId == cashBoxId).toList();
  }

  /// ✅ فلتر الأطراف النقدية فقط (لها cashBoxId)
  List<JournalDetailModel> get cashSides {
    return where((item) => item.isCashSide).toList();
  }

  /// ✅ فلتر الأطراف غير النقدية (ليس لها cashBoxId)
  List<JournalDetailModel> get nonCashSides {
    return where((item) => item.isNonCashSide).toList();
  }

  // ============================================================
  // 📊 إحصائيات حسب العملة
  // ============================================================

  Map<String, double> get totalsByCurrency {
    final result = <String, double>{};
    for (final item in this) {
      final currency = item.currencyCode ?? 'USD';
      result[currency] = (result[currency] ?? 0) + item.amount;
    }
    return result;
  }

  Map<String, double> get netByCurrency {
    final result = <String, double>{};
    for (final item in this) {
      final currency = item.currencyCode ?? 'USD';
      result[currency] = (result[currency] ?? 0) + item.debit - item.credit;
    }
    return result;
  }

  // ============================================================
  // 📊 إحصائيات حسب نوع الجهة (جديد)
  // ============================================================

  /// ✅ إجمالي المبالغ حسب نوع الجهة
  Map<String, double> get totalsByPartyType {
    final result = <String, double>{};
    for (final item in this) {
      final type = item.partyType ?? 'unknown';
      result[type] = (result[type] ?? 0) + item.amount;
    }
    return result;
  }

  /// ✅ إجمالي المبالغ للعملاء
  double get customersTotal =>
      customers.fold(0, (sum, item) => sum + item.amount);

  /// ✅ إجمالي المبالغ للموردين
  double get suppliersTotal =>
      suppliers.fold(0, (sum, item) => sum + item.amount);

  /// ✅ إجمالي المبالغ للموظفين
  double get employeesTotal =>
      employees.fold(0, (sum, item) => sum + item.amount);

  // ============================================================
  // 📊 إحصائيات الصندوق (جديد)
  // ============================================================

  /// ✅ إجمالي الأطراف النقدية
  double get cashSidesTotal =>
      cashSides.fold(0, (sum, item) => sum + item.amount);

  /// ✅ إجمالي الأطراف غير النقدية
  double get nonCashSidesTotal =>
      nonCashSides.fold(0, (sum, item) => sum + item.amount);

  /// ✅ صافي المبالغ النقدية (مدين - دائن)
  double get netCashAmount {
    double totalDebit = 0;
    double totalCredit = 0;
    for (var item in cashSides) {
      totalDebit += item.debit;
      totalCredit += item.credit;
    }
    return totalDebit - totalCredit;
  }

  // ============================================================
  // 📊 قوائم القيم المستخدمة
  // ============================================================

  List<String> get usedCurrencies {
    return map((item) => item.currencyCode ?? 'USD').toSet().toList();
  }

  List<String> get usedParties {
    return where((item) => item.partyId != null)
        .map((item) => item.partyId!)
        .toSet()
        .toList();
  }

  /// ✅ قائمة أنواع الجهات المستخدمة
  List<String> get usedPartyTypes {
    return where((item) => item.partyType != null)
        .map((item) => item.partyType!)
        .toSet()
        .toList();
  }

  /// ✅ قائمة الصناديق المستخدمة
  List<String> get usedCashBoxes {
    return where((item) => item.cashBoxId != null)
        .map((item) => item.cashBoxId!)
        .toSet()
        .toList();
  }

  // ============================================================
  // ✅ التحقق من الصلاحية
  // ============================================================

  List<String> get validationErrors {
    final errors = <String>[];
    for (var i = 0; i < length; i++) {
      final error = this[i].validationError;
      if (error != null) {
        errors.add('السطر ${i + 1}: $error');
      }
    }
    return errors;
  }

  bool get isValid => validationErrors.isEmpty;
}
