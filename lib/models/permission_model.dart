// lib/models/permission_model.dart
class PermissionModel {
  final String id;
  final String module;
  final String action;
  final String name;
  final String nameAr;
  final String? description;
  final bool isActive;

  PermissionModel({
    required this.id,
    required this.module,
    required this.action,
    required this.name,
    required this.nameAr,
    this.description,
    this.isActive = true,
  });

  factory PermissionModel.fromJson(Map<String, dynamic> json) {
    return PermissionModel(
      id: json['id'],
      module: json['module'] ?? '',
      action: json['action'] ?? '',
      name: json['name'] ?? '',
      nameAr: json['name_ar'] ?? '',
      description: json['description'],
      isActive: json['is_active'] ?? true,
    );
  }

  String get displayName => nameAr.isNotEmpty ? nameAr : name;
  String get fullKey => '$module.$action';
}
