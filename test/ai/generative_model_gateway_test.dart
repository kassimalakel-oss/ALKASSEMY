import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/ai/interface/generative_model.dart';

Map<String, dynamic> _validResponse() => {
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

void main() {
  group('GenerativeModel authenticated gateway', () {
    test('sends generation requests through the injected gateway transport',
        () async {
      Map<String, dynamic>? received;
      final model = GenerativeModel(
        request: (body) async {
          received = body;
          return _validResponse();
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
      expect(
        received!['generationConfig']['responseMimeType'],
        'application/json',
      );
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

    test('rejects a successful HTTP response with no model candidate', () async {
      var calls = 0;
      final model = GenerativeModel(
        request: (_) async {
          calls++;
          return <String, dynamic>{'candidates': []};
        },
      );

      await expectLater(
        model.generateContent([GenerativeModel.text('اختبار')]),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('NO_CANDIDATE'),
        )),
      );
      expect(calls, 1);
    });

    test('does not retry an ambiguous gateway failure', () async {
      var calls = 0;
      final model = GenerativeModel(
        request: (_) async {
          calls++;
          throw Exception('connection reset after request');
        },
      );

      await expectLater(
        model.generateContent([GenerativeModel.text('اختبار')]),
        throwsException,
      );
      expect(calls, 1);
    });
  });
}
