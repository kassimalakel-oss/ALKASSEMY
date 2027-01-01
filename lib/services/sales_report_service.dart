// lib/services/sales_report_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/sales_invoice_model.dart';
import '../models/party_model.dart';
import '../models/pos_transaction_model.dart';
import '../utils/exchange_rate_math.dart';

import 'package:easy_localization/easy_localization.dart';
class SalesReportService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 🆕 دالة مساعدة للحصول على رمز العملة
  // ============================================================
  String _getCurrencySymbol(String code) {
    switch (code) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'KWD':
        return 'tr_local_e560a3'.tr();
      default:
        return code;
    }
  }

  // ============================================================
  // 🆕 تنسيق المبلغ مع العملة
  // ============================================================
  String _formatAmountWithCurrency(double amount, String currency) {
    final symbol = _getCurrencySymbol(currency);
    return '${amount.toStringAsFixed(2)} $symbol';
  }

  // ============================================================
  // 📊 تقرير المبيعات الموحد (فواتير + نقاط بيع) مع دعم العملات
  // ============================================================
  Future<Map<String, dynamic>> getSalesReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? partyId,
    String? status,
    String? transactionType, // 'invoices', 'pos', أو null للكل
    String? branchId,
  }) async {
    try {
      // ==========================================
      // 1. جلب الفواتير
      // ==========================================
      List<SalesInvoiceModel> invoices = [];
      if (transactionType == null || transactionType == 'invoices') {
        dynamic invoiceQuery = _supabase
            .from(SupabaseConfig.tableSalesInvoices)
            .select('*, party:party_id(*), warehouse:warehouse_id(*)')
            .eq('company_id', companyId);
        if (branchId != null && branchId.isNotEmpty) {
          invoiceQuery = invoiceQuery.eq('branch_id', branchId);
        }
        if (status != null && status.isNotEmpty) {
          invoiceQuery = invoiceQuery.eq('status', status);
        } else {
          invoiceQuery = invoiceQuery.inFilter('status', [
            SalesInvoiceModel.statusConfirmed,
            SalesInvoiceModel.statusCompleted,
          ]);
        }
        final invoiceResponse =
            await invoiceQuery.order('date', ascending: false);

        invoices = invoiceResponse
            .map((json) => SalesInvoiceModel.fromJson(json))
            .toList();
      }

      // ==========================================
      // 2. جلب معاملات نقاط البيع
      // ==========================================
      List<PosTransactionModel> posTransactions = [];
      if (transactionType == null || transactionType == 'pos') {
        dynamic posQuery = _supabase
            .from('pos_transactions')
            .select()
            .eq('company_id', companyId);
        if (branchId != null && branchId.isNotEmpty) {
          posQuery = posQuery.eq('branch_id', branchId);
        }
        posQuery = posQuery.eq('status', 'completed');
        final posResponse =
            await posQuery.order('created_at', ascending: false);

        posTransactions = posResponse
            .map((json) => PosTransactionModel.fromJson(json))
            .toList();
      }

      // ==========================================
      // 3. تطبيق الفلاتر الزمنية والجهة
      // ==========================================
      String? startDateStr = startDate?.toIso8601String().split('T').first;
      String? endDateStr = endDate?.toIso8601String().split('T').first;

      // تصفية الفواتير
      if (startDateStr != null) {
        invoices = invoices
            .where((s) =>
                s.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(startDateStr) >=
                0)
            .toList();
      }
      if (endDateStr != null) {
        invoices = invoices
            .where((s) =>
                s.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(endDateStr) <=
                0)
            .toList();
      }
      if (partyId != null) {
        invoices = invoices.where((s) => s.partyId == partyId).toList();
      }
      if (status != null) {
        invoices = invoices.where((s) => s.status == status).toList();
      }

      // تصفية معاملات نقاط البيع
      if (startDateStr != null) {
        posTransactions = posTransactions
            .where((t) =>
                t.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(startDateStr) >=
                0)
            .toList();
      }
      if (endDateStr != null) {
        posTransactions = posTransactions
            .where((t) =>
                t.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(endDateStr) <=
                0)
            .toList();
      }

      // ==========================================
      // 4. دمج البيانات وتوحيدها للعرض (مع دعم العملة)
      // ==========================================
      final List<Map<String, dynamic>> combinedSales = [];

      // إضافة الفواتير مع العملة
      for (var inv in invoices) {
        combinedSales.add({
          'type': 'invoice',
          'reference_number': inv.invoiceNumber,
          'date': inv.date,
          'party_name': inv.party?.displayName ?? '',
          'party_id': inv.partyId,
          'total_amount': inv.totalAmount,
          'paid_amount': inv.paidAmount,
          'remaining_amount': inv.remainingAmount,
          'tax_amount': inv.taxAmount,
          'discount_amount': inv.discountAmount,
          'bonus_amount': inv.bonusAmount,
          'payment_status': inv.paymentStatus,
          'payment_status_name': inv.paymentStatusName,
          'status': inv.status,
          'status_name': inv.statusName,
          'currency': inv.currency, // 🆕
          'currency_symbol': inv.currencySymbol, // 🆕
          'base_amount': inv.baseAmount, // 🆕
          'exchange_rate': inv.exchangeRate,
          'formatted_total': inv.formattedTotal, // 🆕
          'formatted_base_amount': inv.formattedBaseAmount, // 🆕
        });
      }

      // إضافة معاملات نقاط البيع مع العملة
      for (var pos in posTransactions) {
        final currency = pos.currency;
        final currencySymbol = _getCurrencySymbol(currency);
        combinedSales.add({
          'type': 'pos',
          'reference_number':
              pos.transactionNumber,
          'date': pos.date,
          'party_name': '_pdf_fragment_0199'.tr(),
          'party_id': null,
          'total_amount': pos.totalAmount,
          'paid_amount': pos.totalAmount,
          'remaining_amount': 0,
          'tax_amount': pos.taxAmount,
          'discount_amount': pos.discountAmount,
          'bonus_amount': 0,
          'payment_status': 'paid',
          'payment_status_name': 'tr_local_7a262d'.tr(),
          'status': 'completed',
          'status_name': '_pdf_fragment_0185'.tr(),
          'currency': currency, // 🆕
          'currency_symbol': currencySymbol, // 🆕
          'base_amount': ExchangeRateMath.toBase(pos.totalAmount, pos.exchangeRate), // 🆕
          'exchange_rate': pos.exchangeRate,
          'formatted_total':
              '${pos.totalAmount.toStringAsFixed(2)} $currencySymbol', // 🆕
          'formatted_base_amount':
              '${ExchangeRateMath.toBase(pos.totalAmount, pos.exchangeRate).toStringAsFixed(2)} ﷼', // 🆕
        });
      }

      // ترتيب النتائج حسب التاريخ (الأحدث أولاً)
      combinedSales
          .sort((a, b) => (b['date'] as DateTime).compareTo(a['date']));

      // ==========================================
      // 5. حساب الإحصائيات الكلية (مع دعم العملات)
      // ==========================================
      double totalAmount = 0,
          totalPaid = 0,
          totalRemaining = 0,
          totalTax = 0,
          totalDiscount = 0,
          totalBonus = 0;
      double totalBaseAmount = 0;
      int totalCount = combinedSales.length;
      int paidCount = 0, partialCount = 0, unpaidCount = 0;

      // 🆕 تتبع المبيعات حسب العملة
      final Map<String, double> salesByCurrency = {};

      for (var s in combinedSales) {
        final amount = (s['total_amount'] as num).toDouble();
        final paid = (s['paid_amount'] as num).toDouble();
        final remaining = (s['remaining_amount'] as num).toDouble();
        final baseAmount = (s['base_amount'] as num).toDouble();
        final currency = s['currency'] ?? 'YER';

        totalAmount += amount;
        totalPaid += paid;
        totalRemaining += remaining;
        totalTax += (s['tax_amount'] as num).toDouble();
        totalDiscount += (s['discount_amount'] as num).toDouble();
        totalBonus += (s['bonus_amount'] as num).toDouble();
        totalBaseAmount += baseAmount;

        salesByCurrency[currency] = (salesByCurrency[currency] ?? 0) + amount;

        final statusStr = s['payment_status'] as String;
        if (statusStr == 'paid') {
          paidCount++;
        } else if (statusStr == 'partial') {
          partialCount++;
        } else {
          unpaidCount++;
        }
      }

      // 🆕 حساب الإحصائيات حسب العملة
      final currencySummary = <String, dynamic>{};
      for (var entry in salesByCurrency.entries) {
        final symbol = _getCurrencySymbol(entry.key);
        currencySummary[entry.key] = {
          'total': entry.value,
          'formatted': '${entry.value.toStringAsFixed(2)} $symbol',
          'count': combinedSales
              .where((s) => (s['currency'] ?? 'YER') == entry.key)
              .length,
        };
      }

      return {
        'sales': combinedSales,
        'summary': {
          'total_count': totalCount,
          'paid_count': paidCount,
          'partial_count': partialCount,
          'unpaid_count': unpaidCount,
          'total_amount': totalAmount,
          'total_paid': totalPaid,
          'total_remaining': totalRemaining,
          'total_tax': totalTax,
          'total_discount': totalDiscount,
          'total_bonus': totalBonus,
          'total_base_amount': totalBaseAmount,
          'sales_by_currency': salesByCurrency, // 🆕
          'currency_summary': currencySummary, // 🆕
        },
      };
    } catch (e) {
      debugPrint('❌ Error getting sales report: $e');
      return {'sales': [], 'summary': {}};
    }
  }

  // ============================================================
  // 📊 تقرير المبيعات حسب الجهة (مع دعم العملات)
  // ============================================================
  Future<List<Map<String, dynamic>>> getSalesByPartyReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? branchId,
  }) async {
    try {
      final partiesResponse = await _supabase
          .from('parties')
          .select('id, full_name, code')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('full_name');

      String? startDateStr = startDate?.toIso8601String().split('T').first;
      String? endDateStr = endDate?.toIso8601String().split('T').first;
      final List<Map<String, dynamic>> report = [];

      for (var party in partiesResponse) {
        dynamic salesQuery = _supabase
            .from(SupabaseConfig.tableSalesInvoices)
            .select(
                'total_amount, paid_amount, remaining_amount, tax_amount, status, date, currency, exchange_rate')
            .eq('company_id', companyId)
            .eq('party_id', party['id'])
            .inFilter('status', [
              SalesInvoiceModel.statusConfirmed,
              SalesInvoiceModel.statusCompleted,
            ]);
        if (branchId != null && branchId.isNotEmpty) {
          salesQuery = salesQuery.eq('branch_id', branchId);
        }
        final salesResponse = await salesQuery;

        var sales = salesResponse
            .map((json) => SalesInvoiceModel.fromJson(json))
            .toList();

        if (startDateStr != null) {
          sales = sales
              .where((s) =>
                  s.date
                      .toIso8601String()
                      .split('T')
                      .first
                      .compareTo(startDateStr) >=
                  0)
              .toList();
        }
        if (endDateStr != null) {
          sales = sales
              .where((s) =>
                  s.date
                      .toIso8601String()
                      .split('T')
                      .first
                      .compareTo(endDateStr) <=
                  0)
              .toList();
        }

        if (sales.isNotEmpty) {
          double total = 0, paid = 0, remaining = 0;
          double totalBase = 0;
          final Map<String, double> currencyTotals = {};

          for (var s in sales) {
            total += s.totalAmount;
            paid += s.paidAmount;
            remaining += s.remainingAmount;
            totalBase += s.baseAmount;
            currencyTotals[s.currency] =
                (currencyTotals[s.currency] ?? 0) + s.totalAmount;
          }

          final mainCurrency = currencyTotals.entries
              .reduce((a, b) => a.value > b.value ? a : b)
              .key;
          final mainSymbol = _getCurrencySymbol(mainCurrency);

          report.add({
            'party_id': party['id'],
            'party_name': party['full_name'] ?? '',
            'party_code': party['code'] ?? '',
            'sales_count': sales.length,
            'total_amount': total,
            'total_paid': paid,
            'total_remaining': remaining,
            'total_base_amount': totalBase,
            'main_currency': mainCurrency,
            'main_currency_symbol': mainSymbol,
            'formatted_total': '${total.toStringAsFixed(2)} $mainSymbol',
            'currency_breakdown': currencyTotals, // 🆕
          });
        }
      }
      return report;
    } catch (e) {
      debugPrint('❌ Error getting sales by party report: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 كشف حساب جهة (مع دعم العملات)
  // ============================================================
  Future<Map<String, dynamic>> getPartyStatement({
    required String companyId,
    required String partyId,
    DateTime? startDate,
    DateTime? endDate,
    String? branchId,
  }) async {
    try {
      final partyResponse = await _supabase
          .from('parties')
          .select()
          .eq('id', partyId)
          .eq('company_id', companyId)
          .maybeSingle();
      final party =
          partyResponse != null ? PartyModel.fromJson(partyResponse) : null;

      dynamic salesQuery = _supabase
          .from(SupabaseConfig.tableSalesInvoices)
          .select()
          .eq('company_id', companyId)
          .eq('party_id', partyId);
      if (branchId != null && branchId.isNotEmpty) {
        salesQuery = salesQuery.eq('branch_id', branchId);
      }
      final salesResponse = await salesQuery.order('date', ascending: true);

      var sales = salesResponse
          .map((json) => SalesInvoiceModel.fromJson(json))
          .toList();

      dynamic paymentsQuery = _supabase
          .from('payments')
          .select()
          .eq('company_id', companyId)
          .eq('party_id', partyId)
          .eq('payment_type', 'receipt');
      if (branchId != null && branchId.isNotEmpty) {
        paymentsQuery = paymentsQuery.eq('branch_id', branchId);
      }
      final paymentsResponse =
          await paymentsQuery.order('payment_date', ascending: true);

      var payments = paymentsResponse.map((json) => json).toList();

      String? startDateStr = startDate?.toIso8601String().split('T').first;
      String? endDateStr = endDate?.toIso8601String().split('T').first;
      if (startDateStr != null) {
        sales = sales
            .where((s) =>
                s.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(startDateStr) >=
                0)
            .toList();
        payments = payments
            .where((p) =>
                (p['payment_date'] ?? '').toString().compareTo(startDateStr) >=
                0)
            .toList();
      }
      if (endDateStr != null) {
        sales = sales
            .where((s) =>
                s.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(endDateStr) <=
                0)
            .toList();
        payments = payments
            .where((p) =>
                (p['payment_date'] ?? '').toString().compareTo(endDateStr) <= 0)
            .toList();
      }

      final List<Map<String, dynamic>> transactions = [];
      double balance = 0;
      String mainCurrency = sales.isNotEmpty ? sales.first.currency : 'YER';

      for (var s in sales) {
        final currency = s.currency;
        final symbol = _getCurrencySymbol(currency);
        balance += s.totalAmount;
        transactions.add({
          'date': s.date,
          'type': 'sale',
          'type_name': '_pdf_dynamic_label_0282'.tr(),
          'reference': s.invoiceNumber,
          'debit': s.totalAmount,
          'credit': 0.0,
          'balance': balance,
          'status': s.status,
          'payment_status': s.paymentStatus,
          'currency': currency,
          'currency_symbol': symbol,
          'formatted_debit': '${s.totalAmount.toStringAsFixed(2)} $symbol',
          'formatted_balance': '${balance.toStringAsFixed(2)} $symbol',
        });

        if (s.paidAmount > 0) {
          balance -= s.paidAmount;
          transactions.add({
            'date': s.date,
            'type': 'payment',
            'type_name': 'tr_local_d6137f'.tr(),
            'reference': '${'tr_local_d6137f'.tr()} - ${s.invoiceNumber}',
            'debit': 0.0,
            'credit': s.paidAmount,
            'balance': balance,
            'status': 'completed',
            'payment_status': s.paymentStatus,
            'currency': currency,
            'currency_symbol': symbol,
            'formatted_credit': '${s.paidAmount.toStringAsFixed(2)} $symbol',
            'formatted_balance': '${balance.toStringAsFixed(2)} $symbol',
          });
        }
      }

      for (var p in payments) {
        final amount = (p['amount'] ?? 0).toDouble();
        final currency = p['currency'] ?? mainCurrency;
        final symbol = _getCurrencySymbol(currency);
        balance -= amount;
        transactions.add({
          'date': DateTime.tryParse(p['payment_date'] ?? '') ?? DateTime.now(),
          'type': 'payment',
          'type_name': '_pdf_fragment_0136'.tr(),
          'reference': p['payment_number'] ?? '',
          'debit': 0.0,
          'credit': amount,
          'balance': balance,
          'status': 'completed',
          'payment_status': 'paid',
          'currency': currency,
          'currency_symbol': symbol,
          'formatted_credit': '${amount.toStringAsFixed(2)} $symbol',
          'formatted_balance': '${balance.toStringAsFixed(2)} $symbol',
        });
      }

      transactions.sort((a, b) => (a['date'] as DateTime).compareTo(b['date']));

      // 🆕 إحصائيات العملات
      final currencyTotals = <String, double>{};
      for (var s in sales) {
        currencyTotals[s.currency] =
            (currencyTotals[s.currency] ?? 0) + s.totalAmount;
      }

      return {
        'party': party != null
            ? {
                'id': party.id,
                'name': party.displayName,
                'code': party.code,
                'phone': party.phone,
                'email': party.email,
                'type': party.typeDisplayAr,
                'roles': party.rolesDisplayAr,
                'main_currency': mainCurrency,
                'main_currency_symbol': _getCurrencySymbol(mainCurrency),
              }
            : null,
        'transactions': transactions,
        'summary': {
          'total_sales': sales.fold(0.0, (sum, s) => sum + s.totalAmount),
          'total_paid': sales.fold(0.0, (sum, s) => sum + s.paidAmount) +
              payments.fold(
                  0.0, (sum, p) => sum + (p['amount'] ?? 0).toDouble()),
          'total_remaining':
              sales.fold(0.0, (sum, s) => sum + s.remainingAmount),
          'sales_count': sales.length,
          'payments_count': payments.length,
          'closing_balance': balance,
          'currency_breakdown': currencyTotals, // 🆕
        },
      };
    } catch (e) {
      debugPrint('❌ Error getting party statement: $e');
      return {'party': null, 'transactions': [], 'summary': {}};
    }
  }

  // ============================================================
  // 📊 ملخص مرتجعات المبيعات (مع دعم العملات)
  // ============================================================
  Future<Map<String, dynamic>> getSalesReturnsReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? partyId,
    String? branchId,
  }) async {
    try {
      dynamic returnsQuery = _supabase
          .from('sales_returns')
          .select('*, party:party_id(*)')
          .eq('company_id', companyId);
      if (branchId != null && branchId.isNotEmpty) {
        returnsQuery = returnsQuery.eq('branch_id', branchId);
      }
      final response = await returnsQuery.order('return_date', ascending: false);

      var returns = response.toList();
      String? startDateStr = startDate?.toIso8601String().split('T').first;
      String? endDateStr = endDate?.toIso8601String().split('T').first;

      if (startDateStr != null) {
        returns = returns
            .where((item) =>
                (item['return_date'] ?? '')
                    .toString()
                    .compareTo(startDateStr) >=
                0)
            .toList();
      }
      if (endDateStr != null) {
        returns = returns
            .where((item) =>
                (item['return_date'] ?? '').toString().compareTo(endDateStr) <=
                0)
            .toList();
      }
      if (partyId != null) {
        returns = returns.where((item) => item['party_id'] == partyId).toList();
      }

      double totalAmount = 0;
      final Map<String, double> returnsByCurrency = {};
      final List<Map<String, dynamic>> result = returns.map((item) {
        final amount = (item['total_amount'] ?? 0).toDouble();
        final currency = item['currency'] ?? 'YER';
        final symbol = _getCurrencySymbol(currency);
        totalAmount += amount;
        returnsByCurrency[currency] =
            (returnsByCurrency[currency] ?? 0) + amount;

        final partyData = item['party'] as Map<String, dynamic>?;
        return {
          'id': item['id'],
          'return_number': item['return_number'] ??
              item['id']?.toString().substring(0, 8) ??
              '',
          'date':
              DateTime.tryParse(item['return_date'] ?? '') ?? DateTime.now(),
          'party_name':
              partyData?['full_name'] ?? partyData?['company_name'] ?? '',
          'party_code': partyData?['code'] ?? '',
          'total_amount': amount,
          'reason': item['reason'] ?? '',
          'status': item['status'] ?? '',
          'currency': currency, // 🆕
          'currency_symbol': symbol, // 🆕
          'formatted_amount': '${amount.toStringAsFixed(2)} $symbol', // 🆕
        };
      }).toList();

      return {
        'returns': result,
        'summary': {
          'total_count': result.length,
          'total_amount': totalAmount,
          'returns_by_currency': returnsByCurrency, // 🆕
          'formatted_total': _formatAmountWithCurrency(
              totalAmount,
              returnsByCurrency.entries
                  .reduce((a, b) => a.value > b.value ? a : b)
                  .key), // 🆕
        }
      };
    } catch (e) {
      debugPrint('❌ Error getting sales returns report: $e');
      return {'returns': [], 'summary': {}};
    }
  }
}
