// lib/services/company_setup_service.dart
// ============================================================
// 🏗️ خدمة إعداد الشركة - المصدر الوحيد للكيانات الأساسية = PostgreSQL
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../config/default_entity_codes.dart';

class CompanySetupService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 🚀 إنشاء / ضمان الكيانات الافتراضية للشركة
  // ============================================================

  /// إنشاء جميع الكيانات الافتراضية للشركة
  /// المصدر الوحيد = PostgreSQL (لا يوجد fallback محلي)
  Future<Map<String, dynamic>> createDefaultEntities(
    String companyId,
    String userId,
  ) async {
    try {
      if (kDebugMode) {
        debugPrint('🏗️ بدء تهيئة الكيانات الافتراضية للشركة: $companyId');
      }

      final result = await _supabase.rpc(
        'create_default_company_entities',
        params: {
          'p_company_id': companyId,
          'p_owner_id': userId,
        },
      );

      if (kDebugMode) {
        debugPrint('✅ تم إنشاء/ضمان الكيانات الافتراضية: $result');
      }

      if (result is Map) {
        return Map<String, dynamic>.from(result);
      }

      return {
        'success': true,
        'result': result,
      };
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ فشل إنشاء الكيانات الافتراضية للشركة $companyId');
        debugPrint('❌ Error: $e');
        debugPrint('$stackTrace');
      }

      // ⚠️ PostgreSQL هو المصدر الوحيد للكيانات الأساسية
      rethrow;
    }
  }

  // ============================================================
  // 🔍 دوال استعلام مساعدة (للاستخدام الآمن)
  // ============================================================

  /// الحصول على معرف الفرع الرئيسي للشركة
  Future<String?> getDefaultBranchId(String companyId) async {
    try {
      final result = await _supabase
          .from('company_branches')
          .select('id')
          .eq('company_id', companyId)
          .eq('code', DefaultEntityCodes.headquarters)
          .maybeSingle();

      return result?['id'] as String?;
    } catch (e) {
      debugPrint('❌ خطأ في جلب الفرع الرئيسي: $e');
      return null;
    }
  }

  /// الحصول على معرف المستودع الافتراضي للشركة
  Future<String?> getDefaultWarehouseId(String companyId) async {
    try {
      final result = await _supabase
          .from('warehouses')
          .select('id')
          .eq('company_id', companyId)
          .eq('code', DefaultEntityCodes.warehouse)
          .maybeSingle();

      return result?['id'] as String?;
    } catch (e) {
      debugPrint('❌ خطأ في جلب المستودع الافتراضي: $e');
      return null;
    }
  }

  /// الحصول على معرف الصندوق الافتراضي للشركة
  Future<String?> getDefaultCashBoxId(String companyId) async {
    try {
      final result = await _supabase
          .from('cash_boxes')
          .select('id')
          .eq('company_id', companyId)
          .eq('code', DefaultEntityCodes.cashBox)
          .maybeSingle();

      return result?['id'] as String?;
    } catch (e) {
      debugPrint('❌ خطأ في جلب الصندوق الافتراضي: $e');
      return null;
    }
  }

  /// الحصول على معرف مركز التكلفة الافتراضي للشركة
  Future<String?> getDefaultCostCenterId(String companyId) async {
    try {
      final result = await _supabase
          .from('cost_centers')
          .select('id')
          .eq('company_id', companyId)
          .eq('code', DefaultEntityCodes.costCenter)
          .maybeSingle();

      return result?['id'] as String?;
    } catch (e) {
      debugPrint('❌ خطأ في جلب مركز التكلفة الافتراضي: $e');
      return null;
    }
  }

  // ============================================================
  // 📅 دوال الفترة المالية (تجنباً لاستخدام is_current)
  // ============================================================

  /// الحصول على الفترة المالية الحالية بناءً على السنة والشهر
  Future<Map<String, dynamic>?> getCurrentFiscalPeriod(String companyId) async {
    try {
      final now = DateTime.now();
      final periodNumber = (now.year * 12) + now.month;

      final result = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('period_number', periodNumber)
          .maybeSingle();

      return result;
    } catch (e) {
      debugPrint('❌ خطأ في جلب الفترة المالية الحالية: $e');
      return null;
    }
  }

  /// الحصول على الفترة المالية لشهر وسنة محددين
  Future<Map<String, dynamic>?> getFiscalPeriod(
    String companyId, {
    required int year,
    required int month,
  }) async {
    try {
      final periodNumber = (year * 12) + month;

      final result = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('period_number', periodNumber)
          .maybeSingle();

      return result;
    } catch (e) {
      debugPrint('❌ خطأ في جلب الفترة المالية: $e');
      return null;
    }
  }

  // ============================================================
  // 📊 دوال مجمعة
  // ============================================================

  /// الحصول على جميع الكيانات الافتراضية دفعة واحدة
  Future<Map<String, dynamic>> getDefaultEntities(String companyId) async {
    try {
      final branchId = await getDefaultBranchId(companyId);
      final warehouseId = await getDefaultWarehouseId(companyId);
      final cashBoxId = await getDefaultCashBoxId(companyId);
      final costCenterId = await getDefaultCostCenterId(companyId);
      final period = await getCurrentFiscalPeriod(companyId);

      return {
        'branch_id': branchId,
        'warehouse_id': warehouseId,
        'cash_box_id': cashBoxId,
        'cost_center_id': costCenterId,
        'fiscal_period': period,
        'all_exist': branchId != null &&
            warehouseId != null &&
            cashBoxId != null &&
            costCenterId != null &&
            period != null,
      };
    } catch (e) {
      debugPrint('❌ خطأ في جلب الكيانات الافتراضية: $e');
      return {
        'branch_id': null,
        'warehouse_id': null,
        'cash_box_id': null,
        'cost_center_id': null,
        'fiscal_period': null,
        'all_exist': false,
        'error': e.toString(),
      };
    }
  }

  /// التأكد من وجود جميع الكيانات الافتراضية
  Future<bool> verifyDefaultEntitiesExist(String companyId) async {
    try {
      final entities = await getDefaultEntities(companyId);
      return entities['all_exist'] as bool? ?? false;
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من الكيانات: $e');
      return false;
    }
  }
}