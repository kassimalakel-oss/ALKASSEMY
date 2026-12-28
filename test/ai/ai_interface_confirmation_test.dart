import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/ai.dart';

class _CommandRouter extends AIRouter {
  _CommandRouter(CommandRegistry registry) : super(registry: registry);

  @override
  Future<String> route(
    String userMessage, {
    String? conversationHistory,
  }) async {
    return '{"command":"create_account","parameters":{"code":"101","name":"Cash","type":"asset"}}';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AIInterface pending command authorization', () {
    late CommandRegistry registry;
    late CommandEngine engine;
    late AIInterface ai;

    setUp(() {
      registry = CommandRegistry();
      engine = CommandEngine(registry: registry, adapters: const {});
      ai = AIInterface(
        registry: registry,
        engine: engine,
        companyId: 'company-1',
        branchId: 'branch-1',
        userId: 'user-1',
        router: _CommandRouter(registry),
      );
    });

    test('cancels a pending command when permission is revoked before confirmation',
        () async {
      final prompt = await ai.chat(
        'أضف حساب نقدية',
        additionalContext: {
          'isAdmin': false,
          'isOwner': false,
          'permissions': ['accounts.create'],
        },
      );

      expect(prompt, contains('تأكيد'));
      final response = await ai.confirmCommand('نعم');

      expect(response, contains('تم إلغاء الأمر المعلّق'));
      expect(response, contains('صلاحيات المستخدم تغيّرت'));
    });

    test('does not cancel pending command when permission ordering changes only',
        () async {
      await ai.chat(
        'أضف حساب نقدية',
        additionalContext: {
          'isAdmin': false,
          'isOwner': false,
          'permissions': ['accounts.create', 'accounts.read'],
        },
      );

      ai.updateAuthorizationContext(
        isAdmin: false,
        isOwner: false,
        permissions: ['accounts.read', 'accounts.create'],
      );
      final response = await ai.confirmCommand('نعم');

      expect(response, isNot(contains('صلاحيات المستخدم تغيّرت')));
    });
  });
}
