import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/ai.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AI command authorization', () {
    late CommandRegistry registry;
    late CommandEngine engine;

    setUp(() {
      registry = CommandRegistry();
      engine = CommandEngine(registry: registry, adapters: const {});
    });

    test('purchase statement command maps to the implemented adapter method', () {
      final capability = CommandRegistry().find('get_purchase_party_statement');

      expect(capability, isNotNull);
      expect(capability!.method, 'getPurchasePartyStatement');
      expect(
        capability.parameters.any((parameter) =>
            parameter.name == 'partyName' && !parameter.required),
        isTrue,
      );
    });

    test('rejects account creation for a non-admin user', () async {
      final result = await engine.executeCommand({
        'command': 'create_account',
        'parameters': {
          'companyId': 'company-1',
          'code': '101',
          'name': 'Cash',
          'type': 'asset',
        },
        'isAdmin': false,
        'isOwner': false,
        'permissions': <String>[],
        'confirmed': false,
      });

      expect(result.success, isFalse);
      expect(result.requiresConfirmation, isFalse);
      expect(result.message, contains('الصلاحية'));
    });

    test('requires confirmation for every state-changing capability', () async {
      const mutatingPrefixes = [
        'create_', 'update_', 'delete_', 'cancel_', 'post_', 'approve_',
        'reject_', 'adjust_', 'transfer_', 'open_', 'close_', 'start_',
        'add_', 'remove_', 'set_', 'record_', 'issue_', 'reverse_', 'void_',
        'sync_', 'toggle_', 'resolve_', 'clean_', 'check_and_create_',
      ];
      for (final capability in registry.allCommands.where(
        (item) => mutatingPrefixes.any(item.command.startsWith),
      )) {
        final parameters = <String, dynamic>{};
        for (final parameter in capability.parameters.where((p) => p.required)) {
          parameters[parameter.name] = parameter.enumValues?.isNotEmpty == true
              ? parameter.enumValues!.first
              : switch (parameter.type) {
                  ParameterType.string => 'test-value',
                  ParameterType.number => 1,
                  ParameterType.boolean => true,
                  ParameterType.array => <dynamic>[],
                  ParameterType.object => <String, dynamic>{},
                  ParameterType.date => '2026-12-28',
                  ParameterType.datetime => '2026-12-28T10:00:00',
                  ParameterType.time => '10:00:00',
                };
        }
        for (final name in capability.requiredParameterNames) {
          parameters.putIfAbsent(name, () => 'test-value');
        }

        final result = await engine.executeCommand({
          'command': capability.command,
          'parameters': parameters,
          'confirmed': false,
          'isOwner': true,
          'isAdmin': true,
          'permissions': capability.permissionLevel == null
              ? <String>[]
              : <String>[capability.permissionLevel!],
        });

        expect(
          result.requiresConfirmation,
          isTrue,
          reason: '${capability.command} must ask for approval before changing data.',
        );
      }
    });

    test('requires confirmation before creating and posting a sales invoice', () async {
      final result = await engine.executeCommand({
        'command': 'create_sales_invoice',
        'parameters': {
          'companyId': 'company-1',
          'branchId': 'branch-1',
          'warehouseId': 'warehouse-1',
          'userId': 'user-1',
          'customer': 'customer-1',
          'items': <Map<String, dynamic>>[],
        },
        'confirmed': false,
      });

      expect(result.success, isTrue);
      expect(result.requiresConfirmation, isTrue);
      expect(result.command, 'create_sales_invoice');
    });

    test('requires explicit confirmation for a user with accounts.create', () async {
      final result = await engine.executeCommand({
        'command': 'create_account',
        'parameters': {
          'companyId': 'company-1',
          'code': '101',
          'name': 'Cash',
          'type': 'asset',
        },
        'isAdmin': false,
        'isOwner': false,
        'permissions': ['accounts.create'],
        'confirmed': false,
      });

      expect(result.success, isTrue);
      expect(result.requiresConfirmation, isTrue);
      expect(result.command, 'create_account');
    });
  });
}
