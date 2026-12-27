import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stock transfer retry identity is durable but not queued offline', () {
    final database = File('lib/data/offline/offline_database.dart').readAsStringSync();
    final repository = File('lib/data/offline/stock_transfer_intent_repository.dart').readAsStringSync();
    final screen = File('lib/screens/stock_movements/add_stock_movement_screen.dart').readAsStringSync();
    final service = File('lib/services/stock_movement_service.dart').readAsStringSync();

    expect(database, contains('static const int schemaVersion = 6;'));
    expect(database, contains('CREATE TABLE IF NOT EXISTS stock_transfer_intents'));
    expect(database, contains('UNIQUE(company_id, user_id, fingerprint)'));
    expect(database, contains('if (oldVersion < 5)'));
    expect(database, contains('if (oldVersion < 6)'));
    expect(database, contains('payload_json TEXT NOT NULL'));

    expect(repository, contains('getOrCreate'));
    expect(repository, contains('payload_json'));
    expect(repository, contains('StockTransferIntent'));
    expect(repository, contains('newOfflineOperationId()'));
    expect(repository, contains('stock_transfer_intents'));
    expect(repository, contains('Future<void> complete'));
    expect(repository, contains('_currentUserId()'));
    expect(repository, contains('currentUserId ?? OfflineUserScope.currentUserId'));

    expect(screen, contains('StockTransferIntentRepository'));
    expect(screen, contains('await _transferIntentRepository.getOrCreate'));
    expect(screen, contains('await _transferIntentRepository.complete'));
    expect(screen, contains('jsonEncode(['));
    expect(screen, contains("periodId: payload['period_id'] as String?"));
    expect(screen, isNot(contains('Uuid().v4()')));

    expect(service, contains('Future<String?> resolveTransferPeriodId'));
    expect(service, contains("'sync_stock_transfer_v1'"));
  });
}
