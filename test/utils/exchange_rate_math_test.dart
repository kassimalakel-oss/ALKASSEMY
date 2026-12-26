import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/utils/exchange_rate_math.dart';

void main() {
  group('ExchangeRateMath', () {
    test('converts transaction currency to company base by division', () {
      expect(ExchangeRateMath.toBase(25000, 250), 100);
    });

    test('converts company base to transaction currency by multiplication', () {
      expect(ExchangeRateMath.toTransaction(100, 250), 25000);
    });

    test('round-trips through the same quote without drift', () {
      const original = 1234.56;
      const quote = 530.0;
      final foreign = ExchangeRateMath.toTransaction(original, quote);
      expect(ExchangeRateMath.toBase(foreign, quote), closeTo(original, 1e-10));
    });

    test('accepts a valid unit quote', () {
      expect(ExchangeRateMath.toTransaction(125, 1), 125);
      expect(ExchangeRateMath.toBase(125, 1), 125);
    });

    test('rejects zero, negative and non-finite exchange rates', () {
      expect(() => ExchangeRateMath.toBase(100, 0), throwsArgumentError);\n      expect(() => ExchangeRateMath.toBase(100, -1), throwsArgumentError);\n      expect(() => ExchangeRateMath.toTransaction(100, double.infinity), throwsArgumentError);
    });
  });
}
