// lib/models/currency_model.dart
import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
/// نموذج العملة - يعرف العملة فقط (بدون أسعار صرف)
/// الأسعار موجودة في جدول منفصل: company_exchange_rates
class CurrencyModel {
  final String? id;
  final String code; // ISO 4217: USD, SAR, YER
  final int isoNumeric; // ISO 4217: 840, 682, 886
  final String name; // US Dollar
  final String nameAr; // دولار أمريكي
  final String? symbol; // $, ر.س, ﷼
  final String symbolPosition; // 'before' or 'after'
  final int decimalPlaces; // 2, 3, 0
  final bool allowFraction; // true/false
  final String roundingMethod; // HALF_UP, HALF_DOWN, etc.
  final String? locale; // en_US, ar_YE
  final bool autoUpdate; // تحديث تلقائي من API
  final int displayOrder; // ترتيب العرض
  final String? color; // لون مخصص
  final String? icon; // أيقونة مخصصة
  final bool isActive; // نشط/غير نشط
  final DateTime createdAt;
  final DateTime updatedAt;

  CurrencyModel({
    this.id,
    required this.code,
    required this.isoNumeric,
    required this.name,
    required this.nameAr,
    this.symbol,
    this.symbolPosition = 'before',
    this.decimalPlaces = 2,
    this.allowFraction = true,
    this.roundingMethod = 'HALF_UP',
    this.locale,
    this.autoUpdate = true,
    this.displayOrder = 0,
    this.color,
    this.icon,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  /// إنشاء كائن من JSON (من Supabase)
  factory CurrencyModel.fromJson(Map<String, dynamic> json) {
    return CurrencyModel(
      id: json['id'],
      code: json['code'] ?? '',
      isoNumeric: json['iso_numeric'] ?? 0,
      name: json['name'] ?? '',
      nameAr: json['name_ar'] ?? '',
      symbol: json['symbol'],
      symbolPosition: json['symbol_position'] ?? 'before',
      decimalPlaces: json['decimal_places'] ?? 2,
      allowFraction: json['allow_fraction'] ?? true,
      roundingMethod: json['rounding_method'] ?? 'HALF_UP',
      locale: json['locale'],
      autoUpdate: json['auto_update'] ?? true,
      displayOrder: json['display_order'] ?? 0,
      color: json['color'],
      icon: json['icon'],
      isActive: json['is_active'] ?? true,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
    );
  }

  /// تحويل الكائن إلى JSON (لـ Supabase)
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'code': code,
      'iso_numeric': isoNumeric,
      'name': name,
      'name_ar': nameAr,
      'symbol': symbol,
      'symbol_position': symbolPosition,
      'decimal_places': decimalPlaces,
      'allow_fraction': allowFraction,
      'rounding_method': roundingMethod,
      'locale': locale,
      'auto_update': autoUpdate,
      'display_order': displayOrder,
      'color': color,
      'icon': icon,
      'is_active': isActive,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  /// اسم العملة للعرض (حسب اللغة)
  String get displayName => nameAr.isNotEmpty ? nameAr : name;

  /// الرمز الكامل للعرض
  String get fullSymbol => symbol?.isNotEmpty == true ? symbol! : code;

  /// هل العملة نشطة؟
  bool get isActiveCurrency => isActive;

  /// هل يتم التحديث تلقائياً؟
  bool get canAutoUpdate => autoUpdate;

  /// تنسيق المبلغ حسب العملة
  String format(double amount, {bool showSymbol = true}) {
    final formatter = NumberFormat.currency(
      locale: locale ?? 'en_US',
      symbol: showSymbol ? (symbol ?? code) : '',
      decimalDigits: allowFraction ? decimalPlaces : 0,
    );
    return formatter.format(round(amount));
  }

  /// تنسيق المبلغ بدون رمز العملة
  String formatAmount(double amount) {
    return round(amount).toStringAsFixed(allowFraction ? decimalPlaces : 0);
  }

  /// Round using the configured ISO currency precision and tie-breaking policy.
  double round(double amount) {
    if (!amount.isFinite) {
      throw ArgumentError.value(amount, 'amount', 'Amount must be finite');
    }
    final scale = allowFraction ? decimalPlaces.clamp(0, 9).toInt() : 0;
    final factor = pow(10, scale).toDouble();
    final scaled = amount.abs() * factor;
    final lower = scaled.floorToDouble();
    final fraction = scaled - lower;
    const epsilon = 1e-10;
    late final double rounded;

    switch (roundingMethod.trim().toUpperCase()) {
      case 'HALF_UP':
        rounded = scaled.roundToDouble();
        break;
      case 'HALF_DOWN':
        rounded = fraction > 0.5 + epsilon ? lower + 1 : lower;
        break;
      case 'HALF_EVEN':
        if (fraction > 0.5 + epsilon) {
          rounded = lower + 1;
        } else if (fraction < 0.5 - epsilon) {
          rounded = lower;
        } else {
          rounded = lower % 2 == 0 ? lower : lower + 1;
        }
        break;
      default:
        return double.parse(amount.toStringAsFixed(scale));
    }
    return (amount.isNegative ? -rounded : rounded) / factor;
  }

  /// التحقق من صحة العملة
  bool get isValid => code.isNotEmpty && name.isNotEmpty;

  @override
  String toString() => '$code - $displayName';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencyModel &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          code == other.code;

  @override
  int get hashCode => id.hashCode ^ code.hashCode;

  /// نسخة جديدة مع تعديل بعض الحقول
  CurrencyModel copyWith({
    String? id,
    String? code,
    int? isoNumeric,
    String? name,
    String? nameAr,
    String? symbol,
    String? symbolPosition,
    int? decimalPlaces,
    bool? allowFraction,
    String? roundingMethod,
    String? locale,
    bool? autoUpdate,
    int? displayOrder,
    String? color,
    String? icon,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CurrencyModel(
      id: id ?? this.id,
      code: code ?? this.code,
      isoNumeric: isoNumeric ?? this.isoNumeric,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      symbol: symbol ?? this.symbol,
      symbolPosition: symbolPosition ?? this.symbolPosition,
      decimalPlaces: decimalPlaces ?? this.decimalPlaces,
      allowFraction: allowFraction ?? this.allowFraction,
      roundingMethod: roundingMethod ?? this.roundingMethod,
      locale: locale ?? this.locale,
      autoUpdate: autoUpdate ?? this.autoUpdate,
      displayOrder: displayOrder ?? this.displayOrder,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// العملات المعروفة مسبقاً (للتطوير السريع)
  /// ✅ تم تغييرها من const إلى static final
  static final List<CurrencyModel> supportedCurrencies = [
    CurrencyModel(
      id: 'usd',
      code: 'USD',
      isoNumeric: 840,
      name: 'US Dollar',
      nameAr: 'tr_local_8f18ae'.tr(),
      symbol: '\$',
      decimalPlaces: 2,
      locale: 'en_US',
      autoUpdate: true,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
    CurrencyModel(
      id: 'sar',
      code: 'SAR',
      isoNumeric: 682,
      name: 'Saudi Riyal',
      nameAr: 'tr_local_69582c'.tr(),
      symbol: '_pdf_fragment_0129'.tr(),
      decimalPlaces: 2,
      locale: 'ar_SA',
      autoUpdate: true,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
    CurrencyModel(
      id: 'yer',
      code: 'YER',
      isoNumeric: 886,
      name: 'Yemeni Rial',
      nameAr: 'tr_local_c52e48'.tr(),
      symbol: '﷼',
      decimalPlaces: 2,
      locale: 'ar_YE',
      autoUpdate: false,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
    CurrencyModel(
      id: 'aed',
      code: 'AED',
      isoNumeric: 784,
      name: 'UAE Dirham',
      nameAr: 'tr_local_e8b3c7'.tr(),
      symbol: 'tr_local_9f8d2c'.tr(),
      decimalPlaces: 2,
      locale: 'ar_AE',
      autoUpdate: true,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
    CurrencyModel(
      id: 'eur',
      code: 'EUR',
      isoNumeric: 978,
      name: 'Euro',
      nameAr: 'tr_local_a3e54b'.tr(),
      symbol: '€',
      decimalPlaces: 2,
      locale: 'de_DE',
      autoUpdate: true,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
    CurrencyModel(
      id: 'gbp',
      code: 'GBP',
      isoNumeric: 826,
      name: 'British Pound',
      nameAr: 'tr_local_cd7b59'.tr(),
      symbol: '£',
      decimalPlaces: 2,
      locale: 'en_GB',
      autoUpdate: true,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
    CurrencyModel(
      id: 'jpy',
      code: 'JPY',
      isoNumeric: 392,
      name: 'Japanese Yen',
      nameAr: 'tr_local_320fa7'.tr(),
      symbol: '¥',
      decimalPlaces: 0,
      locale: 'ja_JP',
      autoUpdate: true,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
    CurrencyModel(
      id: 'kwd',
      code: 'KWD',
      isoNumeric: 414,
      name: 'Kuwaiti Dinar',
      nameAr: 'tr_local_6fa9aa'.tr(),
      symbol: 'tr_local_e560a3'.tr(),
      decimalPlaces: 3,
      locale: 'ar_KW',
      autoUpdate: true,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
    ),
  ];

  /// البحث عن عملة بالكود
  static CurrencyModel? findByCode(String code) {
    try {
      return supportedCurrencies.firstWhere(
        (c) => c.code == code,
        orElse: () => supportedCurrencies.first,
      );
    } catch (e) {
      return null;
    }
  }

  /// البحث عن عملة بالـ ISO
  static CurrencyModel? findByIso(int isoNumeric) {
    try {
      return supportedCurrencies.firstWhere(
        (c) => c.isoNumeric == isoNumeric,
        orElse: () => supportedCurrencies.first,
      );
    } catch (e) {
      return null;
    }
  }

  /// ✅ إضافة طريقة للحصول على العملات كخريطة
  static Map<String, CurrencyModel> get supportedCurrenciesMap {
    return {for (var c in supportedCurrencies) c.code: c};
  }

  /// ✅ إضافة طريقة للحصول على العملات النشطة
  static List<CurrencyModel> get activeSupportedCurrencies {
    return supportedCurrencies.where((c) => c.isActive).toList();
  }

  /// ✅ إضافة طريقة للحصول على العملات التي يتم تحديثها تلقائياً
  static List<CurrencyModel> get autoUpdateCurrencies {
    return supportedCurrencies.where((c) => c.autoUpdate).toList();
  }
}
