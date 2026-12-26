// lib/models/account_model.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';

class AccountModel {
  final String? id;
  final String code;
  final String name;
  final String nameAr;
  final String type;
  final String? parentId;
  final String companyId;
  final String? userId;
  final bool isParent;
  final bool isContra;
  final double balance;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  // ✅ إضافة حقل normal_balance
  final String normalBalance; // 'debit'or'.tr()credit'

  AccountModel({
    this.id,
    required this.code,
    required this.name,
    required this.nameAr,
    required this.type,
    this.parentId,
    required this.companyId,
    this.userId,
    this.isParent = false,
    this.isContra = false,
    this.balance = 0,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.normalBalance = 'debit', // ✅ القيمة الافتراضية
  });

  // ============================================================
  // 🏭 Factory from JSON
  // ============================================================
  factory AccountModel.fromJson(Map<String, dynamic> json) {
    return AccountModel(
      id: json['id'],
      code: json['code'] ?? '',
      name: json['name'] ?? '',
      nameAr: json['name_ar'] ?? json['name'] ?? '',
      type: json['type'] ?? '',
      parentId: json['parent_id'],
      companyId: json['company_id'] ?? '',
      userId: json['user_id'],
      isParent: json['is_parent'] ?? false,
      isContra: json['is_contra'] ?? false,
      balance: (json['balance'] ?? 0).toDouble(),
      isActive: json['is_active'] ?? true,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      normalBalance: json['normal_balance'] ?? 'debit', // ✅ إضافة
    );
  }

  // ============================================================
  // 📦 To JSON
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'code': code,
      'name': name,
      'name_ar': nameAr,
      'type': type,
      'parent_id': parentId,
      'company_id': companyId,
      'user_id': userId,
      'is_parent': isParent,
      'is_contra': isContra,
      'balance': balance,
      'is_active': isActive,
      'normal_balance': normalBalance, // ✅ إضافة
      'created_at': createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // ============================================================
  // 📋 أنواع الحسابات
  // ============================================================
  static const List<String> accountTypes = [
    'asset',
    'liability',
    'equity',
    'revenue',
    'expense',
  ];

  // ============================================================
  // 🌐 أسماء الأنواع بالعربية
  // ============================================================
  String get typeNameAr {
    switch (type) {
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
        return type;
    }
  }

  // ============================================================
  // 🌐 أسماء الأنواع بالإنجليزية
  // ============================================================
  String get typeNameEn {
    switch (type) {
      case 'asset':
        return 'Asset';
      case 'liability':
        return 'Liability';
      case 'equity':
        return 'Equity';
      case 'revenue':
        return 'Revenue';
      case 'expense':
        return 'Expense';
      default:
        return type;
    }
  }

  // ============================================================
  // 🌐 الحصول على اسم الحساب حسب اللغة
  // ============================================================
  String getDisplayName(BuildContext context) {
    final locale = context.locale.languageCode;
    return getDisplayNameByLocale(locale);
  }

  // ============================================================
  // 🌐 الحصول على اسم الحساب حسب اللغة (بدون Context)
  // ============================================================
  String getDisplayNameByLocale(String locale) {
    if (locale == 'ar') {
      return nameAr.isNotEmpty ? nameAr : name;
    } else {
      return name.isNotEmpty ? name : nameAr;
    }
  }

  // ============================================================
  // 🌐 الحصول على اسم النوع حسب اللغة
  // ============================================================
  String getTypeName(BuildContext context) {
    final locale = context.locale.languageCode;
    if (locale == 'ar') {
      return typeNameAr;
    } else {
      return typeNameEn;
    }
  }

  // ============================================================
  // 🌐 الحصول على طبيعة الحساب حسب اللغة
  // ============================================================
  String getNatureName(BuildContext context) {
    final locale = context.locale.languageCode;
    if (locale == 'ar') {
      return isDebitNormal ? 'مدين' : '_pdf_fragment_0127'.tr();
    } else {
      return isDebitNormal ? 'Debit' : 'Credit';
    }
  }

  // ============================================================
  // 🎨 لون النوع
  // ============================================================
  Color get typeColor {
    switch (type) {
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
    switch (type) {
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
    switch (type) {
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
  // 💰 هل الحساب مدين بطبيعته؟
  // ============================================================
  bool get isDebitNormal {
    // ✅ استخدام normal_balance من قاعدة البيانات
    if (normalBalance == 'debit') return true;
    if (normalBalance == 'credit') return false;

    // ✅ في حالة عدم وجود normal_balance، استخدم المنطق القديم
    if (isContra) {
      return type == 'liability' || type == 'equity' || type == 'revenue';
    }
    return type == 'asset' || type == 'expense';
  }

  // ============================================================
  // 💰 هل الحساب دائن بطبيعته؟
  // ============================================================
  bool get isCreditNormal {
    // ✅ استخدام normal_balance من قاعدة البيانات
    if (normalBalance == 'credit') return true;
    if (normalBalance == 'debit') return false;

    // ✅ في حالة عدم وجود normal_balance، استخدم المنطق القديم
    if (isContra) {
      return type == 'asset' || type == 'expense';
    }
    return type == 'liability' || type == 'equity' || type == 'revenue';
  }

  // ============================================================
  // 📊 طبيعة الحساب (نص)
  // ============================================================
  String get natureName {
    if (isDebitNormal) return '_pdf_dynamic_label_0319'.tr();
    if (isCreditNormal) return '_pdf_fragment_0127'.tr();
    return '_pdf_fragment_0166'.tr();
  }

  // ============================================================
  // 💵 تنسيق الرصيد
  // ============================================================
  String get formattedBalance {
    String sign = balance >= 0 ? '' : '-';
    String balanceStr = balance.abs().toStringAsFixed(2);
    return '$sign$balanceStr';
  }

  // ============================================================
  // 💵 تنسيق الرصيد مع العملة
  // ============================================================
  String get formattedBalanceWithCurrency {
    return '${formattedBalance.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    )} ريال';
  }

  // ============================================================
  // 🔍 هل الحساب رئيسي؟
  // ============================================================
  bool get isMainAccount => parentId == null;

  // ============================================================
  // 🔍 هل الحساب فرعي؟
  // ============================================================
  bool get isSubAccount => parentId != null;

  // ============================================================
  // 📝 وصف الحساب
  // ============================================================
  String getDescription(BuildContext context) {
    String desc = '$code - ${getDisplayName(context)}';
    if (isParent) desc += ' (${'parent'.tr()})';
    if (isContra) desc += ' (${'contra'.tr()})';
    return desc;
  }

  // ============================================================
  // 📋 مستوى الحساب في الشجرة (بناءً على طول الكود)
  // ============================================================
  int get level {
    if (code.length <= 1) return 0;
    if (code.length <= 2) return 1;
    if (code.length <= 4) return 2;
    return 3;
  }

  // ============================================================
  // 📋 مسافة بادئة للعرض في الشجرة
  // ============================================================
  double get indentPadding {
    return level * 16.0;
  }

  // ============================================================
  // 📝 نسخة من الحساب مع تحديث البيانات
  // ============================================================
  AccountModel copyWith({
    String? id,
    String? code,
    String? name,
    String? nameAr,
    String? type,
    String? parentId,
    String? companyId,
    String? userId,
    bool? isParent,
    bool? isContra,
    double? balance,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? normalBalance, // ✅ إضافة
  }) {
    return AccountModel(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      type: type ?? this.type,
      parentId: parentId ?? this.parentId,
      companyId: companyId ?? this.companyId,
      userId: userId ?? this.userId,
      isParent: isParent ?? this.isParent,
      isContra: isContra ?? this.isContra,
      balance: balance ?? this.balance,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      normalBalance: normalBalance ?? this.normalBalance, // ✅ إضافة
    );
  }

  // ============================================================
  // ✅ مقارنة الحسابات
  // ============================================================
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AccountModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  // ============================================================
  // 📝 تمثيل نصي
  // ============================================================
  @override
  String toString() {
    return 'AccountModel(id: $id, code: $code, name: ${getDisplayNameByLocale('ar')}, type: $type, normalBalance: $normalBalance, balance: $balance)';
  }
}
