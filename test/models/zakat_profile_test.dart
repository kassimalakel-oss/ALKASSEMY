import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/zakat/zakat_profile.dart';

void main() {
  group('ZakatProfile', () {
    test('round trips a jurisdiction-specific draft without universal defaults', () {
      final profile = ZakatProfile(
        companyId: 'company-1',
        countryCode: 'GB',
        jurisdictionCode: 'GB-ENG',
        frameworkKey: 'company-policy-2026',
        frameworkVersion: '1.0',
        legalReference: 'Internal approved policy reference',
        calculationMethod: 'custom_ruleset',
        calendarType: 'fiscal',
        baseCurrencyCode: 'GBP',
        nisabBasis: 'silver',
        nisabAmount: 500,
        nisabCurrencyCode: 'GBP',
        rate: null,
        effectiveFrom: DateTime(2026, 4, 1),
        ruleset: const {'asset_categories': ['cash', 'trade_goods']},
      );

      final json = profile.toJson();
      final restored = ZakatProfile.fromJson({
        ...json,
        'id': 'profile-1',
      });

      expect(restored.countryCode, 'GB');
      expect(restored.jurisdictionCode, 'GB-ENG');
      expect(restored.frameworkKey, 'company-policy-2026');
      expect(restored.baseCurrencyCode, 'GBP');
      expect(restored.rate, isNull);
      expect(restored.isActive, isFalse);
      expect(restored.verificationStatus, 'draft');
      expect(restored.ruleset['asset_categories'], ['cash', 'trade_goods']);
    });

    test('serializes the effective dates as ISO calendar dates', () {
      final profile = ZakatProfile(
        companyId: 'company-1',
        countryCode: 'AE',
        frameworkKey: 'framework-ae',
        calculationMethod: 'net_assets',
        calendarType: 'hijri',
        baseCurrencyCode: 'AED',
        effectiveFrom: DateTime(2026, 1, 2, 15, 30),
      );

      expect(profile.toJson()['effective_from'], '2026-01-02');
      expect(profile.toJson()['effective_to'], isNull);
      expect(profile.toJson()['rate'], isNull);
    });
  });
}
