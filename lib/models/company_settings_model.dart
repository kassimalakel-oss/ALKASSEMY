import 'package:easy_localization/easy_localization.dart';
// lib/models/company_settings_model.dart
class CompanySettingsModel {
  final String id;
  final String companyId;
  final String companyName;
  final String? companyLogo;
  final String? taxNumber;
  final String? vatNumber;
  final String? address;
  final String? phone;
  final String? email;
  final String? website;
  final String? baseCurrencyId;
  final String? baseCurrencyCode;
  final String? baseCurrencyName;
  final String? baseCurrencySymbol;
  final String fiscalYearStart;
  final String language;
  final String timezone;
  final String country;
  final double vatRate;
  final String invoicePrefix;
  final String quotePrefix;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  CompanySettingsModel({
    required this.id,
    required this.companyId,
    required this.companyName,
    this.companyLogo,
    this.taxNumber,
    this.vatNumber,
    this.address,
    this.phone,
    this.email,
    this.website,
    this.baseCurrencyId,
    this.baseCurrencyCode,
    this.baseCurrencyName,
    this.baseCurrencySymbol,
    this.fiscalYearStart = '2024-01-01',
    this.language = 'ar',
    this.timezone = 'Asia/Aden',
    this.country = 'YE',
    this.vatRate = 5.0,
    this.invoicePrefix = 'INV',
    this.quotePrefix = 'QUO',
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  // ============================================================
  // ✅ copyWith - لإنشاء نسخة جديدة مع تعديل بعض الحقول
  // ============================================================
  CompanySettingsModel copyWith({
    String? id,
    String? companyId,
    String? companyName,
    String? companyLogo,
    String? taxNumber,
    String? vatNumber,
    String? address,
    String? phone,
    String? email,
    String? website,
    String? baseCurrencyId,
    String? baseCurrencyCode,
    String? baseCurrencyName,
    String? baseCurrencySymbol,
    String? fiscalYearStart,
    String? language,
    String? timezone,
    String? country,
    double? vatRate,
    String? invoicePrefix,
    String? quotePrefix,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CompanySettingsModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      companyName: companyName ?? this.companyName,
      companyLogo: companyLogo ?? this.companyLogo,
      taxNumber: taxNumber ?? this.taxNumber,
      vatNumber: vatNumber ?? this.vatNumber,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      website: website ?? this.website,
      baseCurrencyId: baseCurrencyId ?? this.baseCurrencyId,
      baseCurrencyCode: baseCurrencyCode ?? this.baseCurrencyCode,
      baseCurrencyName: baseCurrencyName ?? this.baseCurrencyName,
      baseCurrencySymbol: baseCurrencySymbol ?? this.baseCurrencySymbol,
      fiscalYearStart: fiscalYearStart ?? this.fiscalYearStart,
      language: language ?? this.language,
      timezone: timezone ?? this.timezone,
      country: country ?? this.country,
      vatRate: vatRate ?? this.vatRate,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      quotePrefix: quotePrefix ?? this.quotePrefix,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ============================================================
  // 📥 fromJson - تحويل من JSON إلى كائن
  // ============================================================
  factory CompanySettingsModel.fromJson(Map<String, dynamic> json) {
    return CompanySettingsModel(
      id: json['id']?.toString() ?? '',
      companyId: json['company_id']?.toString() ?? '',
      companyName: json['company_name']?.toString() ?? '',
      companyLogo: json['company_logo']?.toString(),
      taxNumber: json['tax_number']?.toString(),
      vatNumber: json['vat_number']?.toString(),
      address: json['address']?.toString(),
      phone: json['phone']?.toString(),
      email: json['email']?.toString(),
      website: json['website']?.toString(),
      baseCurrencyId: json['base_currency_id']?.toString(),
      baseCurrencyCode: json['base_currency_code']?.toString() ?? 'YER',
      baseCurrencyName: json['base_currency_name']?.toString() ?? 'tr_local_c52e48'.tr(),
      baseCurrencySymbol: json['base_currency_symbol']?.toString() ?? 'ر.ي',
      fiscalYearStart: json['fiscal_year_start']?.toString() ?? '2024-01-01',
      language: json['language']?.toString() ?? 'ar',
      timezone: json['timezone']?.toString() ?? 'Asia/Aden',
      country: json['country']?.toString() ?? 'YE',
      vatRate: (json['vat_rate'] ?? 5.0).toDouble(),
      invoicePrefix: json['invoice_prefix']?.toString() ?? 'INV',
      quotePrefix: json['quote_prefix']?.toString() ?? 'QUO',
      isActive: json['is_active'] ?? true,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  // ============================================================
  // 📤 toJson - تحويل من كائن إلى JSON
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'company_name': companyName,
      'company_logo': companyLogo,
      'tax_number': taxNumber,
      'vat_number': vatNumber,
      'address': address,
      'phone': phone,
      'email': email,
      'website': website,
      'base_currency_id': baseCurrencyId,
      'base_currency_code': baseCurrencyCode,
      'base_currency_name': baseCurrencyName,
      'base_currency_symbol': baseCurrencySymbol,
      'fiscal_year_start': fiscalYearStart,
      'language': language,
      'timezone': timezone,
      'country': country,
      'vat_rate': vatRate,
      'invoice_prefix': invoicePrefix,
      'quote_prefix': quotePrefix,
      'is_active': isActive,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // ============================================================
  // 📝 دوال مساعدة
  // ============================================================

  // ✅ الحصول على نسبة الضريبة المنسقة
  String getFormattedVatRate() {
    return '$vatRate%';
  }

  // ✅ الحصول على اسم الدولة
  String getCountryName() {
    switch (country) {
      case 'YE':
        return 'yemen'.tr();
      case 'SA':
        return 'tr_local_79af5b'.tr();
      case 'AE':
        return 'tr_local_28622d'.tr();
      case 'US':
        return 'usa'.tr();
      case 'EG':
        return 'egypt'.tr();
      case 'JO':
        return 'jordan'.tr();
      case 'KW':
        return 'kuwait'.tr();
      case 'QA':
        return 'qatar'.tr();
      case 'BH':
        return 'bahrain'.tr();
      case 'OM':
        return 'tr_local_20a489'.tr();
      case 'GB':
        return 'tr_local_1530da'.tr();
      case 'FR':
        return 'tr_local_628dc7'.tr();
      case 'DE':
        return 'tr_local_99980b'.tr();
      default:
        return country;
    }
  }

  // ✅ الحصول على اسم اللغة
  String getLanguageName() {
    switch (language) {
      case 'ar':
        return 'arabic'.tr();
      case 'en':
        return 'English';
      case 'fr':
        return 'Français';
      case 'es':
        return 'Español';
      case 'de':
        return 'Deutsch';
      default:
        return language;
    }
  }

  // ✅ الحصول على رمز العملة
  String getCurrencySymbol() {
    if (baseCurrencySymbol != null && baseCurrencySymbol!.isNotEmpty) {
      return baseCurrencySymbol!;
    }
    // الرجوع إلى الرموز الافتراضية
    switch (baseCurrencyCode) {
      case 'YER':
        return '_pdf_fragment_0130'.tr();
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'USD':
        return '\$';
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      case 'EGP':
        return 'tr_local_3c1111'.tr();
      case 'JOD':
        return 'tr_local_a13e6d'.tr();
      case 'KWD':
        return 'tr_local_e560a3'.tr();
      case 'QAR':
        return 'tr_local_1072f6'.tr();
      case 'BHD':
        return 'tr_local_7be508'.tr();
      case 'OMR':
        return 'tr_local_39c108'.tr();
      default:
        return baseCurrencyCode ?? '_pdf_fragment_0130'.tr();
    }
  }

  // ✅ الحصول على اسم العملة الكامل
  String getCurrencyFullName() {
    if (baseCurrencyName != null && baseCurrencyName!.isNotEmpty) {
      return baseCurrencyName!;
    }
    switch (baseCurrencyCode) {
      case 'YER':
        return 'tr_local_c52e48'.tr();
      case 'SAR':
        return 'tr_local_69582c'.tr();
      case 'USD':
        return 'tr_local_8f18ae'.tr();
      case 'EUR':
        return 'tr_local_a3e54b'.tr();
      case 'GBP':
        return 'tr_local_cd7b59'.tr();
      case 'AED':
        return 'tr_local_e8b3c7'.tr();
      case 'EGP':
        return 'tr_local_214423'.tr();
      case 'JOD':
        return 'tr_local_83c7ca'.tr();
      case 'KWD':
        return 'tr_local_6fa9aa'.tr();
      case 'QAR':
        return 'tr_local_1b99db'.tr();
      case 'BHD':
        return 'tr_local_bf73f2'.tr();
      case 'OMR':
        return 'tr_local_0139a5'.tr();
      default:
        return baseCurrencyCode ?? 'tr_local_c52e48'.tr();
    }
  }

  // ✅ التحقق من صحة الإعدادات
  bool isValid() {
    return companyId.isNotEmpty &&
        companyName.isNotEmpty &&
        language.isNotEmpty &&
        country.isNotEmpty &&
        vatRate >= 0;
  }

  // ✅ الحصول على التنسيق الكامل للعملة
  String getFormattedCurrency(double amount) {
    return '$amount ${getCurrencySymbol()}';
  }

  // ✅ الحصول على تنسيق الضريبة
  String getFormattedTax(double amount) {
    final tax = amount * (vatRate / 100);
    return '$tax ${getCurrencySymbol()}';
  }

  // ✅ الحصول على عنوان كامل للشركة
  String getFullAddress() {
    final parts = <String>[];
    if (address != null && address!.isNotEmpty) parts.add(address!);
    if (country.isNotEmpty) parts.add(getCountryName());
    return parts.join(', ');
  }

  // ✅ معلومات الاتصال كاملة
  String getContactInfo() {
    final parts = <String>[];
    if (phone != null && phone!.isNotEmpty) parts.add('📞 $phone');
    if (email != null && email!.isNotEmpty) parts.add('📧 $email');
    if (website != null && website!.isNotEmpty) parts.add('🌐 $website');
    return parts.join(' | ');
  }

  // ✅ تنسيق السنة المالية
  String getFormattedFiscalYear() {
    try {
      final parts = fiscalYearStart.split('-');
      if (parts.length == 3) {
        final year = int.parse(parts[0]);
        return '$year - ${year + 1}';
      }
      return fiscalYearStart;
    } catch (e) {
      return fiscalYearStart;
    }
  }

  // ✅ الحصول على المنطقة الزمنية المنسقة
  String getFormattedTimezone() {
    switch (timezone) {
      case 'Asia/Aden':
        return 'tr_local_9d5285'.tr();
      case 'Asia/Riyadh':
        return 'tr_local_c98a04'.tr();
      case 'Asia/Dubai':
        return 'tr_local_5fb4f9'.tr();
      case 'Asia/Kuwait':
        return 'tr_local_532f5c'.tr();
      case 'Asia/Qatar':
        return 'tr_local_a3b858'.tr();
      case 'Asia/Bahrain':
        return 'tr_local_eeac54'.tr();
      case 'Asia/Muscat':
        return 'tr_local_7e5b36'.tr();
      case 'Asia/Amman':
        return 'tr_local_88f9ca'.tr();
      case 'Asia/Cairo':
        return 'tr_local_3302fc'.tr();
      case 'Europe/London':
        return 'tr_local_36784e'.tr();
      case 'America/New_York':
        return 'tr_local_2c2cf4'.tr();
      default:
        return timezone;
    }
  }

  // ✅ نسخة مبسطة للعرض في القوائم
  String get displayName => companyName;
  String get displayCurrency => '${getCurrencySymbol()} ($baseCurrencyCode)';
  String get displayVat => getFormattedVatRate();
  String get displayCountry => getCountryName();
  String get displayLanguage => getLanguageName();

  @override
  String toString() {
    return 'CompanySettingsModel(companyName: $companyName, currency: $baseCurrencyCode, vatRate: $vatRate%)';
  }
}
