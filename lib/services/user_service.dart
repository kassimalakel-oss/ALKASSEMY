// lib/services/user_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/user_model.dart';
import '../data/offline/offline_cache_repository.dart';

import 'package:easy_localization/easy_localization.dart';
class UserService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // ✅ إنشاء مستخدم جديد باستخدام RPC (معدل)
  // ============================================================

  /// ✅ إضافة مستخدم جديد للشركة باستخدام RPC add_company_user
  Future<Map<String, dynamic>> createUser({
    required String email,
    required String fullName,
    String? roleId,
    String? roleName,
    String? phone,
    String? jobTitle,
    String? department,
    List<String>? branchIds,
    bool sendInvitation = true,
  }) async {
    try {
      final response = await _supabase.functions.invoke(
        'create-user',
        body: {
          'email': email.trim(),
          'full_name': fullName.trim(),
          if (roleId != null) 'role_id': roleId,
          if (roleName != null) 'role_name': roleName,
          if (phone != null) 'phone': phone.trim(),
          if (jobTitle != null) 'job_title': jobTitle.trim(),
          if (department != null) 'department': department.trim(),
          'branch_ids': branchIds ?? <String>[],
          'send_invitation': sendInvitation,
        },
      );

      final data = response.data;
      if (response.status == 200 && data is Map && data['success'] == true) {
        return {
          'success': true,
          'message': 'tr_local_4696d3'.tr(),
          'user_id': data['user_id'],
          'invitation_sent': data['invitation_sent'] == true,
        };
      }
      return {
        'success': false,
        'message': data is Map
            ? (data['error']?.toString() ?? 'failed_to_create_user'.tr())
            : 'failed_to_create_user'.tr(),
      };
    } catch (e) {
      debugPrint('❌ خطأ في دعوة المستخدم: $e');
      return {
        'success': false,
        'message': _getErrorMessage(e.toString()),
      };
    }
  }

  // ============================================================
  // ✅ جلب جميع المستخدمين في الشركة
  // ============================================================

  Future<List<UserProfileModel>> getUsers(String companyId) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('*')
          .eq('company_id', companyId)
          .order('created_at', ascending: false);

      final rows = List<Map<String, dynamic>>.from(response);
      try {
        await cache.replaceScope(
          companyId: companyId,
          entityType: 'user_profiles',
          records: rows.where((row) => row['id'] != null).map((row) =>
            OfflineCacheRecord(
              companyId: companyId,
              entityType: 'user_profiles',
              entityId: row['id'].toString(),
              payload: row,
              fetchedAt: DateTime.now().toUtc(),
            )),
        );
      } catch (cacheError) {
        debugPrint('Unable to refresh encrypted user search cache: $cacheError');
      }
      return rows.map(UserProfileModel.fromJson).toList();
    } catch (e) {
      debugPrint('❌ خطأ في جلب المستخدمين: $e');
      try {
        final cached = await cache.getAll(
          companyId: companyId,
          entityType: 'user_profiles',
        );
        return cached.map((record) => UserProfileModel.fromJson(record.payload)).toList();
      } catch (cacheError) {
        debugPrint('Unable to read encrypted user search cache: $cacheError');
        return [];
      }
    }
  }

  // ============================================================
  // ✅ جلب مستخدم بالمعرف
  // ============================================================

  Future<UserProfileModel?> getUserById(String userId) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('*')
          .eq('id', userId)
          .maybeSingle();

      if (response == null) return null;
      return UserProfileModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ خطأ في جلب المستخدم: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ جلب مستخدم بالبريد الإلكتروني
  // ============================================================

  Future<UserProfileModel?> getUserByEmail(String email) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('*')
          .eq('email', email)
          .maybeSingle();

      if (response == null) return null;
      return UserProfileModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ خطأ في جلب المستخدم بالبريد: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ تحديث معلومات المستخدم
  // ============================================================

  Future<UserProfileModel?> updateUser(
    String userId,
    Map<String, dynamic> data,
  ) async {
    const allowedFields = {
      'full_name',
      'phone',
      'job_title',
      'department',
      'avatar_url',
    };
    if (data.keys.any((key) => !allowedFields.contains(key))) {
      debugPrint('رفض تحديث حقول هوية أو صلاحيات عبر مسار الملف الشخصي');
      return null;
    }
    try {
      final response = await _supabase
          .from('user_profiles')
          .update({
            ...data,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', userId)
          .select('*')
          .maybeSingle();

      if (response == null) return null;
      return UserProfileModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ خطأ في تحديث المستخدم: $e');
      return null;
    }
  }

  /// Atomically updates editable profile fields, role, and the full branch set.
  Future<bool> updateUserWithAccess({
    required String userId,
    required String fullName,
    String? phone,
    String? jobTitle,
    String? department,
    String? roleId,
    required List<String> branchIds,
  }) async {
    try {
      final result = await _supabase.rpc('save_company_user_v1', params: {
        'p_user_id': userId,
        'p_full_name': fullName.trim(),
        'p_phone': phone,
        'p_job_title': jobTitle,
        'p_department': department,
        'p_role_id': roleId,
        'p_branch_ids': branchIds,
      });
      if (result != true) return false;

      // Metadata is only a cache/index; the database remains authoritative.
      try {
        final sync = await _supabase.functions.invoke(
          'update-user-metadata-index-ts',
          body: {'user_id': userId},
        );
        if (sync.status != 200) {
          debugPrint('⚠️ User saved; metadata sync deferred for $userId');
        }
      } catch (syncError) {
        debugPrint('⚠️ User saved; metadata sync deferred: $syncError');
      }
      return true;
    } catch (e) {
      debugPrint('❌ فشل التحديث الذري للمستخدم وصلاحياته وفروعه: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ تحديث دور المستخدم
  // ============================================================

  Future<bool> updateUserRole(String userId, String? roleId) async {
    if (roleId == null || roleId.isEmpty) return false;
    try {
      final result = await _supabase.rpc('assign_company_user_role_v1',
          params: {'p_user_id': userId, 'p_role_id': roleId});
      if (result != true) return false;
      await _syncUserMetadata(userId);
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في تحديث دور المستخدم: $e');
      return false;
    }
  }

  Future<void> _syncUserMetadata(String userId) async {
    try {
      final response = await _supabase.functions.invoke(
        'update-user-metadata-index-ts',
        body: {'user_id': userId},
      );
      if (response.status != 200) {
        debugPrint('⚠️ User state saved; metadata refresh deferred for $userId');
      }
    } catch (e) {
      debugPrint('⚠️ User state saved; metadata refresh deferred: $e');
    }
  }

  // ============================================================
  // ✅ تعطيل/تفعيل المستخدم
  // ============================================================

  Future<bool> toggleUserStatus(String userId, bool isActive) async {
    try {
      final updated = await _supabase
          .from('user_profiles')
          .update({
            'is_active': isActive,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', userId)
          .select('id')
          .maybeSingle();
      if (updated == null) return false;
      await _syncUserMetadata(userId);
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في تغيير حالة المستخدم: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ تعطيل مستخدم (حذف منطقي)
  // ============================================================

  Future<bool> deleteUser(String userId) async {
    try {
      final updated = await _supabase
          .from('user_profiles')
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', userId)
          .select('id')
          .maybeSingle();
      if (updated == null) return false;
      await _syncUserMetadata(userId);
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في حذف المستخدم: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ تحديث آخر تسجيل دخول
  // ============================================================

  Future<void> updateLastLogin(String userId) async {
    try {
      await _supabase.from('user_profiles').update({
        'last_login_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);
    } catch (e) {
      debugPrint('❌ خطأ في تحديث آخر تسجيل دخول: $e');
    }
  }

  // ============================================================
  // ✅ جلب المستخدمين حسب الدور
  // ============================================================

  Future<List<UserProfileModel>> getUsersByRole(
    String companyId,
    String roleId,
  ) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('*')
          .eq('company_id', companyId)
          .eq('role_id', roleId)
          .order('created_at', ascending: false);

      return response.map((json) => UserProfileModel.fromJson(json)).toList();
    } catch (e) {
      debugPrint('❌ خطأ في جلب المستخدمين حسب الدور: $e');
      return [];
    }
  }

  // ============================================================
  // ✅ جلب المستخدمين النشطين
  // ============================================================

  Future<List<UserProfileModel>> getActiveUsers(String companyId) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('*')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('created_at', ascending: false);

      return response.map((json) => UserProfileModel.fromJson(json)).toList();
    } catch (e) {
      debugPrint('❌ خطأ في جلب المستخدمين النشطين: $e');
      return [];
    }
  }

  // ============================================================
  // 🔍 البحث عن مستخدمين
  // ============================================================

  Future<List<UserProfileModel>> searchUsers(
    String companyId,
    String query,
  ) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('*')
          .eq('company_id', companyId)
          .or('full_name.ilike.%$query%,email.ilike.%$query%')
          .limit(20);

      return response.map((json) => UserProfileModel.fromJson(json)).toList();
    } catch (e) {
      debugPrint('❌ خطأ في البحث عن مستخدمين: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 إحصائيات المستخدمين
  // ============================================================

  Future<Map<String, dynamic>> getUserStats(String companyId) async {
    try {
      final users = await getUsers(companyId);

      return {
        'total': users.length,
        'active': users.where((u) => u.isActive).length,
        'inactive': users.where((u) => !u.isActive).length,
        'admins': users.where((u) => u.role?.toLowerCase() == 'admin').length,
        'owners': users
            .where((u) => u.userType == 'owner')
            .length, // ✅ userType موجود في UserProfileModel
        'verified': users.where((u) => u.isVerified).length,
      };
    } catch (e) {
      return {
        'total': 0,
        'active': 0,
        'inactive': 0,
        'admins': 0,
        'owners': 0,
        'verified': 0,
      };
    }
  }

  // ============================================================
  // ✅ التحقق من وجود مستخدم
  // ============================================================

  Future<bool> userExists(String email) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('id')
          .eq('email', email)
          .maybeSingle();

      return response != null;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // ✅ جلب مستخدمي شركة معينة مع تفاصيل الأدوار
  // ============================================================

  Future<List<Map<String, dynamic>>> getUsersWithRoles(
    String companyId,
  ) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('''
            *,
            roles:role_id (
              id,
              name,
              name_ar,
              is_system,
              priority
            )
          ''')
          .eq('company_id', companyId)
          .order('created_at', ascending: false);

      return response;
    } catch (e) {
      debugPrint('❌ خطأ في جلب المستخدمين مع الأدوار: $e');
      return [];
    }
  }

  // ============================================================
  // 🛠️ دوال مساعدة
  // ============================================================

  String _getErrorMessage(String error) {
    if (error.contains('Only company owners can add users')) {
      return 'tr_local_6bf220'.tr();
    }
    if (error.contains('User already registered')) {
      return 'tr_local_094955'.tr();
    }
    if (error.contains('Invalid email')) {
      return 'tr_local_445e75'.tr();
    }
    return 'tr_local_201cac'.tr();
  }

  // ============================================================
  // 🔄 مزامنة صلاحيات مستخدم واحد (اختياري)
  // ============================================================

  Future<bool> syncUserPermissions(String userId) async {
    try {
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في مزامنة صلاحيات المستخدم: $e');
      return false;
    }
  }

  // ============================================================
  // 📧 إرسال بريد إعادة تعيين كلمة المرور (اختياري)
  // ============================================================

  Future<bool> sendPasswordResetEmail(String email) async {
    try {
      await _supabase.auth.resetPasswordForEmail(email);
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في إرسال إعادة تعيين كلمة المرور: $e');
      return false;
    }
  }
}
