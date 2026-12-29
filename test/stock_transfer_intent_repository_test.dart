import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:alqasemysoft/data/offline/offline_database.dart';
import 'package:alqasemysoft/data/offline/offline_payload_cipher.dart';
import 'package:alqasemysoft/data/offline/stock_transfer_intent_repository.dart';
import 'package:alqasemysoft/data/offline/stock_transfer_submission_coordinator.dart';

class _MemoryKeyStore implements OfflineKeyStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  // These are pure IO/repository tests. Do not initialize TestWidgetsFlutterBinding:
  // its test HttpOverrides replaces real loopback HTTP with synthetic 400 responses.
  SharedPreferences.setMockInitialValues({});
  late Directory directory;
  late String databasePath;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('stock-transfer-intent-');
    databasePath = '${directory.path}/offline.db';
  });

  tearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('restores the same operation ID and exact payload after database reopen', () async {
    final firstConnection = await databaseFactoryFfi.openDatabase(databasePath);
    final firstDatabase = OfflineDatabase.testing(firstConnection);
    await firstDatabase.createSchemaForTesting();

    final keyStore = _MemoryKeyStore();
    final firstRepository = StockTransferIntentRepository(
      database: firstDatabase,
      currentUserId: () async => 'user-1',
      cipher: OfflinePayloadCipher.testing(keyStore: keyStore),
    );
    const fingerprint = 'company-1|product-1|warehouse-a|warehouse-b|7|memo';
    final firstIntent = await firstRepository.getOrCreate(
      companyId: 'company-1',
      userId: 'user-1',
      fingerprint: fingerprint,
      payload: {
        'company_id': 'company-1',
        'product_id': 'product-1',
        'from_warehouse_id': 'warehouse-a',
        'to_warehouse_id': 'warehouse-b',
        'quantity': 7,
        'period_id': 'period-2026',
        'notes': 'memo',
      },
    );

    final rawIntent = (await firstConnection.query('stock_transfer_intents')).single;
    final firstOutbox = await firstConnection.query('sync_outbox');
    final firstDocuments = await firstConnection.query('offline_documents');
    expect(firstOutbox, hasLength(1));
    expect(firstOutbox.single['operation_type'], 'stock_transfer.apply');
    expect(firstOutbox.single['operation_id'], firstIntent.operationId);
    expect(firstDocuments, hasLength(1));
    expect(firstDocuments.single['document_type'], 'stock_transfer');
    expect(firstDocuments.single['operation_id'], firstIntent.operationId);
    expect(firstDocuments.single['payload_json'], isNot(contains('memo')));
    expect(rawIntent['payload_json'], isNot(contains('memo')));
    expect(rawIntent['fingerprint'], isNot(contains('memo')));

    // Simulate process termination while the server result is uncertain.
    await firstDatabase.close();

    final reopenedConnection = await databaseFactoryFfi.openDatabase(databasePath);
    final reopenedDatabase = OfflineDatabase.testing(reopenedConnection);
    final reopenedRepository = StockTransferIntentRepository(
      database: reopenedDatabase,
      currentUserId: () async => 'user-1',
      // New cipher instance models a new app process reading platform secure storage.
      cipher: OfflinePayloadCipher.testing(keyStore: keyStore),
    );

    final recoveredIntent = await reopenedRepository.getOrCreate(
      companyId: 'company-1',
      userId: 'user-1',
      fingerprint: fingerprint,
      // The current period changed after restart. The original period must win.
      payload: {
        'company_id': 'company-1',
        'product_id': 'product-1',
        'from_warehouse_id': 'warehouse-a',
        'to_warehouse_id': 'warehouse-b',
        'quantity': 7,
        'period_id': 'period-2027',
        'notes': 'memo',
      },
    );

    expect(recoveredIntent.operationId, firstIntent.operationId);
    expect(recoveredIntent.payload, firstIntent.payload);
    expect(recoveredIntent.payload['period_id'], 'period-2026');
    final pendingIntent = await reopenedRepository.getPending(
      companyId: 'company-1',
      userId: 'user-1',
    );
    expect(pendingIntent?.operationId, firstIntent.operationId);
    expect(pendingIntent?.payload, firstIntent.payload);
    expect(await reopenedConnection.query('sync_outbox'), hasLength(1));
    expect(await reopenedConnection.query('offline_documents'), hasLength(1));

    await expectLater(
      StockTransferIntentRepository(
        database: reopenedDatabase,
        currentUserId: () async => 'user-2',
        cipher: OfflinePayloadCipher.testing(keyStore: keyStore),
      ).getOrCreate(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: fingerprint,
        payload: {'company_id': 'company-1'},
      ),
      throwsA(isA<StateError>()),
    );

    await reopenedRepository.complete(
      operationId: recoveredIntent.operationId,
      companyId: 'company-1',
      userId: 'user-1',
    );

    final nextIntent = await reopenedRepository.getOrCreate(
      companyId: 'company-1',
      userId: 'user-1',
      fingerprint: fingerprint,
      payload: {
        'company_id': 'company-1',
        'product_id': 'product-1',
        'from_warehouse_id': 'warehouse-a',
        'to_warehouse_id': 'warehouse-b',
        'quantity': 7,
        'period_id': 'period-2027',
        'notes': 'memo',
      },
    );
    expect(nextIntent.operationId, isNot(recoveredIntent.operationId));
    expect(nextIntent.payload['period_id'], 'period-2027');

    await reopenedDatabase.close();
  });

  test('returns one ID for concurrent requests with the same fingerprint', () async {
    final connection = await databaseFactoryFfi.openDatabase(databasePath);
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final repository = StockTransferIntentRepository(
      database: database,
      currentUserId: () async => 'user-1',
      cipher: OfflinePayloadCipher.testing(keyStore: _MemoryKeyStore()),
    );

    final intents = await Future.wait(List.generate(
      8,
      (_) => repository.getOrCreate(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: 'same-payload',
        payload: {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'from_warehouse_id': 'warehouse-a',
          'to_warehouse_id': 'warehouse-b',
          'quantity': 2,
          'period_id': 'period-1',
          'notes': null,
        },
      ),
    ));

    expect(intents.map((intent) => intent.operationId).toSet(), hasLength(1));
    await database.close();
  });
  test('retains the idempotency envelope after a lost response and reuses it on retry', () async {
    final connection = await databaseFactoryFfi.openDatabase(databasePath);
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final keyStore = _MemoryKeyStore();
    final repository = StockTransferIntentRepository(
      database: database,
      currentUserId: () async => 'user-1',
      cipher: OfflinePayloadCipher.testing(keyStore: keyStore),
    );
    final coordinator = StockTransferSubmissionCoordinator(
      repository: repository,
    );

    const fingerprint = 'company-1|product-1|warehouse-a|warehouse-b|5|memo';
    final originalPayload = <String, dynamic>{
      'company_id': 'company-1',
      'product_id': 'product-1',
      'from_warehouse_id': 'warehouse-a',
      'to_warehouse_id': 'warehouse-b',
      'quantity': 5,
      'period_id': 'period-2026',
      'notes': 'memo',
    };
    final retryPayload = <String, dynamic>{
      ...originalPayload,
      'period_id': 'period-2027',
    };

    final serverCommittedOperationIds = <String>{};
    final attemptedOperationIds = <String>[];

    await expectLater(
      coordinator.submit(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: fingerprint,
        payload: originalPayload,
        send: (intent) async {
          attemptedOperationIds.add(intent.operationId);
          // Simulate server commit followed by a lost HTTP response.
          serverCommittedOperationIds.add(intent.operationId);
          throw const SocketException('response lost after server commit');
        },
      ),
      throwsA(isA<SocketException>()),
    );

    expect(await connection.query('stock_transfer_intents'), hasLength(1));

    // Editing the form after an uncertain response must not create a second
    // operation while the original transfer may already exist on the server.
    await expectLater(
      coordinator.submit(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: 'changed-transfer-payload',
        payload: retryPayload,
        send: (_) async => fail('A changed payload must not be sent.'),
      ),
      throwsA(isA<StateError>()),
    );
    expect(await connection.query('stock_transfer_intents'), hasLength(1));

    await coordinator.submit(
      companyId: 'company-1',
      userId: 'user-1',
      fingerprint: fingerprint,
      payload: retryPayload,
      send: (intent) async {
        attemptedOperationIds.add(intent.operationId);
        // Replaying the same key must not create a second server operation.
        serverCommittedOperationIds.add(intent.operationId);
        expect(intent.payload, originalPayload);
      },
    );

    expect(attemptedOperationIds, hasLength(2));
    expect(attemptedOperationIds.first, attemptedOperationIds.last);
    expect(serverCommittedOperationIds, hasLength(1));
    expect(await connection.query('stock_transfer_intents'), isEmpty);
    await database.close();
  });


  test('loopback HTTP retry reuses the committed transfer after the response socket is lost', () async {
    final connection = await databaseFactoryFfi.openDatabase(databasePath);
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final keyStore = _MemoryKeyStore();
    final committed = <String, Map<String, dynamic>>{};
    final requests = <Map<String, dynamic>>[];
    var duplicateReplays = 0;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final envelope = jsonDecode(body) as Map<String, dynamic>;
      requests.add(envelope);
      final operationId = envelope['p_operation_id'] as String;
      final payload = Map<String, dynamic>.from(envelope['p_payload'] as Map);
      final prior = committed[operationId];
      if (prior == null) {
        committed[operationId] = payload;
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      if (jsonEncode(prior) != jsonEncode(payload)) {
        request.response.statusCode = HttpStatus.conflict;
        await request.response.close();
        return;
      }
      duplicateReplays++;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'success': true,
        'duplicate': true,
        'transfer_id': 'transfer-1',
        'from_movement_id': 'movement-out-1',
        'to_movement_id': 'movement-in-1',
      }));
      await request.response.close();
    });

    final endpoint = Uri.parse('http://127.0.0.1:${server.port}/rest/v1/rpc/sync_stock_transfer_v1');
    final client = http.Client();
    const fingerprint = 'company-1|product-1|warehouse-a|warehouse-b|5|memo';
    final payload = <String, dynamic>{
      'company_id': 'company-1',
      'product_id': 'product-1',
      'from_warehouse_id': 'warehouse-a',
      'to_warehouse_id': 'warehouse-b',
      'quantity': 5,
      'period_id': 'period-2026',
      'notes': 'memo',
    };

    Future<void> send(StockTransferIntent intent) async {
      final response = await client.post(
        endpoint,
        headers: {
          'content-type': 'application/json',
          'apikey': 'integration-test-key',
          'authorization': 'Bearer integration-test-user-token',
        },
        body: jsonEncode({
          'p_operation_id': intent.operationId,
          'p_payload': intent.payload,
        }),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('RPC HTTP status: ${response.statusCode}');
      }
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      if (result['success'] != true ||
          result['transfer_id'] == null ||
          result['from_movement_id'] == null ||
          result['to_movement_id'] == null) {
        throw StateError('The server did not confirm the complete transfer.');
      }
    }

    OfflineDatabase? reopenedDatabase;
    var databaseClosed = false;
    try {
      final coordinator = StockTransferSubmissionCoordinator(
        repository: StockTransferIntentRepository(
          database: database,
          currentUserId: () async => 'user-1',
          cipher: OfflinePayloadCipher.testing(keyStore: keyStore),
        ),
      );
      await expectLater(
        coordinator.submit(
          companyId: 'company-1',
          userId: 'user-1',
          fingerprint: fingerprint,
          payload: payload,
          send: send,
        ),
        throwsA(anyOf(isA<SocketException>(), isA<http.ClientException>())),
      );
      expect(committed, hasLength(1));
      expect(await connection.query('stock_transfer_intents'), hasLength(1));

      await database.close();
      databaseClosed = true;
      final reopenedConnection = await databaseFactoryFfi.openDatabase(databasePath);
      final reopenedDb = OfflineDatabase.testing(reopenedConnection);
      reopenedDatabase = reopenedDb;
      final retryCoordinator = StockTransferSubmissionCoordinator(
        repository: StockTransferIntentRepository(
          database: reopenedDb,
          currentUserId: () async => 'user-1',
          cipher: OfflinePayloadCipher.testing(keyStore: keyStore),
        ),
      );
      await retryCoordinator.submit(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: fingerprint,
        payload: {...payload, 'period_id': 'period-2027'},
        send: send,
      );

      expect(requests, hasLength(2));
      expect(requests[0]['p_operation_id'], requests[1]['p_operation_id']);
      expect(requests[0]['p_payload'], requests[1]['p_payload']);
      expect(requests[1]['p_payload']['period_id'], 'period-2026');
      expect(committed, hasLength(1));
      expect(duplicateReplays, 1);
      expect(await reopenedConnection.query('stock_transfer_intents'), isEmpty);
      await reopenedDb.close();
      reopenedDatabase = null;
    } finally {
      client.close();
      await server.close(force: true);
      final databaseToClose = reopenedDatabase;
      if (databaseToClose != null) await databaseToClose.close();
      if (!databaseClosed) await database.close();
    }
  });

  test('network interruption matrix retains intent until a confirmed RPC response', () async {
    final connection = await databaseFactoryFfi.openDatabase(databasePath);
    final database = OfflineDatabase.testing(connection);
    await database.createSchemaForTesting();
    final keyStore = _MemoryKeyStore();
    final repository = StockTransferIntentRepository(
      database: database,
      currentUserId: () async => 'user-1',
      cipher: OfflinePayloadCipher.testing(keyStore: keyStore),
    );
    final coordinator = StockTransferSubmissionCoordinator(
      repository: repository,
    );

    var responseMode = 'success';
    var modeAttempts = 0;
    final committed = <String, Map<String, dynamic>>{};
    final receivedOperationIds = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final envelope = jsonDecode(body) as Map<String, dynamic>;
      final operationId = envelope['p_operation_id'] as String;
      final payload = Map<String, dynamic>.from(envelope['p_payload'] as Map);
      receivedOperationIds.add(operationId);
      modeAttempts++;

      if (responseMode == 'serviceUnavailable' && modeAttempts == 1) {
        request.response.statusCode = HttpStatus.serviceUnavailable;
        await request.response.close();
        return;
      }
      if (responseMode == 'malformed' && modeAttempts == 1) {
        request.response.statusCode = HttpStatus.ok;
        request.response.write('{invalid-json');
        await request.response.close();
        return;
      }

      final prior = committed[operationId];
      if (prior != null && jsonEncode(prior) != jsonEncode(payload)) {
        request.response.statusCode = HttpStatus.conflict;
        await request.response.close();
        return;
      }
      committed.putIfAbsent(operationId, () => payload);

      if (responseMode == 'commitThenDelay' && modeAttempts == 1) {
        // The server has committed the operation, but the client times out
        // before it receives a response. The retry must replay this key.
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }

      try {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'success': true,
          'duplicate': prior != null,
          'transfer_id': 'transfer-$operationId',
          'from_movement_id': 'out-$operationId',
          'to_movement_id': 'in-$operationId',
        }));
        await request.response.close();
      } catch (_) {
        // Expected when the timed-out client has already closed its socket.
      }
    });

    final endpoint = Uri.parse(
      'http://127.0.0.1:${server.port}/rest/v1/rpc/sync_stock_transfer_v1',
    );

    Future<void> postIntent(
      StockTransferIntent intent, {
      Uri? target,
      Duration? timeout,
    }) async {
      final client = http.Client();
      try {
        final pending = client.post(
          target ?? endpoint,
          headers: {
            'content-type': 'application/json',
            'apikey': 'integration-test-key',
            'authorization': 'Bearer integration-test-user-token',
          },
          body: jsonEncode({
            'p_operation_id': intent.operationId,
            'p_payload': intent.payload,
          }),
        );
        final response = timeout == null
            ? await pending
            : await pending.timeout(timeout);
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('RPC HTTP status: ${response.statusCode}');
        }
        final result = jsonDecode(response.body) as Map<String, dynamic>;
        if (result['success'] != true ||
            result['transfer_id'] == null ||
            result['from_movement_id'] == null ||
            result['to_movement_id'] == null) {
          throw StateError('The RPC response did not confirm the complete transfer.');
        }
      } finally {
        client.close();
      }
    }

    Future<void> verifyRetry({
      required String fingerprint,
      required Map<String, dynamic> payload,
      required Matcher expectedFailure,
      required Future<void> Function(StockTransferIntent intent) firstSend,
    }) async {
      await expectLater(
        coordinator.submit(
          companyId: 'company-1',
          userId: 'user-1',
          fingerprint: fingerprint,
          payload: payload,
          send: firstSend,
        ),
        throwsA(expectedFailure),
      );
      final pendingRows = await connection.query('stock_transfer_intents');
      expect(pendingRows, hasLength(1));
      final originalOperationId = pendingRows.single['operation_id'];

      await coordinator.submit(
        companyId: 'company-1',
        userId: 'user-1',
        fingerprint: fingerprint,
        payload: payload,
        send: (intent) => postIntent(intent),
      );

      expect(await connection.query('stock_transfer_intents'), isEmpty);
      expect(
        receivedOperationIds.where((id) => id == originalOperationId).length,
        greaterThanOrEqualTo(1),
      );
    }

    try {
      // 1. Connection refused before the request reaches any server.
      final unavailableSocket = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final unavailablePort = unavailableSocket.port;
      await unavailableSocket.close();
      final refusedEndpoint = Uri.parse(
        'http://127.0.0.1:$unavailablePort/rest/v1/rpc/sync_stock_transfer_v1',
      );
      await verifyRetry(
        fingerprint: 'pre-delivery-failure',
        payload: {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'from_warehouse_id': 'warehouse-a',
          'to_warehouse_id': 'warehouse-b',
          'quantity': 1,
          'period_id': 'period-1',
        },
        expectedFailure: anyOf(
          isA<SocketException>(),
          isA<http.ClientException>(),
        ),
        firstSend: (intent) => postIntent(intent, target: refusedEndpoint),
      );

      // 2. A transient HTTP 503 must not clear the durable intent.
      responseMode = 'serviceUnavailable';
      modeAttempts = 0;
      await verifyRetry(
        fingerprint: 'http-503-failure',
        payload: {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'from_warehouse_id': 'warehouse-a',
          'to_warehouse_id': 'warehouse-b',
          'quantity': 2,
          'period_id': 'period-1',
        },
        expectedFailure: isA<HttpException>(),
        firstSend: postIntent,
      );

      // 3. A 200 response with malformed JSON is not a confirmed commit.
      responseMode = 'malformed';
      modeAttempts = 0;
      await verifyRetry(
        fingerprint: 'malformed-response',
        payload: {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'from_warehouse_id': 'warehouse-a',
          'to_warehouse_id': 'warehouse-b',
          'quantity': 3,
          'period_id': 'period-1',
        },
        expectedFailure: isA<FormatException>(),
        firstSend: postIntent,
      );

      // 4. Server commits, then delays the response beyond the client timeout.
      // Retrying must return the same committed operation, not create another.
      responseMode = 'commitThenDelay';
      modeAttempts = 0;
      final beforeTimeoutCommits = committed.length;
      await verifyRetry(
        fingerprint: 'commit-before-timeout',
        payload: {
          'company_id': 'company-1',
          'product_id': 'product-1',
          'from_warehouse_id': 'warehouse-a',
          'to_warehouse_id': 'warehouse-b',
          'quantity': 4,
          'period_id': 'period-1',
        },
        expectedFailure: isA<TimeoutException>(),
        firstSend: (intent) => postIntent(
          intent,
          timeout: const Duration(milliseconds: 25),
        ),
      );
      expect(committed.length, beforeTimeoutCommits + 1);
      expect(modeAttempts, 2);
    } finally {
      await server.close(force: true);
      await database.close();
    }
  });

}
