import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/zakat/zakat_calculation_engine.dart';

void main() {
  group('ZakatCalculationEngine', () {
    const engine = ZakatCalculationEngine();

    test('does not assume a universal rate or eligibility rules', () {
      final result = engine.calculate(const ZakatCalculationInput(
        eligibleAssets: 100000,
        deductibleLiabilities: 10000,
      ));

      expect(result.readyForAssessment, isFalse);
      expect(result.amountDue, 0);
      expect(result.validationErrors, contains('verified_rate_required'));
      expect(result.validationErrors, contains('nisab_assessment_required'));
      expect(result.validationErrors, contains('hawl_assessment_required'));
      expect(result.validationErrors, contains('nisab_threshold_required'));
      expect(result.validationErrors, contains('framework_not_verified'));
    });

    test('calculates only when rate, nisab and hawl assessments are explicit', () {
      final result = engine.calculate(const ZakatCalculationInput(
        eligibleAssets: 100000,
        deductibleLiabilities: 20000,
        adjustments: 5000,
        nisabAmount: 1000,
        ratePercent: 2.5,
        isNisabMet: true,
        isHawlComplete: true,
        dayCountBasis: 354,
        frameworkVerified: true,
      ));

      expect(result.readyForAssessment, isTrue);
      expect(result.zakatableBase, 85000);
      expect(result.amountDue, 2125);
    });

    test('does not calculate a due amount when nisab or hawl is not met', () {
      final belowNisab = engine.calculate(const ZakatCalculationInput(
        eligibleAssets: 500,
        deductibleLiabilities: 0,
        nisabAmount: 1000,
        ratePercent: 2.5,
        isNisabMet: false,
        isHawlComplete: true,
        frameworkVerified: true,
      ));
      final incompleteHawl = engine.calculate(const ZakatCalculationInput(
        eligibleAssets: 5000,
        deductibleLiabilities: 0,
        nisabAmount: 1000,
        ratePercent: 2.5,
        isNisabMet: true,
        isHawlComplete: false,
        frameworkVerified: true,
      ));

      expect(belowNisab.amountDue, 0);
      expect(incompleteHawl.amountDue, 0);
    });

    test('rejects invalid numeric inputs', () {
      final result = engine.calculate(const ZakatCalculationInput(
        eligibleAssets: double.nan,
        deductibleLiabilities: -1,
        ratePercent: 101,
        isNisabMet: true,
        isHawlComplete: true,
      ));

      expect(result.readyForAssessment, isFalse);
      expect(result.validationErrors, contains('eligible_assets_invalid'));
      expect(result.validationErrors, contains('deductible_liabilities_invalid'));
      expect(result.validationErrors, contains('verified_rate_required'));
    });
  });
}
