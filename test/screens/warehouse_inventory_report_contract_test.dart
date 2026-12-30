import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('warehouse inventory report data contract', () {
    test('screen loads the warehouse-scoped valuation snapshot directly', () {
      final screen = File(
        'lib/screens/reports/warehouse_inventory_screen.dart',
      ).readAsStringSync();

      expect(screen, contains('_reportService.getWarehouseStockValuation('));
      expect(screen, contains('rethrowOnError: true'));
      expect(screen, contains('warehouseProvider.loadWarehouses('));
      expect(screen, contains('forceRefresh: true'));
      expect(screen, contains("final rawItems = valuation['items'];"));
      expect(screen, contains("final rawSummary = valuation['summary'];"));
      expect(screen, isNot(contains('InventoryReportProvider')));
      expect(screen, isNot(contains('inventoryProvider')));
      expect(screen, isNot(contains('_loadDataDirectFallback')));
    });

    test('screen exposes company, currency and report failures instead of empty data', () {
      final screen = File(
        'lib/screens/reports/warehouse_inventory_screen.dart',
      ).readAsStringSync();

      expect(screen, contains('companyId == null || companyId.isEmpty'));
      expect(screen, contains('_error = e.toString();'));
      expect(screen, contains('_isLoading = false;'));
      expect(screen, contains('_buildErrorWidget(pc, isDark)'));
    });

    test('warehouse report service can propagate errors to the screen', () {
      final service = File(
        'lib/services/warehouse_report_service.dart',
      ).readAsStringSync();

      expect(service, contains('bool rethrowOnError = false'));
      expect(service, contains('rethrowOnError: rethrowOnError'));
      expect(
        RegExp(r'if \(rethrowOnError\) rethrow;').allMatches(service).length,
        2,
      );
    });

    test('warehouse report reads the canonical company stock projection', () {
      final service = File(
        'lib/services/warehouse_report_service.dart',
      ).readAsStringSync();

      expect(service, contains("_supabase.rpc('get_inventory_valuation'"));
      expect(service, contains(".from('product_stock')"));
      expect(service, contains(".eq('company_id', companyId)"));
      expect(service, contains("'product_name': product.nameAr ?? product.name"));
      expect(service, contains("'purchase_price': convertedAverageCost"));
      expect(service, contains("'total_products': totalProducts"));
    });
  });
}
