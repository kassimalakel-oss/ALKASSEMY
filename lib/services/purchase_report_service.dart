// lib/services/purchase_report_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/purchase_model.dart';
import '../models/party_model.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';
import '../utils/exchange_rate_math.dart';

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
    String? targetCurrencyCode,
    String? branchId,
  }) async {
    try {
      dynamic query = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select('*, party:party_id(*), warehouse:warehouse_id(*)')
          .eq('company_id', companyId);

      if (startDate != null) {
        query = query.gte(
          'date',
          startDate.toIso8601String().split('T').first,
        );
      }
      if (endDate != null) {
        query = query.lte(
          'date',
          endDate.toIso8601String().split('T').first,
        );
      }
      if (partyId != null && partyId.isNotEmpty) {
        query = query.eq('party_id', partyId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      if (status != null && status.isNotEmpty) {
        query = query.eq('status', status);
      } else {
        query = query.inFilter('status', [
          PurchaseModel.statusConfirmed,
          PurchaseModel.statusCompleted,
        ]);
      }

      final response = await query.order('date', ascending: false);
      final purchases = response
          .map<PurchaseModel>(
            (json) => PurchaseModel.fromJson(
              Map<String, dynamic>.from(json),
            ),
          )
          .toList();

      final summary = buildCurrencySummary(purchases);
      final targetCurrency = targetCurrencyCode?.trim().toUpperCase();
      if (targetCurrency != null && targetCurrency.isNotEmpty) {
        final companyBaseCurrency =
            await _currencyService.getCompanyBaseCurrency(companyId);
        final fallbackBaseCode =
            companyBaseCurrency?.code.trim().toUpperCase() ?? 'YER';
        var totalAmount = 0.0;
        var totalPaid = 0.0;
        var totalRemaining = 0.0;
        var totalTax = 0.0;
        var totalDiscount = 0.0;

        Future<double> convertSnapshot({
          required double amount,
          required String baseCode,
          required PurchaseModel purchase,
        }) async {
          if (baseCode == targetCurrency) return amount;
          final rate = await _exchangeRateService.getExchangeRateValue(
            fromCurrencyCode: baseCode,
            toCurrencyCode: targetCurrency,
            companyId: companyId,
            effectiveDate: purchase.date,
          );
          if (rate == null || !rate.isFinite || rate <= 0) {
            throw StateError(
              'Missing historical exchange rate: $baseCode -> '
              '$targetCurrency on ${purchase.date.toIso8601String()}',
            );
          }
          return ExchangeRateMath.toTransaction(amount, rate);
        }

        for (final purchase in purchases) {
          final baseCode =
              purchase.baseCurrencyCode?.trim().toUpperCase();
          final sourceBaseCode =
              baseCode == null || baseCode.isEmpty
                  ? fallbackBaseCode
                  : baseCode;
          totalAmount += await convertSnapshot(
            amount: purchase.baseAmount,
            baseCode: sourceBaseCode,
            purchase: purchase,
          );
          totalPaid += await convertSnapshot(
            amount: purchase.basePaidAmount,
            baseCode: sourceBaseCode,
            purchase: purchase,
          );
          totalRemaining += await convertSnapshot(
            amount: purchase.baseRemainingAmount,
            baseCode: sourceBaseCode,
            purchase: purchase,
          );
          totalTax += await convertSnapshot(
            amount: ExchangeRateMath.toBase(
              purchase.taxAmount,
              purchase.exchangeRate,
            ),
            baseCode: sourceBaseCode,
            purchase: purchase,
          );
          totalDiscount += await convertSnapshot(
            amount: ExchangeRateMath.toBase(
              purchase.discountAmount,
              purchase.exchangeRate,
            ),
            baseCode: sourceBaseCode,
            purchase: purchase,
          );
        }

        summary.addAll({
          'total_amount': totalAmount,
          'total_paid': totalPaid,
          'total_remaining': totalRemaining,
          'total_tax': totalTax,
          'total_discount': totalDiscount,
          'currency_code': targetCurrency,
        });
      }

      return {
        'purchases': purchases,
        'summary': summary,
      };
    } catch (error, stackTrace) {
      debugPrint('Purchase report query failed: $error\n$stackTrace');
      rethrow;
    }
  }

  /// Aggregates each transaction currency independently. Never add native
  /// amounts from different currencies into one unlabeled total.
  @visibleForTesting
  static Map<String, dynamic> buildCurrencySummary(
    List<PurchaseModel> purchases,
  ) {
    final amountsByCurrency = <String, double>{};
    final paidByCurrency = <String, double>{};
    final remainingByCurrency = <String, double>{};
    final taxByCurrency = <String, double>{};
    final discountByCurrency = <String, double>{};
    final baseAmountsByCurrency = <String, double>{};
    final basePaidByCurrency = <String, double>{};
    final baseRemainingByCurrency = <String, double>{};

    var paidCount = 0;
    var partialCount = 0;
    var unpaidCount = 0;

    for (final purchase in purchases) {
      final currency = purchase.currency.trim().toUpperCase();
      amountsByCurrency.update(
        currency,
        (value) => value + purchase.totalAmount,
        ifAbsent: () => purchase.totalAmount,
      );
      paidByCurrency.update(
        currency,
        (value) => value + purchase.paidAmount,
        ifAbsent: () => purchase.paidAmount,
      );
      remainingByCurrency.update(
        currency,
        (value) => value + purchase.remainingAmount,
        ifAbsent: () => purchase.remainingAmount,
      );
      taxByCurrency.update(
        currency,
        (value) => value + purchase.taxAmount,
        ifAbsent: () => purchase.taxAmount,
      );
      discountByCurrency.update(
        currency,
        (value) => value + purchase.discountAmount,
        ifAbsent: () => purchase.discountAmount,
      );

      final baseCurrency =
          purchase.baseCurrencyCode?.trim().toUpperCase();
      if (baseCurrency != null && baseCurrency.isNotEmpty) {
        baseAmountsByCurrency.update(
          baseCurrency,
          (value) => value + purchase.baseAmount,
          ifAbsent: () => purchase.baseAmount,
        );
        basePaidByCurrency.update(
          baseCurrency,
          (value) => value + purchase.basePaidAmount,
          ifAbsent: () => purchase.basePaidAmount,
        );
        baseRemainingByCurrency.update(
          baseCurrency,
          (value) => value + purchase.baseRemainingAmount,
          ifAbsent: () => purchase.baseRemainingAmount,
        );
      }

      if (purchase.paymentStatus == PurchaseModel.paymentPaid) {
        paidCount++;
      } else if (purchase.paymentStatus == PurchaseModel.paymentPartial) {
        partialCount++;
      } else if (purchase.paymentStatus == PurchaseModel.paymentUnpaid) {
        unpaidCount++;
      }
    }

    double? singleCurrencyTotal(Map<String, double> values) =>
        values.length == 1 ? values.values.first : null;

    return {
      'total_count': purchases.length,
      'paid_count': paidCount,
      'partial_count': partialCount,
      'unpaid_count': unpaidCount,
      'amounts_by_currency': amountsByCurrency,
      'paid_by_currency': paidByCurrency,
      'remaining_by_currency': remainingByCurrency,
      'tax_by_currency': taxByCurrency,
      'discount_by_currency': discountByCurrency,
      'base_amounts_by_currency': baseAmountsByCurrency,
      'base_paid_by_currency': basePaidByCurrency,
      'base_remaining_by_currency': baseRemainingByCurrency,
      // Backwards-compatible numeric totals exist only for a single currency.
      'total_amount': singleCurrencyTotal(amountsByCurrency),
      'total_paid': singleCurrencyTotal(paidByCurrency),
      'total_remaining': singleCurrencyTotal(remainingByCurrency),
      'currency_code':
          amountsByCurrency.length == 1 ? amountsByCurrency.keys.first : null,
    };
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
