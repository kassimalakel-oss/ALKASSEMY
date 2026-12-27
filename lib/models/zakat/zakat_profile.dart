/// Company-specific Zakat framework configuration.
/// Jurisdiction and rules are data, not hard-coded to a single country.
class ZakatProfile {
  final String? id;
  final String companyId;
  final String countryCode;
  final String? jurisdictionCode;
  final String frameworkKey;
  final String? frameworkVersion;
  final String? legalReference;
  final String calculationMethod;
  final String calendarType;
  final String baseCurrencyCode;
  final String? nisabBasis;
  final double? nisabAmount;
  final String? nisabCurrencyCode;
  final double? rate;
  final int? dayCountBasis;
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;
  final Map<String, dynamic> ruleset;
  final String verificationStatus;
  final bool isActive;

  const ZakatProfile({
    this.id,
    required this.companyId,
    required this.countryCode,
    this.jurisdictionCode,
    required this.frameworkKey,
    this.frameworkVersion,
    this.legalReference,
    required this.calculationMethod,
    required this.calendarType,
    required this.baseCurrencyCode,
    this.nisabBasis,
    this.nisabAmount,
    this.nisabCurrencyCode,
    this.rate,
    this.dayCountBasis,
    required this.effectiveFrom,
    this.effectiveTo,
    this.ruleset = const {},
    this.verificationStatus = 'draft',
    this.isActive = false,
  });

  factory ZakatProfile.fromJson(Map<String, dynamic> json) => ZakatProfile(
    id: json['id'] as String?,
    companyId: json['company_id'] as String,
    countryCode: (json['country_code'] as String).trim().toUpperCase(),
    jurisdictionCode: json['jurisdiction_code'] as String?,
    frameworkKey: json['framework_key'] as String,
    frameworkVersion: json['framework_version'] as String?,
    legalReference: json['legal_reference'] as String?,
    calculationMethod: json['calculation_method'] as String,
    calendarType: json['calendar_type'] as String,
    baseCurrencyCode: (json['base_currency_code'] as String).trim().toUpperCase(),
    nisabBasis: json['nisab_basis'] as String?,
    nisabAmount: (json['nisab_amount'] as num?)?.toDouble(),
    nisabCurrencyCode: json['nisab_currency_code'] as String?,
    rate: (json['rate'] as num?)?.toDouble(),
    dayCountBasis: (json['day_count_basis'] as num?)?.toInt(),
    effectiveFrom: DateTime.parse(json['effective_from'] as String),
    effectiveTo: json['effective_to'] == null ? null : DateTime.parse(json['effective_to'] as String),
    ruleset: Map<String, dynamic>.from(json['ruleset'] as Map? ?? const {}),
    verificationStatus: json['verification_status'] as String? ?? 'draft',
    isActive: json['is_active'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'company_id': companyId,
    'country_code': countryCode,
    'jurisdiction_code': jurisdictionCode,
    'framework_key': frameworkKey,
    'framework_version': frameworkVersion,
    'legal_reference': legalReference,
    'calculation_method': calculationMethod,
    'calendar_type': calendarType,
    'base_currency_code': baseCurrencyCode,
    'nisab_basis': nisabBasis,
    'nisab_amount': nisabAmount,
    'nisab_currency_code': nisabCurrencyCode,
    'rate': rate,
    'day_count_basis': dayCountBasis,
    'effective_from': effectiveFrom.toIso8601String().split('T').first,
    'effective_to': effectiveTo?.toIso8601String().split('T').first,
    'ruleset': ruleset,
    'verification_status': verificationStatus,
    'is_active': isActive,
  };
}
