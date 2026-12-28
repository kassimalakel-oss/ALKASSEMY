// lib/ai/adapters/sales_report_adapter.dart

import '../../services/sales_report_service.dart';
import '../../services/party_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة تقارير المبيعات
class SalesReportAdapter {
  final SalesReportService _salesReportService;
  final PartyService _partyService;

  SalesReportAdapter({
    SalesReportService? salesReportService,
    PartyService? partyService,
  })  : _salesReportService = salesReportService ?? SalesReportService(),
        _partyService = partyService ?? PartyService();

  // ============================================================
  // 📊 تقرير المبيعات العام
  // ============================================================
  Future<Map<String, dynamic>> getSalesReport(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'sales': [], 'summary': {}},
        };
      }

      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final partyId = params['partyId'] as String?;
      final customerName = params['customerName'] as String?;
      final status = params['status'] as String?;
      final paymentStatus = params['paymentStatus'] as String?;
      final transactionType = params['transactionType'] as String? ?? 'all';
      final branchId = params['branchId'] as String?;

      // إذا تم إعطاء اسم العميل، نبحث عن partyId
      String? finalPartyId = partyId;
      if (customerName != null &&
          customerName.isNotEmpty &&
          finalPartyId == null) {
        final parties = await _partyService.searchParties(
          companyId,
          customerName,
          role: 'customer',
        );
        if (parties.isEmpty) {
          return {
            'success': false,
            'message': 'لم أعثر على عميل بهذا الاسم؛ لم يتم عرض تقرير لجميع العملاء.',
            'data': {'sales': [], 'summary': {}},
          };
        }
        if (parties.length == 1) {
          finalPartyId = parties.single.id;
        } else if (parties.length > 1) {
          final normalizedName = customerName.trim().toLowerCase();
          final exactMatches = parties.where((party) =>
              party.fullName.trim().toLowerCase() == normalizedName ||
              party.code.trim().toLowerCase() == normalizedName).toList();
          if (exactMatches.length == 1) {
            finalPartyId = exactMatches.single.id;
          } else {
            return {
              'success': false,
              'message':
                  'تم العثور على أكثر من عميل مطابق. حدّد الاسم الكامل أو رمز العميل.',
              'data': {
                'candidates': parties.take(8).map((party) => {
                  'id': party.id,
                  'name': party.fullName,
                  'code': party.code,
                }).toList(),
              },
            };
          }
        }
      }

      final report = await _salesReportService.getSalesReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        partyId: finalPartyId,
        status: status,
        transactionType: transactionType,
        branchId: branchId,
      );

      // تصفية حسب حالة الدفع إذا كانت محددة
      var sales = report['sales'] as List<Map<String, dynamic>>;
      if (paymentStatus != null) {
        sales =
            sales.where((s) => s['payment_status'] == paymentStatus).toList();
      }

      final summary = report['summary'] as Map<String, dynamic>;

      return {
        'success': true,
        'message': 'tr_local_0030d1'.tr(),
        'data': {
          'sales': sales,
          'summary': {
            ...summary,
            'filtered_count': sales.length,
          },
        },
        'command': 'get_sales_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المبيعات: $e',
        'data': {'sales': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المبيعات حسب الجهة
  // ============================================================
  Future<Map<String, dynamic>> getSalesByParty(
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
      final branchId = params['branchId'] as String?;
      final limit = params['limit'] as int? ?? 20;

      final report = await _salesReportService.getSalesByPartyReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        branchId: branchId,
      );

      // ترتيب حسب إجمالي المبيعات (تنازلي)
      report.sort((a, b) =>
          (b['total_amount'] as double).compareTo(a['total_amount'] as double));

      // تطبيق الحد
      final limitedReport = report.take(limit).toList();

      return {
        'success': true,
        'message': 'tr_local_3c0730'.tr(),
        'data': {
          'count': limitedReport.length,
          'parties': limitedReport,
        },
        'command': 'get_sales_by_party',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المبيعات حسب الجهة: $e',
        'data': {'parties': []},
      };
    }
  }

  // ============================================================
  // 📊 كشف حساب جهة
  // ============================================================
  Future<Map<String, dynamic>> getPartyStatement(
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
      final partyName = params['partyName'] as String?;
      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final branchId = params['branchId'] as String?;

      String? finalPartyId = partyId;
      if (partyName != null &&
          partyName.isNotEmpty &&
          (finalPartyId == null || finalPartyId.isEmpty)) {
        final parties = await _partyService.searchParties(
          companyId,
          partyName,
        );
        if (parties.length == 1) {
          finalPartyId = parties.single.id;
        } else if (parties.length > 1) {
          final normalizedName = partyName.trim().toLowerCase();
          final exactMatches = parties.where((party) =>
              party.fullName.trim().toLowerCase() == normalizedName ||
              party.code.trim().toLowerCase() == normalizedName).toList();
          if (exactMatches.length == 1) {
            finalPartyId = exactMatches.single.id;
          } else {
            return {
              'success': false,
              'message':
                  'تم العثور على أكثر من جهة مطابقة. حدّد الاسم الكامل أو رمز العميل/المورد.',
              'data': {
                'candidates': parties.take(8).map((party) => {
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

      if (finalPartyId == null || finalPartyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_21ba94'.tr(),
        };
      }

      final statement = await _salesReportService.getPartyStatement(
        companyId: companyId,
        partyId: finalPartyId,
        startDate: startDate,
        endDate: endDate,
        branchId: branchId,
      );

      return {
        'success': true,
        'message': 'tr_local_0dffd4'.tr(),
        'data': statement,
        'command': 'get_party_statement',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في كشف حساب الجهة: $e',
        'data': {'party': null, 'transactions': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير مرتجعات المبيعات
  // ============================================================
  Future<Map<String, dynamic>> getSalesReturnsReport(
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
      final customerName = params['customerName'] as String?;
      final status = params['status'] as String?;
      final branchId = params['branchId'] as String?;

      String? finalPartyId = partyId;
      if (customerName != null &&
          customerName.isNotEmpty &&
          finalPartyId == null) {
        final parties = await _partyService.searchParties(
          companyId,
          customerName,
          role: 'customer',
        );
        if (parties.isEmpty) {
          return {
            'success': false,
            'message': 'لم أعثر على عميل بهذا الاسم؛ لم يتم عرض تقرير لجميع العملاء.',
            'data': {'returns': [], 'summary': {}},
          };
        }
        if (parties.length == 1) {
          finalPartyId = parties.single.id;
        } else if (parties.length > 1) {
          final normalizedName = customerName.trim().toLowerCase();
          final exactMatches = parties.where((party) =>
              party.fullName.trim().toLowerCase() == normalizedName ||
              party.code.trim().toLowerCase() == normalizedName).toList();
          if (exactMatches.length == 1) {
            finalPartyId = exactMatches.single.id;
          } else {
            return {
              'success': false,
              'message':
                  'تم العثور على أكثر من عميل مطابق. حدّد الاسم الكامل أو رمز العميل.',
              'data': {
                'candidates': parties.take(8).map((party) => {
                  'id': party.id,
                  'name': party.fullName,
                  'code': party.code,
                }).toList(),
              },
            };
          }
        }
      }

      final report = await _salesReportService.getSalesReturnsReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        partyId: finalPartyId,
        branchId: branchId,
      );

      var returns = report['returns'] as List<Map<String, dynamic>>;
      if (status != null) {
        returns = returns.where((r) => r['status'] == status).toList();
      }

      return {
        'success': true,
        'message': 'tr_local_a70510'.tr(),
        'data': {
          'returns': returns,
          'summary': {
            ...report['summary'] as Map<String, dynamic>,
            'filtered_count': returns.length,
          },
        },
        'command': 'get_sales_returns_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير مرتجعات المبيعات: $e',
        'data': {'returns': [], 'summary': {}},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المبيعات اليومية
  // ============================================================
  Future<Map<String, dynamic>> getDailySalesReport(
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
      final branchId = params['branchId'] as String?;

      final startDate = DateTime(date.year, date.month, date.day);
      final endDate = startDate.add(const Duration(days: 1));

      final report = await _salesReportService.getSalesReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        branchId: branchId,
      );

      final sales = report['sales'] as List<Map<String, dynamic>>;
      final summary = report['summary'] as Map<String, dynamic>;

      return {
        'success': true,
        'message': 'tr_local_e5d838'.tr(),
        'data': {
          'date': date.toString().split(' ').first,
          'total_sales': summary['total_amount'] ?? 0,
          'total_count': summary['total_count'] ?? 0,
          'sales_by_currency': summary['sales_by_currency'] ?? {},
          'sales': sales,
        },
        'command': 'get_daily_sales_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المبيعات اليومية: $e',
        'data': {},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المبيعات الشهرية
  // ============================================================
  Future<Map<String, dynamic>> getMonthlySalesReport(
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

      final year = params['year'] as int? ?? DateTime.now().year;
      final branchId = params['branchId'] as String?;

      final monthlyData = <Map<String, dynamic>>[];
      double totalYearSales = 0;

      for (int month = 1; month <= 12; month++) {
        final startDate = DateTime(year, month, 1);
        final endDate = month == 12
            ? DateTime(year, month, 31)
            : DateTime(year, month + 1, 0);

        final report = await _salesReportService.getSalesReport(
          companyId: companyId,
          startDate: startDate,
          endDate: endDate,
          branchId: branchId,
        );

        final summary = report['summary'] as Map<String, dynamic>;
        final monthSales = (summary['total_amount'] as double?) ?? 0;
        totalYearSales += monthSales;

        monthlyData.add({
          'month': month,
          'month_name': _getMonthName(month),
          'total_sales': monthSales,
          'count': summary['total_count'] ?? 0,
        });
      }

      return {
        'success': true,
        'message': 'tr_local_e58049'.tr(),
        'data': {
          'year': year,
          'total_year_sales': totalYearSales,
          'months': monthlyData,
          'average_monthly': totalYearSales / 12,
        },
        'command': 'get_monthly_sales_report',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المبيعات الشهرية: $e',
        'data': {},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المبيعات حسب المنتج
  // ============================================================
  Future<Map<String, dynamic>> getSalesByProduct(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'products': []},
        };
      }

      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final branchId = params['branchId'] as String?;
      final limit = params['limit'] as int? ?? 20;

      // جلب جميع فواتير المبيعات
      final report = await _salesReportService.getSalesReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        branchId: branchId,
      );

      final sales = report['sales'] as List<Map<String, dynamic>>;

      // تجميع المبيعات حسب المنتج
      final productSales = <String, Map<String, dynamic>>{};

      for (final sale in sales) {
        final productNameKey = sale['product_name'] ?? 'غير محدد';
        final amount = sale['total_amount'] as double;

        if (!productSales.containsKey(productNameKey)) {
          productSales[productNameKey] = {
            'product_name': productNameKey,
            'total_sales': 0.0,
            'count': 0,
          };
        }
        productSales[productNameKey]!['total_sales'] =
            (productSales[productNameKey]!['total_sales'] as double) + amount;
        productSales[productNameKey]!['count'] =
            (productSales[productNameKey]!['count'] as int) + 1;
      }

      // تحويل إلى قائمة وترتيب
      var productList = productSales.values.toList();
      productList.sort((a, b) =>
          (b['total_sales'] as double).compareTo(a['total_sales'] as double));

      // تطبيق الحد
      if (limit > 0 && productList.length > limit) {
        productList = productList.take(limit).toList();
      }

      return {
        'success': true,
        'message': 'tr_local_37140a'.tr(),
        'data': {
          'count': productList.length,
          'products': productList,
        },
        'command': 'get_sales_by_product',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المبيعات حسب المنتج: $e',
        'data': {'products': []},
      };
    }
  }

  // ============================================================
  // 📊 تقرير المبيعات حسب طريقة الدفع
  // ============================================================
  Future<Map<String, dynamic>> getSalesByPaymentMethod(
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

      final startDate = params['startDate'] as DateTime?;
      final endDate = params['endDate'] as DateTime?;
      final branchId = params['branchId'] as String?;

      final report = await _salesReportService.getSalesReport(
        companyId: companyId,
        startDate: startDate,
        endDate: endDate,
        branchId: branchId,
      );

      final sales = report['sales'] as List<Map<String, dynamic>>;

      // تجميع حسب طريقة الدفع
      final paymentMethods = <String, Map<String, dynamic>>{
        'cash': {'method': '_pdf_dynamic_label_0365'.tr(), 'total': 0.0, 'count': 0},
        'credit': {'method': '_pdf_dynamic_label_0011'.tr(), 'total': 0.0, 'count': 0},
        'bank_transfer': {'method': '_pdf_dynamic_label_0172'.tr(), 'total': 0.0, 'count': 0},
        'check': {'method': '_pdf_dynamic_label_0254'.tr(), 'total': 0.0, 'count': 0},
        'card': {'method': '_pdf_fragment_0078'.tr(), 'total': 0.0, 'count': 0},
      };

      for (final sale in sales) {
        final method = sale['payment_method'] ?? 'cash';
        final amount = sale['total_amount'] as double;

        if (paymentMethods.containsKey(method)) {
          paymentMethods[method]!['total'] =
              (paymentMethods[method]!['total'] as double) + amount;
          paymentMethods[method]!['count'] =
              (paymentMethods[method]!['count'] as int) + 1;
        }
      }

      // حساب الإجمالي الكلي
      double totalAll = 0;
      for (final data in paymentMethods.values) {
        totalAll += data['total'] as double;
      }

      // حساب النسب المئوية
      final result = paymentMethods.values.map((data) {
        final total = data['total'] as double;
        return {
          ...data,
          'percentage': totalAll > 0 ? (total / totalAll * 100) : 0,
        };
      }).toList();

      return {
        'success': true,
        'message': 'tr_local_a448ae'.tr(),
        'data': {
          'payment_methods': result,
          'total_all': totalAll,
          'total_count': sales.length,
        },
        'command': 'get_sales_by_payment_method',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تقرير المبيعات حسب طريقة الدفع: $e',
        'data': {},
      };
    }
  }

  // ============================================================
  // 🏭 دوال مساعدة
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
