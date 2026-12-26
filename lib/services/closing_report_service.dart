// lib/services/closing_report_service.dart

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/period_service.dart';
import '../../models/fiscal_period_model.dart';
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class ClosingReportService {
  final SupabaseClient _supabase = Supabase.instance.client;
  final PeriodService _periodService = PeriodService();

  // ============================================================
  // 📊 توليد تقرير الإقفال الكامل
  // ============================================================
  Future<ClosingReport> generateClosingReport({
    required String companyId,
    required String periodId,
  }) async {
    try {
      // جلب الفترة
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        throw Exception('tr_local_ad632b'.tr());
      }

      // جلب جميع قيود الإقفال
      final closingEntries = await _supabase
          .from('journal_entries')
          .select('''
            *,
            journal_details (
              *,
              account:accounts(*)
            )
          ''')
          .eq('company_id', companyId)
          .eq('period_id', periodId)
          .eq('entry_type', 'CLOSING')
          .eq('is_posted', true);

      // تحليل القيود
      List<ClosingEntrySummary> summaries = [];
      double totalRevenue = 0;
      double totalExpenses = 0;
      double netIncome = 0;

      for (var entry in closingEntries) {
        final entryType = entry['entry_type'] ?? '';
        final description = entry['description'] ?? '';
        final lines = entry['journal_details'] as List? ?? [];

        double debit = 0;
        double credit = 0;

        for (var line in lines) {
          final debitAmount = (line['debit'] ?? 0).toDouble();
          final creditAmount = (line['credit'] ?? 0).toDouble();

          debit += debitAmount;
          credit += creditAmount;

          // حساب الإجماليات حسب نوع القيد
          if (entryType == 'REVENUE_CLOSING') {
            totalRevenue = credit;
          } else if (entryType == 'EXPENSE_CLOSING') {
            totalExpenses = debit;
          }
        }

        final summaryLines = lines.map((l) {
          final account = l['account'] as Map<String, dynamic>? ?? {};
          return ClosingLineSummary(
            accountName: account['name_ar'] ?? account['name'] ?? 'غير معروف',
            accountCode: account['code'] ?? '',
            debit: (l['debit'] ?? 0).toDouble(),
            credit: (l['credit'] ?? 0).toDouble(),
          );
        }).toList();

        summaries.add(ClosingEntrySummary(
          entryType: entryType,
          description: description,
          debit: debit,
          credit: credit,
          lines: summaryLines,
        ));
      }

      netIncome = totalRevenue - totalExpenses;

      return ClosingReport(
        periodId: period.id!,
        periodName: period.periodName,
        periodNumber: period.periodNumber,
        closingDate: DateTime.now(),
        summaries: summaries,
        totalRevenue: totalRevenue,
        totalExpenses: totalExpenses,
        netIncome: netIncome,
        isProfitable: netIncome > 0,
        entriesCount: closingEntries.length,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error generating closing report: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 توليد ملخص الإقفال
  // ============================================================
  Future<ClosingSummary> generateClosingSummary({
    required String companyId,
    required String periodId,
  }) async {
    try {
      final report = await generateClosingReport(
        companyId: companyId,
        periodId: periodId,
      );

      return ClosingSummary(
        periodName: report.periodName,
        periodNumber: report.periodNumber,
        closingDate: report.closingDate,
        totalRevenue: report.totalRevenue,
        totalExpenses: report.totalExpenses,
        netIncome: report.netIncome,
        isProfitable: report.isProfitable,
        entriesCount: report.entriesCount,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error generating closing summary: $e');
      rethrow;
    }
  }

  // ============================================================
  // 📊 جلب تقرير الإقفال حسب الفترة
  // ============================================================
  Future<ClosingReport?> getClosingReportByPeriodId({
    required String periodId,
  }) async {
    try {
      final response = await _supabase.from('fiscal_periods').select('''
            *,
            closing_operations (
              *,
              journal_entries (
                *,
                journal_details (
                  *,
                  account:accounts(*)
                )
              )
            )
          ''').eq('id', periodId).maybeSingle();

      if (response == null) return null;

      final period = FiscalPeriodModel.fromJson(response);
      final operations = response['closing_operations'] as List? ?? [];

      List<ClosingEntrySummary> summaries = [];
      double totalRevenue = 0;
      double totalExpenses = 0;

      for (var op in operations) {
        final entry = op['journal_entries'] as Map<String, dynamic>?;
        if (entry == null) continue;

        final lines = entry['journal_details'] as List? ?? [];
        double debit = 0;
        double credit = 0;

        final summaryLines = lines.map((l) {
          final account = l['account'] as Map<String, dynamic>? ?? {};
          final debitAmount = (l['debit'] ?? 0).toDouble();
          final creditAmount = (l['credit'] ?? 0).toDouble();

          debit += debitAmount;
          credit += creditAmount;

          return ClosingLineSummary(
            accountName: account['name_ar'] ?? account['name'] ?? 'غير معروف',
            accountCode: account['code'] ?? '',
            debit: debitAmount,
            credit: creditAmount,
          );
        }).toList();

        final entryType = op['operation_type'] ?? '';
        if (entryType == 'REVENUE_CLOSING') {
          totalRevenue = credit;
        } else if (entryType == 'EXPENSE_CLOSING') {
          totalExpenses = debit;
        }

        summaries.add(ClosingEntrySummary(
          entryType: entryType,
          description: entry['description'] ?? '',
          debit: debit,
          credit: credit,
          lines: summaryLines,
        ));
      }

      final netIncome = totalRevenue - totalExpenses;

      return ClosingReport(
        periodId: period.id!,
        periodName: period.periodName,
        periodNumber: period.periodNumber,
        closingDate: period.closedAt ?? DateTime.now(),
        summaries: summaries,
        totalRevenue: totalRevenue,
        totalExpenses: totalExpenses,
        netIncome: netIncome,
        isProfitable: netIncome > 0,
        entriesCount: operations.length,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching closing report by period: $e');
      return null;
    }
  }

  // ============================================================
  // 📊 جلب تقرير الإقفال حسب النطاق الزمني
  // ============================================================
  Future<List<ClosingReport>> getClosingReportsByDateRange({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      final periods = await _supabase
          .from('fiscal_periods')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_closed', true)
          .gte('closed_at', startDate.toIso8601String())
          .lte('closed_at', endDate.toIso8601String())
          .order('closed_at', ascending: false);

      List<ClosingReport> reports = [];
      for (var p in periods) {
        final report = await getClosingReportByPeriodId(
          periodId: p['id'],
        );
        if (report != null) {
          reports.add(report);
        }
      }

      return reports;
    } catch (e) {
      if (kDebugMode) {
        print('❌ Error fetching closing reports by date range: $e');
      }
      return [];
    }
  }

  // ============================================================
  // 📊 إحصائيات الإقفال
  // ============================================================
  Future<ClosingStatistics> getClosingStatistics({
    required String companyId,
    required int year,
  }) async {
    try {
      final startDate = DateTime(year, 1, 1);
      final endDate = DateTime(year, 12, 31);

      final reports = await getClosingReportsByDateRange(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
      );

      int totalClosings = reports.length;
      double totalRevenue = 0;
      double totalExpenses = 0;
      double totalNetIncome = 0;
      int profitableMonths = 0;
      int lossMonths = 0;

      for (var report in reports) {
        totalRevenue += report.totalRevenue;
        totalExpenses += report.totalExpenses;
        totalNetIncome += report.netIncome;
        if (report.isProfitable) {
          profitableMonths++;
        } else {
          lossMonths++;
        }
      }

      return ClosingStatistics(
        year: year,
        totalClosings: totalClosings,
        totalRevenue: totalRevenue,
        totalExpenses: totalExpenses,
        totalNetIncome: totalNetIncome,
        averageNetIncome:
            totalClosings > 0 ? totalNetIncome / totalClosings : 0,
        profitableMonths: profitableMonths,
        lossMonths: lossMonths,
        bestMonth: reports.isNotEmpty
            ? reports.reduce((a, b) => a.netIncome > b.netIncome ? a : b)
            : null,
        worstMonth: reports.isNotEmpty
            ? reports.reduce((a, b) => a.netIncome < b.netIncome ? a : b)
            : null,
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error getting closing statistics: $e');
      return ClosingStatistics(
        year: year,
        totalClosings: 0,
        totalRevenue: 0,
        totalExpenses: 0,
        totalNetIncome: 0,
        averageNetIncome: 0,
        profitableMonths: 0,
        lossMonths: 0,
        bestMonth: null,
        worstMonth: null,
      );
    }
  }
}

// ============================================================
// 📦 النماذج
// ============================================================

class ClosingReport {
  final String periodId;
  final String periodName;
  final int periodNumber;
  final DateTime closingDate;
  final List<ClosingEntrySummary> summaries;
  final double totalRevenue;
  final double totalExpenses;
  final double netIncome;
  final bool isProfitable;
  final int entriesCount;

  ClosingReport({
    required this.periodId,
    required this.periodName,
    required this.periodNumber,
    required this.closingDate,
    required this.summaries,
    required this.totalRevenue,
    required this.totalExpenses,
    required this.netIncome,
    required this.isProfitable,
    required this.entriesCount,
  });

  double get profitMargin =>
      totalRevenue > 0 ? (netIncome / totalRevenue) * 100 : 0;

  String get formattedTotalRevenue => totalRevenue.toStringAsFixed(2);
  String get formattedTotalExpenses => totalExpenses.toStringAsFixed(2);
  String get formattedNetIncome => netIncome.toStringAsFixed(2);
  String get formattedProfitMargin => profitMargin.toStringAsFixed(2);
}

class ClosingEntrySummary {
  final String entryType;
  final String description;
  final double debit;
  final double credit;
  final List<ClosingLineSummary> lines;

  ClosingEntrySummary({
    required this.entryType,
    required this.description,
    required this.debit,
    required this.credit,
    required this.lines,
  });

  double get totalAmount => debit + credit;
  String get formattedDebit => debit.toStringAsFixed(2);
  String get formattedCredit => credit.toStringAsFixed(2);
  String get formattedTotal => totalAmount.toStringAsFixed(2);

  String get entryTypeName {
    switch (entryType) {
      case 'REVENUE_CLOSING':
        return 'tr_local_f6dd68'.tr();
      case 'EXPENSE_CLOSING':
        return 'tr_local_210ae1'.tr();
      case 'INCOME_SUMMARY':
        return 'tr_local_cfe604'.tr();
      case 'RETAINED_EARNINGS':
        return 'tr_local_9b0a29'.tr();
      default:
        return entryType;
    }
  }
}

class ClosingLineSummary {
  final String accountName;
  final String accountCode;
  final double debit;
  final double credit;

  ClosingLineSummary({
    required this.accountName,
    required this.accountCode,
    required this.debit,
    required this.credit,
  });

  double get amount => debit + credit;
  String get formattedDebit => debit.toStringAsFixed(2);
  String get formattedCredit => credit.toStringAsFixed(2);
  String get formattedAmount => amount.toStringAsFixed(2);

  bool get isDebit => debit > 0;
  bool get isCredit => credit > 0;
}

class ClosingSummary {
  final String periodName;
  final int periodNumber;
  final DateTime closingDate;
  final double totalRevenue;
  final double totalExpenses;
  final double netIncome;
  final bool isProfitable;
  final int entriesCount;

  ClosingSummary({
    required this.periodName,
    required this.periodNumber,
    required this.closingDate,
    required this.totalRevenue,
    required this.totalExpenses,
    required this.netIncome,
    required this.isProfitable,
    required this.entriesCount,
  });

  double get profitMargin =>
      totalRevenue > 0 ? (netIncome / totalRevenue) * 100 : 0;
  String get formattedNetIncome => netIncome.toStringAsFixed(2);
  String get formattedProfitMargin => profitMargin.toStringAsFixed(2);

  String get status => isProfitable ? 'ربح ✅' : 'tr_local_0feaa9'.tr();
  Color get statusColor => isProfitable ? Colors.green : Colors.red;
}

class ClosingStatistics {
  final int year;
  final int totalClosings;
  final double totalRevenue;
  final double totalExpenses;
  final double totalNetIncome;
  final double averageNetIncome;
  final int profitableMonths;
  final int lossMonths;
  final ClosingReport? bestMonth;
  final ClosingReport? worstMonth;

  ClosingStatistics({
    required this.year,
    required this.totalClosings,
    required this.totalRevenue,
    required this.totalExpenses,
    required this.totalNetIncome,
    required this.averageNetIncome,
    required this.profitableMonths,
    required this.lossMonths,
    this.bestMonth,
    this.worstMonth,
  });

  double get profitMargin =>
      totalRevenue > 0 ? (totalNetIncome / totalRevenue) * 100 : 0;
  String get formattedTotalRevenue => totalRevenue.toStringAsFixed(2);
  String get formattedTotalExpenses => totalExpenses.toStringAsFixed(2);
  String get formattedTotalNetIncome => totalNetIncome.toStringAsFixed(2);
  String get formattedAverageNetIncome => averageNetIncome.toStringAsFixed(2);
  String get formattedProfitMargin => profitMargin.toStringAsFixed(2);
}
