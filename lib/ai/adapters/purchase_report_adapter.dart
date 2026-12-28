// lib/ai/adapters/purchase_report_adapter.dart

import '../../services/purchase_report_service.dart';
import '../../services/party_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة تقارير المشتريات
class PurchaseReportAdapter {
  final PurchaseReportService _purchaseReportService;
  final PartyService _partyService;

  PurchaseReportAdapter({
    PurchaseReportService? purchaseReportService,
    PartyService? partyService,
  })  : _purchaseReportService =
            purchaseReportService ?? PurchaseReportService(),
        _partyService = partyService ?? PartyService();

  // ============================================================
  // 📊 تقرير المشتريات العام
  // ============================================================
  Future<Map<String, dynamic>> getPurchaseReport(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'purchases': [], 'summary': {}},
        };
      }

      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final partyId = params['partyId'] as String?;
      final status = params['status'] as String?;
      final targetCurrency = params['targetCurrencyCode'] as String?;
      final branchId = params['branchId'] as String?;

      final report = await _purchaseReportService.getPurchaseReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        partyId: partyId,
        status: status,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );

      return {
        'success': true,
        'message': 'tr_local_e516c4'.tr(),
        'data': report,
        'command': 'get_purchase_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المشتريات: $e',
        'data': {'purchases': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المشتريات حسب الجهة
  // ============================================================
  Future<Map<String, dynamic>> getPurchasesByParty(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'parties': []},
        };
      }

      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final targetCurrency = params['targetCurrencyCode'] as String?;
      final branchId = params['branchId'] as String?;

      final report = await _purchaseReportService.getPurchasesByPartyReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );

      // ترتيب حسب إجمالي المشتريات (تنازلي)
      report.sort((a, b) =>
          (b['total_amount'] as double).compareTo(a['total_amount'] as double));

      // ✅ حساب الإجمالي الكلي
      double totalAmount = 0;
      for (final party in report) {
        totalAmount += (party['total_amount'] as double?) ?? 0;
      }

      return {
        'success': true,
        'message': 'tr_local_53f687'.tr(),
        'data': {
          'count': report.length,
          'totalAmount': totalAmount,
          'parties': report,
        },
        'command': 'get_purchases_by_party',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المشتريات حسب الجهة: $e',
        'data': {'parties': []},
      };
    }
  }

  // ============================================================
  // 📊 كشف حساب جهة (مورد)
  // ============================================================
  Future<Map<String, dynamic>> getPurchasePartyStatement(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'party': null, 'transactions': [], 'summary': {}},
        };
      }

      final partyId = params['partyId'] as String?;
      final partyName = (params['partyName'] as String?)?.trim();
      String? resolvedPartyId = partyId;

      if ((resolvedPartyId == null || resolvedPartyId.isEmpty) &&
          partyName != null &&
          partyName.isNotEmpty) {
        final matches = await _partyService.searchParties(
          companyId,
          partyName,
          role: 'supplier',
        );
        if (matches.length == 1) {
          resolvedPartyId = matches.single.id;
        } else if (matches.length > 1) {
          final normalizedName = partyName.toLowerCase();
          final exactMatches = matches.where((party) =>
              party.fullName.trim().toLowerCase() == normalizedName ||
              party.code.trim().toLowerCase() == normalizedName).toList();
          if (exactMatches.length == 1) {
            resolvedPartyId = exactMatches.single.id;
          } else {
            return {
              'success': false,
              'message':
                  'تم العثور على أكثر من مورد أو جهة مطابقة للاسم. حدّد الاسم الكامل أو رمز المورد.',
              'data': {
                'candidates': matches.take(8).map((party) => {
                  'id': party.id,
                  'name': party.fullName,
                  'code': party.code,
                  'type': party.partyType,
                }).toList(),
              },
            };
          }
        }
      }

      if (resolvedPartyId == null || resolvedPartyId.isEmpty) {
        return {
          'success': false,
          'message': 'لم أتمكن من تحديد المورد. أرسل اسمه أو رمزه بوضوح.',
        };
      }

      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final targetCurrency = params['targetCurrencyCode'] as String?;
      final branchId = params['branchId'] as String?;

      final statement = await _purchaseReportService.getPartyStatement(
        companyId: companyId,
        partyId: resolvedPartyId,
        startDate: startDate,
        endDate: endDate,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );

      return {
        'success': true,
        'message': 'tr_local_debb36'.tr(),
        'data': statement,
        'command': 'get_purchase_party_statement',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في كشف حساب المورد: $e',
        'data': {'party': null, 'transactions': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير مرتجعات المشتريات
  // ============================================================
  Future<Map<String, dynamic>> getPurchaseReturnsReport(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'returns': [], 'summary': {}},
        };
      }

      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final partyId = params['partyId'] as String?;
      final targetCurrency = params['targetCurrencyCode'] as String?;
      final branchId = params['branchId'] as String?;

      final report = await _purchaseReportService.getPurchaseReturnsReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        partyId: partyId,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );

      return {
        'success': true,
        'message': 'tr_local_e535ff'.tr(),
        'data': report,
        'command': 'get_purchase_returns_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير مرتجعات المشتريات: $e',
        'data': {'returns': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المشتريات اليومية
  // ============================================================
  Future<Map<String, dynamic>> getDailyPurchaseReport(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {},
        };
      }

      final date = params['date'] as DateTime? ?? DateTime.now();
      final targetCurrency = params['targetCurrencyCode'] as String?;
      final branchId = params['branchId'] as String?;

      final startDate = DateTime(date.year, date.month, date.day);
      final endDate = startDate.add(const Duration(days: 1));

      final report = await _purchaseReportService.getPurchaseReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        targetCurrencyCode: targetCurrency,
        branchId: branchId,
      );

      final summary = report['summary'] as Map<String, dynamic>;

      return {
        'success': true,
        'message': 'tr_local_5d36aa'.tr(),
        'data': {
          'date': date.toString().split(' ').first,
          'total_purchases': summary['total_amount'] ?? 0,
          'total_count': summary['total_count'] ?? 0,
          'purchases': report['purchases'] ?? [],
        },
        'command': 'get_daily_purchase_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المشتريات اليومية: $e',
        'data': {},
      };
    }
  }
}
