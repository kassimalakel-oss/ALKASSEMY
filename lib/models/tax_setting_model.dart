// lib/models/tax_setting_model.dart

import 'package:easy_localization/easy_localization.dart';
class TaxSettingModel {
  final String? id;
  final String? companyId;
  final String name;
  final String nameAr;
  final double rate;
  final String type;
  final bool isDefault;
  final bool isActive;
  final String appliesTo;
  final String? accountId;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;

  TaxSettingModel({
    this.id,
    this.companyId,
    required this.name,
    required this.nameAr,
    required this.rate,
    this.type = 'vat',
    this.isDefault = false,
    this.isActive = true,
    this.appliesTo = 'all',
    this.accountId,
    this.description,
    required this.createdAt,
    required this.updatedAt,
  });

  factory TaxSettingModel.fromJson(Map<String, dynamic> json) {
    return TaxSettingModel(
      id: json['id'],
      companyId: json['company_id'],
      name: json['name'] ?? '',
      nameAr: json['name_ar'] ?? '',
      rate: (json['rate'] ?? 0).toDouble(),
      type: json['type'] ?? 'vat',
      isDefault: json['is_default'] ?? false,
      isActive: json['is_active'] ?? true,
      appliesTo: json['applies_to'] ?? 'all',
      accountId: json['account_id'],
      description: json['description'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'name': name,
      'name_ar': nameAr,
      'rate': rate,
      'type': type,
      'is_default': isDefault,
      'is_active': isActive,
      'applies_to': appliesTo,
      'account_id': accountId,
      'description': description,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // أنواع الضرائب
  static const String typeVat = 'vat';
  static const String typeSalesTax = 'sales_tax';
  static const String typeIncomeTax = 'income_tax';
  static const String typeCustom = 'custom';

  // نطاق التطبيق
  static const String appliesAll = 'all';
  static const String appliesProducts = 'products';
  static const String appliesServices = 'services';
  static const String appliesBoth = 'both';

  String get typeName {
    switch (type) {
      case typeVat:
        return 'vatTax'.tr();
      case typeSalesTax:
        return 'sales_tax'.tr();
      case typeIncomeTax:
        return 'incomeTax'.tr();
      case typeCustom:
        return 'customTax'.tr();
      default:
        return type;
    }
  }

  String get appliesToName {
    switch (appliesTo) {
      case appliesAll:
        return 'allNotifications'.tr();
      case appliesProducts:
        return 'appliesProducts'.tr();
      case appliesServices:
        return 'appliesServices'.tr();
      case appliesBoth:
        return 'appliesBoth'.tr();
      default:
        return appliesTo;
    }
  }

  String get formattedRate => '${rate.toStringAsFixed(2)}%';

  bool get isVat => type == typeVat;
  bool get isSalesTax => type == typeSalesTax;
  bool get isDefaultTax => isDefault;
  bool get isActiveTax => isActive;
}
