/// Validated arithmetic core for a Zakat calculation.
///
/// This class intentionally does not decide legal eligibility, nisab,
/// hawl, asset classification, liability deductibility, valuation or rates.
/// Those decisions must come from a verified jurisdiction/framework profile
/// and an auditable source-data assessment.
class ZakatCalculationInput {
  final double eligibleAssets;
  final double deductibleLiabilities;
  final double adjustments;
  final double? nisabAmount;
  final double? ratePercent;
  final bool? isNisabMet;
  final bool? isHawlComplete;
  final int? dayCountBasis;
  final bool frameworkVerified;

  const ZakatCalculationInput({
    required this.eligibleAssets,
    required this.deductibleLiabilities,
    this.adjustments = 0,
    this.nisabAmount,
    this.ratePercent,
    this.isNisabMet,
    this.isHawlComplete,
    this.dayCountBasis,
    this.frameworkVerified = false,
  });
}

class ZakatCalculationResult {
  final double zakatableBase;
  final double amountDue;
  final bool readyForAssessment;
  final List<String> validationErrors;

  const ZakatCalculationResult({
    required this.zakatableBase,
    required this.amountDue,
    required this.readyForAssessment,
    required this.validationErrors,
  });
}

class ZakatCalculationEngine {
  const ZakatCalculationEngine();

  ZakatCalculationResult calculate(ZakatCalculationInput input) {
    final errors = <String>[];
    if (!_valid(input.eligibleAssets) || input.eligibleAssets < 0) {
      errors.add('eligible_assets_invalid');
    }
    if (!_valid(input.deductibleLiabilities) || input.deductibleLiabilities < 0) {
      errors.add('deductible_liabilities_invalid');
    }
    if (!_valid(input.adjustments)) errors.add('adjustments_invalid');
    if (input.nisabAmount == null) errors.add('nisab_threshold_required');
    if (input.nisabAmount != null &&
        (!_valid(input.nisabAmount!) || input.nisabAmount! < 0)) {
      errors.add('nisab_invalid');
    }
    if (!input.frameworkVerified) errors.add('framework_not_verified');
    if (input.ratePercent == null ||
        !_valid(input.ratePercent!) ||
        input.ratePercent! <= 0 ||
        input.ratePercent! > 100) {
      errors.add('verified_rate_required');
    }
    if (input.isNisabMet == null) errors.add('nisab_assessment_required');
    if (input.isHawlComplete == null) errors.add('hawl_assessment_required');
    if (input.dayCountBasis != null && input.dayCountBasis! <= 0) {
      errors.add('day_count_basis_invalid');
    }

    final base = input.eligibleAssets -
        input.deductibleLiabilities +
        input.adjustments;
    if (!_valid(base)) errors.add('zakatable_base_invalid');

    final ready = errors.isEmpty;
    final eligible = ready &&
        base > 0 &&
        input.isNisabMet == true &&
        input.isHawlComplete == true;

    return ZakatCalculationResult(
      zakatableBase: base.isFinite ? base : 0,
      amountDue: eligible ? base * input.ratePercent! / 100 : 0,
      readyForAssessment: ready,
      validationErrors: List.unmodifiable(errors),
    );
  }

  bool _valid(double value) => value.isFinite;
}
