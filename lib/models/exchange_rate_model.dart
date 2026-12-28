// lib/models/exchange_rate_model.dart

/// نموذج سعر الصرف - يمثل سعر الصرف بين عملتين
class ExchangeRateModel {
  final String? id;
  final String companyId;
  final String fromCurrencyId;
  final String toCurrencyId;
  final double rate;
  final String rateType; // SPOT, BUY, SELL, AVERAGE, MANUAL, CLOSING
  final String source; // MANUAL, ECB, EXCHANGE_RATE_API, OPEN_ER_API
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;
  final bool isCurrent;
  final String? notes;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  // حقول إضافية من العلاقات (للعرض)
  String? fromCurrencyCode;
  String? toCurrencyCode;
  String? fromCurrencyName;
  String? toCurrencyName;

  ExchangeRateModel({
    this.id,
    required this.companyId,
    required this.fromCurrencyId,
    required this.toCurrencyId,
    required this.rate,
    this.rateType = 'SPOT',
    this.source = 'MANUAL',
    required this.effectiveFrom,
    this.effectiveTo,
    this.isCurrent = true,
    this.notes,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.fromCurrencyCode,
    this.toCurrencyCode,
    this.fromCurrencyName,
    this.toCurrencyName,
  });

  /// إنشاء كائن من JSON (من Supabase)
  factory ExchangeRateModel.fromJson(Map<String, dynamic> json) {
    final rawRate = json['exchange_rate'];
    final parsedRate = rawRate is num ? rawRate.toDouble() : double.tryParse('$rawRate');
    if (parsedRate == null || !parsedRate.isFinite || parsedRate <= 0) {
      throw const FormatException('Exchange rate must be finite and greater than zero.');
    }
    final effectiveFrom = DateTime.tryParse(json['effective_from']?.toString() ?? '');
    if (effectiveFrom == null) {
      throw const FormatException('Exchange-rate effective_from is required.');
    }
    return ExchangeRateModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      fromCurrencyId: json['from_currency_id'] ?? '',
      toCurrencyId: json['to_currency_id'] ?? '',
      rate: parsedRate,
      rateType: json['rate_type'] ?? 'SPOT',
      source: json['source'] ?? 'MANUAL',
      effectiveFrom: effectiveFrom,
      effectiveTo: json['effective_to'] != null
          ? DateTime.tryParse(json['effective_to'])
          : null,
      isCurrent: json['is_current'] == true,
      notes: json['notes'],
      createdBy: json['created_by'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      fromCurrencyCode: json['from_currency_code'],
      toCurrencyCode: json['to_currency_code'],
      fromCurrencyName: json['from_currency_name'],
      toCurrencyName: json['to_currency_name'],
    );
  }

  /// تحويل الكائن إلى JSON
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'company_id': companyId,
      'from_currency_id': fromCurrencyId,
      'to_currency_id': toCurrencyId,
      'exchange_rate': rate,
      'rate_type': rateType,
      'source': source,
      'effective_from': effectiveFrom.toIso8601String(),
      if (effectiveTo != null) 'effective_to': effectiveTo!.toIso8601String(),
      'is_current': isCurrent,
      if (notes != null) 'notes': notes,
      if (createdBy != null) 'created_by': createdBy,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  /// عرض السعر مع العملات
  String get displayRate => '$fromCurrencyCode → $toCurrencyCode: $rate';

  /// هل السعر لا يزال سارياً؟
  bool get isActive {
    final now = DateTime.now();
    return !effectiveFrom.isAfter(now) &&
        (effectiveTo == null || effectiveTo!.isAfter(now));
  }

  @override
  String toString() => displayRate;

  ExchangeRateModel copyWith({
    String? id,
    String? companyId,
    String? fromCurrencyId,
    String? toCurrencyId,
    double? rate,
    String? rateType,
    String? source,
    DateTime? effectiveFrom,
    DateTime? effectiveTo,
    bool? isCurrent,
    String? notes,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? fromCurrencyCode,
    String? toCurrencyCode,
    String? fromCurrencyName,
    String? toCurrencyName,
  }) {
    return ExchangeRateModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      fromCurrencyId: fromCurrencyId ?? this.fromCurrencyId,
      toCurrencyId: toCurrencyId ?? this.toCurrencyId,
      rate: rate ?? this.rate,
      rateType: rateType ?? this.rateType,
      source: source ?? this.source,
      effectiveFrom: effectiveFrom ?? this.effectiveFrom,
      effectiveTo: effectiveTo ?? this.effectiveTo,
      isCurrent: isCurrent ?? this.isCurrent,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      fromCurrencyCode: fromCurrencyCode ?? this.fromCurrencyCode,
      toCurrencyCode: toCurrencyCode ?? this.toCurrencyCode,
      fromCurrencyName: fromCurrencyName ?? this.fromCurrencyName,
      toCurrencyName: toCurrencyName ?? this.toCurrencyName,
    );
  }

  /// نسخة للسعر الحالي فقط
  ExchangeRateModel get asCurrent => copyWith(isCurrent: true);

  /// نسخة غير نشطة (للتاريخ)
  ExchangeRateModel get asHistorical => copyWith(isCurrent: false);
}
