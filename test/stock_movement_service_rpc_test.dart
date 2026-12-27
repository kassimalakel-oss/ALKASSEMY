import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:alqasemysoft/services/stock_movement_service.dart';

void main() {
  test('stock transfer uses SupabaseClient.rpc and preserves the supplied period',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, dynamic>>[];
    final requestDone = Completer<void>();
    server.listen((request) async {
      try {
        expect(request.method, 'POST');
        expect(
          request.uri.path,
          '/rest/v1/rpc/sync_stock_transfer_v1',
        );
        expect(request.headers.value('apikey'), 'test-anon-key');
        expect(
          request.headers.value(HttpHeaders.authorizationHeader),
          isNotNull,
        );
        final body = await utf8.decoder.bind(request).join();
        requests.add(jsonDecode(body) as Map<String, dynamic>);
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'success': true,
            'transfer_id': 'transfer-1',
            'from_movement_id': 'movement-out-1',
            'to_movement_id': 'movement-in-1',
          }));
        await request.response.close();
        if (!requestDone.isCompleted) requestDone.complete();
      } catch (error, stackTrace) {
        if (!requestDone.isCompleted) {
          requestDone.completeError(error, stackTrace);
        }
      }
    });

    final transport = http.Client();
    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'test-anon-key',
      headers: const {'Authorization': 'Bearer test-user-token'},
      httpClient: transport,
      allowInsecureHttp: true,
    );
    addTearDown(() async {
      await client.dispose();
      transport.close();
      await server.close(force: true);
    });

    final service = StockMovementService(
      supabase: client,
      currentUserIdProvider: () async => 'user-1',
    );

    final result = await service.transferStock(
      operationId: '00000000-0000-4000-8000-000000000001',
      productId: '00000000-0000-4000-8000-000000000002',
      fromWarehouseId: '00000000-0000-4000-8000-000000000003',
      toWarehouseId: '00000000-0000-4000-8000-000000000004',
      quantity: 2.5,
      companyId: '00000000-0000-4000-8000-000000000005',
      userId: 'user-1',
      notes: 'RPC SDK contract',
      periodId: null,
    );
    await requestDone.future;

    expect(result['success'], isTrue);
    expect(requests, hasLength(1));
    expect(requests.single['p_operation_id'],
        '00000000-0000-4000-8000-000000000001');
    final payload =
        requests.single['p_payload'] as Map<String, dynamic>;
    expect(payload['period_id'], isNull);
    expect(payload['quantity'], 2.5);
    expect(payload['notes'], 'RPC SDK contract');
  });
}
