// lib/models/user_model.dart
import 'role_model.dart';
import 'branch_model.dart';
import 'cash_box_model.dart';
import 'cost_center_model.dart';
import 'fiscal_period_model.dart';

import 'package:easy_localization/easy_localization.dart';
class UserProfileModel {
  final String id;
  final String fullName;
  final String email;
  final String? phone;
  final String? role;
  final String? roleId;
  final String? companyId;
  final bool isActive;
  final bool isVerified;
  final String? avatarUrl;
  final String? jobTitle;
  final String? department;
  final DateTime? lastLoginAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final RoleModel? roleDetails;

  // ✅ إضافة userType
  final String? userType; // 'owner', 'user', 'super_admin'

  // ✅ الفروع
  final List<BranchModel>? assignedBranches;
  final String? currentBranchId;
  final BranchModel? currentBranch;

  // 🆕 الصناديق
  final List<CashBoxModel>? assignedCashBoxes;
  final String? currentCashBoxId;
  final CashBoxModel? currentCashBox;

  // 🆕 مراكز التكلفة
  final List<CostCenterModel>? assignedCostCenters;
  final String? currentCostCenterId;
  final CostCenterModel? currentCostCenter;

  // 🆕 الفترات المالية
  final List<FiscalPeriodModel>? assignedPeriods;
  final String? currentPeriodId;
  final FiscalPeriodModel? currentPeriod;

  // 🆕 الإعدادات الافتراضية
  final String? defaultBranchId;
  final String? defaultCashBoxId;
  final String? defaultCostCenterId;
  final String? defaultPeriodId;

  UserProfileModel({
    required this.id,
    required this.fullName,
    required this.email,
    this.phone,
    this.role,
    this.roleId,
    this.companyId,
    this.isActive = true,
    this.isVerified = false,
    this.avatarUrl,
    this.jobTitle,
    this.department,
    this.lastLoginAt,
    required this.createdAt,
    required this.updatedAt,
    this.roleDetails,
    this.userType, // ✅ إضافة userType
    // ✅ الفروع
    this.assignedBranches,
    this.currentBranchId,
    this.currentBranch,
    // 🆕 الصناديق
    this.assignedCashBoxes,
    this.currentCashBoxId,
    this.currentCashBox,
    // 🆕 مراكز التكلفة
    this.assignedCostCenters,
    this.currentCostCenterId,
    this.currentCostCenter,
    // 🆕 الفترات
    this.assignedPeriods,
    this.currentPeriodId,
    this.currentPeriod,
    // 🆕 الإعدادات الافتراضية
    this.defaultBranchId,
    this.defaultCashBoxId,
    this.defaultCostCenterId,
    this.defaultPeriodId,
  });

  // ============================================================
  // 📥 من JSON
  // ============================================================

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    // ✅ معالجة الفروع
    List<BranchModel>? parsedBranches;
    if (json['assigned_branches'] != null &&
        json['assigned_branches'] is List) {
      parsedBranches = (json['assigned_branches'] as List)
          .map((branchJson) => BranchModel.fromJson(branchJson))
          .toList();
    }

    BranchModel? parsedCurrentBranch;
    if (json['current_branch'] != null) {
      parsedCurrentBranch = BranchModel.fromJson(json['current_branch']);
    }

    // 🆕 معالجة الصناديق
    List<CashBoxModel>? parsedCashBoxes;
    if (json['assigned_cash_boxes'] != null &&
        json['assigned_cash_boxes'] is List) {
      parsedCashBoxes = (json['assigned_cash_boxes'] as List)
          .map((cashBoxJson) => CashBoxModel.fromJson(cashBoxJson))
          .toList();
    }

    CashBoxModel? parsedCurrentCashBox;
    if (json['current_cash_box'] != null) {
      parsedCurrentCashBox = CashBoxModel.fromJson(json['current_cash_box']);
    }

    // 🆕 معالجة مراكز التكلفة
    List<CostCenterModel>? parsedCostCenters;
    if (json['assigned_cost_centers'] != null &&
        json['assigned_cost_centers'] is List) {
      parsedCostCenters = (json['assigned_cost_centers'] as List)
          .map((ccJson) => CostCenterModel.fromJson(ccJson))
          .toList();
    }

    CostCenterModel? parsedCurrentCostCenter;
    if (json['current_cost_center'] != null) {
      parsedCurrentCostCenter =
          CostCenterModel.fromJson(json['current_cost_center']);
    }

    // 🆕 معالجة الفترات المالية
    List<FiscalPeriodModel>? parsedPeriods;
    if (json['assigned_periods'] != null && json['assigned_periods'] is List) {
      parsedPeriods = (json['assigned_periods'] as List)
          .map((periodJson) => FiscalPeriodModel.fromJson(periodJson))
          .toList();
    }

    FiscalPeriodModel? parsedCurrentPeriod;
    if (json['current_period'] != null) {
      parsedCurrentPeriod = FiscalPeriodModel.fromJson(json['current_period']);
    }

    return UserProfileModel(
      id: json['id'] ?? '',
      fullName: json['full_name'] ?? '',
      email: json['email'] ?? '',
      phone: json['phone'],
      role: json['role'],
      roleId: json['role_id'],
      companyId: json['company_id'],
      isActive: json['is_active'] ?? true,
      isVerified: json['is_verified'] ?? false,
      avatarUrl: json['avatar_url'],
      jobTitle: json['job_title'],
      department: json['department'],
      lastLoginAt: json['last_login_at'] != null
          ? DateTime.tryParse(json['last_login_at'])
          : null,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      roleDetails:
          json['roles'] != null ? RoleModel.fromJson(json['roles']) : null,
      // ✅ إضافة userType من JSON
      userType: json['user_type'] as String?,
      // ✅ الفروع
      assignedBranches: parsedBranches,
      currentBranchId: json['current_branch_id'],
      currentBranch: parsedCurrentBranch,
      // 🆕 الصناديق
      assignedCashBoxes: parsedCashBoxes,
      currentCashBoxId: json['current_cash_box_id'],
      currentCashBox: parsedCurrentCashBox,
      // 🆕 مراكز التكلفة
      assignedCostCenters: parsedCostCenters,
      currentCostCenterId: json['current_cost_center_id'],
      currentCostCenter: parsedCurrentCostCenter,
      // 🆕 الفترات
      assignedPeriods: parsedPeriods,
      currentPeriodId: json['current_period_id'],
      currentPeriod: parsedCurrentPeriod,
      // 🆕 الإعدادات الافتراضية
      defaultBranchId: json['default_branch_id'],
      defaultCashBoxId: json['default_cash_box_id'],
      defaultCostCenterId: json['default_cost_center_id'],
      defaultPeriodId: json['default_period_id'],
    );
  }

  // ============================================================
  // 📤 إلى JSON
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'full_name': fullName,
      'email': email,
      'phone': phone,
      'role': role,
      'role_id': roleId,
      'company_id': companyId,
      'is_active': isActive,
      'is_verified': isVerified,
      'avatar_url': avatarUrl,
      'job_title': jobTitle,
      'department': department,
      'last_login_at': lastLoginAt?.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
      'user_type': userType, // ✅ إضافة userType
      // ✅ الفروع
      'current_branch_id': currentBranchId,
      'default_branch_id': defaultBranchId,
      // 🆕 الصناديق
      'current_cash_box_id': currentCashBoxId,
      'default_cash_box_id': defaultCashBoxId,
      // 🆕 مراكز التكلفة
      'current_cost_center_id': currentCostCenterId,
      'default_cost_center_id': defaultCostCenterId,
      // 🆕 الفترات
      'current_period_id': currentPeriodId,
      'default_period_id': defaultPeriodId,
    };
  }

  // ============================================================
  // ✅ دوال مساعدة - الفروع
  // ============================================================

  bool get hasMultipleBranches => (assignedBranches?.length ?? 0) > 1;
  bool get hasSingleBranch => (assignedBranches?.length ?? 0) == 1;
  bool get hasAnyBranch => (assignedBranches?.length ?? 0) > 0;

  String get currentBranchName => currentBranch?.displayName ?? 'not_specified'.tr();
  String? get safeCurrentBranchId => currentBranchId ?? currentBranch?.id;
  String? get safeDefaultBranchId => defaultBranchId ?? safeCurrentBranchId;

  bool hasBranch(String branchId) {
    return assignedBranches?.any((b) => b.id == branchId) ?? false;
  }

  BranchModel? get defaultBranch {
    if (assignedBranches == null || assignedBranches!.isEmpty) return null;
    if (defaultBranchId != null) {
      try {
        return assignedBranches!.firstWhere((b) => b.id == defaultBranchId);
      } catch (_) {}
    }
    final headquarters = assignedBranches!.firstWhere(
      (b) => b.isHeadquarters,
      orElse: () => assignedBranches!.first,
    );
    return headquarters;
  }

  // ============================================================
  // 🆕 دوال مساعدة - الصناديق
  // ============================================================

  bool get hasMultipleCashBoxes => (assignedCashBoxes?.length ?? 0) > 1;
  bool get hasSingleCashBox => (assignedCashBoxes?.length ?? 0) == 1;
  bool get hasAnyCashBox => (assignedCashBoxes?.length ?? 0) > 0;

  String get currentCashBoxName => currentCashBox?.displayName ?? 'not_specified'.tr();
  String? get safeCurrentCashBoxId => currentCashBoxId ?? currentCashBox?.id;
  String? get safeDefaultCashBoxId => defaultCashBoxId ?? safeCurrentCashBoxId;

  bool hasCashBox(String cashBoxId) {
    return assignedCashBoxes?.any((c) => c.id == cashBoxId) ?? false;
  }

  CashBoxModel? get defaultCashBox {
    if (assignedCashBoxes == null || assignedCashBoxes!.isEmpty) return null;
    if (defaultCashBoxId != null) {
      try {
        return assignedCashBoxes!.firstWhere((c) => c.id == defaultCashBoxId);
      } catch (_) {}
    }
    return assignedCashBoxes!.first;
  }

  // ============================================================
  // 🆕 دوال مساعدة - مراكز التكلفة
  // ============================================================

  bool get hasMultipleCostCenters => (assignedCostCenters?.length ?? 0) > 1;
  bool get hasSingleCostCenter => (assignedCostCenters?.length ?? 0) == 1;
  bool get hasAnyCostCenter => (assignedCostCenters?.length ?? 0) > 0;

  String get currentCostCenterName =>
      currentCostCenter?.displayName ?? 'not_specified'.tr();
  String? get safeCurrentCostCenterId =>
      currentCostCenterId ?? currentCostCenter?.id;
  String? get safeDefaultCostCenterId =>
      defaultCostCenterId ?? safeCurrentCostCenterId;

  bool hasCostCenter(String costCenterId) {
    return assignedCostCenters?.any((c) => c.id == costCenterId) ?? false;
  }

  CostCenterModel? get defaultCostCenter {
    if (assignedCostCenters == null || assignedCostCenters!.isEmpty) {
      return null;
    }
    if (defaultCostCenterId != null) {
      try {
        return assignedCostCenters!
            .firstWhere((c) => c.id == defaultCostCenterId);
      } catch (_) {}
    }
    return assignedCostCenters!.first;
  }

  // ============================================================
  // 🆕 دوال مساعدة - الفترات المالية
  // ============================================================

  bool get hasMultiplePeriods => (assignedPeriods?.length ?? 0) > 1;
  bool get hasSinglePeriod => (assignedPeriods?.length ?? 0) == 1;
  bool get hasAnyPeriod => (assignedPeriods?.length ?? 0) > 0;

  String get currentPeriodName => currentPeriod?.fullName ?? 'not_specified'.tr();
  String? get safeCurrentPeriodId => currentPeriodId ?? currentPeriod?.id;
  String? get safeDefaultPeriodId => defaultPeriodId ?? safeCurrentPeriodId;

  bool hasPeriod(String periodId) {
    return assignedPeriods?.any((p) => p.id == periodId) ?? false;
  }

  FiscalPeriodModel? get defaultPeriod {
    if (assignedPeriods == null || assignedPeriods!.isEmpty) return null;
    if (defaultPeriodId != null) {
      try {
        return assignedPeriods!.firstWhere((p) => p.id == defaultPeriodId);
      } catch (_) {}
    }
    final openPeriod = assignedPeriods!.firstWhere(
      (p) => p.isOpen,
      orElse: () => assignedPeriods!.first,
    );
    return openPeriod;
  }

  // ============================================================
  // 🆕 دوال مساعدة - userType
  // ============================================================

  bool get isOwner => userType == 'owner' || userType == 'super_admin';
  bool get isSuperAdmin => userType == 'super_admin';
  bool get isRegularUser => userType == 'user';

  // ============================================================
  // 🆕 الحصول على جميع القيم الافتراضية
  // ============================================================

  Map<String, String?> get defaultSettings {
    return {
      'branchId': safeDefaultBranchId,
      'cashBoxId': safeDefaultCashBoxId,
      'costCenterId': safeDefaultCostCenterId,
      'periodId': safeDefaultPeriodId,
    };
  }

  bool get hasCompleteDefaults {
    return safeDefaultBranchId != null &&
        safeDefaultBranchId!.isNotEmpty &&
        safeDefaultPeriodId != null &&
        safeDefaultPeriodId!.isNotEmpty;
  }

  List<String> get defaultErrors {
    final errors = <String>[];
    if (safeDefaultBranchId == null || safeDefaultBranchId!.isEmpty) {
      errors.add('tr_local_87b314'.tr());
    }
    if (safeDefaultCashBoxId == null || safeDefaultCashBoxId!.isEmpty) {
      errors.add('tr_local_e0d1ab'.tr());
    }
    if (safeDefaultPeriodId == null || safeDefaultPeriodId!.isEmpty) {
      errors.add('tr_local_da5098'.tr());
    }
    return errors;
  }

  // ============================================================
  // ✅ الدوال الموجودة سابقاً
  // ============================================================

  bool get isActiveUser => isActive && isVerified;
  String get displayName => fullName;

  bool get isAdmin => role == 'admin' || (roleDetails?.name == 'admin');
  bool get isAccountant =>
      role == 'accountant' || (roleDetails?.name == 'accountant');
  bool get isManager => role == 'manager' || (roleDetails?.name == 'manager');

  String get roleName {
    if (roleDetails != null) return roleDetails!.nameAr;
    switch (role) {
      case 'admin':
        return 'admin'.tr();
      case 'accountant':
        return 'accountant'.tr();
      case 'manager':
        return 'tr_local_bd4c63'.tr();
      case 'viewer':
        return 'tr_local_2a123e'.tr();
      default:
        return 'viewer'.tr();
    }
  }

  // ============================================================
  // 📝 نسخة مع تحديث الإعدادات
  // ============================================================

  UserProfileModel copyWith({
    String? id,
    String? fullName,
    String? email,
    String? phone,
    String? role,
    String? roleId,
    String? companyId,
    bool? isActive,
    bool? isVerified,
    String? avatarUrl,
    String? jobTitle,
    String? department,
    DateTime? lastLoginAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    RoleModel? roleDetails,
    String? userType, // ✅ إضافة userType
    // الفروع
    List<BranchModel>? assignedBranches,
    String? currentBranchId,
    BranchModel? currentBranch,
    // الصناديق
    List<CashBoxModel>? assignedCashBoxes,
    String? currentCashBoxId,
    CashBoxModel? currentCashBox,
    // مراكز التكلفة
    List<CostCenterModel>? assignedCostCenters,
    String? currentCostCenterId,
    CostCenterModel? currentCostCenter,
    // الفترات
    List<FiscalPeriodModel>? assignedPeriods,
    String? currentPeriodId,
    FiscalPeriodModel? currentPeriod,
    // الإعدادات الافتراضية
    String? defaultBranchId,
    String? defaultCashBoxId,
    String? defaultCostCenterId,
    String? defaultPeriodId,
  }) {
    return UserProfileModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      roleId: roleId ?? this.roleId,
      companyId: companyId ?? this.companyId,
      isActive: isActive ?? this.isActive,
      isVerified: isVerified ?? this.isVerified,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      jobTitle: jobTitle ?? this.jobTitle,
      department: department ?? this.department,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      roleDetails: roleDetails ?? this.roleDetails,
      userType: userType ?? this.userType, // ✅ إضافة userType
      // الفروع
      assignedBranches: assignedBranches ?? this.assignedBranches,
      currentBranchId: currentBranchId ?? this.currentBranchId,
      currentBranch: currentBranch ?? this.currentBranch,
      // الصناديق
      assignedCashBoxes: assignedCashBoxes ?? this.assignedCashBoxes,
      currentCashBoxId: currentCashBoxId ?? this.currentCashBoxId,
      currentCashBox: currentCashBox ?? this.currentCashBox,
      // مراكز التكلفة
      assignedCostCenters: assignedCostCenters ?? this.assignedCostCenters,
      currentCostCenterId: currentCostCenterId ?? this.currentCostCenterId,
      currentCostCenter: currentCostCenter ?? this.currentCostCenter,
      // الفترات
      assignedPeriods: assignedPeriods ?? this.assignedPeriods,
      currentPeriodId: currentPeriodId ?? this.currentPeriodId,
      currentPeriod: currentPeriod ?? this.currentPeriod,
      // الإعدادات الافتراضية
      defaultBranchId: defaultBranchId ?? this.defaultBranchId,
      defaultCashBoxId: defaultCashBoxId ?? this.defaultCashBoxId,
      defaultCostCenterId: defaultCostCenterId ?? this.defaultCostCenterId,
      defaultPeriodId: defaultPeriodId ?? this.defaultPeriodId,
    );
  }

  @override
  String toString() {
    return 'UserProfileModel(id: $id, fullName: $fullName, '
        'userType: $userType, '
        'currentBranch: ${currentBranch?.name ?? 'null'}, '
        'currentCashBox: ${currentCashBox?.name ?? 'null'}, '
        'defaultPeriod: ${defaultPeriod?.periodName ?? 'null'})';
  }
}

// ============================================================
// 📝 نماذج الطلبات
// ============================================================

class LoginRequest {
  final String email;
  final String password;

  LoginRequest({required this.email, required this.password});

  Map<String, dynamic> toJson() => {'email': email, 'password': password};
}

class RegisterRequest {
  final String email;
  final String password;
  final String fullName;
  final String companyName;
  final String? phone;

  RegisterRequest({
    required this.email,
    required this.password,
    required this.fullName,
    required this.companyName,
    this.phone,
  });

  Map<String, dynamic> toJson() {
    return {
      'email': email,
      'password': password,
      'full_name': fullName,
      'company_name': companyName,
      'phone': phone,
    };
  }
}
