import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/ai.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AI command authorization', () {
    late CommandEngine engine;

    setUp(() {
      final registry = CommandRegistry();
      engine = CommandEngine(registry: registry);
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

    test('requires confirmation before creating and posting a sales invoice', () async {
      final result = await engine.executeCommand({
        'command': 'create_sales_invoice',
        'parameters': {
          'companyId': 'company-1',
          'branchId': 'branch-1',
          'warehouseId': 'warehouse-1',
          'userId': 'user-1',
          'customer': <String, dynamic>{'id': 'customer-1'},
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
