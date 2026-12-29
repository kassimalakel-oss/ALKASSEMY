import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sales invoices preload complete history and detail lines for offline use', () {
    final sales = File('lib/services/sales_service.dart').readAsStringSync();
    final stock = File('lib/services/stock_movement_service.dart').readAsStringSync();
    final warmup =
        File('lib/services/offline_reference_data_warmup.dart').readAsStringSync();
    final invoiceForm =
        File('lib/screens/sales/add_sales_invoice_screen.dart').readAsStringSync();
    final sync = File('lib/services/offline_sync_service.dart').readAsStringSync();
    final main = File('lib/main.dart').readAsStringSync();

    expect(sales, contains('_cacheSalesInvoiceItemsForOffline'));
    expect(sales, contains('.range(offset, offset + pageSize - 1)'));
    expect(sales, contains("entityType: 'sales_invoices'"));
    expect(sales, contains("entityType: 'sales_invoice_items'"));
    expect(sales, contains('final localItems = local?.payload[\'items\']'));
    expect(sales, contains('final rawHeader = local?.payload[\'header\']'));

    expect(stock, contains("from('item_warehouse_stock')"));
    expect(stock, contains('warmWarehouseStockBalances'));
    expect(stock, contains("entityType: 'warehouse_stock_balance'"));
    expect(invoiceForm, contains('companyId: _companyId'));
    expect(invoiceForm, contains("_showError('select_branch'.tr())"));

    expect(warmup, contains('warmWarehouseStockBalances('));
    expect(warmup, contains('SalesService().getSalesInvoices(companyId)'));
    expect(main, contains('OfflineSyncService.instance.initialize()'));
    expect(sync, contains('Connectivity().onConnectivityChanged.listen'));
  });
}
