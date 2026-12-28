import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/ai.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AI command dispatch contract', () {
    late CommandRegistry registry;

    setUp(() {
      // Construction itself must fail if two capability files register the
      // same command identifier.
      registry = CommandRegistry();
    });

    test('every registered capability resolves to a real adapter method', () {
      final engineSource =
          File('lib/ai/engine/command_engine.dart').readAsStringSync();

      for (final capability in registry.allCommands) {
        final adapterStem = capability.adapter
            .replaceFirst('Adapter', '')
            .replaceAllMapped(
              RegExp(r'[A-Z]'),
              (match) => '_${match.group(0)!.toLowerCase()}',
            )
            .substring(1);
        final adapterFileName = '${adapterStem}_adapter.dart';
        final adapterSource = File('lib/ai/adapters/$adapterFileName')
            .readAsStringSync();

        final declaration = RegExp(
          r'\bFuture[\s\S]{0,240}?\b' +
              RegExp.escape(capability.method) +
              r'\s*\(',
        );
        expect(
          declaration.hasMatch(adapterSource),
          isTrue,
          reason:
              '${capability.command} references missing ${capability.adapter}.${capability.method}',
        );
        final adapterClass = capability.adapter.replaceFirst('Adapter', '');
        final adapterVariable =
            adapterClass[0].toLowerCase() + adapterClass.substring(1);
        final dispatchMapping = RegExp(
          "'${RegExp.escape(capability.method)}'\\s*:\\s*"
          "${RegExp.escape(adapterVariable)}\\.${RegExp.escape(capability.method)}",
        );
        expect(
          dispatchMapping.hasMatch(engineSource),
          isTrue,
          reason:
              '${capability.command} does not map to ${capability.adapter}.${capability.method} in the dispatcher.',
        );
      }
    });

    test('numeric parameter defaults are numeric values', () {
      for (final capability in registry.allCommands) {
        for (final parameter in capability.parameters) {
          if (parameter.type == ParameterType.number &&
              parameter.defaultValue != null) {
            expect(
              parameter.defaultValue,
              isA<num>(),
              reason:
                  '${capability.command}.${parameter.name} must expose a numeric default.',
            );
          }
        }
      }
    });

    test('does not retry an adapter when it throws ArgumentError internally', () async {
      var invocationCount = 0;
      final engine = CommandEngine(
        registry: registry,
        adapters: {
          'FinancialReportAdapter': {
            'getTrialBalance': (Map<String, dynamic> params) async {
              invocationCount++;
              throw ArgumentError('service validation failed after invocation');
            },
          },
        },
      );

      final result = await engine.executeCommand({
        'command': 'get_trial_balance',
        'parameters': {'companyId': 'company-test'},
      });

      expect(result.success, isFalse);
      expect(invocationCount, 1,
          reason: 'An internal ArgumentError must never trigger a second call.');
      expect(engine.getExecutionStats()['failureCount'], 1,
          reason: 'Thrown adapter errors must be visible in execution metrics.');
    });

    test('records adapter business failures as failed executions', () async {
      final engine = CommandEngine(
        registry: registry,
        adapters: {
          'FinancialReportAdapter': {
            'getTrialBalance': (Map<String, dynamic> params) async => {
                  'success': false,
                  'message': 'fixture failure',
                },
          },
        },
      );

      final result = await engine.executeCommand({
        'command': 'get_trial_balance',
        'parameters': {'companyId': 'company-test'},
      });

      expect(result.success, isFalse);
      expect(engine.getExecutionStats()['failureCount'], 1);
      expect(engine.hasAdapterMethodForCommand('get_trial_balance'), isTrue);
    });

    test('dispatches a command through its explicit adapter method table', () async {
      final engine = CommandEngine(
        registry: registry,
        adapters: {
          'FinancialReportAdapter': {
            'getTrialBalance': (Map<String, dynamic> params) async => {
                  'success': true,
                  'message': 'trial balance fixture',
                  'data': {'companyId': params['companyId']},
                  'command': 'get_trial_balance',
                },
          },
        },
      );

      expect(engine.hasAdapterMethodForCommand('get_trial_balance'), isTrue);
      final result = await engine.executeCommand({
        'command': 'get_trial_balance',
        'parameters': {'companyId': 'company-test'},
      });

      expect(result.success, isTrue);
      expect(result.command, 'get_trial_balance');
      expect(result.data?['companyId'], 'company-test');
    });
  });
}
