// lib/services/role_service.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/role_model.dart';
import '../models/permission_model.dart';
import '../data/offline/offline_cache_repository.dart';

import 'package:easy_localization/easy_localization.dart';
class RoleService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  // ✅ ✅ ✅ تحديث app_metadata في JWT للمستخدم
  Future<bool> _updateUserAppMetadata(String userId) async {
    try {
      // The server derives role and active permissions from the database.
      // Client-supplied role/permission lists are never authoritative.
      final response = await _supabase.functions.invoke(
        'update-user-metadata-index-ts',
        body: {'user_id': userId},
      );
      if (response.status != 200) return false;
      final data = response.data;
      return data is Map && data['success'] == true;
    } catch (e) {
      debugPrint('❌ Error syncing authoritative app_metadata: $e');
      return false;
    }
  }

  // ============================================================
  // 🏗️ إنشاء الأدوار الافتراضية لشركة
  // ============================================================
  Future<bool> createDefaultRoles(String companyId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      // Provisioning is server-side, atomic and idempotent for every company.
      // The RPC verifies the caller is the active company administrator.
      await _supabase.rpc('ensure_company_default_roles_v1', params: {
        'p_company_id': companyId,
      });
      final companyRoles = await _supabase
          .from('roles')
          .select('id, name')
          .eq('company_id', companyId)
          .eq('is_active', true);
      const requiredRoles = <String>{
        'admin', 'manager', 'accountant', 'warehouse_keeper', 'sales', 'user', 'viewer',
      };
      final presentRoles = companyRoles
          .map((role) => role['name']?.toString().trim().toLowerCase() ?? '')
          .toSet();
      if (!presentRoles.containsAll(requiredRoles)) {
        throw StateError('تهيئة الأدوار الافتراضية غير مكتملة لهذه الشركة');
      }
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 📋 جلب جميع الأدوار للشركة
  // ============================================================
  Future<List<RoleModel>> getRoles(String companyId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    final cache = OfflineCacheRepository();

    List<RoleModel> parseRows(Iterable<Map<String, dynamic>> rows) =>
        rows.map((json) {
          final permissions = json['role_permissions'] as List? ?? [];
          final role = RoleModel.fromJson(json);
          role.permissionIds = permissions.map((permission) =>
            (permission is Map ? permission['permission_id'] : null).toString()).toList()
            ..removeWhere((id) => id == 'null');
          return role;
        }).toList();

    try {
      final response = await _supabase
          .from('roles')
          .select('*, role_permissions(permission_id)')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('name');

      final rows = List<Map<String, dynamic>>.from(response);
      try {
        await cache.replaceScope(
          companyId: companyId,
          entityType: 'roles',
          records: rows.where((row) => row['id'] != null).map((row) =>
            OfflineCacheRecord(
              companyId: companyId,
              entityType: 'roles',
              entityId: row['id'].toString(),
              payload: row,
              fetchedAt: DateTime.now().toUtc(),
            )),
        );
      } catch (cacheError) {
        debugPrint('Unable to refresh encrypted role search cache: $cacheError');
      }
      _isLoading = false;
      notifyListeners();
      return parseRows(rows);
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      try {
        final cached = await cache.getAll(companyId: companyId, entityType: 'roles');
        return parseRows(cached.map((record) => record.payload));
      } catch (cacheError) {
        debugPrint('Unable to read encrypted role search cache: $cacheError');
        return [];
      }
    }
  }

  // ============================================================
  // 📋 جلب دور واحد
  // ============================================================
  Future<RoleModel?> getRole(String roleId) async {
    try {
      final response = await _supabase
          .from('roles')
          .select('*, role_permissions(permission_id)')
          .eq('id', roleId)
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) return null;

      final permissions = response['role_permissions'] as List? ?? [];
      final role = RoleModel.fromJson(response);
      role.permissionIds =
          permissions.map((p) => p['permission_id'].toString()).toList();
      return role;
    } catch (e) {
      debugPrint('❌ Error getting role: $e');
      return null;
    }
  }

  // ============================================================
  // 📋 جلب جميع الصلاحيات
  // ============================================================
  Future<List<PermissionModel>> getAllPermissions() async {
    try {
      final response = await _supabase
          .from('permissions')
          .select()
          .eq('is_active', true)
          .neq('name', 'system.owner')
          .order('module')
          .order('action');

      return (response as List)
          .map((json) => PermissionModel.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('❌ Error getting permissions: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب الصلاحيات مجمعة حسب الوحدة
  // ============================================================
  Future<Map<String, List<PermissionModel>>> getGroupedPermissions() async {
    final permissions = await getAllPermissions();
    final grouped = <String, List<PermissionModel>>{};

    for (var p in permissions) {
      grouped.putIfAbsent(p.module, () => []).add(p);
    }

    return grouped;
  }

  // ============================================================
  // ➕ إنشاء دور جديد
  // ============================================================
  Future<RoleModel?> createRole(
      RoleModel role, List<String> permissionIds) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final roleId = await _supabase.rpc('save_company_role_v1', params: {
        'p_role_id': null,
        'p_name': role.name,
        'p_name_ar': role.nameAr,
        'p_description': role.description,
        'p_permission_ids': permissionIds,
      });
      final created = await getRole(roleId.toString());
      if (created == null) {
        throw StateError('تم حفظ الدور لكن تعذر إعادة قراءته');
      }
      _isLoading = false;
      notifyListeners();
      return created;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  // ============================================================
  // ✏️ تحديث دور
  // ============================================================
  Future<bool> updateRole(String roleId, Map<String, dynamic> data,
      List<String> permissionIds) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final existing = await getRole(roleId);
      if (existing == null) {
        throw StateError('الدور غير موجود أو لا يمكن الوصول إليه');
      }
      await _supabase.rpc('save_company_role_v1', params: {
        'p_role_id': roleId,
        'p_name': data['name'] ?? existing.name,
        'p_name_ar': data['name_ar'] ?? existing.nameAr,
        'p_description': data.containsKey('description')
            ? data['description']
            : existing.description,
        'p_permission_ids': permissionIds,
      });
      await _syncRoleUsers(roleId);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> _syncRoleUsers(String roleId) async {
    try {
      final role = await getRole(roleId);
      if (role == null) return;
      final userIds = await _supabase.rpc(
        'get_company_user_ids_for_metadata_sync_v1',
        params: {'p_company_id': role.companyId, 'p_role_id': roleId},
      );
      for (final value in (userIds as List)) {
        final userId = value.toString();
        if (userId.isEmpty) continue;
        final synced = await syncUserPermissions(userId);
        if (!synced) {
          debugPrint('⚠️ Role metadata sync deferred for user $userId');
        }
      }
    } catch (e) {
      debugPrint('⚠️ Could not refresh all users after role update: $e');
    }
  }

  // ============================================================
  // ❌ حذف دور
  // ============================================================
  Future<bool> deleteRole(String roleId, bool isSystem) async {
    if (isSystem) {
      _error = 'tr_local_4bc230'.tr();
      return false;
    }
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _supabase.rpc('delete_company_role_v1', params: {
        'p_role_id': roleId,
      });
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 👤 تعيين دور لمستخدم (مع تحديث JWT تلقائياً)
  // ============================================================
  Future<bool> assignRoleToUser(String userId, String roleId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final assigned = await _supabase.rpc('assign_company_user_role_v1',
          params: {'p_user_id': userId, 'p_role_id': roleId});
      if (assigned != true) {
        throw StateError('لم يتم إسناد الدور للمستخدم');
      }
      // Database role assignment is authoritative; refresh the informational
      // JWT index through the scoped server-side sync path.
      final metadataSynced = await syncUserPermissions(userId);
      if (!metadataSynced) {
        debugPrint('⚠️ Role saved; JWT metadata refresh will retry on next sync');
      }
      _isLoading = false;
      notifyListeners();
      debugPrint('✅ Role assigned to user $userId');
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      debugPrint('❌ Error assigning role: $e');
      return false;
    }
  }

  // ============================================================
  // 🔄 تحديث صلاحيات المستخدم بالكامل (JWT + DB)
  // ============================================================
  Future<bool> syncUserPermissions(String userId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      // The Edge Function obtains the role and permissions from the database.
      // It also clears metadata for inactive users and preserves the platform
      // identity without treating JWT metadata as an authorization source.
      final success = await _updateUserAppMetadata(userId);
      _isLoading = false;
      notifyListeners();
      return success;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🔄 مزامنة جميع مستخدمي شركة (دفعة واحدة)
  // ============================================================
  Future<Map<String, bool>> syncAllCompanyUsers(String companyId) async {
    final results = <String, bool>{};

    try {
      final userIds = await _supabase.rpc(
        'get_company_user_ids_for_metadata_sync_v1',
        params: {'p_company_id': companyId, 'p_role_id': null},
      );

      for (final value in (userIds as List)) {
        final userId = value.toString();
        if (userId.isEmpty) continue;
        final success = await syncUserPermissions(userId);
        results[userId] = success;
      }

      debugPrint('✅ Synced ${results.length} users for company $companyId');
      return results;
    } catch (e) {
      debugPrint('❌ Error syncing company users: $e');
      return results;
    }
  }

  // ============================================================
  // 🔍 التحقق من صلاحية مستخدم (من قاعدة البيانات)
  // ============================================================
  Future<bool> hasPermission(
      String userId, String module, String action) async {
    try {
      final response = await _supabase.rpc(
        'check_user_permission',
        params: {
          'p_user_id': userId,
          'p_module': module,
          'p_action': action,
        },
      );
      return response ?? false;
    } catch (e) {
      debugPrint('❌ Error checking permission: $e');
      return false;
    }
  }

  // ============================================================
  // 📋 جلب صلاحيات مستخدم (ككائنات كاملة)
  // ============================================================
  Future<List<PermissionModel>> getUserPermissionsFull(String userId) async {
    try {
      final profile = await _supabase
          .from('user_profiles')
          .select('role_id, company_id, is_active')
          .eq('id', userId)
          .maybeSingle();
      final roleId = profile?['role_id']?.toString();
      final companyId = profile?['company_id']?.toString();
      if (profile == null ||
          profile['is_active'] != true ||
          roleId == null ||
          roleId.isEmpty ||
          companyId == null ||
          companyId.isEmpty) {
        return [];
      }

      final activeRole = await _supabase
          .from('roles')
          .select('id')
          .eq('id', roleId)
          .eq('company_id', companyId)
          .eq('is_active', true)
          .maybeSingle();
      if (activeRole == null) return [];

      final roleRows = await _supabase
          .from('role_permissions')
          .select('permission_id')
          .eq('role_id', roleId);
      final permissionIds = roleRows
          .map((row) => row['permission_id'].toString())
          .toSet()
          .toList();
      if (permissionIds.isEmpty) return [];

      final response = await _supabase
          .from('permissions')
          .select()
          .inFilter('id', permissionIds)
          .eq('is_active', true)
          .neq('name', 'system.owner')
          .order('module')
          .order('action');
      return (response as List)
          .map((json) => PermissionModel.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('❌ Error getting user permissions full: $e');
      return [];
    }
  }

  // ============================================================
  // 👤 الحصول على دور المستخدم الحالي (من user_profiles)
  // ============================================================
  Future<Map<String, dynamic>?> getUserRoleInfo(String userId) async {
    try {
      final profile = await _supabase
          .from('user_profiles')
          .select('role_id, role, email, full_name')
          .eq('id', userId)
          .maybeSingle();
      if (profile == null) return null;

      // Preserve the old consumer shape without querying a nonexistent
      // public.users relation; all values are sourced from user_profiles.
      return {
        ...profile,
        'users': {
          'email': profile['email'],
          'user_metadata': {'full_name': profile['full_name']},
        },
      };
    } catch (e) {
      debugPrint('❌ Error getting user role info: $e');
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات الأدوار في الشركة
  // ============================================================
  Future<Map<String, int>> getRolesStatistics(String companyId) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('role')
          .eq('company_id', companyId)
          .eq('is_active', true);

      final stats = <String, int>{};
      for (var profile in response as List) {
        final role = profile['role'] as String? ?? 'user';
        stats[role] = (stats[role] ?? 0) + 1;
      }

      return stats;
    } catch (e) {
      debugPrint('❌ Error getting roles statistics: $e');
      return {};
    }
  }

  // ============================================================
  // 🧹 reset error
  // ============================================================
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
