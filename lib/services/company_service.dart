// lib/services/company_service.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/company_model.dart';

import 'package:easy_localization/easy_localization.dart';
class CompanyService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  bool _isLoading = false;
  String? _error;
  CompanyModel? _currentCompany;
  String? _currentUserRole;

  bool get isLoading => _isLoading;
  String? get error => _error;
  CompanyModel? get currentCompany => _currentCompany;
  String? get currentUserRole => _currentUserRole;

  // ============================================================
  // ✅ إنشاء شركة جديدة (باستخدام RPC)
  // ============================================================

  Future<Map<String, dynamic>> createCompanyWithOwner({
    required String companyName,
    String? ownerEmail,
    String? ownerFullName,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _supabase.rpc(
        'create_company_with_owner',
        params: {
          'p_company_name': companyName,
          if (ownerEmail != null) 'p_owner_email': ownerEmail,
          if (ownerFullName != null) 'p_owner_full_name': ownerFullName,
        },
      );

      if (result != null) {
        _isLoading = false;
        notifyListeners();
        return {
          'success': true,
          'company_id': result['company_id'],
          'owner_id': result['owner_id'],
        };
      } else {
        _error = 'tr_local_779b56'.tr();
        _isLoading = false;
        notifyListeners();
        return {'success': false, 'message': _error};
      }
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'message': _error};
    }
  }

  // ============================================================
  // ✅ جلب جميع الشركات التي ينتمي إليها المستخدم
  // ============================================================

  Future<List<CompanyModel>> getUserCompanies() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return [];

      final userCompanies = await _supabase
          .from('user_profiles')
          .select('company_id, role, user_type')
          .eq('id', user.id)
          .eq('is_active', true);

      if (userCompanies.isEmpty) return [];

      final companyIds = userCompanies
          .map((e) => e['company_id'] as String?)
          .where((id) => id != null && id.isNotEmpty)
          .cast<String>()
          .toList();

      if (companyIds.isEmpty) return [];

      final companiesData = await _supabase
          .from('companies')
          .select()
          .inFilter('id', companyIds)
          .eq('is_active', true)
          .order('name');

      return companiesData.map((json) => CompanyModel.fromJson(json)).toList();
    } catch (e) {
      debugPrint('❌ Error fetching user companies: $e');
      return [];
    }
  }

  // ============================================================
  // ✅ جلب الشركة الحالية للمستخدم
  // ============================================================

  Future<CompanyModel?> getCurrentCompany() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return null;

      final profile = await _supabase
          .from('user_profiles')
          .select('company_id')
          .eq('id', user.id)
          .maybeSingle();

      if (profile == null || profile['company_id'] == null) {
        return null;
      }

      return await getCompanyById(profile['company_id']);
    } catch (e) {
      debugPrint('❌ Error getting current company: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ جلب شركة بالمعرف
  // ============================================================

  Future<CompanyModel?> getCompanyById(String companyId) async {
    try {
      final response = await _supabase
          .from('companies')
          .select()
          .eq('id', companyId)
          .maybeSingle();

      if (response == null) return null;
      return CompanyModel.fromJson(response);
    } catch (e) {
      debugPrint('❌ Error fetching company: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ جلب دور المستخدم في الشركة
  // ============================================================

  Future<String?> getUserRoleInCompany(String companyId) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return null;

      final result = await _supabase
          .from('user_profiles')
          .select('role, user_type')
          .eq('id', user.id)
          .eq('company_id', companyId)
          .maybeSingle();

      if (result == null) return null;

      if (result['user_type'] == 'owner') {
        return 'owner';
      }

      return result['role'] as String?;
    } catch (e) {
      debugPrint('❌ Error getting user role: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ تبديل الشركة النشطة
  // ============================================================

  Future<bool> switchCompany(String companyId) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return false;

      final membership = await _supabase
          .from('user_profiles')
          .select('role, user_type')
          .eq('id', user.id)
          .eq('company_id', companyId)
          .eq('is_active', true)
          .maybeSingle();

      if (membership == null) {
        _error = 'tr_local_295af7'.tr();
        return false;
      }

      final company = await getCompanyById(companyId);
      if (company == null) {
        _error = 'tr_local_4c3932'.tr();
        return false;
      }

      _currentCompany = company;
      _currentUserRole = membership['user_type'] == 'owner'
          ? 'owner'
          : membership['role'] as String?;

      await _supabase.from('user_profiles').update({
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', user.id);

      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('❌ Error switching company: $e');
      _error = e.toString();
      return false;
    }
  }

  // ============================================================
  // ✅ تحديث بيانات شركة
  // ============================================================

  Future<bool> updateCompany(String id, Map<String, dynamic> data) async {
    const allowedFields = {
      'name',
      'tax_number',
      'address',
      'phone',
      'email',
      'logo_url',
      'currency_code',
    };
    final safeData = <String, dynamic>{
      for (final entry in data.entries)
        if (allowedFields.contains(entry.key)) entry.key: entry.value,
    };
    if (safeData.isEmpty) return false;

    try {
      final updated = await _supabase
          .from('companies')
          .update({
            ...safeData,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id)
          .select('id')
          .maybeSingle();
      if (updated == null) return false;

      if (_currentCompany != null && _currentCompany!.id == id) {
        final updatedCompany = await getCompanyById(id);
        if (updatedCompany != null) {
          _currentCompany = updatedCompany;
          notifyListeners();
        }
      }
      return true;
    } catch (e) {
      debugPrint('❌ Error updating company: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ تحديث اسم الشركة
  // ============================================================

  Future<bool> updateCompanyName(String companyId, String newName) async {
    return await updateCompany(companyId, {'name': newName});
  }

  // ============================================================
  // ✅ حذف شركة (تعطيل فقط)
  // ============================================================

  Future<bool> deleteCompany(String companyId) async {
    try {
      final updated = await _supabase
          .from('companies')
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', companyId)
          .select('id')
          .maybeSingle();
      if (updated == null) return false;

      if (_currentCompany != null && _currentCompany!.id == companyId) {
        _currentCompany = null;
        _currentUserRole = null;
        notifyListeners();
      }

      return true;
    } catch (e) {
      debugPrint('❌ Error deleting company: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ جلب جميع الشركات (للاستخدام الإداري)
  // ============================================================

  Future<List<CompanyModel>> getAllCompanies() async {
    try {
      final response = await _supabase.from('companies').select().order('name');

      return response.map((json) => CompanyModel.fromJson(json)).toList();
    } catch (e) {
      debugPrint('❌ Error fetching all companies: $e');
      return [];
    }
  }

  // ============================================================
  // ✅ جلب إحصائيات الشركة (بدون count)
  // ============================================================

  Future<Map<String, dynamic>> getCompanyStats(String companyId) async {
    try {
      // ✅ جلب المستخدمين (بدون count)
      final users = await _supabase
          .from('user_profiles')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true);

      // ✅ جلب الفروع (بدون count)
      final branches = await _supabase
          .from('company_branches')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true);

      return {
        'total_users': users.length,
        'total_branches': branches.length,
      };
    } catch (e) {
      debugPrint('❌ Error getting company stats: $e');
      return {'total_users': 0, 'total_branches': 0};
    }
  }

  // ============================================================
  // ✅ جلب إحصائيات الشركة باستخدام RPC (الأفضل)
  // ============================================================

  Future<Map<String, dynamic>> getCompanyStatsRPC(String companyId) async {
    try {
      final result = await _supabase.rpc(
        'get_company_stats',
        params: {'p_company_id': companyId},
      );

      if (result != null) {
        return {
          'total_users': result['total_users'] ?? 0,
          'total_branches': result['total_branches'] ?? 0,
        };
      }
      return {'total_users': 0, 'total_branches': 0};
    } catch (e) {
      debugPrint('❌ Error getting company stats via RPC: $e');
      return {'total_users': 0, 'total_branches': 0};
    }
  }

  // ============================================================
  // 🧹 تنظيف
  // ============================================================

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void setCurrentCompany(CompanyModel company) {
    _currentCompany = company;
    notifyListeners();
  }
}

// ============================================================
// ✅ Extension لتسهيل استخدام CompanyService
// ============================================================
extension CompanyServiceExtension on BuildContext {
  CompanyService get companyService =>
      Provider.of<CompanyService>(this, listen: true);

  CompanyService get companyServiceRead =>
      Provider.of<CompanyService>(this, listen: false);
}
