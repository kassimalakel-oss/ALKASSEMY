// lib/models/company_currency_settings.dart

/// إعدادات العملات للشركة
class CompanyCurrencySettings {
  final String companyId;
  final String baseCurrencyId; // العملة الأساسية للشركة
  final String defaultRateType; // نوع السعر الافتراضي
  final bool autoUpdateRates; // تحديث تلقائي
  final DateTime? lastRateUpdate; // آخر تحديث
  final String preferredProvider; // المزود المفضل

  CompanyCurrencySettings({
    required this.companyId,
    required this.baseCurrencyId,
    this.defaultRateType = 'SPOT',
    this.autoUpdateRates = true,
    this.lastRateUpdate,
    this.preferredProvider = 'EXCHANGE_RATE_API',
  });

  factory CompanyCurrencySettings.fromJson(Map<String, dynamic> json) {
    return CompanyCurrencySettings(
      companyId: json['company_id'] ?? '',
      baseCurrencyId: json['base_currency_id'] ?? '',
      defaultRateType: json['default_rate_type'] ?? 'SPOT',
      autoUpdateRates: json['auto_update_rates'] ?? true,
      lastRateUpdate: json['last_rate_update'] != null
          ? DateTime.tryParse(json['last_rate_update'])
          : null,
      preferredProvider: json['preferred_provider'] ?? 'EXCHANGE_RATE_API',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'base_currency_id': baseCurrencyId,
      'default_rate_type': defaultRateType,
      'auto_update_rates': autoUpdateRates,
      if (lastRateUpdate != null)
        'last_rate_update': lastRateUpdate!.toIso8601String(),
      'preferred_provider': preferredProvider,
    };
  }
}
