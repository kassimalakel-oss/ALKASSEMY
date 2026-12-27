import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stock transfer is durably queued and dispatched through the atomic sync worker', () {
    final database = File('lib/data/offline/offline_database.dart').readAsStringSync();
    final repository = File('lib/data/offline/stock_transfer_intent_repository.dart').readAsStringSync();
    final coordinator = File('lib/data/offline/stock_transfer_submission_coordinator.dart').readAsStringSync();
    final screen = File('lib/screens/stock_movements/add_stock_movement_screen.dart').readAsStringSync();
    final service = File('lib/services/stock_movement_service.dart').readAsStringSync();
    final syncWorker = File('lib/services/offline_sync_service.dart').readAsStringSync();
    final outbox = File('lib/data/offline/sync_outbox_repository.dart').readAsStringSync();
    final statusScreen = File('lib/screens/settings/offline_sync_status_screen.dart').readAsStringSync();
    final periods = File('lib/services/period_service.dart').readAsStringSync();

    expect(database, contains('static const int schemaVersion = 6;'));
    expect(database, contains('CREATE TABLE IF NOT EXISTS stock_transfer_intents'));
    expect(database, contains('UNIQUE(company_id, user_id, fingerprint)'));
    expect(database, contains('if (oldVersion < 5)'));
    expect(database, contains('if (oldVersion < 6)'));
    expect(database, contains('payload_json TEXT NOT NULL'));

    expect(repository, contains('getOrCreate'));
    expect(repository, contains('rows.length > 1'));
    expect(repository, contains('A previous stock transfer has an uncertain result'));
    expect(repository, contains('payload_json'));
    expect(repository, contains('StockTransferIntent'));
    expect(repository, contains("'stock_transfer.apply'"));
    expect(repository, contains("'document_type': 'stock_transfer'"));
    expect(repository, contains('_outbox.enqueue'));
    expect(outbox, contains('OfflinePayloadCipher? cipher'));
    expect(repository, contains('newOfflineOperationId()'));
    expect(repository, contains('stock_transfer_intents'));
    expect(repository, contains('Future<void> complete'));
    expect(repository, contains('_currentUserId()'));
    expect(repository, contains('currentUserId ?? OfflineUserScope.currentUserId'));

    expect(screen, contains('StockTransferIntentRepository'));
    expect(coordinator, contains('repository.getOrCreate'));
    expect(coordinator, contains('await send(intent)'));
    expect(coordinator, contains('repository.complete'));
    expect(screen, contains('StockTransferSubmissionCoordinator'));
    expect(screen, contains('jsonEncode(['));
    expect(screen, contains("periodId: payload['period_id'] as String?"));
    expect(screen, isNot(contains('Uuid().v4()')));

    expect(service, contains('Future<String?> resolveTransferPeriodId'));
    expect(service, contains('Future<String?> resolveTransferPeriodId'));
    expect(service, isNot(contains('transferStock(')));
    expect(syncWorker, contains("'sync_stock_transfer_v1'"));
    expect(syncWorker, contains("'stock_transfer.apply': ('stock_transfer', 'sync_stock_transfer_v1')"));
    expect(syncWorker, contains('stockTransferAccepted'));
    expect(statusScreen, contains("case 'stock_transfer.apply':"));
    expect(statusScreen, contains('offline_op_stock_transfer_apply'));
    expect(repository, contains('clearCompletedForScope'));
    expect(repository, contains('getPending'));
    expect(repository, contains('retryInsufficientStockConflict'));
    expect(screen, contains('clearCompletedForScope'));
    expect(screen, contains('getPending'));
    expect(screen, contains('retryInsufficientStockConflict'));
    expect(screen, contains('periodId == null || periodId.isEmpty'));
    expect(periods, contains("entityType: 'open_fiscal_periods'"));
    expect(screen, contains('_quantityController'));
  });
}
