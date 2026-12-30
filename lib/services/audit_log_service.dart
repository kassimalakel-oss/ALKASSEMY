// lib/services/audit_log_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/audit_log_model.dart';
import '../data/offline/offline_cache_repository.dart';

class AuditLogService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // تسجيل حدث في سجل التدقيق
  Future<bool> logEvent({
    required String tableName,
    required String recordId,
    required String action,
    Map<String, dynamic>? oldData,
    Map<String, dynamic>? newData,
    String? ipAddress,
    String? userAgent,
  }) async {
    try {
      final user = _supabase.auth.currentUser;
      final companyId = await _getCurrentCompanyId();

      final log = AuditLogModel(
        companyId: companyId,
        tableName: tableName,
        recordId: recordId,
        action: action,
        oldData: oldData,
        newData: newData,
        changedBy: user?.id,
        changedAt: DateTime.now(),
        ipAddress: ipAddress,
        userAgent: userAgent,
      );

      await _supabase.from('audit_logs').insert(log.toJson());
      return true;
    } catch (e) {
      if (kDebugMode) print('Error logging audit event: $e');
      return false;
    }
  }

  // جلب جميع سجلات التدقيق لشركة معينة
  Future<List<AuditLogModel>> getAuditLogs(String companyId) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('audit_logs')
          .select()
          .eq('company_id', companyId)
          .order('changed_at', ascending: false)
          .limit(500);

      final logs = response.map((json) => AuditLogModel.fromJson(json)).toList();
      final actorIds = logs
          .map((log) => log.changedBy)
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();
      final names = <String, String>{};
      if (actorIds.isNotEmpty) {
        try {
          final profiles = await _supabase
              .from('user_profiles')
              .select('id, full_name, email, job_title')
              .eq('company_id', companyId)
              .inFilter('id', actorIds);
          for (final profile in profiles) {
            final id = profile['id']?.toString();
            if (id == null) continue;
            final name = (profile['full_name'] ?? '').toString().trim();
            final job = (profile['job_title'] ?? '').toString().trim();
            final email = (profile['email'] ?? '').toString().trim();
            names[id] = [
              if (name.isNotEmpty) name,
              if (job.isNotEmpty) job,
              if (name.isEmpty && email.isNotEmpty) email,
            ].join(' — ');
          }
        } catch (profileError) {
          if (kDebugMode) {
            print('Could not resolve audit employee names: $profileError');
          }
        }
      }
      final enrichedLogs = logs.map((log) => AuditLogModel(
        id: log.id,
        companyId: log.companyId,
        tableName: log.tableName,
        recordId: log.recordId,
        action: log.action,
        oldData: log.oldData,
        newData: log.newData,
        changedBy: log.changedBy,
        actorName: log.changedBy == null ? null : names[log.changedBy],
        changedAt: log.changedAt,
        ipAddress: log.ipAddress,
        userAgent: log.userAgent,
        deviceId: log.deviceId,
        operationId: log.operationId,
      )).toList();
      try {
        await cache.replaceScope(
          companyId: companyId,
          entityType: 'global_search_audit_logs',
          records: enrichedLogs.where((log) => log.id != null).map((log) => OfflineCacheRecord(
            companyId: companyId,
            entityType: 'global_search_audit_logs',
            entityId: log.id!,
            payload: {...log.toJson(), 'actor_name': log.actorName},
            fetchedAt: DateTime.now().toUtc(),
          )),
        );
      } catch (cacheError) {
        if (kDebugMode) print('Unable to refresh encrypted audit search cache: $cacheError');
      }
      return enrichedLogs;
    } catch (e) {
      if (kDebugMode) print('Error fetching audit logs: $e');
      try {
        final cached = await cache.getAll(
          companyId: companyId,
          entityType: 'global_search_audit_logs',
        );
        return cached.map((record) => AuditLogModel.fromJson(record.payload)).toList();
      } catch (cacheError) {
        if (kDebugMode) print('Unable to read encrypted audit search cache: $cacheError');
        return [];
      }
    }
  }

  // جلب سجلات التدقيق حسب الجدول
  Future<List<AuditLogModel>> getAuditLogsByTable(
      String companyId, String tableName) async {
    try {
      final response = await _supabase
          .from('audit_logs')
          .select()
          .eq('company_id', companyId)
          .eq('table_name', tableName)
          .order('changed_at', ascending: false);

      return response.map((json) => AuditLogModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching audit logs by table: $e');
      return [];
    }
  }

  // جلب سجلات التدقيق حسب الإجراء
  Future<List<AuditLogModel>> getAuditLogsByAction(
      String companyId, String action) async {
    try {
      final response = await _supabase
          .from('audit_logs')
          .select()
          .eq('company_id', companyId)
          .eq('action', action)
          .order('changed_at', ascending: false);

      return response.map((json) => AuditLogModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching audit logs by action: $e');
      return [];
    }
  }

  // جلب سجلات التدقيق حسب التاريخ
  Future<List<AuditLogModel>> getAuditLogsByDateRange(
    String companyId,
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      final response = await _supabase
          .from('audit_logs')
          .select()
          .eq('company_id', companyId)
          .gte('changed_at', startDate.toIso8601String())
          .lte('changed_at', endDate.toIso8601String())
          .order('changed_at', ascending: false);

      return response.map((json) => AuditLogModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching audit logs by date range: $e');
      return [];
    }
  }

  // جلب سجلات التدقيق لسجل معين
  Future<List<AuditLogModel>> getRecordAuditLogs(
      String tableName, String recordId) async {
    try {
      final response = await _supabase
          .from('audit_logs')
          .select()
          .eq('table_name', tableName)
          .eq('record_id', recordId)
          .order('changed_at', ascending: false);

      return response.map((json) => AuditLogModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('Error fetching record audit logs: $e');
      return [];
    }
  }

  // إحصائيات سجل التدقيق
  Future<Map<String, dynamic>> getAuditStats(String companyId) async {
    try {
      final logs = await getAuditLogs(companyId);

      int inserts =
          logs.where((l) => l.action == AuditLogModel.actionInsert).length;
      int updates =
          logs.where((l) => l.action == AuditLogModel.actionUpdate).length;
      int deletes =
          logs.where((l) => l.action == AuditLogModel.actionDelete).length;

      // آخر 7 أيام
      final now = DateTime.now();
      final last7Days = now.subtract(const Duration(days: 7));
      final recentLogs =
          logs.where((l) => l.changedAt.isAfter(last7Days)).length;

      return {
        'total': logs.length,
        'inserts': inserts,
        'updates': updates,
        'deletes': deletes,
        'recent7Days': recentLogs,
      };
    } catch (e) {
      return {
        'total': 0,
        'inserts': 0,
        'updates': 0,
        'deletes': 0,
        'recent7Days': 0,
      };
    }
  }

  // حذف سجلات قديمة (أقدم من تاريخ معين)
  Future<int> deleteOldLogs(DateTime beforeDate) async {
    try {
      final response = await _supabase
          .from('audit_logs')
          .delete()
          .lt('changed_at', beforeDate.toIso8601String())
          .select();

      return response.length;
    } catch (e) {
      if (kDebugMode) print('Error deleting old logs: $e');
      return 0;
    }
  }

  // الحصول على معرف الشركة الحالية
  Future<String?> _getCurrentCompanyId() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return null;

    final response = await _supabase
        .from('user_profiles')
        .select('company_id')
        .eq('id', user.id)
        .maybeSingle();

    return response?['company_id'];
  }
}
