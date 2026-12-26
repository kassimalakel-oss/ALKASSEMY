import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const locales = ['ar', 'en', 'fr', 'es'];
  const key = 'tr_local_401b2f';

  for (final languageCode in locales) {
    test('translation asset contains the return-period key for $languageCode',
        () async {
      final json = jsonDecode(
        await rootBundle.loadString('assets/translations/$languageCode.json'),
      ) as Map<String, dynamic>;

      expect(json.containsKey(key), isTrue);
      expect(json[key], isA<String>());
      expect((json[key] as String).trim(), isNotEmpty);
    });
  }

  for (final languageCode in locales) {
    test('translation asset contains the queued purchase edit message for $languageCode', () async {
      final json = jsonDecode(
        await rootBundle.loadString('assets/translations/$languageCode.json'),
      ) as Map<String, dynamic>;
      expect(json['purchase_update_queued'], isA<String>());
      expect((json['purchase_update_queued'] as String).trim(), isNotEmpty);
      expect(json['purchase_revision_fixed_fields_note'], isA<String>());
      expect((json['purchase_revision_fixed_fields_note'] as String).trim(), isNotEmpty);
    });
  }

  test('application configures EasyLocalization with Arabic fallback', () {
    final source = File('lib/main.dart').readAsStringSync();

    expect(source, contains("fallbackLocale: const Locale('ar')"));
    expect(source, contains('useFallbackTranslations: true'));
    for (final languageCode in locales) {
      expect(source, contains("Locale('$languageCode')"));
    }
  });
}
