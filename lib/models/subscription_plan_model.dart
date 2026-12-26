// lib/models/subscription_plan_model.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
/// نموذج خطة الاشتراك
class SubscriptionPlanModel {
  final String? id;
  final String name;
  final String nameAr;
  final String? description;
  final String? descriptionAr;
  final String code;
  final String type;
  final double price;
  final String currency;
  final double? originalPrice;
  final double discountPercent;
  final int maxUsers;
  final int maxProducts;
  final int maxInvoices;
  final int maxBranches;
  final Map<String, dynamic>? features;
  final bool isPopular;
  final bool isActive;
  final int trialDays;
  final int sortOrder;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  SubscriptionPlanModel({
    this.id,
    required this.name,
    required this.nameAr,
    this.description,
    this.descriptionAr,
    this.code = 'free',
    required this.type,
    required this.price,
    this.currency = 'USD', // ✅ ثابت دولار
    this.originalPrice,
    this.discountPercent = 0,
    this.maxUsers = 1,
    this.maxProducts = 100,
    this.maxInvoices = 500,
    this.maxBranches = 1,
    this.features,
    this.isPopular = false,
    this.isActive = true,
    this.trialDays = 14,
    this.sortOrder = 0,
    this.createdAt,
    this.updatedAt,
  });

  // ============================================================
  // 📥 من JSON
  // ============================================================
  factory SubscriptionPlanModel.fromJson(Map<String, dynamic> json) {
    return SubscriptionPlanModel(
      id: json['id'],
      name: json['name'] ?? '',
      nameAr: json['name_ar'] ?? '',
      description: json['description'],
      descriptionAr: json['description_ar'],
      code: json['code'] ?? 'free',
      type: json['type'] ?? 'monthly',
      price: (json['price'] ?? 0).toDouble(),
      currency: 'USD', // ✅ تجاهل العملة من JSON واستخدام دولار
      originalPrice: json['original_price'] != null
          ? (json['original_price'] as num).toDouble()
          : null,
      discountPercent: (json['discount_percent'] ?? 0).toDouble(),
      maxUsers: (json['max_users'] ?? 1).toInt(),
      maxProducts: (json['max_products'] ?? 100).toInt(),
      maxInvoices: (json['max_invoices'] ?? 500).toInt(),
      maxBranches: (json['max_branches'] ?? 1).toInt(),
      features: json['features'] as Map<String, dynamic>?,
      isPopular: json['is_popular'] ?? false,
      isActive: json['is_active'] ?? true,
      trialDays: (json['trial_days'] ?? 14).toInt(),
      sortOrder: (json['sort_order'] ?? 0).toInt(),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
    );
  }

  // ============================================================
  // 📤 إلى JSON
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'name_ar': nameAr,
      if (description != null) 'description': description,
      if (descriptionAr != null) 'description_ar': descriptionAr,
      'code': code,
      'type': type,
      'price': price,
      if (originalPrice != null) 'original_price': originalPrice,
      'discount_percent': discountPercent,
      'max_users': maxUsers,
      'max_products': maxProducts,
      'max_invoices': maxInvoices,
      'max_branches': maxBranches,
      if (features != null) 'features': features,
      'is_popular': isPopular,
      'is_active': isActive,
      'trial_days': trialDays,
      'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    };
  }

  // ============================================================
  // 💰 دوال العملة والسعر - ثابت دولار
  // ============================================================

  /// عرض السعر مع رمز الدولار
  String get formattedPrice {
    if (price == 0) return 'tr_local_5abc46'.tr();
    return '\$${price.toStringAsFixed(0)}';
  }

  /// عرض السعر مع رمز الدولار والمدة
  String get formattedPriceWithPeriod {
    if (price == 0) return 'tr_local_5abc46'.tr();
    final period = _getPeriodText();
    return '\$${price.toStringAsFixed(0)}$period';
  }

  /// عرض السعر الأصلي مع الخصم
  String get formattedOriginalPrice {
    if (originalPrice == null || originalPrice == 0) return '';
    return '\$${originalPrice!.toStringAsFixed(0)}';
  }

  /// عرض السعر مع الخصم
  String get formattedPriceWithDiscount {
    if (price == 0) return 'tr_local_5abc46'.tr();
    if (hasDiscount && originalPrice != null) {
      return '\$${price.toStringAsFixed(0)}';
    }
    return formattedPrice;
  }

  /// عرض السعر للمقارنة (للعرض في واجهات المستخدم)
  String get priceDisplay {
    if (price == 0) return 'tr_local_5abc46'.tr();
    return '\$${price.toStringAsFixed(0)}';
  }

  /// عرض السعر مع الخصم للمقارنة
  String get priceWithDiscountDisplay {
    if (!hasDiscount) return priceDisplay;
    return '\$${price.toStringAsFixed(0)}';
  }

  /// رمز العملة ثابت دولار
  String get currencySymbol => '\$';

  String _getPeriodText() {
    switch (type) {
      case 'monthly':
        return 'tr_local_f9f285'.tr();
      case 'quarterly':
        return 'tr_local_da032f'.tr();
      case 'yearly':
        return 'tr_local_ddf4f0'.tr();
      case 'lifetime':
        return '';
      default:
        return '';
    }
  }

  // ============================================================
  // 📋 معلومات الخطة
  // ============================================================

  /// اسم الخطة المعروض (بالعربية)
  String get displayName => nameAr;

  /// اسم الخطة بالعربية
  String get arabicName => nameAr;

  /// اسم الخطة بالإنجليزية
  String get englishName => name;

  /// نوع الخطة بالعربية
  String get typeName {
    switch (type) {
      case 'monthly':
        return 'monthly'.tr();
      case 'quarterly':
        return 'quarterly'.tr();
      case 'yearly':
        return 'yearly'.tr();
      case 'lifetime':
        return 'lifetime'.tr();
      default:
        return type;
    }
  }

  /// نوع الخطة بالإنجليزية
  String get typeNameEn {
    switch (type) {
      case 'monthly':
        return 'Monthly';
      case 'quarterly':
        return 'Quarterly';
      case 'yearly':
        return 'Yearly';
      case 'lifetime':
        return 'Lifetime';
      default:
        return type;
    }
  }

  bool get isFree => price == 0;
  bool get isLifetime => type == 'lifetime';
  bool get isMonthly => type == 'monthly';
  bool get isQuarterly => type == 'quarterly';
  bool get isYearly => type == 'yearly';

  bool get hasDiscount =>
      discountPercent > 0 && originalPrice != null && originalPrice! > price;

  /// قيمة الخصم الفعلية
  double get discountValue {
    if (!hasDiscount || originalPrice == null) return 0;
    return originalPrice! - price;
  }

  /// نسبة الخصم المئوية
  String get discountPercentFormatted {
    if (!hasDiscount) return '';
    return '${discountPercent.toStringAsFixed(0)}%';
  }

  /// قيمة الخصم بالدولار
  String get discountValueFormatted {
    if (!hasDiscount) return '';
    return '\$${discountValue.toStringAsFixed(0)}';
  }

  // ============================================================
  // 📊 الحدود
  // ============================================================

  /// ملخص الحدود
  String get limitsSummary {
    final parts = <String>[];

    if (maxUsers > 0) parts.add('$maxUsers مستخدم');
    if (maxProducts > 0) parts.add('$maxProducts منتج');
    if (maxInvoices > 0) parts.add('invoice_limit_per_month'.tr(namedArgs: {'count': maxInvoices.toString()}));
    if (maxBranches > 0) parts.add('$maxBranches فرع');

    return parts.join(' • ');
  }

  /// قائمة الحدود
  List<LimitItem> get limitsList {
    final list = <LimitItem>[];

    list.add(LimitItem(
      key: 'users',
      label: 'users'.tr(),
      value: maxUsers,
      icon: Icons.people,
    ));

    list.add(LimitItem(
      key: 'products',
      label: 'purchaseItems'.tr(),
      value: maxProducts,
      icon: Icons.inventory,
    ));

    list.add(LimitItem(
      key: 'invoices',
      label: 'tr_local_6face9'.tr(),
      value: maxInvoices,
      icon: Icons.receipt,
    ));

    list.add(LimitItem(
      key: 'branches',
      label: 'branches'.tr(),
      value: maxBranches,
      icon: Icons.business,
    ));

    return list;
  }

  // ============================================================
  // ✨ الميزات
  // ============================================================

  /// قائمة الميزات كـ List<String>
  List<String> getFeaturesList() {
    if (features == null || features!.isEmpty) return [];

    final List<String> featureList = [];

    features!.forEach((key, value) {
      final name = _getFeatureName(key);
      if (value == true || value == 'true') {
        featureList.add(name);
      } else if (value is String && value.isNotEmpty) {
        featureList.add('$name: $value');
      } else if (value is num && value > 0) {
        featureList.add('$name: $value');
      }
    });

    return featureList;
  }

  /// قائمة الميزات كـ List<FeatureItem>
  List<FeatureItem> get featuresList {
    if (features == null || features!.isEmpty) return [];

    final List<FeatureItem> list = [];

    features!.forEach((key, value) {
      final name = _getFeatureName(key);
      final icon = _getFeatureIcon(key);
      bool enabled = false;
      String? detail;

      if (value == true || value == 'true') {
        enabled = true;
      } else if (value is String && value.isNotEmpty) {
        enabled = true;
        detail = value;
      } else if (value is num && value > 0) {
        enabled = true;
        detail = value.toString();
      }

      if (enabled) {
        list.add(FeatureItem(
          key: key,
          name: name,
          icon: icon,
          detail: detail,
        ));
      }
    });

    return list;
  }

  String _getFeatureName(String key) {
    final names = {
      'allow_reports': 'tr_local_1e1073'.tr(),
      'allow_export': 'tr_local_a23c56'.tr(),
      'allow_api': 'tr_local_743724'.tr(),
      'allow_customization': 'tr_local_ba8b68'.tr(),
      'allow_multiple_branches': 'tr_local_76a989'.tr(),
      'allow_inventory': 'tr_local_9f25df'.tr(),
      'allow_pos': 'tr_local_eba622'.tr(),
      'allow_employees': 'tr_local_5a835a'.tr(),
      'allow_customers': 'tr_local_a6f78f'.tr(),
      'allow_suppliers': 'tr_local_117767'.tr(),
      'allow_accounting': 'tr_local_413e1d'.tr(),
      'allow_projects': 'tr_local_0eb91b'.tr(),
      'allow_tasks': 'tr_local_82c1d4'.tr(),
      'allow_chat': 'tr_local_5eef8d'.tr(),
      'allow_notifications': 'tr_local_013ffa'.tr(),
      'allow_backup': 'tr_local_5fcf01'.tr(),
      'allow_restore': 'tr_local_7d4f71'.tr(),
      'allow_audit': 'auditLogs'.tr(),
      'allow_analytics': 'tr_local_7f0dea'.tr(),
      'allow_marketing': 'tr_local_f2b3de'.tr(),
      'allow_ecommerce': 'tr_local_4e0d4d'.tr(),
      'allow_attendance': 'tr_local_f336ed'.tr(),
      'allow_payroll': 'tr_local_0646af'.tr(),
      'allow_hr': 'tr_local_e68a69'.tr(),
      'allow_crm': 'tr_local_9724d8'.tr(),
      'allow_pos_offline': 'tr_local_60c42a'.tr(),
      'allow_multi_currency': 'tr_local_811f4f'.tr(),
      'allow_tax': 'tr_local_09b15f'.tr(),
      'allow_shipping': 'tr_local_b2645f'.tr(),
    };
    return names[key] ?? key.replaceAll('_', ' ');
  }

  IconData _getFeatureIcon(String key) {
    final icons = {
      'allow_reports': Icons.analytics,
      'allow_export': Icons.download,
      'allow_api': Icons.api,
      'allow_customization': Icons.settings,
      'allow_multiple_branches': Icons.business_center,
      'allow_inventory': Icons.inventory,
      'allow_pos': Icons.point_of_sale,
      'allow_employees': Icons.people,
      'allow_customers': Icons.people_outline,
      'allow_suppliers': Icons.local_shipping,
      'allow_accounting': Icons.account_balance,
      'allow_projects': Icons.folder,
      'allow_tasks': Icons.task,
      'allow_chat': Icons.chat,
      'allow_notifications': Icons.notifications,
      'allow_backup': Icons.backup,
      'allow_restore': Icons.restore,
      'allow_audit': Icons.history,
      'allow_analytics': Icons.trending_up,
      'allow_marketing': Icons.campaign,
      'allow_ecommerce': Icons.shopping_cart,
      'allow_attendance': Icons.fingerprint,
      'allow_payroll': Icons.payments,
      'allow_hr': Icons.people_alt,
      'allow_crm': Icons.contact_mail,
      'allow_pos_offline': Icons.offline_bolt,
      'allow_multi_currency': Icons.currency_exchange,
      'allow_tax': Icons.receipt_long,
      'allow_shipping': Icons.local_shipping,
    };
    return icons[key] ?? Icons.star;
  }

  /// التحقق من وجود ميزة معينة
  bool hasFeature(String featureKey) {
    if (features == null) return false;
    final value = features![featureKey];
    if (value == null) return false;
    if (value is bool) return value;
    if (value is String) return value.isNotEmpty && value != 'false';
    if (value is num) return value > 0;
    return false;
  }

  // ============================================================
  // 📋 نسخة محدثة
  // ============================================================
  SubscriptionPlanModel copyWith({
    String? id,
    String? name,
    String? nameAr,
    String? description,
    String? descriptionAr,
    String? code,
    String? type,
    double? price,
    String? currency,
    double? originalPrice,
    double? discountPercent,
    int? maxUsers,
    int? maxProducts,
    int? maxInvoices,
    int? maxBranches,
    Map<String, dynamic>? features,
    bool? isPopular,
    bool? isActive,
    int? trialDays,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SubscriptionPlanModel(
      id: id ?? this.id,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      description: description ?? this.description,
      descriptionAr: descriptionAr ?? this.descriptionAr,
      code: code ?? this.code,
      type: type ?? this.type,
      price: price ?? this.price,
      currency: 'USD', // ✅ دائماً دولار
      originalPrice: originalPrice ?? this.originalPrice,
      discountPercent: discountPercent ?? this.discountPercent,
      maxUsers: maxUsers ?? this.maxUsers,
      maxProducts: maxProducts ?? this.maxProducts,
      maxInvoices: maxInvoices ?? this.maxInvoices,
      maxBranches: maxBranches ?? this.maxBranches,
      features: features ?? this.features,
      isPopular: isPopular ?? this.isPopular,
      isActive: isActive ?? this.isActive,
      trialDays: trialDays ?? this.trialDays,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ============================================================
  // 🎯 toString
  // ============================================================
  @override
  String toString() {
    return 'SubscriptionPlanModel(id: $id, name: $nameAr, price: \$$price, type: $type)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SubscriptionPlanModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

// ============================================================
// 📦 نماذج مساعدة
// ============================================================

/// عنصر حد (للعرض في الواجهة)
class LimitItem {
  final String key;
  final String label;
  final int value;
  final IconData icon;

  LimitItem({
    required this.key,
    required this.label,
    required this.value,
    required this.icon,
  });

  String get displayValue => value == -1 ? 'غير محدود' : value.toString();
  bool get isUnlimited => value == -1;
}

/// عنصر ميزة (للعرض في الواجهة)
class FeatureItem {
  final String key;
  final String name;
  final IconData icon;
  final String? detail;

  FeatureItem({
    required this.key,
    required this.name,
    required this.icon,
    this.detail,
  });

  String get displayName => detail != null ? '$name: $detail' : name;
}