// lib/services/purchase_report_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/purchase_model.dart';
import '../models/party_model.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class PurchaseReportService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  // ============================================================
  // 📊 تقرير المشتريات حسب الفترة (مع دعم العملات)
  // ============================================================
  Future<Map<String, dynamic>> getPurchaseReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? partyId,
    String? status,
    String? targetCurrencyCode, // ✅ دعم العملات
    String? branchId,
  }) async {
    try {
      String? startDateStr = startDate?.toIso8601String().split('T').first;
      String? endDateStr = endDate?.toIso8601String().split('T').first;

      dynamic purchaseQuery = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('*, party:party_id(*), warehouse:warehouse_id(*)')
          .eq('company_id', companyId);
      if (branchId != null && branchId.isNotEmpty) {
        purchaseQuery = purchaseQuery.eq('branch_id', branchId);
      }
      if (status != null && status.isNotEmpty) {
        purchaseQuery = purchaseQuery.eq('status', status);
      } else {
        purchaseQuery = purchaseQuery.inFilter('status', [
          PurchaseModel.statusConfirmed,
          PurchaseModel.statusCompleted,
        ]);
      }
      final response = await purchaseQuery.order('date', ascending: false);

      var purchases =
          response.map((json) => PurchaseModel.fromJson(json)).toList();

      // تصفية حسب التاريخ
      if (startDateStr != null) {
        purchases = purchases
            .where((p) =>
                p.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(startDateStr) >=
                0)
            .toList();
      }
      if (endDateStr != null) {
        purchases = purchases
            .where((p) =>
                p.date
                    .toIso8601String()
                    .split('T')
                    .first
                    .compareTo(endDateStr) <=
                0)
            .toList();
      }
      if (partyId != null) {
        purchases = purchases.where((p) => p.partyId == partyId).toList();
      }
      if (status != null) {
        purchases = purchases.where((p) => p.status == status).toList();
      }

      // ✅ جلب العملة الأساسية
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'YER';
      final targetCurrency = targetCurrencyCode ?? baseCurrencyCode;

      // ✅ حساب الإحصائيات مع تحويل العملات
      double totalAmount = 0,
          totalPaid = 0,
          totalRemaining = 0,
          totalTax = 0,
          totalDiscount = 0,
          totalBonus = 0;

      int totalCount = purchases.length;
      int paidCount = 0, partialCount = 0, unpaidCount = 0;

      // ✅ تجميع العملات المستخدمة
      final Map<String, double> amountsByCurrency = {};

      for (var p in purchases) {
        final currency = p.currency;

        // تحويل المبالغ إلى العملة المستهدفة
        double convertedAmount = p.totalAmount;
        double convertedPaid = p.paidAmount;
        double convertedRemaining = p.remainingAmount;
        double convertedTax = p.taxAmount;
        double convertedDiscount = p.discountAmount;
        double convertedBonus = p.bonusAmount;

        if (currency != targetCurrency) {
          final rate = await _exchangeRateService.getExchangeRateValue(
            fromCurrencyCode: currency,
            toCurrencyCode: targetCurrency,
            companyId: companyId,
          );
          if (rate != null && rate > 0) {
            convertedAmount = p.totalAmount * rate;
            convertedPaid = p.paidAmount * rate;
            convertedRemaining = p.remainingAmount * rate;
            convertedTax = p.taxAmount * rate;
            convertedDiscount = p.discountAmount * rate;
            convertedBonus = p.bonusAmount * rate;
          }
        }

        totalAmount += convertedAmount;
        totalPaid += convertedPaid;
        totalRemaining += convertedRemaining;
        totalTax += convertedTax;
        totalDiscount += convertedDiscount;
        totalBonus += convertedBonus;

        // تجميع المبالغ حسب العملة الأصلية
        amountsByCurrency[currency] =
            (amountsByCurrency[currency] ?? 0) + p.totalAmount;

        if (p.paymentStatus == PurchaseModel.paymentPaid) paidCount++;
        if (p.paymentStatus == PurchaseModel.paymentPartial) partialCount++;
        if (p.paymentStatus == PurchaseModel.paymentUnpaid) unpaidCount++;
      }

      // ✅ جلب رمز العملة للعرض
      final currency = await _currencyService.getCurrencyByCode(targetCurrency);
      final currencySymbol = currency?.symbol ?? targetCurrency;

      return {
        'purchases': purchases,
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
          'currency_code': targetCurrency,
          'currency_symbol': currencySymbol,
          'amounts_by_currency': amountsByCurrency,
          'base_currency_code': baseCurrencyCode,
        },
      };
    } catch (e) {
      debugPrint('❌ Error getting purchase report: $e');
      return {'purchases': [], 'summary': {}};
    }
  }

  // ============================================================
  // 📊 تقرير المشتريات حسب الجهة (مع دعم العملات)
  // ============================================================
  Future<List<Map<String, dynamic>>> getPurchasesByPartyReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? targetCurrencyCode,
    String? branchId,
  }) async {
    try {
      final partiesResponse = await _supabase
          .from('parties')
          .select('id, full_name, code, company_name, preferred_currency_code')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('full_name');

      String? startDateStr = startDate?.toIso8601String().split('T').first;
      String? endDateStr = endDate?.toIso8601String().split('T').first;

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'YER';
      final targetCurrency = targetCurrencyCode ?? baseCurrencyCode;

      final List<Map<String, dynamic>> report = [];

      for (var party in partiesResponse) {
        dynamic purchasesQuery = _supabase
            .from(SupabaseConfig.tablePurchases)
            .select(
                'total_amount, paid_amount, remaining_amount, tax_amount, status, date, currency')
            .eq('company_id', companyId)
            .eq('party_id', party['id'])
            .inFilter('status', [
              PurchaseModel.statusConfirmed,
              PurchaseModel.statusCompleted,
            ]);
        if (branchId != null && branchId.isNotEmpty) {
          purchasesQuery = purchasesQuery.eq('branch_id', branchId);
        }
        final purchasesResponse = await purchasesQuery;

        var purchases = purchasesResponse
            .map((json) => PurchaseModel.fromJson(json))
            .toList();

        if (startDateStr != null) {
          purchases = purchases
              .where((p) =>
                  p.date
                      .toIso8601String()
                      .split('T')
                      .first
                      .compareTo(startDateStr) >=
                  0)
              .toList();
        }
        if (endDateStr != null) {
          purchases = purchases
              .where((p) =>
                  p.date
                      .toIso8601String()
                      .split('T')
                      .first
                      .compareTo(endDateStr) <=
                  0)
              .toList();
        }

        if (purchases.isNotEmpty) {
          double total = 0, paid = 0, remaining = 0;
          final Map<String, double> amountsByCurrency = {};

          for (var p in purchases) {
            final currency = p.currency;

            // تحويل إلى العملة المستهدفة
            double amount = p.totalAmount;
            if (currency != targetCurrency) {
              final rate = await _exchangeRateService.getExchangeRateValue(
                fromCurrencyCode: currency,
                toCurrencyCode: targetCurrency,
                companyId: companyId,
              );
              if (rate != null && rate > 0) {
                amount = p.totalAmount * rate;
              }
            }

            total += amount;
            paid += p.paidAmount *
                (p.currency == targetCurrency
                    ? 1
                    : await _getRate(
                        companyId, p.currency, targetCurrency));
            remaining += p.remainingAmount *
                (p.currency == targetCurrency
                    ? 1
                    : await _getRate(
                        companyId, p.currency, targetCurrency));

            amountsByCurrency[currency] =
                (amountsByCurrency[currency] ?? 0) + p.totalAmount;
          }

          report.add({
            'party_id': party['id'],
            'party_name': party['full_name'] ?? party['company_name'] ?? '',
            'party_code': party['code'] ?? '',
            'preferred_currency': party['preferred_currency_code'] ?? 'YER',
            'purchase_count': purchases.length,
            'total_amount': total,
            'total_paid': paid,
            'total_remaining': remaining,
            'currency_code': targetCurrency,
            'amounts_by_currency': amountsByCurrency,
          });
        }
      }

      return report;
    } catch (e) {
      debugPrint('❌ Error getting purchases by party report: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 كشف حساب جهة (مشتريات) مع دعم العملات
  // ============================================================
  Future<Map<String, dynamic>> getPartyStatement({
    required String companyId,
    required String partyId,
    DateTime? startDate,
    DateTime? endDate,
    String? targetCurrencyCode, // ✅ دعم العملات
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

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'YER';
      final targetCurrency = targetCurrencyCode ??
          party?.preferredCurrencyCode ??
          baseCurrencyCode;

      dynamic purchasesQuery = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select()
          .eq('company_id', companyId)
          .eq('party_id', partyId);
      if (branchId != null && branchId.isNotEmpty) {
        purchasesQuery = purchasesQuery.eq('branch_id', branchId);
      }
      final purchasesResponse =
          await purchasesQuery.order('date', ascending: true);

      var purchases = purchasesResponse
          .map((json) => PurchaseModel.fromJson(json))
          .toList();

      dynamic paymentsQuery = _supabase
          .from('payments')
          .select()
          .eq('company_id', companyId)
          .eq('party_id', partyId)
          .eq('payment_type', 'payment');
      if (branchId != null && branchId.isNotEmpty) {
        paymentsQuery = paymentsQuery.eq('branch_id', branchId);
      }
      final paymentsResponse =
          await paymentsQuery.order('payment_date', ascending: true);

      var payments = paymentsResponse.map((json) => json).toList();

      String? startDateStr = startDate?.toIso8601String().split('T').first;
      String? endDateStr = endDate?.toIso8601String().split('T').first;

      if (startDateStr != null) {
        purchases = purchases
            .where((p) =>
                p.date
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
        purchases = purchases
            .where((p) =>
                p.date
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
      double baseBalance = 0;

      // إضافة فواتير الشراء
      for (var p in purchases) {
        final currency = p.currency;
        final rate = await _getRate(companyId, currency, targetCurrency);
        final convertedAmount = p.totalAmount * rate;

        balance += convertedAmount;
        baseBalance += p.totalAmount;

        transactions.add({
          'date': p.date,
          'type': 'purchase',
          'type_name': '_pdf_fragment_0152'.tr(),
          'reference': p.purchaseNumber,
          'debit': convertedAmount,
          'credit': 0.0,
          'balance': balance,
          'currency': targetCurrency,
          'original_currency': currency,
          'original_amount': p.totalAmount,
          'exchange_rate': rate,
          'status': p.status,
          'payment_status': p.paymentStatus,
        });

        if (p.paidAmount > 0) {
          final convertedPaid = p.paidAmount * rate;
          balance -= convertedPaid;
          baseBalance -= p.paidAmount;

          transactions.add({
            'date': p.date,
            'type': 'payment',
            'type_name': 'tr_local_d6137f'.tr(),
            'reference': '${'tr_local_d6137f'.tr()} - ${p.purchaseNumber}',
            'debit': 0.0,
            'credit': convertedPaid,
            'balance': balance,
            'currency': targetCurrency,
            'original_currency': currency,
            'original_amount': p.paidAmount,
            'exchange_rate': rate,
            'status': 'completed',
            'payment_status': p.paymentStatus,
          });
        }
      }

      // إضافة المدفوعات المنفصلة
      for (var p in payments) {
        final amount = (p['amount'] ?? 0).toDouble();
        final currency = p['currency'] ?? 'YER';
        final rate = await _getRate(companyId, currency, targetCurrency);
        final convertedAmount = amount * rate;

        balance -= convertedAmount;
        baseBalance -= amount;

        transactions.add({
          'date': DateTime.tryParse(p['payment_date'] ?? '') ?? DateTime.now(),
          'type': 'payment',
          'type_name': '_pdf_fragment_0136'.tr(),
          'reference': p['payment_number'] ?? '',
          'debit': 0.0,
          'credit': convertedAmount,
          'balance': balance,
          'currency': targetCurrency,
          'original_currency': currency,
          'original_amount': amount,
          'exchange_rate': rate,
          'status': 'completed',
          'payment_status': 'paid',
        });
      }

      // ترتيب المعاملات حسب التاريخ
      transactions.sort((a, b) => (a['date'] as DateTime).compareTo(b['date']));

      // حساب المجاميع
      double totalPurchases = 0, totalPaid = 0, totalRemaining = 0;
      for (var p in purchases) {
        final rate =
            await _getRate(companyId, p.currency, targetCurrency);
        totalPurchases += p.totalAmount * rate;
        totalPaid += p.paidAmount * rate;
        totalRemaining += p.remainingAmount * rate;
      }
      for (var p in payments) {
        final rate =
            await _getRate(companyId, p['currency'] ?? 'YER', targetCurrency);
        totalPaid += (p['amount'] ?? 0).toDouble() * rate;
      }

      final currency = await _currencyService.getCurrencyByCode(targetCurrency);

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
                'preferred_currency': party.preferredCurrencyCode ?? 'YER',
              }
            : null,
        'transactions': transactions,
        'currency_code': targetCurrency,
        'currency_symbol': currency?.symbol ?? targetCurrency,
        'summary': {
          'total_purchases': totalPurchases,
          'total_paid': totalPaid,
          'total_remaining': totalRemaining,
          'purchase_count': purchases.length,
          'payments_count': payments.length,
          'closing_balance': balance,
          'base_closing_balance': baseBalance,
          'base_currency_code': baseCurrencyCode,
        },
      };
    } catch (e) {
      debugPrint('❌ Error getting party statement: $e');
      return {'party': null, 'transactions': [], 'summary': {}};
    }
  }

  // ============================================================
  // 📊 ملخص مرتجعات المشتريات (مع دعم العملات)
  // ============================================================
  Future<Map<String, dynamic>> getPurchaseReturnsReport({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
    String? partyId,
    String? targetCurrencyCode,
    String? branchId,
  }) async {
    try {
      dynamic returnsQuery = _supabase
          .from('purchase_returns')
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
        returns = returns.where((item) {
          final date = item['return_date'] ?? '';
          return date.toString().compareTo(startDateStr) >= 0;
        }).toList();
      }
      if (endDateStr != null) {
        returns = returns.where((item) {
          final date = item['return_date'] ?? '';
          return date.toString().compareTo(endDateStr) <= 0;
        }).toList();
      }
      if (partyId != null) {
        returns = returns.where((item) => item['party_id'] == partyId).toList();
      }

      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'YER';
      final targetCurrency = targetCurrencyCode ?? baseCurrencyCode;

      double totalAmount = 0;
      final Map<String, double> amountsByCurrency = {};
      final List<Map<String, dynamic>> result = [];

      for (var item in returns) {
        final amount = (item['total_amount'] ?? 0).toDouble();
        final currency = item['currency'] ?? 'YER';

        // تحويل المبلغ
        double convertedAmount = amount;
        if (currency != targetCurrency) {
          final rate = await _exchangeRateService.getExchangeRateValue(
            fromCurrencyCode: currency,
            toCurrencyCode: targetCurrency,
            companyId: companyId,
          );
          if (rate != null && rate > 0) {
            convertedAmount = amount * rate;
          }
        }

        totalAmount += convertedAmount;
        amountsByCurrency[currency] =
            (amountsByCurrency[currency] ?? 0) + amount;

        final partyData = item['party'] as Map<String, dynamic>?;
        result.add({
          'id': item['id'],
          'return_number': item['return_number'] ??
              item['id']?.toString().substring(0, 8) ??
              '',
          'date':
              DateTime.tryParse(item['return_date'] ?? '') ?? DateTime.now(),
          'party_name':
              partyData?['full_name'] ?? partyData?['company_name'] ?? '',
          'party_code': partyData?['code'] ?? '',
          'total_amount': convertedAmount,
          'original_amount': amount,
          'original_currency': currency,
          'reason': item['reason'] ?? '',
          'status': item['status'] ?? '',
        });
      }

      final currency = await _currencyService.getCurrencyByCode(targetCurrency);

      return {
        'returns': result,
        'currency_code': targetCurrency,
        'currency_symbol': currency?.symbol ?? targetCurrency,
        'summary': {
          'total_count': result.length,
          'total_amount': totalAmount,
          'amounts_by_currency': amountsByCurrency,
          'base_currency_code': baseCurrencyCode,
        },
      };
    } catch (e) {
      debugPrint('❌ Error getting purchase returns report: $e');
      return {'returns': [], 'summary': {}};
    }
  }

  // ============================================================
  // 🔧 دالة مساعدة للحصول على سعر الصرف
  // ============================================================
  Future<double> _getRate(
      String companyId, String fromCurrency, String toCurrency) async {
    if (fromCurrency == toCurrency) return 1.0;

    final rate = await _exchangeRateService.getExchangeRateValue(
      fromCurrencyCode: fromCurrency,
      toCurrencyCode: toCurrency,
      companyId: companyId,
    );
    return rate ?? 1.0;
  }
}
