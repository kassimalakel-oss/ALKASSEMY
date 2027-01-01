import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';

/// Read-only reporting queries for sales analytics and item performance.
/// All monetary totals remain grouped by transaction currency.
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
      if (invoices.isEmpty) return [];

      final currencyByInvoice = <String, String>{
        for (final invoice in invoices)
          invoice['id'].toString(): (invoice['currency'] ?? 'YER').toString(),
      };
      final invoiceIds = currencyByInvoice.keys.toList();
      final rows = await _db
          .from(SupabaseConfig.tableSalesInvoiceItems)
          .select('invoice_id, product_id, product_name, quantity, selected_quantity, selected_unit_name, unit_price, discount_amount, tax_amount, total')
          .inFilter('invoice_id', invoiceIds);

      final grouped = <String, Map<String, dynamic>>{};
      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw);
        final productId = (row['product_id'] ?? '').toString();
        final productName = (row['product_name'] ?? '').toString();
        final currency = currencyByInvoice[row['invoice_id']?.toString()] ?? 'YER';
        final unitName = (row['selected_unit_name'] ?? '').toString();
        final key = '${productId.isEmpty ? productName : productId}|$currency|$unitName';
        final quantity = (row['selected_quantity'] as num?)?.toDouble() ??
            (row['quantity'] as num?)?.toDouble() ?? 0;
        final price = (row['unit_price'] as num?)?.toDouble() ?? 0;
        final discount = (row['discount_amount'] as num?)?.toDouble() ?? 0;
        final tax = (row['tax_amount'] as num?)?.toDouble() ?? 0;
        final total = (row['total'] as num?)?.toDouble() ??
            (quantity * price - discount + tax);
        final current = grouped.putIfAbsent(key, () => {
          'product_id': productId,
          'product_name': productName.isEmpty ? '—' : productName,
          'currency': currency,
          'quantity': 0.0,
          'sales_total': 0.0,
          'discount_total': 0.0,
          'invoice_count': <String>{},
          'unit_name': unitName,
        });
        current['quantity'] = (current['quantity'] as double) + quantity;
        current['sales_total'] = (current['sales_total'] as double) + total;
        current['discount_total'] = (current['discount_total'] as double) + discount;
        (current['invoice_count'] as Set<String>).add(row['invoice_id'].toString());
      }
      final result = grouped.values.map((item) {
        final copy = Map<String, dynamic>.from(item);
        copy['invoice_count'] = (item['invoice_count'] as Set<String>).length;
        return copy;
      }).toList();
      result.sort((a, b) => (b['sales_total'] as double).compareTo(a['sales_total'] as double));
      return result;
    } catch (error, stack) {
      debugPrint('Sales item report failed: $error\n$stack');
      rethrow;
    }
  }
}
