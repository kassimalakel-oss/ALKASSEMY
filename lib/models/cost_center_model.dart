// lib/models/cost_center_model.dart
// ============================================================
// 📊 نموذج مركز التكلفة (Cost Center) - النسخة المُكتملة
// ============================================================
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class CostCenterModel {
  final String? id;
  final String companyId;
  final String code;
  final String name;
  final String? nameAr;
  final String? description;
  final String? parentCostCenterId; // هيكل هرمي
  final String? branchId; // ربط بفرع محدد
  final String? managerId; // مدير المركز
  final String? costCenterType; // operational, project, department, service
  final double budget; // الميزانية المخصصة
  final double spentAmount; // المبلغ المنفق
  final double remainingBudget; // المتبقي من الميزانية
  final String? periodId; // الفترة المالية
  final bool isActive;
  final bool isDeleted;
  final DateTime? deletedAt;
  final String? deletedBy;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  // بيانات إضافية من العلاقات
  final String? branchName;
  final String? managerName;
  final String? parentCostCenterName;
  final String? periodName;

  CostCenterModel({
    this.id,
    required this.companyId,
    required this.code,
    required this.name,
    this.nameAr,
    this.description,
    this.parentCostCenterId,
    this.branchId,
    this.managerId,
    this.costCenterType,
    this.budget = 0,
    this.spentAmount = 0,
    this.remainingBudget = 0,
    this.periodId,
    this.isActive = true,
    this.isDeleted = false,
    this.deletedAt,
    this.deletedBy,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.branchName,
    this.managerName,
    this.parentCostCenterName,
    this.periodName,
  });

  // ============================================================
  // 🏷️ Getters
  // ============================================================

  String get displayName => nameAr?.isNotEmpty == true ? nameAr! : name;

  String get costCenterTypeName {
    switch (costCenterType) {
      case 'operational':
        return 'tr_local_dfd45d'.tr();
      case 'project':
        return 'tr_local_4c8482'.tr();
      case 'department':
        return 'tr_local_14a8ee'.tr();
      case 'service':
        return 'tr_local_7e27fd'.tr();
      default:
        return 'not_specified'.tr();
    }
  }

  /// ✅ لون نوع مركز التكلفة
  Color get costCenterTypeColor {
    switch (costCenterType) {
      case 'operational':
        return Colors.blue;
      case 'project':
        return Colors.green;
      case 'department':
        return Colors.orange;
      case 'service':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  bool get hasParent =>
      parentCostCenterId != null && parentCostCenterId!.isNotEmpty;
  bool get hasBranch => branchId != null && branchId!.isNotEmpty;
  bool get hasManager => managerId != null && managerId!.isNotEmpty;
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  bool get isOverBudget => spentAmount > budget;
  bool get hasRemainingBudget => remainingBudget > 0;

  double get budgetUtilization {
    if (budget <= 0) return 0;
    return (spentAmount / budget * 100).clamp(0, 100);
  }

  String get budgetUtilizationStatus {
    final utilization = budgetUtilization;
    if (utilization >= 90) return 'tr_local_746855'.tr();
    if (utilization >= 70) return 'tr_local_5db9cd'.tr();
    if (utilization >= 30) return 'tr_local_1d0205'.tr();
    return 'tr_local_ea4d57'.tr();
  }

  Color get budgetUtilizationColor {
    final utilization = budgetUtilization;
    if (utilization >= 90) return Colors.red;
    if (utilization >= 70) return Colors.orange;
    if (utilization >= 30) return Colors.green;
    return Colors.blue;
  }

  // ============================================================
  // 📥 fromJson / 📤 toJson
  // ============================================================

  factory CostCenterModel.fromJson(Map<String, dynamic> json) {
    return CostCenterModel(
      id: json['id'] as String?,
      companyId: json['company_id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      nameAr: json['name_ar'] as String?,
      description: json['description'] as String?,
      parentCostCenterId: json['parent_cost_center_id'] as String?,
      branchId: json['branch_id'] as String?,
      managerId: json['manager_id'] as String?,
      costCenterType: json['cost_center_type'] as String?,
      budget: (json['budget'] as num?)?.toDouble() ?? 0,
      spentAmount: (json['spent_amount'] as num?)?.toDouble() ?? 0,
      remainingBudget: (json['remaining_budget'] as num?)?.toDouble() ?? 0,
      periodId: json['period_id'] as String?,
      isActive: json['is_active'] ?? true,
      isDeleted: json['is_deleted'] ?? false,
      deletedAt: json['deleted_at'] != null
          ? DateTime.tryParse(json['deleted_at'])
          : null,
      deletedBy: json['deleted_by'] as String?,
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      branchName: json['branch_name'] as String?,
      managerName: json['manager_name'] as String?,
      parentCostCenterName: json['parent_cost_center_name'] as String?,
      periodName: json['period_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'company_id': companyId,
      'code': code,
      'name': name,
      if (nameAr != null) 'name_ar': nameAr,
      if (description != null) 'description': description,
      if (parentCostCenterId != null)
        'parent_cost_center_id': parentCostCenterId,
      if (branchId != null) 'branch_id': branchId,
      if (managerId != null) 'manager_id': managerId,
      if (costCenterType != null) 'cost_center_type': costCenterType,
      'budget': budget,
      'spent_amount': spentAmount,
      'remaining_budget': remainingBudget,
      if (periodId != null) 'period_id': periodId,
      'is_active': isActive,
      'is_deleted': isDeleted,
      if (deletedAt != null) 'deleted_at': deletedAt?.toIso8601String(),
      if (deletedBy != null) 'deleted_by': deletedBy,
      if (createdBy != null) 'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // ============================================================
  // 📋 نسخة معدلة
  // ============================================================

  CostCenterModel copyWith({
    String? id,
    String? companyId,
    String? code,
    String? name,
    String? nameAr,
    String? description,
    String? parentCostCenterId,
    String? branchId,
    String? managerId,
    String? costCenterType,
    double? budget,
    double? spentAmount,
    double? remainingBudget,
    String? periodId,
    bool? isActive,
    bool? isDeleted,
    DateTime? deletedAt,
    String? deletedBy,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? branchName,
    String? managerName,
    String? parentCostCenterName,
    String? periodName,
  }) {
    return CostCenterModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      code: code ?? this.code,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      description: description ?? this.description,
      parentCostCenterId: parentCostCenterId ?? this.parentCostCenterId,
      branchId: branchId ?? this.branchId,
      managerId: managerId ?? this.managerId,
      costCenterType: costCenterType ?? this.costCenterType,
      budget: budget ?? this.budget,
      spentAmount: spentAmount ?? this.spentAmount,
      remainingBudget: remainingBudget ?? this.remainingBudget,
      periodId: periodId ?? this.periodId,
      isActive: isActive ?? this.isActive,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      deletedBy: deletedBy ?? this.deletedBy,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      branchName: branchName ?? this.branchName,
      managerName: managerName ?? this.managerName,
      parentCostCenterName: parentCostCenterName ?? this.parentCostCenterName,
      periodName: periodName ?? this.periodName,
    );
  }

  // ============================================================
  // 📊 تحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'code': code,
      'name': displayName,
      'type': costCenterTypeName,
      'typeColor': costCenterTypeColor.toARGB32(),
      'branch': branchName ?? 'not_specified'.tr(),
      'manager': managerName ?? 'not_specified'.tr(),
      'parent': parentCostCenterName ?? 'tr_local_9d7155'.tr(),
      'budget': budget,
      'spent': spentAmount,
      'remaining': remainingBudget,
      'utilization': budgetUtilization,
      'utilizationStatus': budgetUtilizationStatus,
      'isActive': isActive,
      'hasParent': hasParent,
      'hasBranch': hasBranch,
      'hasManager': hasManager,
      'period': periodName ?? 'not_specified'.tr(),
    };
  }

  // ============================================================
  // ✅ مقارنة
  // ============================================================

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CostCenterModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'CostCenterModel(id: $id, code: $code, name: $displayName, type: $costCenterType)';
  }
}

// ============================================================
// 📊 نموذج ملخص مركز التكلفة
// ============================================================

class CostCenterSummaryModel {
  final String id;
  final String code;
  final String name;
  final String? branchName;
  final double budget;
  final double spentAmount;
  final double remainingBudget;
  final double utilizationPercentage;
  final int transactionCount;
  final DateTime? lastTransactionAt;
  final List<CostCenterModel>? children;

  CostCenterSummaryModel({
    required this.id,
    required this.code,
    required this.name,
    this.branchName,
    required this.budget,
    required this.spentAmount,
    required this.remainingBudget,
    required this.utilizationPercentage,
    this.transactionCount = 0,
    this.lastTransactionAt,
    this.children,
  });

  factory CostCenterSummaryModel.fromJson(Map<String, dynamic> json) {
    return CostCenterSummaryModel(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      name: json['name_ar'] as String? ?? json['name'] as String? ?? '',
      branchName: json['branch_name'] as String?,
      budget: (json['budget'] as num?)?.toDouble() ?? 0,
      spentAmount: (json['spent_amount'] as num?)?.toDouble() ?? 0,
      remainingBudget: (json['remaining_budget'] as num?)?.toDouble() ?? 0,
      utilizationPercentage:
          (json['utilization_percentage'] as num?)?.toDouble() ?? 0,
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      lastTransactionAt: json['last_transaction_at'] != null
          ? DateTime.tryParse(json['last_transaction_at'])
          : null,
      children: json['children'] != null
          ? (json['children'] as List)
              .map((c) => CostCenterModel.fromJson(c))
              .toList()
          : null,
    );
  }
}

// ============================================================
// 📦 قائمة مراكز التكلفة - فئة مساعدة
// ============================================================

class CostCenterList {
  final List<CostCenterModel> costCenters;

  CostCenterList(this.costCenters);

  // ============================================================
  // 📊 التصفية والبحث
  // ============================================================

  /// جلب مراكز التكلفة النشطة
  List<CostCenterModel> get activeCostCenters {
    return costCenters.where((c) => c.isActive).toList();
  }

  /// جلب مراكز التكلفة الرئيسية (بدون أب)
  List<CostCenterModel> get rootCostCenters {
    return costCenters.where((c) => !c.hasParent).toList();
  }

  /// جلب مراكز التكلفة حسب الفرع
  List<CostCenterModel> getByBranch(String branchId) {
    return costCenters.where((c) => c.branchId == branchId).toList();
  }

  /// جلب مراكز التكلفة حسب النوع
  List<CostCenterModel> getByType(String type) {
    return costCenters.where((c) => c.costCenterType == type).toList();
  }

  /// جلب مراكز التكلفة حسب الفترة
  List<CostCenterModel> getByPeriod(String periodId) {
    return costCenters.where((c) => c.periodId == periodId).toList();
  }

  /// جلب المراكز الفرعية لمركز معين
  List<CostCenterModel> getChildren(String parentId) {
    return costCenters.where((c) => c.parentCostCenterId == parentId).toList();
  }

  /// جلب مركز التكلفة حسب المعرف
  CostCenterModel? getById(String id) {
    try {
      return costCenters.firstWhere((c) => c.id == id);
    } catch (e) {
      return null;
    }
  }

  /// جلب مركز التكلفة حسب الكود
  CostCenterModel? getByCode(String code) {
    try {
      return costCenters.firstWhere((c) => c.code == code);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات
  // ============================================================

  int get totalCount => costCenters.length;
  int get activeCount => activeCostCenters.length;
  int get rootCount => rootCostCenters.length;

  double get totalBudget {
    return costCenters.fold(0, (sum, c) => sum + c.budget);
  }

  double get totalSpent {
    return costCenters.fold(0, (sum, c) => sum + c.spentAmount);
  }

  double get totalRemaining {
    return costCenters.fold(0, (sum, c) => sum + c.remainingBudget);
  }

  double get overallUtilization {
    if (totalBudget <= 0) return 0;
    return (totalSpent / totalBudget * 100).clamp(0, 100);
  }

  // ============================================================
  // 🏗️ بناء الهيكل الهرمي
  // ============================================================

  /// بناء شجرة مراكز التكلفة
  List<Map<String, dynamic>> buildTree() {
    final Map<String, Map<String, dynamic>> nodeMap = {};
    final List<Map<String, dynamic>> roots = [];

    // إنشاء العقد
    for (var center in costCenters) {
      if (center.id != null) {
        nodeMap[center.id!] = {
          'center': center,
          'children': <Map<String, dynamic>>[],
        };
      }
    }

    // بناء العلاقات
    for (var center in costCenters) {
      if (center.parentCostCenterId != null &&
          nodeMap.containsKey(center.parentCostCenterId)) {
        final parent = nodeMap[center.parentCostCenterId!];
        final childNode = nodeMap[center.id!];
        if (parent != null && childNode != null) {
          parent['children'].add(childNode);
        }
      } else {
        if (center.parentCostCenterId == null ||
            !nodeMap.containsKey(center.parentCostCenterId)) {
          final node = nodeMap[center.id!];
          if (node != null) {
            roots.add(node);
          }
        }
      }
    }

    return roots;
  }

  // ============================================================
  // 📥 من JSON
  // ============================================================

  factory CostCenterList.fromJson(List<Map<String, dynamic>> json) {
    final centers = json.map((j) => CostCenterModel.fromJson(j)).toList();
    return CostCenterList(centers);
  }

  // ============================================================
  // 📤 إلى JSON
  // ============================================================

  List<Map<String, dynamic>> toJson() {
    return costCenters.map((c) => c.toJson()).toList();
  }
}
