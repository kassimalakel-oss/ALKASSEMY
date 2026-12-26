// lib/services/tax_service.dart
import 'package:flutter/foundation.dart';
import '../data/offline/offline_cache_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/tax_setting_model.dart';

import 'package:easy_localization/easy_localization.dart';
class TaxService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // جلب جميع إعدادات الضرائب لشركة معينة
  Future<List<TaxSettingModel>> getTaxSettings(String companyId) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('tax_settings')
          .select()
          .eq('company_id', companyId)
          .order('is_default', ascending: false)
          .order('name');
      final rows = List<Map<String, dynamic>>.from(response);
      await cache.replaceScope(
        companyId: companyId,
        entityType: 'tax_settings',
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: 'tax_settings',
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(TaxSettingModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching tax settings: $e');
      final cached =
          await cache.getAll(companyId: companyId, entityType: 'tax_settings');
      return cached
          .map((record) => TaxSettingModel.fromJson(record.payload))
          .toList();
    }
  }

  // جلب إعدادات الضرائب النشطة فقط
  Future<List<TaxSettingModel>> getActiveTaxSettings(String companyId) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('tax_settings')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('is_default', ascending: false)
          .order('name');
      final rows = List<Map<String, dynamic>>.from(response);
      await cache.replaceScope(
        companyId: companyId,
        entityType: 'active_tax_settings',
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: 'active_tax_settings',
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(TaxSettingModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching active tax settings: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: 'active_tax_settings',
      );
      return cached
          .map((record) => TaxSettingModel.fromJson(record.payload))
          .toList();
    }
  }

    // جلب إعداد الضريبة الافتراضي
  Future<TaxSettingModel?> getDefaultTaxSetting(String companyId) async {
    try {
      final response = await _supabase
          .from('tax_settings')
          .select()
          .eq('company_id', companyId)
          .eq('is_default', true)
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) return null;
      return TaxSettingModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching default tax setting: $e');
      return null;
    }
  }

  // ✅ جلب معدل الضريبة الافتراضي كقيمة رقمية (للتكامل مع الخدمات الأخرى)
  Future<double> getDefaultTaxRate(String companyId) async {
    try {
      final defaultTax = await getDefaultTaxSetting(companyId);
      return defaultTax?.rate ?? 0;
    } catch (e) {
      if (kDebugMode) print('Error getting default tax rate: $e');
      return 0;
    }
  }

  // جلب إعداد ضريبة بالمعرف
  Future<TaxSettingModel?> getTaxSettingById(String id) async {
    try {
      final response = await _supabase
          .from('tax_settings')
          .select()
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return TaxSettingModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching tax setting by id: $e');
      return null;
    }
  }

  // إنشاء إعداد ضريبة جديد
  Future<TaxSettingModel?> createTaxSetting(TaxSettingModel taxSetting) async {
    try {
      // إذا كان هذا الإعداد هو الافتراضي، قم بإلغاء الافتراضي عن الإعدادات الأخرى
      if (taxSetting.isDefault && taxSetting.companyId != null) {
        await _supabase.from('tax_settings').update({'is_default': false}).eq(
            'company_id', taxSetting.companyId!);
      }

      final response = await _supabase
          .from('tax_settings')
          .insert(taxSetting.toJson())
          .select()
          .single();

      return TaxSettingModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error creating tax setting: $e');
      return null;
    }
  }

  // تحديث إعداد ضريبة
  Future<TaxSettingModel?> updateTaxSetting(
      String id, Map<String, dynamic> data) async {
    try {
      // إذا تم تعيين هذا الإعداد كافتراضي، قم بإلغاء الافتراضي عن الإعدادات الأخرى
      if (data['is_default'] == true) {
        final taxSetting = await getTaxSettingById(id);
        if (taxSetting != null && taxSetting.companyId != null) {
          await _supabase.from('tax_settings').update({'is_default': false}).eq(
              'company_id', taxSetting.companyId!);
        }
      }

      final response = await _supabase
          .from('tax_settings')
          .update(data)
          .eq('id', id)
          .select()
          .single();

      return TaxSettingModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('Error updating tax setting: $e');
      return null;
    }
  }

  // حذف إعداد ضريبة (تعطيل فقط)
  Future<bool> deleteTaxSetting(String id) async {
    try {
      await _supabase
          .from('tax_settings')
          .update({'is_active': false}).eq('id', id);
      return true;
    } catch (e) {
      if (kDebugMode) print('Error deleting tax setting: $e');
      return false;
    }
  }

  // تفعيل إعداد ضريبة
  Future<bool> activateTaxSetting(String id) async {
    try {
      await _supabase
          .from('tax_settings')
          .update({'is_active': true}).eq('id', id);
      return true;
    } catch (e) {
      if (kDebugMode) print('Error activating tax setting: $e');
      return false;
    }
  }

  // تعيين إعداد ضريبة كافتراضي
  Future<bool> setDefaultTaxSetting(String id) async {
    try {
      final taxSetting = await getTaxSettingById(id);
      if (taxSetting == null || taxSetting.companyId == null) return false;

      // إلغاء الافتراضي عن الإعدادات الأخرى
      await _supabase.from('tax_settings').update({'is_default': false}).eq(
          'company_id', taxSetting.companyId!);

      // تعيين هذا الإعداد كافتراضي
      await _supabase
          .from('tax_settings')
          .update({'is_default': true, 'is_active': true}).eq('id', id);

      return true;
    } catch (e) {
      if (kDebugMode) print('Error setting default tax setting: $e');
      return false;
    }
  }

  // حساب الضريبة على مبلغ
  double calculateTax(double amount, TaxSettingModel taxSetting) {
    return amount * (taxSetting.rate / 100);
  }

  // حساب المبلغ شامل الضريبة
  double calculateAmountWithTax(double amount, TaxSettingModel taxSetting) {
    return amount + calculateTax(amount, taxSetting);
  }

  // حساب المبلغ قبل الضريبة
  double calculateAmountWithoutTax(
      double amountWithTax, TaxSettingModel taxSetting) {
    return amountWithTax / (1 + (taxSetting.rate / 100));
  }

  // حساب الضريبة باستخدام معدل الضريبة الافتراضي
  Future<double> calculateTaxWithDefaultRate(
      String companyId, double amount) async {
    try {
      final defaultTax = await getDefaultTaxSetting(companyId);
      if (defaultTax == null) return 0;
      return calculateTax(amount, defaultTax);
    } catch (e) {
      if (kDebugMode) print('Error calculating tax with default rate: $e');
      return 0;
    }
  }

  // إحصائيات الضرائب
  Future<Map<String, dynamic>> getTaxStats(String companyId) async {
    try {
      final taxSettings = await getTaxSettings(companyId);

      return {
        'total': taxSettings.length,
        'active': taxSettings.where((t) => t.isActive).length,
        'default': taxSettings.where((t) => t.isDefault).length,
        'vat': taxSettings.where((t) => t.isVat).length,
      };
    } catch (e) {
      return {
        'total': 0,
        'active': 0,
        'default': 0,
        'vat': 0,
      };
    }
  }

  // جلب ملخص الضرائب
  Future<Map<String, dynamic>> getTaxSummary(String companyId) async {
    try {
      final taxSettings = await getActiveTaxSettings(companyId);
      final defaultTax = await getDefaultTaxSetting(companyId);

      return {
        'count': taxSettings.length,
        'defaultRate': defaultTax?.rate ?? 0,
        'defaultName': defaultTax?.name ?? 'tr_local_9d7155'.tr(),
        'hasVat': taxSettings.any((t) => t.isVat),
      };
    } catch (e) {
      return {
        'count': 0,
        'defaultRate': 0.0,
        'defaultName': 'tr_local_9d7155'.tr(),
        'hasVat': false,
      };
    }
  }

  // التحقق من صحة معدل الضريبة
  bool isValidTaxRate(double rate) {
    return rate >= 0 && rate <= 100;
  }

  // تنسيق معدل الضريبة للعرض
  String formatTaxRate(double rate) {
    return '${rate.toStringAsFixed(2)}%';
  }
}
