// lib/models/company_model.dart
import 'company_settings_model.dart';

// ============================================================
// نموذج الشركة (Company) - مع إضافة owner_id
// ============================================================
class CompanyModel {
  final String? id;
  final String name;
  final String? taxNumber;
  final String? address;
  final String? phone;
  final String? email;
  final String? logoUrl;
  final String? ownerId; // ✅ ✅ ✅ أضف هذا الحقل - مالك الشركة
  final DateTime createdAt;
  final DateTime updatedAt;

  CompanyModel({
    this.id,
    required this.name,
    this.taxNumber,
    this.address,
    this.phone,
    this.email,
    this.logoUrl,
    this.ownerId, // ✅ أضف هذا
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  factory CompanyModel.fromJson(Map<String, dynamic> json) {
    return CompanyModel(
      id: json['id'],
      name: json['name'] ?? '',
      taxNumber: json['tax_number'],
      address: json['address'],
      phone: json['phone'],
      email: json['email'],
      logoUrl: json['logo_url'],
      ownerId: json['owner_id'], // ✅ أضف هذا
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'tax_number': taxNumber,
      'address': address,
      'phone': phone,
      'email': email,
      'logo_url': logoUrl,
      'owner_id': ownerId, // ✅ أضف هذا
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  CompanyModel copyWith({
    String? id,
    String? name,
    String? taxNumber,
    String? address,
    String? phone,
    String? email,
    String? logoUrl,
    String? ownerId, // ✅ أضف هذا
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CompanyModel(
      id: id ?? this.id,
      name: name ?? this.name,
      taxNumber: taxNumber ?? this.taxNumber,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      logoUrl: logoUrl ?? this.logoUrl,
      ownerId: ownerId ?? this.ownerId, // ✅ أضف هذا
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ✅ Getters مفيدة
  bool get hasOwner => ownerId != null && ownerId!.isNotEmpty;

  bool isOwner(String userId) => ownerId == userId;
}

// ============================================================
// نموذج الشركة مع إعداداتها (بدون تعديل)
// ============================================================
class CompanyWithSettingsModel {
  final CompanyModel company;
  final CompanySettingsModel? settings;

  CompanyWithSettingsModel({
    required this.company,
    this.settings,
  });

  factory CompanyWithSettingsModel.fromJson(Map<String, dynamic> json) {
    return CompanyWithSettingsModel(
      company: CompanyModel.fromJson(json),
      settings: json['settings'] != null
          ? CompanySettingsModel.fromJson(json['settings'])
          : null,
    );
  }

  String get fullAddress {
    final parts = <String>[];
    if (company.address != null && company.address!.isNotEmpty) {
      parts.add(company.address!);
    }
    if (settings?.address != null && settings!.address!.isNotEmpty) {
      parts.add(settings!.address!);
    }
    return parts.join(' - ');
  }

  String get fullPhone {
    final parts = <String>[];
    if (company.phone != null && company.phone!.isNotEmpty) {
      parts.add(company.phone!);
    }
    if (settings?.phone != null && settings!.phone!.isNotEmpty) {
      parts.add(settings!.phone!);
    }
    return parts.join(' / ');
  }

  String get fullEmail {
    final parts = <String>[];
    if (company.email != null && company.email!.isNotEmpty) {
      parts.add(company.email!);
    }
    if (settings?.email != null && settings!.email!.isNotEmpty) {
      parts.add(settings!.email!);
    }
    return parts.join(' / ');
  }
}
