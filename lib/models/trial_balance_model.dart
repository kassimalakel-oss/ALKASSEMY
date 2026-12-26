// lib/models/trial_balance_model.dart
// ============================================================
// 📊 نموذج ميزان المراجعة - النسخة المحدثة
// ============================================================

import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class TrialBalanceModel {
  // معلومات الحساب
  final String accountId;
  final String accountCode;
  final String accountName;
  final String accountNameAr;
  final String accountType;
  final int level;
  final bool isParent;
  final bool isContra;

  // الأرصدة الافتتاحية
  final double openingBalanceDebit;
  final double openingBalanceCredit;
  final double openingNetBalance;

  // حركة الفترة
  final double periodDebit;
  final double periodCredit;
  final double periodNetMovement;

  // الأرصدة الختامية
  final double closingBalanceDebit;
  final double closingBalanceCredit;
  final double closingNetBalance;

  // طبيعة الحساب
  final String normalBalance; // 'debit'or'.tr()credit'

  TrialBalanceModel({
    required this.accountId,
    required this.accountCode,
    required this.accountName,
    required this.accountNameAr,
    required this.accountType,
    this.level = 0,
    this.isParent = false,
    this.isContra = false,
    this.openingBalanceDebit = 0,
    this.openingBalanceCredit = 0,
    this.openingNetBalance = 0,
    this.periodDebit = 0,
    this.periodCredit = 0,
    this.periodNetMovement = 0,
    this.closingBalanceDebit = 0,
    this.closingBalanceCredit = 0,
    this.closingNetBalance = 0,
    this.normalBalance = 'debit',
  });

  // ============================================================
  // 🏭 Factory from JSON
  // ============================================================
  factory TrialBalanceModel.fromJson(Map<String, dynamic> json) {
    // استخراج معلومات الحساب
    final account = json['account'] as Map<String, dynamic>? ?? {};

    // دعم كلا الاسمين: 'type' و 'account_type'
    final accountType = account['account_type'] ?? account['type'] ?? '';
    final normalBalance = account['normal_balance'] ?? 'debit';

    return TrialBalanceModel(
      accountId: json['account_id'] ?? account['id'] ?? '',
      accountCode: account['code'] ?? json['account_code'] ?? '',
      accountName: account['name'] ?? json['account_name'] ?? '',
      accountNameAr: account['name_ar'] ??
          account['name'] ??
          json['account_name_ar'] ??
          json['account_name'] ??
          '',
      accountType: accountType,
      level: _calculateLevel(account['code'] ?? json['account_code'] ?? ''),
      isParent: account['is_parent'] ?? false,
      isContra: account['is_contra'] ?? false,
      normalBalance: normalBalance,

      // الأرصدة الافتتاحية
      openingBalanceDebit: (json['opening_debit'] ??
              json['openingBalanceDebit'] ??
              json['opening_debit_balance'] ??
              0)
          .toDouble(),
      openingBalanceCredit: (json['opening_credit'] ??
              json['openingBalanceCredit'] ??
              json['opening_credit_balance'] ??
              0)
          .toDouble(),
      openingNetBalance:
          (json['opening_balance'] ?? json['openingNetBalance'] ?? 0)
              .toDouble(),

      // حركة الفترة
      periodDebit: (json['period_debit'] ??
              json['periodDebit'] ??
              json['period_debit_balance'] ??
              0)
          .toDouble(),
      periodCredit: (json['period_credit'] ??
              json['periodCredit'] ??
              json['period_credit_balance'] ??
              0)
          .toDouble(),
      periodNetMovement:
          (json['period_movement'] ?? json['periodNetMovement'] ?? 0)
              .toDouble(),

      // الأرصدة الختامية
      closingBalanceDebit: (json['closing_debit'] ??
              json['closingBalanceDebit'] ??
              json['closing_debit_balance'] ??
              0)
          .toDouble(),
      closingBalanceCredit: (json['closing_credit'] ??
              json['closingBalanceCredit'] ??
              json['closing_credit_balance'] ??
              0)
          .toDouble(),
      closingNetBalance:
          (json['closing_balance'] ?? json['closingNetBalance'] ?? 0)
              .toDouble(),
    );
  }

  /// حساب مستوى الحساب من الكود
  static int _calculateLevel(String code) {
    if (code.isEmpty) return 0;
    if (code.length <= 1) return 0;
    if (code.length <= 2) return 1;
    if (code.length <= 4) return 2;
    return 3;
  }

  // ============================================================
  // 🏭 إنشاء من AccountTrialBalance (المحرك الجديد)
  // ============================================================
  factory TrialBalanceModel.fromAccountBalance({
    required String accountId,
    required String accountCode,
    required String accountName,
    required String accountType,
    required String normalBalance,
    required double openingDebitBalance,
    required double openingCreditBalance,
    required double periodDebitBalance,
    required double periodCreditBalance,
    required double debitBalance,
    required double creditBalance,
  }) {
    final openingNet = openingDebitBalance - openingCreditBalance;
    final periodNet = periodDebitBalance - periodCreditBalance;
    final closingNet = debitBalance - creditBalance;

    return TrialBalanceModel(
      accountId: accountId,
      accountCode: accountCode,
      accountName: accountName,
      accountNameAr: accountName,
      accountType: accountType,
      normalBalance: normalBalance,
      level: _calculateLevel(accountCode),
      isParent: false,
      isContra: false,
      openingBalanceDebit: openingDebitBalance,
      openingBalanceCredit: openingCreditBalance,
      openingNetBalance: openingNet,
      periodDebit: periodDebitBalance,
      periodCredit: periodCreditBalance,
      periodNetMovement: periodNet,
      closingBalanceDebit: debitBalance,
      closingBalanceCredit: creditBalance,
      closingNetBalance: closingNet,
    );
  }

  // ============================================================
  // 🏭 إنشاء من نتيجة RPC
  // ============================================================
  factory TrialBalanceModel.fromRpcResult(Map<String, dynamic> result) {
    final accountType = result['account_type']?.toString() ?? result['type']?.toString() ?? '';
    final normalBalance = result['normal_balance']?.toString() ??
        (['liability', 'equity', 'revenue'].contains(accountType) ? 'credit' : 'debit');
    double amount(String key, [String? fallback]) {
      final raw = result[key] ?? (fallback == null ? null : result[fallback]);
      return raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0.0;
    }
    final openingDebit = amount('opening_debit');
    final openingCredit = amount('opening_credit');
    final periodDebit = amount('period_debit', 'total_debit');
    final periodCredit = amount('period_credit', 'total_credit');
    final closingDebit = amount('closing_debit', 'total_debit');
    final closingCredit = amount('closing_credit', 'total_credit');
    final code = result['account_code']?.toString() ?? '';
    return TrialBalanceModel(
      accountId: result['account_id']?.toString() ?? '',
      accountCode: code,
      accountName: result['account_name']?.toString() ?? '',
      accountNameAr: result['account_name_ar']?.toString() ?? result['account_name']?.toString() ?? '',
      accountType: accountType,
      normalBalance: normalBalance,
      level: _calculateLevel(code),
      isParent: result['is_parent'] == true,
      isContra: result['is_contra'] == true,
      openingBalanceDebit: openingDebit,
      openingBalanceCredit: openingCredit,
      openingNetBalance: openingDebit - openingCredit,
      periodDebit: periodDebit,
      periodCredit: periodCredit,
      periodNetMovement: periodDebit - periodCredit,
      closingBalanceDebit: closingDebit,
      closingBalanceCredit: closingCredit,
      closingNetBalance: result['closing_balance'] is num
          ? amount('closing_balance')
          : result['balance'] is num
              ? amount('balance')
              : closingDebit - closingCredit,
    );
  }

  // ============================================================
  // 📦 To JSON
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      'account_id': accountId,
      'account_code': accountCode,
      'account_name': accountName,
      'account_name_ar': accountNameAr,
      'account_type': accountType,
      'normal_balance': normalBalance,
      'level': level,
      'is_parent': isParent,
      'is_contra': isContra,
      'opening_debit': openingBalanceDebit,
      'opening_credit': openingBalanceCredit,
      'opening_balance': openingNetBalance,
      'period_debit': periodDebit,
      'period_credit': periodCredit,
      'period_movement': periodNetMovement,
      'closing_debit': closingBalanceDebit,
      'closing_credit': closingBalanceCredit,
      'closing_balance': closingNetBalance,
    };
  }

  // ============================================================
  // 🎨 لون النوع
  // ============================================================
  Color get typeColor {
    switch (accountType) {
      case 'asset':
        return Colors.green;
      case 'liability':
        return Colors.orange;
      case 'equity':
        return Colors.blue;
      case 'revenue':
        return Colors.purple;
      case 'expense':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  // ============================================================
  // 🎨 لون خلفية فاتح للنوع
  // ============================================================
  Color get typeLightColor {
    switch (accountType) {
      case 'asset':
        return Colors.green.shade50;
      case 'liability':
        return Colors.orange.shade50;
      case 'equity':
        return Colors.blue.shade50;
      case 'revenue':
        return Colors.purple.shade50;
      case 'expense':
        return Colors.red.shade50;
      default:
        return Colors.grey.shade50;
    }
  }

  // ============================================================
  // 🔣 أيقونة النوع
  // ============================================================
  IconData get typeIcon {
    switch (accountType) {
      case 'asset':
        return Icons.account_balance_wallet;
      case 'liability':
        return Icons.credit_card;
      case 'equity':
        return Icons.account_balance;
      case 'revenue':
        return Icons.trending_up;
      case 'expense':
        return Icons.trending_down;
      default:
        return Icons.category;
    }
  }

  // ============================================================
  // 🌐 اسم النوع بالعربية
  // ============================================================
  String get typeNameAr {
    switch (accountType) {
      case 'asset':
        return 'asset'.tr();
      case 'liability':
        return 'liability'.tr();
      case 'equity':
        return 'equity'.tr();
      case 'revenue':
        return 'revenue'.tr();
      case 'expense':
        return 'expense'.tr();
      default:
        return accountType;
    }
  }

  // ============================================================
  // 💰 هل الحساب مدين بطبيعته؟ (باستخدام normal_balance)
  // ============================================================
  bool get isDebitNormal {
    if (normalBalance == 'debit') return true;
    if (normalBalance == 'credit') return false;

    if (isContra) {
      return accountType == 'liability' ||
          accountType == 'equity' ||
          accountType == 'revenue';
    }
    return accountType == 'asset' || accountType == 'expense';
  }

  // ============================================================
  // 💰 هل الحساب دائن بطبيعته؟ (باستخدام normal_balance)
  // ============================================================
  bool get isCreditNormal {
    if (normalBalance == 'credit') return true;
    if (normalBalance == 'debit') return false;

    if (isContra) {
      return accountType == 'asset' || accountType == 'expense';
    }
    return accountType == 'liability' ||
        accountType == 'equity' ||
        accountType == 'revenue';
  }

  // ============================================================
  // 📊 الرصيد الافتتاحي الصافي مع الإشارة
  // ============================================================
  double get signedOpeningBalance {
    if (isDebitNormal) {
      return openingBalanceDebit - openingBalanceCredit;
    } else {
      return openingBalanceCredit - openingBalanceDebit;
    }
  }

  // ============================================================
  // 📊 الرصيد الختامي الصافي مع الإشارة
  // ============================================================
  double get signedClosingBalance {
    if (isDebitNormal) {
      return closingBalanceDebit - closingBalanceCredit;
    } else {
      return closingBalanceCredit - closingBalanceDebit;
    }
  }

  // ============================================================
  // ✅ هل للحساب حركة في الفترة؟
  // ============================================================
  bool get hasMovement => periodDebit > 0 || periodCredit > 0;

  // ============================================================
  // ✅ هل للحساب رصيد؟
  // ============================================================
  bool get hasBalance => closingBalanceDebit > 0 || closingBalanceCredit > 0;

  // ============================================================
  // ✅ هل للحساب رصيد افتتاحي؟
  // ============================================================
  bool get hasOpeningBalance =>
      openingBalanceDebit > 0 || openingBalanceCredit > 0;

  // ============================================================
  // 📝 تمثيل نصي
  // ============================================================
  @override
  String toString() {
    return 'TrialBalanceModel('
        'accountCode: $accountCode, '
        'accountNameAr: $accountNameAr, '
        'normalBalance: $normalBalance, '
        'closingDebit: $closingBalanceDebit, '
        'closingCredit: $closingBalanceCredit'
        ')';
  }

  // ============================================================
  // ✅ مقارنة
  // ============================================================
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TrialBalanceModel && other.accountId == accountId;
  }

  @override
  int get hashCode => accountId.hashCode;
}

// ============================================================
// 📊 نموذج ملخص ميزان المراجعة
// ============================================================
class TrialBalanceSummary {
  final List<TrialBalanceModel> items;
  final DateTime startDate;
  final DateTime endDate;
  final double totalOpeningDebit;
  final double totalOpeningCredit;
  final double totalPeriodDebit;
  final double totalPeriodCredit;
  final double totalClosingDebit;
  final double totalClosingCredit;
  final bool isBalanced;
  final double difference;

  TrialBalanceSummary({
    required this.items,
    required this.startDate,
    required this.endDate,
  })  : totalOpeningDebit =
            items.fold(0.0, (sum, item) => sum + item.openingBalanceDebit),
        totalOpeningCredit =
            items.fold(0.0, (sum, item) => sum + item.openingBalanceCredit),
        totalPeriodDebit =
            items.fold(0.0, (sum, item) => sum + item.periodDebit),
        totalPeriodCredit =
            items.fold(0.0, (sum, item) => sum + item.periodCredit),
        totalClosingDebit =
            items.fold(0.0, (sum, item) => sum + item.closingBalanceDebit),
        totalClosingCredit =
            items.fold(0.0, (sum, item) => sum + item.closingBalanceCredit),
        isBalanced = (items.fold(
                        0.0, (sum, item) => sum + item.closingBalanceDebit) -
                    items.fold(
                        0.0, (sum, item) => sum + item.closingBalanceCredit))
                .abs() <
            0.001,
        difference = (items.fold(
                    0.0, (sum, item) => sum + item.closingBalanceDebit) -
                items.fold(0.0, (sum, item) => sum + item.closingBalanceCredit))
            .abs();

  /// تجميع حسب نوع الحساب
  Map<String, List<TrialBalanceModel>> get groupedByType {
    final Map<String, List<TrialBalanceModel>> groups = {};
    for (var item in items) {
      groups.putIfAbsent(item.accountType, () => []).add(item);
    }
    return groups;
  }

  /// الحسابات التي لها حركة
  List<TrialBalanceModel> get accountsWithMovement {
    return items.where((item) => item.hasMovement).toList();
  }

  /// الحسابات التي لها رصيد
  List<TrialBalanceModel> get accountsWithBalance {
    return items.where((item) => item.hasBalance).toList();
  }

  /// الحسابات التي لها رصيد افتتاحي
  List<TrialBalanceModel> get accountsWithOpeningBalance {
    return items.where((item) => item.hasOpeningBalance).toList();
  }

  /// عدد الحسابات
  int get totalAccounts => items.length;
}

// ============================================================
// 📊 إحصائيات ميزان المراجعة
// ============================================================
class TrialBalanceStatistics {
  final int totalAccounts;
  final int accountsWithMovement;
  final int accountsWithBalance;
  final Map<String, double> totalsByType;
  final bool isBalanced;
  final double difference;

  TrialBalanceStatistics({
    required this.totalAccounts,
    required this.accountsWithMovement,
    required this.accountsWithBalance,
    required this.totalsByType,
    required this.isBalanced,
    required this.difference,
  });

  factory TrialBalanceStatistics.fromItems(List<TrialBalanceModel> items) {
    final Map<String, double> totalsByType = {};

    for (var item in items) {
      totalsByType[item.accountType] = (totalsByType[item.accountType] ?? 0.0) +
          item.closingNetBalance.abs();
    }

    final totalClosingDebit =
        items.fold(0.0, (sum, item) => sum + item.closingBalanceDebit);
    final totalClosingCredit =
        items.fold(0.0, (sum, item) => sum + item.closingBalanceCredit);

    return TrialBalanceStatistics(
      totalAccounts: items.length,
      accountsWithMovement: items.where((item) => item.hasMovement).length,
      accountsWithBalance: items.where((item) => item.hasBalance).length,
      totalsByType: totalsByType,
      isBalanced: (totalClosingDebit - totalClosingCredit).abs() < 0.001,
      difference: (totalClosingDebit - totalClosingCredit).abs(),
    );
  }
}
