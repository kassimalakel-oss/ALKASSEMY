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
          return convertPartyStatementAmount(amount: amount, rate: rate);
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

            // Convert every amount using the transaction-date rate; missing history is an error.
            final rate = await _resolveStatementRate(
              companyId: companyId,
              fromCurrency: currency,
              toCurrency: targetCurrency,
              effectiveDate: p.date,
            );
            final amount = convertPartyStatementAmount(amount: p.totalAmount, rate: rate);

            total += amount;
            paid += convertPartyStatementAmount(amount: p.paidAmount, rate: rate);
            remaining += convertPartyStatementAmount(amount: p.remainingAmount, rate: rate);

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
    String? targetCurrencyCode,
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
      final baseCurrencyCode = baseCurrency?.code.trim().toUpperCase() ?? 'YER';
      final targetCurrency = (targetCurrencyCode ??
              party?.preferredCurrencyCode ??
              baseCurrencyCode)
          .trim()
          .toUpperCase();

      dynamic purchasesQuery = _supabase
          .from(SupabaseConfig.tablePurchases)
          .select()
          .eq('company_id', companyId)
          .eq('party_id', partyId)
          .inFilter('status', [
            PurchaseModel.statusConfirmed,
            PurchaseModel.statusCompleted,
          ]);
      if (branchId != null && branchId.isNotEmpty) {
        purchasesQuery = purchasesQuery.eq('branch_id', branchId);
      }
      if (endDate != null) {
        purchasesQuery = purchasesQuery.lte(
          'date', endDate.toIso8601String().split('T').first);
      }
      final purchasesResponse =
          await purchasesQuery.order('date', ascending: true);
      final purchases = purchasesResponse
          .map((json) => Map<String, dynamic>.from(json))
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
      // Include future linked payments to avoid stale invoice paid_amount snapshots.
      // The movement builder still excludes movements after the report end date.
      final paymentsResponse =
          await paymentsQuery.order('payment_date', ascending: true);
      final payments = paymentsResponse
          .map((json) => Map<String, dynamic>.from(json))
          .toList();

      final movements = buildPartyStatementMovements(
        purchases: purchases,
        payments: payments,
        startDate: startDate,
        endDate: endDate,
      );
      final transactions = <Map<String, dynamic>>[];
      final nativeOpening = <String, double>{};
      final nativeClosing = <String, double>{};
      var openingBalance = 0.0;
      var periodPurchases = 0.0;
      var periodPaid = 0.0;
      var runningBalance = 0.0;

      for (final movement in movements) {
        final date = movement['date'] as DateTime;
        final currency = (movement['currency'] as String).trim().toUpperCase();
        final amount = (movement['amount'] as num).toDouble();
        final isDebit = movement['direction'] == 'debit';
        final signedAmount = isDebit ? amount : -amount;
        nativeClosing.update(currency, (value) => value + signedAmount,
            ifAbsent: () => signedAmount);
        if (movement['is_opening'] == true) {
          nativeOpening.update(currency, (value) => value + signedAmount,
              ifAbsent: () => signedAmount);
        }

        final rate = await _resolveStatementRate(
          companyId: companyId,
          fromCurrency: currency,
          toCurrency: targetCurrency,
          effectiveDate: date,
        );
        final convertedAmount = convertPartyStatementAmount(amount: amount, rate: rate);
        final convertedSigned = isDebit ? convertedAmount : -convertedAmount;
        if (movement['is_opening'] == true) {
          openingBalance += convertedSigned;
          runningBalance += convertedSigned;
          continue;
        }
        runningBalance += convertedSigned;
        if (isDebit) {
          periodPurchases += convertedAmount;
        } else {
          periodPaid += convertedAmount;
        }
        transactions.add({
          'date': date,
          'type': movement['type'],
          'type_name': (movement['type_name'] as String).tr(),
          'reference': movement['reference'],
          'debit': isDebit ? convertedAmount : 0.0,
          'credit': isDebit ? 0.0 : convertedAmount,
          'balance': runningBalance,
          'currency': targetCurrency,
          'original_currency': currency,
          'original_amount': amount,
          'exchange_rate': rate,
          'status': movement['status'],
          'payment_status': movement['payment_status'],
          'purchase_id': movement['purchase_id'],
          'is_opening': false,
        });
      }

      final currencyModel =
          await _currencyService.getCurrencyByCode(targetCurrency);
      final closingBalance = runningBalance;
      final partyData = party == null
          ? null
          : {
              'id': party.id,
              'name': party.displayName,
              'code': party.code,
              'phone': party.phone,
              'email': party.email,
              'type': party.typeDisplayAr,
              'roles': party.rolesDisplayAr,
              'preferred_currency': party.preferredCurrencyCode ?? 'YER',
              'current_balance': closingBalance,
            };
      return {
        'party': partyData,
        'supplier': partyData,
        'transactions': transactions,
        'currency_code': targetCurrency,
        'currency_symbol': currencyModel?.symbol ?? targetCurrency,
        'summary': {
          'opening_balance': openingBalance,
          'total_purchases': periodPurchases,
          'total_paid': periodPaid,
          'total_remaining': closingBalance,
          'closing_balance': closingBalance,
          'purchase_count':
              transactions.where((item) => item['type'] == 'purchase').length,
          'payments_count':
              transactions.where((item) => item['type'] == 'payment').length,
          'opening_balances_by_currency': nativeOpening,
          'closing_balances_by_currency': nativeClosing,
          'base_currency_code': baseCurrencyCode,
          'currency_code': targetCurrency,
        },
      };
    } catch (error, stackTrace) {
      debugPrint('Party statement query failed: $error\\n$stackTrace');
      rethrow;
    }
  }

  /// The unified movement builder used by supplier statements and their tests.
  /// Linked payment rows are authoritative; invoice paid_amount is a legacy
  /// fallback only when no linked payment row exists for that invoice.
  @visibleForTesting
  static List<Map<String, dynamic>> buildPartyStatementMovements({
    required List<Map<String, dynamic>> purchases,
    required List<Map<String, dynamic>> payments,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    DateTime? asDate(dynamic value) {
      if (value is DateTime) return DateTime(value.year, value.month, value.day);
      if (value == null) return null;
      final parsed = DateTime.tryParse(value.toString());
      return parsed == null
          ? null
          : DateTime(parsed.year, parsed.month, parsed.day);
    }
    final start = asDate(startDate);
    final end = asDate(endDate);
    final eligiblePurchases = purchases.where((purchase) {
      final status = (purchase['status'] ?? '').toString();
      return status == PurchaseModel.statusConfirmed ||
          status == PurchaseModel.statusCompleted;
    }).toList();
    final purchaseIds = eligiblePurchases
        .map((item) => (item['id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
    final linkedPayments = <String, List<Map<String, dynamic>>>{};
    final unlinkedPayments = <Map<String, dynamic>>[];
    for (final payment in payments) {
      final purchaseId = (payment['purchase_id'] ?? '').toString();
      if (purchaseId.isEmpty) {
        unlinkedPayments.add(payment);
      } else if (purchaseIds.contains(purchaseId)) {
        linkedPayments.putIfAbsent(purchaseId, () => []).add(payment);
      }
    }
    final movements = <Map<String, dynamic>>[];
    for (final purchase in eligiblePurchases) {
      final date = asDate(purchase['date']);
      if (date == null) {
        throw StateError('Purchase has no valid date: ' + (purchase['id'] ?? '').toString());
      }
      final purchaseId = (purchase['id'] ?? '').toString();
      final currency = (purchase['currency'] ?? 'YER').toString().trim().toUpperCase();
      final amount = (purchase['total_amount'] as num?)?.toDouble() ?? 0;
      if (amount != 0) {
        movements.add({
          'date': date, 'type': 'purchase',
          'type_name': '_pdf_fragment_0152',
          'reference': purchase['purchase_number'] ?? '',
          'direction': 'debit', 'amount': amount, 'currency': currency,
          'purchase_id': purchaseId, 'status': purchase['status'],
          'payment_status': purchase['payment_status'],
          'is_opening': start != null && date.isBefore(start),
        });
      }
      final invoicePayments = linkedPayments[purchaseId] ?? const [];
      if (invoicePayments.isEmpty) {
        final legacyPaid = (purchase['paid_amount'] as num?)?.toDouble() ?? 0;
        if (legacyPaid > 0) {
          movements.add({
            'date': date, 'type': 'payment',
            'type_name': 'tr_local_d6137f',
            'reference': 'tr_local_d6137f - ' +
                (purchase['purchase_number'] ?? '').toString(),
            'direction': 'credit', 'amount': legacyPaid, 'currency': currency,
            'purchase_id': purchaseId, 'status': 'completed',
            'payment_status': purchase['payment_status'],
            'is_opening': start != null && date.isBefore(start),
            'legacy_invoice_snapshot': true,
          });
        }
      }
    }
    void addPayment(Map<String, dynamic> payment) {
      final date = asDate(payment['payment_date'] ?? payment['date']);
      if (date == null) {
        throw StateError('Payment has no valid date: ' + (payment['id'] ?? '').toString());
      }
      final amount = (payment['amount'] as num?)?.toDouble() ?? 0;
      if (amount == 0) return;
      final currency = (payment['currency_code'] ?? payment['currency'] ??
              payment['original_currency_code'] ?? 'YER')
          .toString().trim().toUpperCase();
      movements.add({
        'date': date, 'type': 'payment',
        'type_name': '_pdf_fragment_0136',
        'reference': payment['payment_number'] ?? '',
        'direction': 'credit', 'amount': amount, 'currency': currency,
        'purchase_id': payment['purchase_id'],
        'status': payment['status'] ?? 'completed',
        'payment_status': 'paid',
        'is_opening': start != null && date.isBefore(start),
      });
    }
    for (final payment in unlinkedPayments) {
      addPayment(payment);
    }
    for (final linked in linkedPayments.values) {
      for (final payment in linked) {
        addPayment(payment);
      }
    }
    final filtered = movements.where((movement) {
      final date = movement['date'] as DateTime;
      return end == null || !date.isAfter(end);
    }).toList()
      ..sort((a, b) {
        final byDate = (a['date'] as DateTime).compareTo(b['date'] as DateTime);
        if (byDate != 0) return byDate;
        if (a['type'] == b['type']) {
          return (a['reference'] ?? '').toString().compareTo((b['reference'] ?? '').toString());
        }
        return a['type'] == 'purchase' ? -1 : 1;
      });
    return filtered;
  }

  @visibleForTesting
  static double convertPartyStatementAmount({
    required double amount,
    required double rate,
  }) {
    if (!rate.isFinite || rate <= 0) {
      throw StateError('A valid historical exchange rate is required');
    }
    return ExchangeRateMath.toTransaction(amount, rate);
  }

  Future<double> _resolveStatementRate({
    required String companyId,
    required String fromCurrency,
    required String toCurrency,
    required DateTime effectiveDate,
  }) async {
    if (fromCurrency == toCurrency) return 1.0;
    final rate = await _exchangeRateService.getExchangeRateValue(
      fromCurrencyCode: fromCurrency,
      toCurrencyCode: toCurrency,
      companyId: companyId,
      effectiveDate: effectiveDate,
    );
    if (rate == null || !rate.isFinite || rate <= 0) {
      throw StateError('Missing historical exchange rate: ' + fromCurrency +
          ' -> ' + toCurrency + ' on ' + effectiveDate.toIso8601String());
    }
    return rate;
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

}
