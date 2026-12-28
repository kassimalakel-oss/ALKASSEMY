import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/interface/generative_model.dart';

void main() {
  group('GenerativeModel authenticated gateway', () {
    test('sends generation requests through the injected gateway transport', () async {
      Map<String, dynamic>? received;
      final model = GenerativeModel(
        request: (body) async {
          received = body;
          return {
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '{"command":"unknown","message":"تم"}'}
                  ],
                  'role': 'model',
                },
                'finishReason': 'STOP',
                'index': 0,
              }
            ],
          };
        },
      );

      final response = await model.generateContent([
        GenerativeModel.text('أظهر مبيعات اليوم'),
      ]);

      expect(received, isNotNull);
      expect(received!['contents'], hasLength(1));
      expect(
        (received!['contents'] as List).first['parts'].first['text'],
        'أظهر مبيعات اليوم',
      );
      expect(received!['generationConfig']['responseMimeType'], 'application/json');
      expect(response.textOrDefault, '{"command":"unknown","message":"تم"}');
    });

    test('rejects empty content without making a gateway request', () async {
      var called = false;
      final model = GenerativeModel(
        request: (_) async {
          called = true;
          return <String, dynamic>{};
        },
      );

      await expectLater(
        model.generateContent(const []),
        throwsArgumentError,
      );
      expect(called, isFalse);
    });
  });
}
