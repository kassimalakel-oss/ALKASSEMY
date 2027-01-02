// lib/services/period_service.dart
// ============================================================
// 📅 خدمة إدارة الفترات المالية - النسخة المحسّنة مع الإنشاء التلقائي
// ============================================================

import 'package:flutter/foundation.dart';
import '../data/offline/offline_cache_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/fiscal_period_model.dart';

import 'package:easy_localization/easy_localization.dart';

/// Selects a previously synchronized fiscal period when the server is
/// unreachable. The server revalidates the period before accepting a document.
FiscalPeriodModel? findCachedFiscalPeriodForDate({
  required Iterable<Map<String, dynamic>> cachedRows,
  required String companyId,
  required DateTime date,
  bool includeClosed = false,
}) {
  final matches = <FiscalPeriodModel>[];
  for (final row in cachedRows) {
    if (row['company_id']?.toString() != companyId ||
        row['is_active'] == false) {
      continue;
    }
    final period = FiscalPeriodModel.fromJson(row);
    if (!includeClosed && period.isClosed) continue;
    if (period.containsDate(date)) matches.add(period);
  }
  matches.sort((a, b) => b.startDate.compareTo(a.startDate));
  return matches.isEmpty ? null : matches.first;
}
class PeriodService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 📅 إدارة الفترات المالية
  // ============================================================

  /// إنشاء فترة مالية جديدة
  Future<FiscalPeriodModel?> createPeriod({
    required String companyId,
    required int periodNumber,
    required String periodName,
    required DateTime startDate,
    required DateTime endDate,
    String? periodType,
    String? parentPeriodId,
  }) async {
    try {
      final normalizedStart = DateTime(startDate.year, startDate.month, startDate.day);
      final normalizedEnd = DateTime(endDate.year, endDate.month, endDate.day);
      if (normalizedEnd.isBefore(normalizedStart)) {
        throw ArgumentError('Period end date must not be before start date.');
      }

      // Reject overlapping active periods for the same company before insert.
      final overlap = await _supabase
          .from('fiscal_periods')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .lte('start_date', normalizedEnd.toIso8601String().split('T').first)
          .gte('end_date', normalizedStart.toIso8601String().split('T').first)
          .limit(1);
      if (overlap.isNotEmpty) {
        throw StateError('An active fiscal period already overlaps this date range.');
      }

      final year = startDate.year;

      final response = await _supabase
          .from('fiscal_periods')
          .insert({
            'company_id': companyId,
            'period_number': periodNumber,
            'period_name': periodName,
            'start_date': startDate.toIso8601String().split('T').first,
            'end_date': endDate.toIso8601String().split('T').first,
            'year': year,
            'period_type': periodType ?? 'monthly',
            'parent_period_id': parentPeriodId,
            'is_closed': false,
            'is_active': true,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      return FiscalPeriodModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error creating period: $e');
      return null;
    }
  }

  /// جلب جميع الفترات المالية لشركة
  Future<List<FiscalPeriodModel>> getPeriods(String companyId) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('year', ascending: false)
          .order('period_number', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await cache.replaceScope(
        companyId: companyId,
        entityType: 'fiscal_periods',
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: 'fiscal_periods',
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(FiscalPeriodModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching periods: $e');
      final cached =
          await cache.getAll(companyId: companyId, entityType: 'fiscal_periods');
      return cached
          .map((record) => FiscalPeriodModel.fromJson(record.payload))
          .toList();
    }
  }

    /// جلب الفترة الحالية (المفتوحة)
  Future<FiscalPeriodModel?> getCurrentPeriod(String companyId) async {
    try {
      final now = DateTime.now();
      final dateStr = now.toIso8601String().split('T').first;

      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('is_closed', false)
          .lte('start_date', dateStr)
          .gte('end_date', dateStr)
          .maybeSingle();

      if (response == null) return null;
      return FiscalPeriodModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching current period: $e');
      return null;
    }
  }

  /// جلب الفترة حسب التاريخ (مع دعم الفترات المغلقة)
  Future<FiscalPeriodModel?> getPeriodByDate(
    String companyId,
    DateTime date, {
    bool includeClosed = false,
  }) async {
    try {
      final dateStr = date.toIso8601String().split('T').first;

      var query = _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .lte('start_date', dateStr)
          .gte('end_date', dateStr);

      // إذا لم نريد تضمين الفترات المغلقة
      if (!includeClosed) {
        query = query.eq('is_closed', false);
      }

      final response = await query.maybeSingle();

      if (response == null) return null;
      return FiscalPeriodModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching period by date: $e');
      // A cached period lets the user queue a document while offline. Its
      // current open/closed state is checked again by the atomic server RPC.
      try {
        final cache = OfflineCacheRepository();
        // getOpenPeriods persists the synchronized snapshot under this exact
        // entity type. Reading 'fiscal_periods' here silently missed every
        // cached open period and made offline document queueing lose its period.
        final openPeriods = await cache.getAll(
          companyId: companyId,
          entityType: 'open_fiscal_periods',
        );
        final allPeriods = includeClosed
            ? await cache.getAll(
                companyId: companyId,
                entityType: 'fiscal_periods',
              )
            : const <OfflineCacheRecord>[];
        return findCachedFiscalPeriodForDate(
          cachedRows: [
            ...openPeriods.map((record) => record.payload),
            ...allPeriods.map((record) => record.payload),
          ],
          companyId: companyId,
          date: date,
          includeClosed: includeClosed,
        );
      } catch (cacheError) {
        if (kDebugMode) {
          print('❌ Error reading cached fiscal periods: $cacheError');
        }
        return null;
      }
    }
  }

  // ============================================================
  // 🆕 الدوال الذكية للإنشاء التلقائي
  // ============================================================

  /// ✅ الحصول على فترة مالية أو إنشاؤها تلقائياً
  /// هذه هي الدالة الرئيسية التي ستستخدمها في جميع أنحاء النظام
  Future<FiscalPeriodModel?> getOrCreatePeriod({
    required String companyId,
    required DateTime date,
    bool autoCreate = false,
    bool autoOpenClosed = false,
  }) async {
    try {
      // 1. البحث عن فترة تغطي التاريخ (مع تضمين المغلقة)
      var period = await getPeriodByDate(
        companyId,
        date,
        includeClosed: true,
      );

      // 2. إذا كانت الفترة موجودة ومفتوحة، إرجاعها
      if (period != null && !period.isClosed) {
        if (kDebugMode) print('✅ Period found: ${period.periodName} (Open)');
        return period;
      }

      // 3. إذا كانت الفترة موجودة ولكنها مغلقة
      if (period != null && period.isClosed) {
        if (autoOpenClosed) {
          if (kDebugMode) {
            print('⚠️ Period ${period.periodName} is closed, reopening...');
          }
          final reopened = await reopenPeriod(period.id!, 'system');
          if (reopened) {
            period = await getPeriodById(period.id!);
            if (period != null && !period.isClosed) {
              if (kDebugMode) print('✅ Period reopened successfully');
              return period;
            }
          }
        }

        // A closed period is a historical accounting boundary. Never create
        // another period over the same dates as a fallback.
        return null;
      }

      // 4. إذا لم توجد فترة، أنشئ واحدة
      if (period == null && autoCreate) {
        if (kDebugMode) {
          print('⚠️ No period found for date, creating new one...');
        }
        return await _createPeriodForDate(companyId, date);
      }

      return null;
    } catch (e) {
      if (kDebugMode) print('❌ Error in getOrCreatePeriod: $e');
      return null;
    }
  }

  /// ✅ إنشاء فترة مالية تلقائياً لتاريخ معين
  Future<FiscalPeriodModel?> _createPeriodForDate(
    String companyId,
    DateTime date,
  ) async {
    try {
      // تحديد بداية ونهاية الفترة (شهرية)
      final startDate = DateTime(date.year, date.month, 1);
      final endDate = date.month == 12
          ? DateTime(date.year, date.month, 31)
          : DateTime(date.year, date.month + 1, 0);

      // التحقق من عدم وجود فترة مكررة
      final existing = await getPeriodByDate(companyId, date);
      if (existing != null) {
        if (kDebugMode) {
          print('⚠️ Period already exists: ${existing.periodName}');
        }
        return existing;
      }

      // إنشاء فترة شهرية
      final period = await createPeriod(
        companyId: companyId,
        periodNumber: date.month,
        periodName: '${_getMonthName(date.month)} ${date.year}',
        startDate: startDate,
        endDate: endDate,
        periodType: 'monthly',
      );

      if (period != null) {
        if (kDebugMode) print('✅ Created period: ${period.periodName}');
      }

      return period;
    } catch (e) {
      if (kDebugMode) print('❌ Error creating period for date: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ التحقق من صحة الفترة للمعاملة (مع الإنشاء التلقائي)
  // ============================================================

  Future<Map<String, dynamic>> validatePeriod({
    required String companyId,
    required DateTime date,
    bool allowClosed = false,
    bool autoCreate = false,
  }) async {
    try {
      // Resolve an existing period first. Reporting may explicitly read a
      // closed period, but validation must never reopen it as a side effect.
      var period = await getPeriodByDate(
        companyId,
        date,
        includeClosed: true,
      );
      if (period == null && autoCreate) {
        period = await getOrCreatePeriod(
          companyId: companyId,
          date: date,
          autoCreate: true,
          autoOpenClosed: false,
        );
      }

      if (period == null) {
        return {
          'valid': false,
          'error': 'tr_local_ce3b2e'.tr(),
          'period': null,
        };
      }

      if (!allowClosed && period.isClosed) {
        return {
          'valid': false,
          'error': 'الفترة المالية (${period.periodName}) مغلقة',
          'period': period,
        };
      }

      return {
        'valid': true,
        'error': null,
        'period': period,
      };
    } catch (e) {
      return {
        'valid': false,
        'error': e.toString(),
        'period': null,
      };
    }
  }

  // ============================================================
  // 📊 باقي الدوال (بدون تغيير)
  // ============================================================

  /// جلب الفترة حسب المعرف
  Future<FiscalPeriodModel?> getPeriodById(String periodId) async {
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('id', periodId)
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) return null;
      return FiscalPeriodModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching period by id: $e');
      return null;
    }
  }

  /// جلب الفترات المفتوحة
  Future<List<FiscalPeriodModel>> getOpenPeriods(String companyId) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('is_closed', false)
          .order('year', ascending: false)
          .order('period_number', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);
      await cache.replaceScope(
        companyId: companyId,
        entityType: 'open_fiscal_periods',
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: 'open_fiscal_periods',
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(FiscalPeriodModel.fromJson).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching open periods: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: 'open_fiscal_periods',
      );
      return cached
          .map((record) => FiscalPeriodModel.fromJson(record.payload))
          .toList();
    }
  }

    /// جلب الفترات المغلقة
  Future<List<FiscalPeriodModel>> getClosedPeriods(String companyId) async {
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('is_closed', true)
          .order('year', ascending: false)
          .order('period_number', ascending: false);

      return response.map((json) => FiscalPeriodModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching closed periods: $e');
      return [];
    }
  }

  /// جلب الفترات حسب السنة
  Future<List<FiscalPeriodModel>> getPeriodsByYear(
      String companyId, int year) async {
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('year', year)
          .order('period_number', ascending: true);

      return response.map((json) => FiscalPeriodModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching periods by year: $e');
      return [];
    }
  }

  /// جلب الفترات حسب النوع
  Future<List<FiscalPeriodModel>> getPeriodsByType(
    String companyId,
    String periodType,
  ) async {
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('period_type', periodType)
          .order('year', ascending: false)
          .order('period_number', ascending: false);

      return response.map((json) => FiscalPeriodModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching periods by type: $e');
      return [];
    }
  }

  /// الحصول على الفترة السابقة (مع مراعاة السنة)
  Future<FiscalPeriodModel?> getPreviousPeriod({
    required String companyId,
    required int periodNumber,
    int? year,
  }) async {
    try {
      if (year != null) {
        if (periodNumber > 1) {
          final response = await _supabase
              .from('fiscal_periods')
              .select()
              .eq('company_id', companyId)
              .eq('is_active', true)
              .eq('year', year)
              .eq('period_number', periodNumber - 1)
              .maybeSingle();

          if (response != null) {
            return FiscalPeriodModel.fromJson(response);
          }
        }

        if (periodNumber == 1) {
          final prevYear = year - 1;
          final response = await _supabase
              .from('fiscal_periods')
              .select()
              .eq('company_id', companyId)
              .eq('is_active', true)
              .eq('year', prevYear)
              .order('period_number', ascending: false)
              .limit(1)
              .maybeSingle();

          if (response != null) {
            return FiscalPeriodModel.fromJson(response);
          }
        }
      }

      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .lt('period_number', periodNumber)
          .order('period_number', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) return null;
      return FiscalPeriodModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching previous period: $e');
      return null;
    }
  }

  /// الحصول على الفترة التالية (مع مراعاة السنة)
  Future<FiscalPeriodModel?> getNextPeriod({
    required String companyId,
    required int periodNumber,
    int? year,
  }) async {
    try {
      if (year != null) {
        final maxResponse = await _supabase
            .from('fiscal_periods')
            .select('period_number')
            .eq('company_id', companyId)
            .eq('is_active', true)
            .eq('year', year)
            .order('period_number', ascending: false)
            .limit(1)
            .maybeSingle();

        if (maxResponse != null) {
          final maxNumber = maxResponse['period_number'] as int;
          if (periodNumber < maxNumber) {
            final response = await _supabase
                .from('fiscal_periods')
                .select()
                .eq('company_id', companyId)
                .eq('is_active', true)
                .eq('year', year)
                .eq('period_number', periodNumber + 1)
                .maybeSingle();

            if (response != null) {
              return FiscalPeriodModel.fromJson(response);
            }
          } else {
            final nextYear = year + 1;
            final response = await _supabase
                .from('fiscal_periods')
                .select()
                .eq('company_id', companyId)
                .eq('is_active', true)
                .eq('year', nextYear)
                .order('period_number', ascending: true)
                .limit(1)
                .maybeSingle();

            if (response != null) {
              return FiscalPeriodModel.fromJson(response);
            }
          }
        }
      }

      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .gt('period_number', periodNumber)
          .order('period_number', ascending: true)
          .limit(1)
          .maybeSingle();

      if (response == null) return null;
      return FiscalPeriodModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching next period: $e');
      return null;
    }
  }

  /// الحصول على الفترة حسب السنة والشهر
  Future<FiscalPeriodModel?> getPeriodByMonth({
    required String companyId,
    required int year,
    required int month,
  }) async {
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('year', year)
          .eq('period_number', month)
          .maybeSingle();

      if (response != null) {
        return FiscalPeriodModel.fromJson(response);
      }

      final startDate = DateTime(year, month, 1);
      final endDate = month == 12
          ? DateTime(year, month, 31)
          : DateTime(year, month + 1, 0);

      final response2 = await _supabase
          .from('fiscal_periods')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .lte('start_date', startDate.toIso8601String().split('T').first)
          .gte('end_date', endDate.toIso8601String().split('T').first)
          .maybeSingle();

      if (response2 == null) return null;
      return FiscalPeriodModel.fromJson(response2);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching period by month: $e');
      return null;
    }
  }

  // ============================================================
  // 📊 دوال إضافية مساعدة
  // ============================================================

  /// جلب جميع السنوات المتاحة
  Future<List<int>> getAvailableYears(String companyId) async {
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select('year')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('year', ascending: false);

      final years = response.map<int>((json) => json['year'] as int).toList();
      return years.toSet().toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching available years: $e');
      return [];
    }
  }

  /// جلب الفترة السابقة المفتوحة
  Future<FiscalPeriodModel?> getPreviousOpenPeriod({
    required String companyId,
    required int periodNumber,
    int? year,
  }) async {
    try {
      final previous = await getPreviousPeriod(
        companyId: companyId,
        periodNumber: periodNumber,
        year: year,
      );

      if (previous == null) return null;
      if (!previous.isClosed) return previous;

      return await getPreviousOpenPeriod(
        companyId: companyId,
        periodNumber: previous.periodNumber,
        year: previous.year,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching previous open period: $e');
      return null;
    }
  }

  /// التحقق من وجود فترة في السنة المحددة
  Future<bool> hasPeriodsInYear(String companyId, int year) async {
    try {
      final response = await _supabase
          .from('fiscal_periods')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('year', year)
          .limit(1);

      return response.isNotEmpty;
    } catch (e) {
      if (kDebugMode) print('❌ Error checking periods in year: $e');
      return false;
    }
  }

  /// جلب نطاق الفترات المتاحة
  Future<Map<String, DateTime?>> getPeriodRange(String companyId) async {
    try {
      final first = await _supabase
          .from('fiscal_periods')
          .select('start_date')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('start_date', ascending: true)
          .limit(1)
          .maybeSingle();

      final last = await _supabase
          .from('fiscal_periods')
          .select('end_date')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('end_date', ascending: false)
          .limit(1)
          .maybeSingle();

      return {
        'firstDate': first != null ? DateTime.parse(first['start_date']) : null,
        'lastDate': last != null ? DateTime.parse(last['end_date']) : null,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting period range: $e');
      return {'firstDate': null, 'lastDate': null};
    }
  }

  // ============================================================
  // 📅 دوال إدارة الفترات
  // ============================================================

  /// إغلاق فترة مالية
  Future<bool> closePeriod(String periodId, String userId) async {
    try {
      final period = await getPeriodById(periodId);
      if (period == null) {
        if (kDebugMode) print('❌ Period not found');
        return false;
      }

      if (period.isClosed) {
        if (kDebugMode) print('⚠️ Period already closed');
        return false;
      }

      await _supabase.from('fiscal_periods').update({
        'is_closed': true,
        'closed_by': userId,
        'closed_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', periodId);

      if (kDebugMode) print('✅ Period $periodId closed successfully');
      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error closing period: $e');
      return false;
    }
  }

  /// فتح فترة مالية (إعادة فتح)
  Future<bool> reopenPeriod(String periodId, String userId) async {
    try {
      final period = await getPeriodById(periodId);
      if (period == null) {
        if (kDebugMode) print('❌ Period not found');
        return false;
      }

      if (!period.isClosed) {
        if (kDebugMode) print('⚠️ Period is already open');
        return false;
      }

      await _supabase.from('fiscal_periods').update({
        'is_closed': false,
        'closed_by': null,
        'closed_at': null,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', periodId);

      if (kDebugMode) print('✅ Period $periodId reopened successfully');
      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error reopening period: $e');
      return false;
    }
  }

  /// تحديث فترة مالية
  Future<FiscalPeriodModel?> updatePeriod({
    required String periodId,
    String? periodName,
    DateTime? startDate,
    DateTime? endDate,
    String? periodType,
  }) async {
    try {
      final data = <String, dynamic>{};
      if (periodName != null) data['period_name'] = periodName;
      if (periodType != null) data['period_type'] = periodType;
      if (startDate != null) {
        data['start_date'] = startDate.toIso8601String().split('T').first;
        data['year'] = startDate.year;
      }
      if (endDate != null) {
        data['end_date'] = endDate.toIso8601String().split('T').first;
      }
      data['updated_at'] = DateTime.now().toIso8601String();

      final response = await _supabase
          .from('fiscal_periods')
          .update(data)
          .eq('id', periodId)
          .select()
          .single();

      return FiscalPeriodModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error updating period: $e');
      return null;
    }
  }

  /// حذف فترة مالية (تعطيل فقط)
  Future<bool> deletePeriod(String periodId, {String? deletedBy}) async {
    try {
      final entries = await _supabase
          .from('journal_entries')
          .select('id')
          .eq('period_id', periodId)
          .limit(1);

      if (entries.isNotEmpty) {
        if (kDebugMode) {
          print('⚠️ Cannot delete period with existing journal entries');
        }
        return false;
      }

      await _supabase.from('fiscal_periods').update({
        'is_active': false,
        'deleted_by': deletedBy,
        'deleted_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', periodId);

      if (kDebugMode) print('✅ Period $periodId deactivated successfully');
      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error deleting period: $e');
      return false;
    }
  }

  // ============================================================
  // 📊 دوال الإحصائيات والتحقق
  // ============================================================

  /// إحصائيات الفترات
  Future<Map<String, dynamic>> getPeriodStatistics(String companyId) async {
    try {
      final periods = await getPeriods(companyId);
      final openPeriods = periods.where((p) => p.isOpen).length;
      final closedPeriods = periods.where((p) => p.isClosed).length;
      final yearlyPeriods = periods.where((p) => p.isYearly).length;
      final quarterlyPeriods = periods.where((p) => p.isQuarterly).length;
      final monthlyPeriods = periods.where((p) => p.isMonthly).length;

      return {
        'totalPeriods': periods.length,
        'openPeriods': openPeriods,
        'closedPeriods': closedPeriods,
        'yearlyPeriods': yearlyPeriods,
        'quarterlyPeriods': quarterlyPeriods,
        'monthlyPeriods': monthlyPeriods,
        'firstPeriod': periods.isNotEmpty ? periods.last : null,
        'lastPeriod': periods.isNotEmpty ? periods.first : null,
        'currentPeriod': await getCurrentPeriod(companyId),
        'availableYears': periods.map((p) => p.year).toSet().toList()..sort(),
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting period statistics: $e');
      return {
        'totalPeriods': 0,
        'openPeriods': 0,
        'closedPeriods': 0,
        'yearlyPeriods': 0,
        'quarterlyPeriods': 0,
        'monthlyPeriods': 0,
        'firstPeriod': null,
        'lastPeriod': null,
        'currentPeriod': null,
        'availableYears': [],
      };
    }
  }

  /// التحقق من تداخل الفترات
  Future<bool> hasOverlap({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? excludePeriodId,
  }) async {
    try {
      var query = _supabase
          .from('fiscal_periods')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .filter(
              'start_date', 'lte', endDate.toIso8601String().split('T').first)
          .filter(
              'end_date', 'gte', startDate.toIso8601String().split('T').first);

      if (excludePeriodId != null) {
        query = query.neq('id', excludePeriodId);
      }

      final result = await query;
      return result.isNotEmpty;
    } catch (e) {
      if (kDebugMode) print('❌ Error checking overlap: $e');
      return true;
    }
  }

  /// التحقق من إمكانية إغلاق الفترة
  Future<Map<String, dynamic>> canClosePeriod({
    required String companyId,
    required String periodId,
  }) async {
    try {
      final period = await getPeriodById(periodId);
      if (period == null) {
        return {'canClose': false, 'reason': 'tr_local_ad632b'.tr()};
      }

      if (period.isClosed) {
        return {'canClose': false, 'reason': 'tr_local_51800f'.tr()};
      }

      final unpostedEntries = await _supabase
          .from('journal_entries')
          .select('id')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .eq('is_posted', false)
          .limit(1);

      if (unpostedEntries.isNotEmpty) {
        return {
          'canClose': false,
          'reason': 'tr_local_e93746'.tr()
        };
      }

      final closingEntries = await _supabase
          .from('journal_entries')
          .select('id')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .eq('entry_type', 'CLOSING')
          .limit(1);

      if (closingEntries.isNotEmpty) {
        return {'canClose': false, 'reason': 'tr_local_70477e'.tr()};
      }

      return {'canClose': true, 'reason': null};
    } catch (e) {
      return {'canClose': false, 'reason': e.toString()};
    }
  }

  // ============================================================
  // 📅 إنشاء فترات السنة
  // ============================================================

  /// إنشاء فترات السنة المالية تلقائياً (شهرية)
  Future<List<FiscalPeriodModel>> generateYearPeriods({
    required String companyId,
    required int year,
  }) async {
    final periods = <FiscalPeriodModel>[];

    try {
      final existing = await getPeriodsByYear(companyId, year);
      final existingMonths = existing
          .where((period) => period.isMonthly)
          .map((period) => period.periodNumber)
          .toSet();

      for (int month = 1; month <= 12; month++) {
        if (existingMonths.contains(month)) continue;
        final startDate = DateTime(year, month, 1);
        final endDate = month == 12
            ? DateTime(year, month, 31)
            : DateTime(year, month + 1, 0);

        final period = await createPeriod(
          companyId: companyId,
          periodNumber: month,
          periodName: 'شهر ${_getMonthName(month)} $year',
          startDate: startDate,
          endDate: endDate,
          periodType: 'monthly',
        );

        if (period != null) {
          periods.add(period);
          if (kDebugMode) print('✅ Created period: ${period.periodName}');
        }
      }

      if (kDebugMode) {
        print('✅ Generated ${periods.length} periods for year $year');
      }
      return periods;
    } catch (e) {
      if (kDebugMode) print('❌ Error generating year periods: $e');
      return periods;
    }
  }

  // ============================================================
  // 📊 ملخص الفترة
  // ============================================================

  /// جلب ملخص الفترة (الإيرادات والمصروفات والأرباح)
  Future<Map<String, dynamic>> getPeriodSummary({
    required String companyId,
    required String periodId,
  }) async {
    try {
      final period = await getPeriodById(periodId);
      if (period == null) {
        return {
          'success': false,
          'error': 'tr_local_ad632b'.tr(),
        };
      }

      final result = await _supabase.rpc('get_period_summary', params: {
        'p_company_id': companyId,
        'p_period_id': periodId,
      });

      return {
        'success': true,
        'period': period,
        'summary': result,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error getting period summary: $e');
      return {
        'success': false,
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 🌙 اسم الشهر (دالة مساعدة)
  // ============================================================

  String _getMonthName(int month) {
    final months = [
      'tr_local_268db6'.tr(),
      'tr_local_00c75a'.tr(),
      'tr_local_1b4c6e'.tr(),
      'tr_local_be5752'.tr(),
      'tr_local_12b6fc'.tr(),
      'tr_local_168bed'.tr(),
      'tr_local_081d25'.tr(),
      'tr_local_ad5310'.tr(),
      'tr_local_827210'.tr(),
      'tr_local_be1964'.tr(),
      'tr_local_4f4173'.tr(),
      'tr_local_fcbc1f'.tr()
    ];
    return months[month - 1];
  }
}
