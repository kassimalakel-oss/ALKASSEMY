// lib/models/role_model.dart
class RoleModel {
  final String? id;
  final String companyId;
  final String name;
  final String nameAr;
  final String? description;
  final bool isSystem;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  List<String> permissionIds;

  RoleModel({
    this.id,
    required this.companyId,
    required this.name,
    required this.nameAr,
    this.description,
    this.isSystem = false,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.permissionIds = const [],
  });

  factory RoleModel.fromJson(Map<String, dynamic> json) {
    return RoleModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      name: json['name'] ?? '',
      nameAr: json['name_ar'] ?? '',
      description: json['description'],
      isSystem: json['is_system'] ?? false,
      isActive: json['is_active'] ?? true,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      permissionIds: json['permissions'] != null
          ? List<String>.from(json['permissions'].map((p) => p['id']))
          : [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'name': name,
      'name_ar': nameAr,
      'description': description,
      'is_system': isSystem,
      'is_active': isActive,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  String get displayName => nameAr.isNotEmpty ? nameAr : name;
}
