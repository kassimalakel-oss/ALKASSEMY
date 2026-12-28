import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/ai.dart';
import 'package:alqasemysoft/ai/interface/generative_model.dart';
import 'package:alqasemysoft/ai/router/ai_router.dart';

Map<String, dynamic> _response(String text) => {
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text}
            ],
            'role': 'model',
          },
          'finishReason': 'STOP',
          'index': 0,
        }
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AIInterface pending command authorization', () {
    late CommandRegistry registry;
    late CommandEngine engine;
    late AIInterface ai;
    late int responseModelCalls;

    setUp(() {
      responseModelCalls = 0;
      registry = CommandRegistry();
      engine = CommandEngine(registry: registry, adapters: const {});
      final router = AIRouter(
        registry: registry,
        routerModel: GenerativeModel(
          request: (_) async => _response('{"category":"accounting"}'),
        ),
        responseModel: GenerativeModel(
          request: (_) async {
            responseModelCalls++;
            return _response(
            '{"command":"create_account","parameters":{"code":"101","name":"Cash","type":"asset"}}',
          );
          },
        ),
      );
      ai = AIInterface(
        registry: registry,
        engine: engine,
        companyId: 'company-1',
        branchId: 'branch-1',
        userId: 'user-1',
        router: router,
      );
    });

    test('chatWithRetry does not replay an AI request', () async {
      final response = await ai.chatWithRetry(
        'أضف حساب نقدية',
        maxRetries: 3,
      );

      expect(response, contains('لا تملك الصلاحية'));
      expect(responseModelCalls, 1);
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

      expect(prompt, startsWith('🔐'));
      ai.updateAuthorizationContext(
        isAdmin: false,
        isOwner: false,
        permissions: const [],
      );
      final response = await ai.confirmCommand('نعم');

      expect(response, contains('أُلغي الأمر المعلّق'));
      expect(response, contains('صلاحيات المستخدم تغيّرت'));
    });
  });
}
