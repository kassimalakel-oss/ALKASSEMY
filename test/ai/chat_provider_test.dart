import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/ai.dart';
import 'package:alqasemysoft/screens/ai_chat/providers/chat_provider.dart';

class _SequencedFakeAIInterface extends _FakeAIInterface {
  @override
  Future<String> chat(
    String userMessage, {
    String? companyId,
    String? branchId,
    String? userId,
    Map<String, dynamic>? additionalContext,
  }) async {
    callCount++;
    return 'تم';
  }
}

class _FakeAIInterface extends AIInterface {
  _FakeAIInterface() : this._(CommandRegistry());

  _FakeAIInterface._(CommandRegistry registry)
      : super(
          registry: registry,
          engine: CommandEngine(registry: registry, adapters: const {}),
          companyId: 'company-1',
        );

  final Completer<String> response = Completer<String>();
  int callCount = 0;

  @override
  Future<String> chat(
    String userMessage, {
    String? companyId,
    String? branchId,
    String? userId,
    Map<String, dynamic>? additionalContext,
  }) {
    callCount++;
    return response.future;
  }

  @override
  void clearHistory() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatProvider submission safety', () {
    test('ignores a second submission while the first is in flight', () async {
      final ai = _FakeAIInterface();
      final provider = ChatProvider(ai, companyId: 'company-1');

      final first = provider.sendMessage('اعرض مبيعات اليوم');
      final second = provider.sendMessage('اعرض مبيعات اليوم');

      expect(ai.callCount, 1);
      expect(provider.userMessageCount, 1);
      expect(provider.isLoading, isTrue);

      ai.response.complete('تم جلب التقرير');
      await Future.wait([first, second]);

      expect(provider.userMessageCount, 1);
      expect(provider.aiMessageCount, 1);
      expect(provider.messages, hasLength(2));
      expect(provider.isLoading, isFalse);
    });

    test('preserves intentional repeated requests after submission completes', () async {
      final ai = _SequencedFakeAIInterface();
      final provider = ChatProvider(ai, companyId: 'company-1');

      await provider.sendMessage('اعرض مبيعات اليوم');
      await provider.sendMessage('اعرض مبيعات اليوم');

      expect(ai.callCount, 2);
      expect(provider.userMessageCount, 2);
      expect(provider.aiMessageCount, 2);
    });

    test('allows the same command again after the previous response completes', () async {
      final ai = _SequencedFakeAIInterface();
      final provider = ChatProvider(ai, companyId: 'company-1');

      await provider.sendMessage('اعرض مبيعات اليوم');
      await provider.sendMessage('اعرض مبيعات اليوم');

      expect(ai.callCount, 2);
      expect(provider.userMessageCount, 2);
      expect(provider.aiMessageCount, 2);
    });

    test('does not replay an AI request after an ambiguous failure', () async {
      final ai = _FakeAIInterface();
      final provider = ChatProvider(ai, companyId: 'company-1');

      final pending = provider.sendMessageWithRetry(
        'أنشئ فاتورة مبيعات',
        maxRetries: 3,
      );
      ai.response.completeError(StateError('network response lost'));
      await pending;

      expect(ai.callCount, 1);
      expect(provider.userMessageCount, 1);
      expect(provider.aiMessageCount, 1);
      expect(provider.isLoading, isFalse);
    });

    test('fails closed when there is no active company context', () async {
      final ai = _FakeAIInterface();
      final provider = ChatProvider(ai);

      await provider.sendMessage('اعرض الميزانية');

      expect(ai.callCount, 0);
      expect(provider.userMessageCount, 1);
      expect(provider.aiMessageCount, 1);
      expect(provider.isLoading, isFalse);
    });
  });
}
