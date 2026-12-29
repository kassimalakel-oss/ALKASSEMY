// lib/services/cost_center_service.dart
// ============================================================
// 📊 خدمة إدارة مراكز التكلفة - النسخة المُصلحة
// ============================================================

import 'package:flutter/foundation.dart';
import '../data/offline/offline_cache_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../config/default_entity_codes.dart';
import '../models/cost_center_model.dart';

import 'package:easy_localization/easy_localization.dart';

class CostCenterService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 📋 جلب مراكز التكلفة
  // ============================================================

  /// جلب جميع مراكز التكلفة لشركة
  Future<List<CostCenterModel>> getCostCenters(
    String companyId, {
    String? branchId,
    bool includeInactive = false,
  }) async {
    final cache = OfflineCacheRepository();
    final scope = branchId ?? '';
    final entityType = includeInactive
        ? 'all_cost_centers'
        : 'active_cost_centers';
    try {
      var query = _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            parent:parent_cost_center_id(id, name, name_ar),
            period:period_id(id, period_name)
          ''')
          .eq('company_id', companyId)
          .eq('is_deleted', false);
      if (!includeInactive) query = query.eq('is_active', true);
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      final response = await query
          .order('code')
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isNotEmpty) {
        await cache.replaceScope(
          companyId: companyId,
          branchId: scope,
          entityType: entityType,
          records: rows.map(
            (row) => OfflineCacheRecord(
              companyId: companyId,
              branchId: scope,
              entityType: entityType,
              entityId: row['id'].toString(),
              payload: row,
              fetchedAt: DateTime.now().toUtc(),
            ),
          ),
        );
      }
      final effectiveRows = rows.isNotEmpty
          ? rows
          : (await cache.getAll(
              companyId: companyId,
              branchId: scope,
              entityType: entityType,
            )).map((record) => record.payload).toList();
      return effectiveRows.map(CostCenterModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost centers: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        branchId: scope,
        entityType: entityType,
      );
      return cached
          .map((record) => CostCenterModel.fromJson(record.payload))
          .toList();
    }
  }

  /// جلب مراكز التكلفة النشطة فقط
  Future<List<CostCenterModel>> getActiveCostCenters(
    String companyId, {
    String? branchId,
  }) async {
    return await getCostCenters(
      companyId,
      branchId: branchId,
      includeInactive: false,
    );
  }

  /// جلب مراكز التكلفة الرئيسية (بدون أب)
  Future<List<CostCenterModel>> getRootCostCenters(
    String companyId, {
    String? branchId,
  }) async {
    try {
      var query = _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            period:period_id(id, period_name)
          ''')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('is_deleted', false)
          .filter('parent_cost_center_id', 'is', null);

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }

      final response = await query.order('code');

      return response.map((json) => CostCenterModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting root cost centers: $e');
      return [];
    }
  }

  /// جلب مراكز التكلفة الفرعية لمركز معين
  Future<List<CostCenterModel>> getChildCostCenters(
    String parentId, {
    bool includeInactive = false,
  }) async {
    try {
      var query = _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            period:period_id(id, period_name)
          ''')
          .eq('parent_cost_center_id', parentId)
          .eq('is_deleted', false);

      if (!includeInactive) {
        query = query.eq('is_active', true);
      }

      final response = await query.order('code');

      return response.map((json) => CostCenterModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting child cost centers: $e');
      return [];
    }
  }

  /// جلب مركز تكلفة بالمعرف
  Future<CostCenterModel?> getCostCenterById(String id) async {
    final cache = OfflineCacheRepository();
    for (final entityType in ['active_cost_centers', 'all_cost_centers']) {
      final cached = await cache.getByEntityId(
        entityType: entityType,
        entityId: id,
      );
      if (cached != null) return CostCenterModel.fromJson(cached.payload);
    }
    try {
      final response = await _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            parent:parent_cost_center_id(id, name, name_ar),
            period:period_id(id, period_name)
          ''')
          .eq('id', id)
          .eq('is_deleted', false)
          .maybeSingle();

      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      await cache.put(OfflineCacheRecord(
        companyId: row['company_id'].toString(),
        branchId: row['branch_id']?.toString() ?? '',
        entityType: 'active_cost_centers',
        entityId: id,
        payload: row,
        fetchedAt: DateTime.now().toUtc(),
      ));
      return CostCenterModel.fromJson(row);
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost center by id: $e');
      return null;
    }
  }

  /// جلب مركز تكلفة بالكود
  Future<CostCenterModel?> getCostCenterByCode(
    String companyId,
    String code,
  ) async {
    try {
      final response = await _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            period:period_id(id, period_name)
          ''')
          .eq('company_id', companyId)
          .eq('code', code)
          .eq('is_deleted', false)
          .maybeSingle();

      if (response == null) return null;
      return CostCenterModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost center by code: $e');
      return null;
    }
  }

  /// جلب مراكز التكلفة حسب النوع
  Future<List<CostCenterModel>> getCostCentersByType(
    String companyId,
    String type, { // operational, project, department, service
    String? branchId,
  }) async {
    try {
      var query = _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            period:period_id(id, period_name)
          ''')
          .eq('company_id', companyId)
          .eq('cost_center_type', type)
          .eq('is_active', true)
          .eq('is_deleted', false);

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }

      final response = await query.order('code');

      return response.map((json) => CostCenterModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost centers by type: $e');
      return [];
    }
  }

  /// جلب مراكز التكلفة حسب الفترة
  Future<List<CostCenterModel>> getCostCentersByPeriod(
    String companyId,
    String periodId, {
    String? branchId,
  }) async {
    try {
      var query = _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            period:period_id(id, period_name)
          ''')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .eq('is_active', true)
          .eq('is_deleted', false);

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }

      final response = await query.order('code');

      return response.map((json) => CostCenterModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost centers by period: $e');
      return [];
    }
  }

  // ============================================================
  // 🆕 إنشاء مركز تكلفة
  // ============================================================

  Future<CostCenterModel?> createCostCenter({
    required String companyId,
    required String code,
    required String name,
    String? nameAr,
    String? description,
    String? parentCostCenterId,
    String? branchId,
    String? managerId,
    String? costCenterType,
    double budget = 0,
    String? periodId,
    String? createdBy,
  }) async {
    try {
      final existing = await getCostCenterByCode(companyId, code);
      if (existing != null) {
        throw Exception('tr_local_b2d9e8'.tr());
      }

      final data = {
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
        'spent_amount': 0,
        'remaining_budget': budget,
        if (periodId != null) 'period_id': periodId,
        'is_active': true,
        'is_deleted': false,
        'created_by': createdBy,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final response = await _supabase.from('cost_centers').insert(data).select(
        '''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            parent:parent_cost_center_id(id, name, name_ar),
            period:period_id(id, period_name)
          ''',
      ).single();

      if (kDebugMode) print('✅ Cost center created: $code - $name');
      return CostCenterModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error creating cost center: $e');
      return null;
    }
  }

  // ============================================================
  // 🔄 تحديث مركز تكلفة
  // ============================================================

  Future<CostCenterModel?> updateCostCenter(
    String id,
    Map<String, dynamic> data,
  ) async {
    try {
      data['updated_at'] = DateTime.now().toIso8601String();

      if (data.containsKey('budget')) {
        final center = await getCostCenterById(id);
        if (center != null) {
          final newBudget = (data['budget'] as num).toDouble();
          data['remaining_budget'] = newBudget - center.spentAmount;
        }
      }

      final response = await _supabase
          .from('cost_centers')
          .update(data)
          .eq('id', id)
          .eq('is_deleted', false)
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            parent:parent_cost_center_id(id, name, name_ar),
            period:period_id(id, period_name)
          ''')
          .single();

      if (kDebugMode) print('✅ Cost center updated: $id');
      return CostCenterModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error updating cost center: $e');
      return null;
    }
  }

  /// تحديث المبلغ المنفق لمركز تكلفة
  Future<bool> updateSpentAmount(String id, double additionalAmount) async {
    try {
      final center = await getCostCenterById(id);
      if (center == null) return false;

      final newSpent = center.spentAmount + additionalAmount;
      final newRemaining = center.budget - newSpent;

      await _supabase
          .from('cost_centers')
          .update({
            'spent_amount': newSpent,
            'remaining_budget': newRemaining,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id);

      if (kDebugMode) print('✅ Spent amount updated for cost center: $id');
      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error updating spent amount: $e');
      return false;
    }
  }

  // ============================================================
  // 🗑️ حذف مركز تكلفة (حذف منطقي)
  // ============================================================

  Future<bool> deleteCostCenter(String id, {String? deletedBy}) async {
    try {
      final children = await getChildCostCenters(id);
      if (children.isNotEmpty) {
        throw Exception('tr_local_002410'.tr());
      }

      await _supabase
          .from('cost_centers')
          .update({
            'is_deleted': true,
            'is_active': false,
            'deleted_at': DateTime.now().toIso8601String(),
            'deleted_by': deletedBy,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id);

      if (kDebugMode) print('✅ Cost center deleted: $id');
      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error deleting cost center: $e');
      return false;
    }
  }

  // ============================================================
  // 📊 إحصائيات مراكز التكلفة
  // ============================================================

  Future<Map<String, dynamic>> getCostCenterStats(
    String companyId, {
    String? branchId,
  }) async {
    try {
      final centers = await getCostCenters(companyId, branchId: branchId);

      int total = centers.length;
      int active = centers.where((c) => c.isActive).length;
      int withBudget = centers.where((c) => c.budget > 0).length;
      int overBudget = centers.where((c) => c.isOverBudget).length;

      double totalBudget = centers.fold(0.0, (sum, c) => sum + c.budget);
      double totalSpent = centers.fold(0.0, (sum, c) => sum + c.spentAmount);
      double totalRemaining = centers.fold(
        0.0,
        (sum, c) => sum + c.remainingBudget,
      );

      final Map<String, int> typeCount = {};
      final Map<String, double> typeBudget = {};
      final Map<String, double> typeSpent = {};

      for (var center in centers) {
        final type = center.costCenterType ?? 'unknown';
        typeCount[type] = (typeCount[type] ?? 0) + 1;
        typeBudget[type] = (typeBudget[type] ?? 0) + center.budget;
        typeSpent[type] = (typeSpent[type] ?? 0) + center.spentAmount;
      }

      final Map<String, int> branchCount = {};
      final Map<String, double> branchBudget = {};

      for (var center in centers) {
        final branchId = center.branchId ?? 'unknown';
        branchCount[branchId] = (branchCount[branchId] ?? 0) + 1;
        branchBudget[branchId] = (branchBudget[branchId] ?? 0) + center.budget;
      }

      return {
        'total': total,
        'active': active,
        'withBudget': withBudget,
        'overBudget': overBudget,
        'totalBudget': totalBudget,
        'totalSpent': totalSpent,
        'totalRemaining': totalRemaining,
        'utilizationPercentage': totalBudget > 0
            ? (totalSpent / totalBudget * 100)
            : 0,
        'typeCount': typeCount,
        'typeBudget': typeBudget,
        'typeSpent': typeSpent,
        'branchCount': branchCount,
        'branchBudget': branchBudget,
        'centers': centers,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost center stats: $e');
      return {
        'total': 0,
        'active': 0,
        'withBudget': 0,
        'overBudget': 0,
        'totalBudget': 0,
        'totalSpent': 0,
        'totalRemaining': 0,
        'utilizationPercentage': 0,
        'typeCount': {},
        'typeBudget': {},
        'typeSpent': {},
        'branchCount': {},
        'branchBudget': {},
        'centers': [],
      };
    }
  }

  // ============================================================
  // 🌳 بناء الهيكل الهرمي
  // ============================================================

  Future<List<Map<String, dynamic>>> buildCostCenterTree(
    String companyId, {
    String? branchId,
  }) async {
    try {
      final centers = await getCostCenters(companyId, branchId: branchId);
      final Map<String, Map<String, dynamic>> nodeMap = {};
      final List<Map<String, dynamic>> roots = [];

      for (var center in centers) {
        if (center.id != null) {
          nodeMap[center.id!] = {
            'center': center,
            'children': <Map<String, dynamic>>[],
          };
        }
      }

      for (var center in centers) {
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
    } catch (e) {
      if (kDebugMode) print('❌ Error building cost center tree: $e');
      return [];
    }
  }

  /// الحصول على مسار مركز التكلفة (من الجذر إلى المركز)
  Future<List<CostCenterModel>> getCostCenterPath(String centerId) async {
    final path = <CostCenterModel>[];
    String? currentId = centerId;

    try {
      while (currentId != null) {
        final center = await getCostCenterById(currentId);
        if (center == null) break;
        path.insert(0, center);
        currentId = center.parentCostCenterId;
      }
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost center path: $e');
    }

    return path;
  }

  // ============================================================
  // 🔍 البحث عن مراكز التكلفة
  // ============================================================

  Future<List<CostCenterModel>> searchCostCenters(
    String companyId,
    String query, {
    String? branchId,
  }) async {
    try {
      var searchQuery = _supabase
          .from('cost_centers')
          .select('''
            *,
            branch:branch_id(id, name, name_ar),
            manager:manager_id(id, first_name, last_name, code, email, job_title),
            period:period_id(id, period_name)
          ''')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('is_deleted', false);

      if (branchId != null && branchId.isNotEmpty) {
        searchQuery = searchQuery.eq('branch_id', branchId);
      }

      final response = await searchQuery
          .or('code.ilike.%$query%,name.ilike.%$query%,name_ar.ilike.%$query%')
          .order('code')
          .limit(20);

      return response.map((json) => CostCenterModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error searching cost centers: $e');
      return [];
    }
  }

  // ============================================================
  // 📈 تقارير مراكز التكلفة
  // ============================================================

  Future<List<Map<String, dynamic>>> getBudgetUtilizationReport(
    String companyId, {
    String? branchId,
    double? minUtilization,
    double? maxUtilization,
  }) async {
    try {
      final centers = await getCostCenters(companyId, branchId: branchId);
      final report = <Map<String, dynamic>>[];

      for (var center in centers) {
        if (center.budget <= 0) continue;

        final utilization = center.budgetUtilization;

        if (minUtilization != null && utilization < minUtilization) continue;
        if (maxUtilization != null && utilization > maxUtilization) continue;

        report.add({
          'id': center.id,
          'code': center.code,
          'name': center.displayName,
          'branch': center.branchName ?? 'not_specified'.tr(),
          'budget': center.budget,
          'spent': center.spentAmount,
          'remaining': center.remainingBudget,
          'utilization': utilization,
          'status': center.budgetUtilizationStatus,
          'type': center.costCenterTypeName,
        });
      }

      report.sort(
        (a, b) =>
            (b['utilization'] as double).compareTo(a['utilization'] as double),
      );

      return report;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting budget utilization report: $e');
      return [];
    }
  }

  /// تقرير ملخص مراكز التكلفة حسب النوع
  Future<Map<String, dynamic>> getCostCenterTypeSummary(
    String companyId, {
    String? branchId,
  }) async {
    try {
      final centers = await getCostCenters(companyId, branchId: branchId);
      final summary = <String, Map<String, dynamic>>{};

      for (var center in centers) {
        final type = center.costCenterType ?? 'unknown';
        if (!summary.containsKey(type)) {
          summary[type] = {
            'type': type,
            'name': center.costCenterTypeName,
            'count': 0,
            'totalBudget': 0.0,
            'totalSpent': 0.0,
            'totalRemaining': 0.0,
            'centers': <CostCenterModel>[],
          };
        }

        final data = summary[type]!;
        data['count'] = data['count'] + 1;
        data['totalBudget'] = data['totalBudget'] + center.budget;
        data['totalSpent'] = data['totalSpent'] + center.spentAmount;
        data['totalRemaining'] =
            data['totalRemaining'] + center.remainingBudget;
        (data['centers'] as List<CostCenterModel>).add(center);
      }

      return summary;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting cost center type summary: $e');
      return {};
    }
  }

  // ============================================================
  // 🆕 إنشاء مركز تكلفة افتراضي للشركة
  // ✅ استخدام الكود الرسمي CC-001
  // ============================================================

  /// إنشاء مركز تكلفة افتراضي للشركة
  Future<CostCenterModel?> createDefaultCostCenter(String companyId) async {
    try {
      // ✅ استخدام الكود الرسمي من DefaultEntityCodes
      final existing = await getCostCenterByCode(
        companyId,
        DefaultEntityCodes.costCenter,
      );

      if (existing != null) {
        return existing; // موجود بالفعل
      }

      return await createCostCenter(
        companyId: companyId,
        code: DefaultEntityCodes.costCenter, // ✅ CC-001
        name: 'tr_local_a1f075'.tr(),
        nameAr: 'tr_local_a1f075'.tr(),
        description: 'tr_local_100234'.tr(),
        costCenterType: 'general',
        budget: 0,
        createdBy: 'system',
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error creating default cost center: $e');
      return null;
    }
  }

  /// ✅ التحقق من وجود مركز التكلفة الافتراضي
  Future<bool> hasDefaultCostCenter(String companyId) async {
    final center = await getCostCenterByCode(
      companyId,
      DefaultEntityCodes.costCenter,
    );
    return center != null;
  }

  /// ✅ جلب مركز التكلفة الافتراضي باستخدام الكود الرسمي
  Future<CostCenterModel?> getDefaultCostCenterByCode(String companyId) async {
    return await getCostCenterByCode(companyId, DefaultEntityCodes.costCenter);
  }
}
