import 'package:easy_localization/easy_localization.dart';
// lib/models/warehouse_model.dart
// ============================================================
// 🔧 نسخة مُصحَّحة (تعديلان فقط):
// 1. copyWith: إمكانية تفريغ branchId (تحويل مخزن فرعي → عام)
// 2. تحويل دفاعي لـ is_default / is_active
// ============================================================
class WarehouseModel {
  final String? id;
  final String code;
  final String name;
  final String? address;
  final String? managerName;
  final String? phone;
  final String companyId;
  final bool isDefault;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  // ✅ الفرع الذي يتبعه هذا المخزن (null = مخزن عام)
  final String? branchId;

  WarehouseModel({
    this.id,
    required this.code,
    required this.name,
    this.address,
    this.managerName,
    this.phone,
    required this.companyId,
    this.isDefault = false,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.branchId,
  });

  // 🛡️ تحويل دفاعي: يقبل bool أو num (0/1) أو String
  static bool _asBool(dynamic v, bool fallback) {
    if (v == null) return fallback;
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == 'true' || v == '1';
    return fallback;
  }

  factory WarehouseModel.fromJson(Map<String, dynamic> json) {
    return WarehouseModel(
      id: json['id'],
      code: json['code'] ?? '',
      name: json['name'] ?? '',
      address: json['address'],
      managerName: json['manager_name'],
      phone: json['phone'],
      companyId: json['company_id'] ?? '',
      isDefault: _asBool(json['is_default'], false),
      isActive: _asBool(json['is_active'], true),
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      branchId: json['branch_id'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'name': name,
      'address': address,
      'manager_name': managerName,
      'phone': phone,
      'company_id': companyId,
      'is_default': isDefault,
      'is_active': isActive,
      'branch_id': branchId,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  /// 🔧 copyWith مع قدرة تفريغ branchId:
  /// مرّر clearBranchId: true لتحويل المخزن إلى عام (branchId = null)
  WarehouseModel copyWith({
    String? id,
    String? code,
    String? name,
    String? address,
    String? managerName,
    String? phone,
    String? companyId,
    bool? isDefault,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? branchId,
    bool clearBranchId = false, // 🆕
  }) {
    return WarehouseModel(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      address: address ?? this.address,
      managerName: managerName ?? this.managerName,
      phone: phone ?? this.phone,
      companyId: companyId ?? this.companyId,
      isDefault: isDefault ?? this.isDefault,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      branchId: clearBranchId ? null : (branchId ?? this.branchId),
    );
  }

  // ============================================================
  // ✅ الدوال المساعدة
  // ============================================================

  bool get isActiveWarehouse => isActive;
  String get displayName => name;
  String get displayCode => code;
  String get fullAddress => address ?? 'not_specified'.tr();
  String get manager => managerName ?? 'not_specified'.tr();

  bool isInBranch(String branchId) => this.branchId == branchId;
  bool get isGlobalWarehouse => branchId == null;
  bool get isBranchSpecific => branchId != null;

  @override
  String toString() =>
      'WarehouseModel(id: $id, code: $code, name: $name, branch: $branchId, default: $isDefault)';
}