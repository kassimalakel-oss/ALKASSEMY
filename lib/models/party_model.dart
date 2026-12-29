// lib/models/party_model.dart
// ============================================================
// 📦 نموذج الجهات الموحدة (العملاء - الموردين - الموظفين)
// تاريخ التعديل: 2026-08-03
// التعديلات: إضافة حقل balance لدعم عرض أرصدة الجهات
// ============================================================

import 'dart:convert';
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class PartyModel {
  // ============================================================
  // 📌 الحقول الأساسية
  // ============================================================

  final String? id;
  final String companyId;
  final String partyType; // customer, supplier, employee, all
  final List<String> roles; // ['customer', 'supplier', 'employee']
  final String entityKind; // person or company
  final String? parentPartyId;
  final String contactType; // contact, invoice, delivery, other
  final String? website;

  // ============================================================
  // 👤 معلومات أساسية
  // ============================================================

  final String code;
  final String firstName;
  final String? lastName;
  final String fullName;
  final String? email;
  final String? phone;
  final String? mobile;
  final String? nationalId;
  final String? passportNumber;
  final String? gender;
  final DateTime? birthDate;
  final String? nationality;
  final String? maritalStatus;

  // ============================================================
  // 🏢 معلومات تجارية
  // ============================================================

  final String? companyName;
  final String? taxNumber;
  final String? vatNumber;
  final String? commercialRegister;

  // ============================================================
  // 🔗 الروابط
  // ============================================================

  final String? employeeId;
  final String? customerId;
  final String? supplierId;
  final String? userId;

  // ============================================================
  // 📊 حسابات شجرة الحسابات
  // ============================================================

  final String? customerAccountId;
  final String? supplierAccountId;
  final String? employeeAccountId;

  // ============================================================
  // 📍 معلومات إضافية
  // ============================================================

  final String? address;
  final String? city;
  final String? country;
  final String? postalCode;

  // ============================================================
  // 💳 الحد الائتماني
  // ============================================================

  final double? creditLimit;
  final int creditDays;

  // ============================================================
  // 💰 دعم العملات - العملة الافتراضية للجهة
  // ============================================================

  final String? preferredCurrencyCode; // العملة المفضلة للجهة
  final double? creditLimitInBaseCurrency; // الحد الائتماني بالعملة الأساسية

  // ============================================================
  // 💰 الرصيد (غير مخزن في قاعدة البيانات - يحسب من القيود)
  // ============================================================

  final double? balance; // ✅ إضافة حقل الرصيد

  // ============================================================
  // 📌 الحالة
  // ============================================================

  final bool isActive;
  final String? notes;

  // ============================================================
  // 📝 معلومات الإنشاء والتعديل
  // ============================================================

  final String? createdBy;
  final String? updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  // ============================================================
  // 🏗️ الكونستركتور
  // ============================================================

  PartyModel({
    this.id,
    required this.companyId,
    required this.partyType,
    this.roles = const ['customer'],
    this.entityKind = 'person',
    this.parentPartyId,
    this.contactType = 'contact',
    this.website,
    required this.code,
    required this.firstName,
    this.lastName,
    required this.fullName,
    this.email,
    this.phone,
    this.mobile,
    this.nationalId,
    this.passportNumber,
    this.gender,
    this.birthDate,
    this.nationality,
    this.maritalStatus,
    this.companyName,
    this.taxNumber,
    this.vatNumber,
    this.commercialRegister,
    this.employeeId,
    this.customerId,
    this.supplierId,
    this.userId,
    this.customerAccountId,
    this.supplierAccountId,
    this.employeeAccountId,
    this.address,
    this.city,
    this.country,
    this.postalCode,
    this.creditLimit,
    this.creditDays = 30,
    // 💰 دعم العملات
    this.preferredCurrencyCode,
    this.creditLimitInBaseCurrency,
    // 💰 الرصيد
    this.balance, // ✅ إضافة
    this.isActive = true,
    this.notes,
    this.createdBy,
    this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  // ============================================================
  // ✨ خصائص مساعدة - الأدوار
  // ============================================================

  /// هل الجهة عميل؟
  bool get isCustomer => roles.any((r) => r.trim().toLowerCase() == 'customer');

  /// هل الجهة مورد؟
  bool get isSupplier => roles.any((r) => r.trim().toLowerCase() == 'supplier');

  /// هل الجهة موظف؟
  bool get isEmployee => roles.any((r) => r.trim().toLowerCase() == 'employee');

  /// هل الجهة متعددة الأدوار؟
  bool get isMultiRole => roles.length > 1;

  /// Removes a role while preserving the party and its other roles.
  /// A party with no remaining business roles is retained but deactivated.
  PartyModel withoutRole(String role) {
    final normalizedRole = role.trim().toLowerCase();
    final remainingRoles = roles
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.isNotEmpty && value != normalizedRole)
        .toSet()
        .toList();
    if (remainingRoles.isEmpty) {
      return copyWith(isActive: false, updatedAt: DateTime.now());
    }
    return copyWith(
      roles: remainingRoles,
      partyType: remainingRoles.length > 1 ? 'all' : remainingRoles.first,
      updatedAt: DateTime.now(),
    );
  }

  /// Adds a business role without changing the party identity or removing
  /// any role already assigned to it.
  PartyModel withRole(String role) {
    final normalizedRole = role.trim().toLowerCase();
    if (normalizedRole.isEmpty) return this;
    final mergedRoles = <String>{
      ...roles.map((value) => value.trim().toLowerCase()).where((value) => value.isNotEmpty),
      normalizedRole,
    }.toList();
    return copyWith(
      roles: mergedRoles,
      partyType: mergedRoles.length > 1 ? 'all' : mergedRoles.first,
      updatedAt: DateTime.now(),
    );
  }

  // ============================================================
  // ✨ خصائص مساعدة - العرض
  // ============================================================

  /// اسم العرض
  String get displayName {
    if (companyName != null && companyName!.isNotEmpty) {
      return companyName!;
    }
    return fullName.isNotEmpty ? fullName : firstName;
  }

  /// النوع للعرض
  String get typeDisplayAr {
    if (isMultiRole) return 'tr_local_4b4279'.tr();
    if (isCustomer) return '_pdf_fragment_0148'.tr();
    if (isSupplier) return '_pdf_fragment_0195'.tr();
    if (isEmployee) return 'tr_local_841e1a'.tr();
    return partyType;
  }

  /// الأدوار للعرض
  String get rolesDisplayAr {
    final roleNames = <String>[];
    if (isCustomer) roleNames.add('_pdf_fragment_0148'.tr());
    if (isSupplier) roleNames.add('_pdf_fragment_0195'.tr());
    if (isEmployee) roleNames.add('tr_local_841e1a'.tr());
    return roleNames.join(' + ');
  }

  /// أيقونة النوع
  IconData get typeIcon {
    if (isMultiRole) return Icons.groups;
    if (isCustomer) return Icons.person;
    if (isSupplier) return Icons.business;
    if (isEmployee) return Icons.people;
    return Icons.person_outline;
  }

  /// لون النوع
  Color get typeColor {
    if (isMultiRole) return Colors.purple;
    if (isCustomer) return Colors.green;
    if (isSupplier) return Colors.orange;
    if (isEmployee) return Colors.blue;
    return Colors.grey;
  }

  // ============================================================
  // ✨ خصائص مساعدة - العمليات
  // ============================================================

  /// هل يمكن البيع له؟
  bool get canSellTo => isCustomer;

  /// هل يمكن الشراء منه؟
  bool get canBuyFrom => isSupplier;

  /// العنوان الكامل
  String get fullAddress {
    final parts = <String>[];
    if (address != null && address!.isNotEmpty) parts.add(address!);
    if (city != null && city!.isNotEmpty) parts.add(city!);
    if (country != null && country!.isNotEmpty) parts.add(country!);
    if (postalCode != null && postalCode!.isNotEmpty) parts.add(postalCode!);
    return parts.isNotEmpty ? parts.join('، ') : '';
  }

  // ============================================================
  // 💰 خصائص مساعدة - العملات
  // ============================================================

  /// العملة المفضلة للجهة (مع قيمة افتراضية)
  String get preferredCurrency => preferredCurrencyCode ?? 'YER';

  /// هل للجهة عملة مفضلة محددة؟
  bool get hasPreferredCurrency =>
      preferredCurrencyCode != null && preferredCurrencyCode!.isNotEmpty;

  /// الحد الائتماني بالعملة المفضلة
  double? get creditLimitInPreferredCurrency {
    if (creditLimit != null &&
        creditLimitInBaseCurrency != null &&
        preferredCurrencyCode != null) {
      return creditLimit;
    }
    return creditLimit;
  }

  // ============================================================
  // 💰 خصائص مساعدة - الرصيد
  // ============================================================

  /// هل للجهة رصيد؟
  bool get hasBalance => balance != null && balance!.abs() > 0.01;

  /// الرصيد المطلق (القيمة المطلقة)
  double get absoluteBalance => balance?.abs() ?? 0;

  /// هل الرصيد مدين (على الجهة)؟
  /// - للعميل: الرصيد الموجب = مدين (عليه مستحقات)
  /// - للمورد: الرصيد الموجب = دائن (له مستحقات)
  bool get isDebitBalance {
    if (balance == null || (isCustomer && isSupplier)) return false;
    if (isCustomer) return balance! > 0;
    if (isSupplier) return balance! < 0;
    return balance! > 0;
  }

  /// هل الرصيد دائن (لصالح الجهة)؟
  bool get isCreditBalance {
    if (balance == null || (isCustomer && isSupplier)) return false;
    if (isCustomer) return balance! < 0;
    if (isSupplier) return balance! > 0;
    return balance! < 0;
  }

  /// لون الرصيد
  Color get balanceColor {
    if ((isCustomer && isSupplier) || balance == null || balance!.abs() < 0.01) return Colors.grey;
    if (isCustomer) {
      return balance! > 0 ? Colors.red : Colors.green;
    }
    if (isSupplier) {
      return balance! > 0 ? Colors.green : Colors.red;
    }
    return balance! > 0 ? Colors.orange : Colors.blue;
  }

  /// نص الرصيد للعرض
  String get balanceDisplay {
    if (balance == null) return '0.00';
    return balance!.toStringAsFixed(2);
  }

  /// نص الرصيد مع العملة
  String get balanceDisplayWithCurrency {
    return '$balanceDisplay $preferredCurrency';
  }

  /// نص حالة الرصيد
  String get balanceStatusText {
    if (isCustomer && isSupplier) return 'role_required_for_balance'.tr();
    if (balance == null || balance!.abs() < 0.01) {
      return 'tr_local_f28154'.tr();
    }
    if (isCustomer) {
      return balance! > 0 ? 'مدين (عليه مستحقات)' : 'tr_local_ff1cdd'.tr();
    }
    if (isSupplier) {
      return balance! > 0 ? 'دائن (له مستحقات)' : 'tr_local_bf6ce1'.tr();
    }
    return balance! > 0 ? 'رصيد دائن' : 'tr_local_e39379'.tr();
  }

  /// أيقونة حالة الرصيد
  IconData get balanceIcon {
    if (isCustomer && isSupplier) return Icons.help_outline;
    if (balance == null || balance!.abs() < 0.01) {
      return Icons.check_circle;
    }
    if (isCustomer) {
      return balance! > 0 ? Icons.warning : Icons.check_circle;
    }
    if (isSupplier) {
      return balance! > 0 ? Icons.check_circle : Icons.warning;
    }
    return balance! > 0 ? Icons.trending_up : Icons.trending_down;
  }

  /// نص الرصيد مع الحالة للعرض في بطاقة
  String get balanceDisplayWithStatus {
    if (balance == null || balance!.abs() < 0.01) {
      return '0.00 $preferredCurrency (${ 'tr_local_f28154'.tr() })';
    }
    return '$balanceDisplay $preferredCurrency ($balanceStatusText)';
  }

  // ============================================================
  // 🏭 Factory from JSON
  // ============================================================

  factory PartyModel.fromJson(Map<String, dynamic> json) {
    return PartyModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      partyType: json['party_type'] ?? 'customer',
      roles: _parseRoles(json['roles'], json['party_type']),
      entityKind: json['entity_kind']?.toString() ?? 'person',
      parentPartyId: json['parent_party_id']?.toString(),
      contactType: json['contact_type']?.toString() ?? 'contact',
      website: json['website']?.toString(),
      code: json['code'] ?? '',
      firstName: json['first_name'] ?? '',
      lastName: json['last_name'],
      fullName: json['full_name'] ?? '',
      email: json['email'],
      phone: json['phone'],
      mobile: json['mobile'],
      nationalId: json['national_id'],
      passportNumber: json['passport_number'],
      gender: json['gender'],
      birthDate: json['birth_date'] != null
          ? DateTime.tryParse(json['birth_date'])
          : null,
      nationality: json['nationality'],
      maritalStatus: json['marital_status'],
      companyName: json['company_name'],
      taxNumber: json['tax_number'],
      vatNumber: json['vat_number'],
      commercialRegister: json['commercial_register'],
      employeeId: json['employee_id'],
      customerId: json['customer_id'],
      supplierId: json['supplier_id'],
      userId: json['user_id'],
      customerAccountId: json['customer_account_id'],
      supplierAccountId: json['supplier_account_id'],
      employeeAccountId: json['employee_account_id'],
      address: json['address'],
      city: json['city'],
      country: json['country'],
      postalCode: json['postal_code'],
      creditLimit: (json['credit_limit'] as num?)?.toDouble(),
      creditDays: json['credit_days'] ?? 30,
      // 💰 دعم العملات
      preferredCurrencyCode: json['preferred_currency_code'],
      creditLimitInBaseCurrency:
          (json['credit_limit_base_currency'] as num?)?.toDouble(),
      // 💰 الرصيد (يأتي من استعلام محسوب)
      balance: (json['balance'] as num?)?.toDouble(),
      isActive: json['is_active'] ?? true,
      notes: json['notes'],
      createdBy: json['created_by'],
      updatedBy: json['updated_by'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
    );
  }

  // ============================================================
  // 🔧 دالة معالجة roles
  // ============================================================

  static List<String> _parseRoles(dynamic rolesData, String? partyType) {
    if (rolesData == null) {
      return _defaultRole(partyType);
    }

    if (rolesData is List) {
      if (rolesData.isEmpty) return _defaultRole(partyType);
      return rolesData.map((r) => r.toString().trim()).toList();
    }

    if (rolesData is String) {
      String cleaned = rolesData.trim();
      cleaned = cleaned.replaceAll('""', '"');

      try {
        final decoded = jsonDecode(cleaned);
        if (decoded is List) {
          final result = decoded.map((r) => r.toString().trim()).toList();
          return result.isEmpty ? _defaultRole(partyType) : result;
        }
        if (decoded is String) {
          return [decoded.trim()];
        }
      } catch (_) {}

      cleaned = cleaned
          .replaceAll('[', '')
          .replaceAll(']', '')
          .replaceAll('"', '')
          .replaceAll("'", '')
          .trim();

      if (cleaned.isNotEmpty) {
        if (cleaned.contains(',')) {
          return cleaned
              .split(',')
              .map((r) => r.trim())
              .where((r) => r.isNotEmpty)
              .toList();
        }
        return [cleaned];
      }
    }

    return _defaultRole(partyType);
  }

  static List<String> _defaultRole(String? partyType) {
    switch (partyType) {
      case 'customer':
        return ['customer'];
      case 'supplier':
        return ['supplier'];
      case 'employee':
        return ['employee'];
      case 'all':
        // An aggregate type does not identify its roles. Never guess customer.
        return [];
      default:
        return ['customer'];
    }
  }

  // ============================================================
  // 📦 To JSON
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'company_id': companyId,
      'party_type': partyType,
      'roles': roles,
      'entity_kind': entityKind,
      'parent_party_id': parentPartyId,
      'contact_type': contactType,
      'website': website,
      'code': code,
      'first_name': firstName,
      'last_name': lastName,
      'full_name': fullName,
      'email': email,
      'phone': phone,
      'mobile': mobile,
      'national_id': nationalId,
      'passport_number': passportNumber,
      'gender': gender,
      'birth_date': birthDate?.toIso8601String(),
      'nationality': nationality,
      'marital_status': maritalStatus,
      'company_name': companyName,
      'tax_number': taxNumber,
      'vat_number': vatNumber,
      'commercial_register': commercialRegister,
      'employee_id': employeeId,
      'customer_id': customerId,
      'supplier_id': supplierId,
      'user_id': userId,
      'customer_account_id': customerAccountId,
      'supplier_account_id': supplierAccountId,
      'employee_account_id': employeeAccountId,
      'address': address,
      'city': city,
      'country': country,
      'postal_code': postalCode,
      'credit_limit': creditLimit,
      'credit_days': creditDays,
      // 💰 دعم العملات
      if (preferredCurrencyCode != null)
        'preferred_currency_code': preferredCurrencyCode,
      if (creditLimitInBaseCurrency != null)
        'credit_limit_base_currency': creditLimitInBaseCurrency,
      'is_active': isActive,
      'notes': notes,
      'created_by': createdBy,
      'updated_by': updatedBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  // ============================================================
  // 📝 نسخة معدلة (Copy With)
  // ============================================================

  PartyModel copyWith({
    String? id,
    String? companyId,
    String? partyType,
    List<String>? roles,
    String? entityKind,
    String? parentPartyId,
    String? contactType,
    String? website,
    String? code,
    String? firstName,
    String? lastName,
    String? fullName,
    String? email,
    String? phone,
    String? mobile,
    String? nationalId,
    String? passportNumber,
    String? gender,
    DateTime? birthDate,
    String? nationality,
    String? maritalStatus,
    String? companyName,
    String? taxNumber,
    String? vatNumber,
    String? commercialRegister,
    String? employeeId,
    String? customerId,
    String? supplierId,
    String? userId,
    String? customerAccountId,
    String? supplierAccountId,
    String? employeeAccountId,
    String? address,
    String? city,
    String? country,
    String? postalCode,
    double? creditLimit,
    int? creditDays,
    // 💰 دعم العملات
    String? preferredCurrencyCode,
    double? creditLimitInBaseCurrency,
    // 💰 الرصيد
    double? balance, // ✅ إضافة
    bool? isActive,
    String? notes,
    String? createdBy,
    String? updatedBy,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PartyModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      partyType: partyType ?? this.partyType,
      roles: roles ?? this.roles,
      entityKind: entityKind ?? this.entityKind,
      parentPartyId: parentPartyId ?? this.parentPartyId,
      contactType: contactType ?? this.contactType,
      website: website ?? this.website,
      code: code ?? this.code,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      mobile: mobile ?? this.mobile,
      nationalId: nationalId ?? this.nationalId,
      passportNumber: passportNumber ?? this.passportNumber,
      gender: gender ?? this.gender,
      birthDate: birthDate ?? this.birthDate,
      nationality: nationality ?? this.nationality,
      maritalStatus: maritalStatus ?? this.maritalStatus,
      companyName: companyName ?? this.companyName,
      taxNumber: taxNumber ?? this.taxNumber,
      vatNumber: vatNumber ?? this.vatNumber,
      commercialRegister: commercialRegister ?? this.commercialRegister,
      employeeId: employeeId ?? this.employeeId,
      customerId: customerId ?? this.customerId,
      supplierId: supplierId ?? this.supplierId,
      userId: userId ?? this.userId,
      customerAccountId: customerAccountId ?? this.customerAccountId,
      supplierAccountId: supplierAccountId ?? this.supplierAccountId,
      employeeAccountId: employeeAccountId ?? this.employeeAccountId,
      address: address ?? this.address,
      city: city ?? this.city,
      country: country ?? this.country,
      postalCode: postalCode ?? this.postalCode,
      creditLimit: creditLimit ?? this.creditLimit,
      creditDays: creditDays ?? this.creditDays,
      preferredCurrencyCode:
          preferredCurrencyCode ?? this.preferredCurrencyCode,
      creditLimitInBaseCurrency:
          creditLimitInBaseCurrency ?? this.creditLimitInBaseCurrency,
      balance: balance ?? this.balance, // ✅ إضافة
      isActive: isActive ?? this.isActive,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'code': code,
      'displayName': displayName,
      'fullName': fullName,
      'companyName': companyName,
      'entityKind': entityKind,
      'parentPartyId': parentPartyId,
      'contactType': contactType,
      'website': website,
      'type': typeDisplayAr,
      'typeIcon': typeIcon.codePoint,
      'typeColor': typeColor.toARGB32(),
      'isCustomer': isCustomer,
      'isSupplier': isSupplier,
      'isEmployee': isEmployee,
      'isMultiRole': isMultiRole,
      'roles': rolesDisplayAr,
      'phone': phone,
      'mobile': mobile,
      'email': email,
      'address': fullAddress,
      'preferredCurrency': preferredCurrency,
      'hasPreferredCurrency': hasPreferredCurrency,
      // 💰 الرصيد
      'balance': balance,
      'hasBalance': hasBalance,
      'balanceDisplay': balanceDisplay,
      'balanceDisplayWithCurrency': balanceDisplayWithCurrency,
      'balanceDisplayWithStatus': balanceDisplayWithStatus,
      'balanceColor': balanceColor.toARGB32(),
      'balanceIcon': balanceIcon.codePoint,
      'balanceStatusText': balanceStatusText,
      'isDebitBalance': isDebitBalance,
      'isCreditBalance': isCreditBalance,
      // الحد الائتماني
      'creditLimit': creditLimit,
      'creditDays': creditDays,
      // الحالة
      'isActive': isActive,
      'notes': notes,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  // ============================================================
  // 🧹 Overrides
  // ============================================================

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PartyModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'PartyModel('
        'id: $id, '
        'code: $code, '
        'displayName: $displayName, '
        'roles: $roles, '
        'preferredCurrency: $preferredCurrency, '
        'balance: $balance)';
  }
}

// ============================================================
// 📦 PartyModelListExtension - إضافات على قوائم الجهات
// ============================================================

extension PartyModelListExtension on List<PartyModel> {
  // ============================================================
  // 🔍 فلاتر
  // ============================================================

  /// فلتر العملاء فقط
  List<PartyModel> get customers => where((p) => p.isCustomer).toList();

  /// فلتر الموردين فقط
  List<PartyModel> get suppliers => where((p) => p.isSupplier).toList();

  /// فلتر الموظفين فقط
  List<PartyModel> get employees => where((p) => p.isEmployee).toList();

  /// فلتر الجهات النشطة
  List<PartyModel> get active => where((p) => p.isActive).toList();

  /// فلتر الجهات غير النشطة
  List<PartyModel> get inactive => where((p) => !p.isActive).toList();

  /// فلتر الجهات التي لها رصيد
  List<PartyModel> get withBalance => where((p) => p.hasBalance).toList();

  /// فلتر الجهات التي ليس لها رصيد
  List<PartyModel> get withoutBalance => where((p) => !p.hasBalance).toList();

  /// فلتر الجهات المدينة (عليها مستحقات)
  List<PartyModel> get debitBalance => where((p) => p.isDebitBalance).toList();

  /// فلتر الجهات الدائنة (لها مستحقات)
  List<PartyModel> get creditBalance =>
      where((p) => p.isCreditBalance).toList();

  // ============================================================
  // 📊 إحصائيات
  // ============================================================

  /// إجمالي أرصدة العملاء
  double get totalCustomersBalance =>
      customers.fold(0, (sum, p) => sum + (p.balance ?? 0));

  /// إجمالي أرصدة الموردين
  double get totalSuppliersBalance =>
      suppliers.fold(0, (sum, p) => sum + (p.balance ?? 0));

  /// إجمالي أرصدة الموظفين
  double get totalEmployeesBalance =>
      employees.fold(0, (sum, p) => sum + (p.balance ?? 0));

  /// إجمالي أرصدة جميع الجهات
  double get totalBalance => fold(0, (sum, p) => sum + (p.balance ?? 0));

  /// متوسط الرصيد
  double get averageBalance => isEmpty ? 0 : totalBalance / length;

  /// أعلى رصيد
  double get maxBalance =>
      isEmpty ? 0 : map((p) => p.balance ?? 0).reduce((a, b) => a > b ? a : b);

  /// أقل رصيد
  double get minBalance =>
      isEmpty ? 0 : map((p) => p.balance ?? 0).reduce((a, b) => a < b ? a : b);

  // ============================================================
  // 📊 تجميع حسب النوع
  // ============================================================

  /// تجميع الجهات حسب النوع
  Map<String, List<PartyModel>> get groupByType {
    final result = <String, List<PartyModel>>{};
    for (final party in this) {
      final type = party.partyType;
      result.putIfAbsent(type, () => []).add(party);
    }
    return result;
  }

  /// تجميع الجهات حسب الحالة
  Map<bool, List<PartyModel>> get groupByActive {
    final result = <bool, List<PartyModel>>{};
    for (final party in this) {
      final isActive = party.isActive;
      result.putIfAbsent(isActive, () => []).add(party);
    }
    return result;
  }

  // ============================================================
  // 🔍 بحث
  // ============================================================

  /// بحث في الأسماء والرموز
  List<PartyModel> search(String query) {
    if (query.isEmpty) return this;
    final q = query.toLowerCase().trim();
    return where((p) =>
        p.displayName.toLowerCase().contains(q) ||
        p.code.toLowerCase().contains(q) ||
        (p.phone?.toLowerCase().contains(q) ?? false) ||
        (p.email?.toLowerCase().contains(q) ?? false) ||
        (p.companyName?.toLowerCase().contains(q) ?? false) ||
        (p.fullName.toLowerCase().contains(q))).toList();
  }

  // ============================================================
  // 📊 ترتيب
  // ============================================================

  /// ترتيب حسب الاسم
  List<PartyModel> sortedByName({bool ascending = true}) {
    final list = toList();
    list.sort((a, b) => ascending
        ? a.displayName.compareTo(b.displayName)
        : b.displayName.compareTo(a.displayName));
    return list;
  }

  /// ترتيب حسب الرصيد
  List<PartyModel> sortedByBalance({bool ascending = true}) {
    final list = toList();
    list.sort((a, b) {
      final aBal = a.balance ?? 0;
      final bBal = b.balance ?? 0;
      return ascending ? aBal.compareTo(bBal) : bBal.compareTo(aBal);
    });
    return list;
  }

  /// ترتيب حسب الكود
  List<PartyModel> sortedByCode({bool ascending = true}) {
    final list = toList();
    list.sort((a, b) =>
        ascending ? a.code.compareTo(b.code) : b.code.compareTo(a.code));
    return list;
  }
}
