// lib/services/branch_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/branch_model.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/user_model.dart'; // ✅ تغيير من user_profile_model إلى user_model

class BranchService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 📋 جلب الفروع
  // ============================================================

  /// جلب جميع الفروع لشركة معينة
  Future<List<BranchModel>> getBranches(String companyId) async {
    // OfflineCacheRepository scopes every row by the authenticated user and
    // company. The snapshot therefore contains only branches visible through
    // this user's RLS-filtered online query.
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('company_branches')
          .select()
          .eq('company_id', companyId)
          .order('is_headquarters', ascending: false)
          .order('code')
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isNotEmpty) {
        await cache.replaceScope(
          companyId: companyId,
          entityType: 'authorized_company_branches',
          records: rows.map((row) => OfflineCacheRecord(
            companyId: companyId,
            entityType: 'authorized_company_branches',
            entityId: row['id'].toString(),
            payload: row,
            fetchedAt: DateTime.now().toUtc(),
          )),
        );
      }
      final effectiveRows = rows.isNotEmpty
          ? rows
          : (await cache.getAll(
              companyId: companyId,
              entityType: 'authorized_company_branches',
            )).map((record) => record.payload).toList();
      return effectiveRows.map(BranchModel.fromJson).toList();
    } catch (e) {
      debugPrint('❌ Offline branch snapshot fallback: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: 'authorized_company_branches',
      );
      return cached.map((record) => BranchModel.fromJson(record.payload)).toList();
    }
  }

  /// جلب الفروع النشطة فقط
  Future<List<BranchModel>> getActiveBranches(String companyId) async {
    // Reuse the authorized, company-scoped snapshot so this lookup remains
    // available after a cold offline restart.
    final branches = await getBranches(companyId);
    return branches.where((branch) => branch.isActive).toList();
  }

  /// جلب المقر الرئيسي
  Future<BranchModel?> getHeadquarters(String companyId) async {
    try {
      final response = await _supabase
          .from('company_branches')
          .select()
          .eq('company_id', companyId)
          .eq('is_headquarters', true)
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) return null;
      return BranchModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ Error fetching headquarters: $e');
      return null;
    }
  }

  /// جلب فرع بالمعرف
  Future<BranchModel?> getBranchById(String id) async {
    final cache = OfflineCacheRepository();
    final cached = await cache.getByEntityId(
      entityType: 'authorized_company_branches',
      entityId: id,
    );
    if (cached != null) {
      return BranchModel.fromJson(cached.payload);
    }

    try {
      final response = await _supabase
          .from('company_branches')
          .select()
          .eq('id', id)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));

      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await cache.put(OfflineCacheRecord(
          companyId: companyId,
          entityType: 'authorized_company_branches',
          entityId: id,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return BranchModel.fromJson(row);
    } catch (e) {
      debugPrint('❌ Error fetching branch by id; no cached snapshot: $e');
      return null;
    }
  }

  /// اختصار لـ getBranchById
  Future<BranchModel?> getBranch(String id) async {
    return await getBranchById(id);
  }

  // ============================================================
  // ✏️ إنشاء وتحديث الفروع
  // ============================================================

  /// إنشاء فرع جديد
  Future<BranchModel?> createBranch(BranchModel branch) async {
    try {
      final branchId = await _supabase.rpc('create_company_branch_v1', params: {
        'p_company_id': branch.companyId,
        'p_branch_data': branch.toJson(),
      });
      if (branchId == null || branchId.toString().isEmpty) return null;
      return await getBranchById(branchId.toString());
    } catch (e) {
      debugPrint('❌ Error creating branch atomically: $e');
      return null;
    }
  }

  /// تحديث فرع
  Future<BranchModel?> updateBranch(
    String id,
    Map<String, dynamic> data,
  ) async {
    const allowedFields = {
      'name',
      'name_ar',
      'address',
      'city',
      'phone',
      'email',
      'manager_name',
      'is_headquarters',
      'is_active',
      'parent_branch_id',
      'branch_type',
      'tax_region_id',
      'tax_number',
      'currency_code',
      'timezone',
      'printer_ip',
      'cash_drawer_ip',
      'invoice_prefix',
      'settings',
    };
    final safeData = <String, dynamic>{
      for (final entry in data.entries)
        if (allowedFields.contains(entry.key)) entry.key: entry.value,
    };
    if (safeData.isEmpty) return null;

    try {
      final response = await _supabase
          .from('company_branches')
          .update({
            ...safeData,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id)
          .select()
          .maybeSingle();

      return response == null ? null : BranchModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ Error updating branch: $e');
      return null;
    }
  }

  /// حذف فرع (تعطيل فقط)
  Future<bool> deleteBranch(String id) async {
    try {
      final updated = await _supabase
          .from('company_branches')
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id)
          .select('id')
          .maybeSingle();
      return updated != null;
    } catch (e) {
      debugPrint('❌ Error deleting branch: $e');
      return false;
    }
  }

  // ============================================================
  // 📊 إحصائيات الفروع
  // ============================================================

  Future<Map<String, dynamic>> getBranchStats(String companyId) async {
    try {
      final branches = await getBranches(companyId);
      return {
        'total': branches.length,
        'active': branches.where((b) => b.isActive).length,
        'headquarters': branches.where((b) => b.isHeadquarters).length,
      };
    } catch (e) {
      return {'total': 0, 'active': 0, 'headquarters': 0};
    }
  }

  // ============================================================
  // 👤 ربط المستخدمين بالفروع (معدل - يستخدم user_profiles)
  // ============================================================

  /// ✅ جلب فروع مستخدم معين
  Future<List<BranchModel>> getUserBranches(String userId) async {
    try {
      final response = await _supabase.from('user_branches').select('''
            branch_id,
            branches:branch_id (*)
          ''').eq('user_id', userId);

      if (response.isEmpty) return [];

      return response
          .map((json) => json['branches'])
          .whereType<Map<String, dynamic>>()
          .where((branchData) => branchData['is_active'] == true)
          .map(BranchModel.fromJson)
          .toList();
    } catch (e) {
      debugPrint('❌ Error fetching user branches: $e');
      return [];
    }
  }

  /// ✅ ربط مستخدم بفرع
  Future<bool> assignUserToBranch({
    required String userId,
    required String branchId,
    String? accessLevel,
    bool isDefault = false,
  }) async {
    try {
      final result = await _supabase.rpc('set_company_user_branch_v1', params: {
        'p_user_id': userId,
        'p_branch_id': branchId,
        'p_access_level': accessLevel ?? 'write',
        'p_is_default': isDefault,
        'p_remove': false,
      });
      return result == true;
    } catch (e) {
      debugPrint('❌ Error assigning user to branch: $e');
      return false;
    }
  }

  /// Atomically replace every branch assignment for a company user.
  Future<bool> replaceUserBranches({
    required String userId,
    required List<String> branchIds,
  }) async {
    try {
      final result = await _supabase.rpc(
        'replace_company_user_branches_v1',
        params: {'p_user_id': userId, 'p_branch_ids': branchIds},
      );
      return result == true;
    } catch (e) {
      debugPrint('❌ Error replacing user branch assignments: $e');
      return false;
    }
  }

  /// ✅ إزالة ربط مستخدم بفرع
  Future<bool> removeUserFromBranch({
    required String userId,
    required String branchId,
  }) async {
    try {
      final result = await _supabase.rpc('set_company_user_branch_v1', params: {
        'p_user_id': userId,
        'p_branch_id': branchId,
        'p_access_level': 'read',
        'p_is_default': false,
        'p_remove': true,
      });
      return result == true;
    } catch (e) {
      debugPrint('❌ Error removing user from branch: $e');
      return false;
    }
  }

  /// ✅ جلب كل المستخدمين في فرع معين (باستخدام user_profiles)
  Future<List<UserProfileModel>> getUsersByBranch(String branchId) async {
    try {
      final response = await _supabase.from('user_branches').select('''
            user_id,
            user_profiles:user_id (
              id,
              full_name,
              email,
              phone,
              role,
              role_id,
              user_type,
              is_active,
              is_verified,
              avatar_url,
              job_title,
              department,
              created_at,
              updated_at
            )
          ''').eq('branch_id', branchId);

      if (response.isEmpty) return [];

      return response.map((json) {
        final profileData = json['user_profiles'] as Map<String, dynamic>;
        return UserProfileModel.fromJson(profileData);
      }).toList();
    } catch (e) {
      debugPrint('❌ Error fetching users by branch: $e');
      return [];
    }
  }

  /// ✅ جلب كل المستخدمين في فرع معين مع معلومات إضافية
  Future<List<Map<String, dynamic>>> getUsersByBranchWithDetails(
    String branchId,
  ) async {
    try {
      final response = await _supabase.from('user_branches').select('''
            user_id,
            access_level,
            is_default,
            user_profiles:user_id (
              id,
              full_name,
              email,
              phone,
              role,
              role_id,
              user_type,
              is_active,
              is_verified,
              job_title,
              department,
              created_at
            )
          ''').eq('branch_id', branchId);

      return response;
    } catch (e) {
      debugPrint('❌ Error fetching users by branch with details: $e');
      return [];
    }
  }

  /// ✅ تحديث الفرع الحالي للمستخدم (في user_profiles)
  Future<bool> updateUserCurrentBranch({
    required String userId,
    required String branchId,
  }) async {
    try {
      final result = await _supabase.rpc('switch_user_branch', params: {
        'p_user_id': userId,
        'p_branch_id': branchId,
      });
      return result == true;
    } catch (e) {
      debugPrint('❌ Error updating user current branch: $e');
      return false;
    }
  }

  /// ✅ جلب الفرع الحالي للمستخدم (من user_profiles)
  Future<BranchModel?> getUserCurrentBranch(String userId) async {
    try {
      // ✅ استخدام user_profiles بدلاً من users
      final response = await _supabase
          .from('user_profiles')
          .select('current_branch_id')
          .eq('id', userId)
          .maybeSingle();

      if (response == null) {
        debugPrint('⚠️ المستخدم غير موجود في user_profiles');
        return null;
      }

      final branchId = response['current_branch_id'];
      if (branchId == null) return null;

      final branch = await getBranchById(branchId);
      return branch != null && branch.isActive ? branch : null;
    } catch (e) {
      debugPrint('❌ Error getting user current branch: $e');
      return null;
    }
  }

  /// ✅ جلب الفرع الافتراضي للمستخدم
  Future<BranchModel?> getUserDefaultBranch(String userId) async {
    try {
      final response = await _supabase
          .from('user_branches')
          .select('branch_id')
          .eq('user_id', userId)
          .eq('is_default', true)
          .maybeSingle();

      if (response == null) {
        // إذا لم يوجد فرع افتراضي، نأخذ أول فرع
        final branches = await getUserBranches(userId);
        if (branches.isNotEmpty) {
          return branches.first;
        }
        return null;
      }

      final branchId = response['branch_id'] as String;
      final branch = await getBranchById(branchId);
      return branch != null && branch.isActive ? branch : null;
    } catch (e) {
      debugPrint('❌ Error getting user default branch: $e');
      return null;
    }
  }

  /// ✅ تعيين فرع افتراضي للمستخدم
  Future<bool> setUserDefaultBranch({
    required String userId,
    required String branchId,
  }) async {
    try {
      if (_supabase.auth.currentUser?.id == userId) {
        final result = await _supabase.rpc(
          'set_my_default_branch_v1',
          params: {'p_branch_id': branchId},
        );
        return result == true;
      }

      final membership = await _supabase
          .from('user_branches')
          .select('access_level')
          .eq('user_id', userId)
          .eq('branch_id', branchId)
          .maybeSingle();
      if (membership == null) return false;

      final result = await _supabase.rpc('set_company_user_branch_v1', params: {
        'p_user_id': userId,
        'p_branch_id': branchId,
        'p_access_level': membership['access_level'] ?? 'write',
        'p_is_default': true,
        'p_remove': false,
      });
      return result == true;
    } catch (e) {
      debugPrint('❌ Error setting user default branch: $e');
      return false;
    }
  }

  /// ✅ التحقق من وصول المستخدم لفرع معين
  Future<bool> userHasAccessToBranch({
    required String userId,
    required String branchId,
  }) async {
    try {
      final membership = await _supabase
          .from('user_branches')
          .select('id')
          .eq('user_id', userId)
          .eq('branch_id', branchId)
          .maybeSingle();
      if (membership == null) return false;

      final branch = await _supabase
          .from('company_branches')
          .select('id')
          .eq('id', branchId)
          .eq('is_active', true)
          .maybeSingle();
      return branch != null;
    } catch (e) {
      debugPrint('❌ Error checking user branch access: $e');
      return false;
    }
  }

  /// ✅ جلب فروع المستخدم مع تفاصيل الوصول
  Future<List<Map<String, dynamic>>> getUserBranchesWithAccess(
    String userId,
  ) async {
    try {
      final response = await _supabase.from('user_branches').select('''
            branch_id,
            access_level,
            is_default,
            branches:branch_id (*)
          ''').eq('user_id', userId);

      return List<Map<String, dynamic>>.from(response)
          .where((row) {
            final branch = row['branches'];
            return branch is Map && branch['is_active'] == true;
          })
          .toList();
    } catch (e) {
      debugPrint('❌ Error fetching user branches with access: $e');
      return [];
    }
  }
}
