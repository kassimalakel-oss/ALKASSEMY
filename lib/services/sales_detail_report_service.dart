import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';

/// Read-only sales item report across invoices and POS transactions.
/// Quantities are grouped by their transaction-time selected unit and money
/// remains grouped by transaction currency.
class SalesDetailReportService {
  final _db = SupabaseConfig.client;

  Future<List<Map<String, dynamic>>> getItemSales({
    required String companyId,
    required DateTime startDate,
    required DateTime endDate,
    String? partyId,
    String? branchId,
  }) async {
    try {
      dynamic invoiceQuery = _db
          .from(SupabaseConfig.tableSalesInvoices)
          .select('id, currency, date, party_id')
          .eq('company_id', companyId)
          .inFilter('status', ['confirmed', 'completed'])
          .gte('date', startDate.toIso8601String().split('T').first)
          .lte('date', endDate.toIso8601String().split('T').first);
      if (partyId != null && partyId.isNotEmpty) {
        invoiceQuery = invoiceQuery.eq('party_id', partyId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        invoiceQuery = invoiceQuery.eq('branch_id', branchId);
      }
      final invoices = List<Map<String, dynamic>>.from(await invoiceQuery);

      dynamic posQuery = _db
          .from('pos_transactions')
          .select('id, currency, created_at, customer_id')
          .eq('company_id', companyId)
          .eq('status', 'completed')
          .eq('is_voided', false)
          .gte('created_at', startDate.toIso8601String().split('T').first)
          .lt(
            'created_at',
            DateTime(endDate.year, endDate.month, endDate.day)
                .add(const Duration(days: 1))
                .toIso8601String()
                .split('T')
                .first,
          );
      if (partyId != null && partyId.isNotEmpty) {
        posQuery = posQuery.eq('customer_id', partyId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        posQuery = posQuery.eq('branch_id', branchId);
      }
      final posTransactions = List<Map<String, dynamic>>.from(await posQuery);

      final currencyByDocument = <String, String>{};
      for (final invoice in invoices) {
        currencyByDocument['invoice:${invoice['id']}'] =
            (invoice['currency'] ?? 'YER').toString();
      }
      for (final transaction in posTransactions) {
        currencyByDocument['pos:${transaction['id']}'] =
            (transaction['currency'] ?? 'YER').toString();
      }

      final invoiceIds = invoices.map((row) => row['id'].toString()).toList();
      final posIds =
          posTransactions.map((row) => row['id'].toString()).toList();

      final invoiceRows = invoiceIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await _db
              .from(SupabaseConfig.tableSalesInvoiceItems)
              .select(
                'invoice_id, product_id, product_name, quantity, selected_quantity, selected_unit_name, unit_price, discount_amount, tax_amount, total',
              )
              .inFilter('invoice_id', invoiceIds));

      final posRows = posIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await _db
              .from('pos_transaction_items')
              .select(
                'transaction_id, product_id, product_name, quantity, selected_quantity, selected_unit_name, unit_price, discount_amount, tax_amount, total',
              )
              .inFilter('transaction_id', posIds));

      final rows = <Map<String, dynamic>>[
        ...invoiceRows.map((row) => <String, dynamic>{
              ...row,
              '_document_id': row['invoice_id'],
              '_document_type': 'invoice',
            }),
        ...posRows.map((row) => <String, dynamic>{
              ...row,
              '_document_id': row['transaction_id'],
              '_document_type': 'pos',
            }),
      ];
      return aggregateItemRows(
        rows: rows,
        currencyByDocument: currencyByDocument,
      );
    } catch (error, stack) {
      debugPrint('Sales item report failed: $error\n$stack');
      rethrow;
    }
  }

  @visibleForTesting
  static List<Map<String, dynamic>> aggregateItemRows({
    required List<Map<String, dynamic>> rows,
    required Map<String, String> currencyByDocument,
  }) {
    final grouped = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final productId = (row['product_id'] ?? '').toString();
      final productName = (row['product_name'] ?? '').toString();
      final currency = currencyByDocument[
              '${row['_document_type']}:${row['_document_id']}'] ??
          'YER';
      final unitName = (row['selected_unit_name'] ?? '').toString();
      final productKey = productId.isEmpty ? productName : productId;
      final key = '$productKey|$currency|$unitName';
      final quantity = (row['selected_quantity'] as num?)?.toDouble() ??
          (row['quantity'] as num?)?.toDouble() ??
          0;
      final discount = (row['discount_amount'] as num?)?.toDouble() ?? 0;
      final total = (row['total'] as num?)?.toDouble() ??
          (quantity * ((row['unit_price'] as num?)?.toDouble() ?? 0) -
              discount +
              ((row['tax_amount'] as num?)?.toDouble() ?? 0));
      final documentKey =
          '${row['_document_type']}:${row['_document_id']}';

      final current = grouped.putIfAbsent(key, () => {
            'product_id': productId,
            'product_name': productName.isEmpty ? '—' : productName,
            'currency': currency,
            'quantity': 0.0,
            'sales_total': 0.0,
            'discount_total': 0.0,
            'documents': <String>{},
            'unit_name': unitName,
            'invoice_documents': <String>{},
            'pos_documents': <String>{},
          });
      current['quantity'] = (current['quantity'] as double) + quantity;
      current['sales_total'] = (current['sales_total'] as double) + total;
      current['discount_total'] =
          (current['discount_total'] as double) + discount;
      (current['documents'] as Set<String>).add(documentKey);
      if (row['_document_type'] == 'pos') {
        (current['pos_documents'] as Set<String>).add(documentKey);
      } else {
        (current['invoice_documents'] as Set<String>).add(documentKey);
      }
    }

    final result = grouped.values.map((item) {
      final copy = Map<String, dynamic>.from(item);
      copy['document_count'] = (item['documents'] as Set<String>).length;
      copy['invoice_count'] =
          (item['invoice_documents'] as Set<String>).length;
      copy['pos_count'] = (item['pos_documents'] as Set<String>).length;
      copy.remove('documents');
      copy.remove('invoice_documents');
      copy.remove('pos_documents');
      return copy;
    }).toList()
      ..sort((a, b) =>
          (b['sales_total'] as double).compareTo(a['sales_total'] as double));
    return result;
  }
}
