// lib/models/currency_conversion_result.dart
import 'currency_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// نتيجة تحويل العملات
class CurrencyConversionResult {
  final double amount; // المبلغ المحوّل
  final String fromCurrency; // العملة المصدر
  final String toCurrency; // العملة الهدف
  final double rate; // سعر الصرف المستخدم
  final double originalAmount; // المبلغ الأصلي
  final DateTime rateDate; // تاريخ السعر المستخدم
  final String rateType; // نوع السعر
  final bool success; // هل نجح التحويل؟
  final String? error; // رسالة الخطأ إن وجدت

  CurrencyConversionResult({
    required this.amount,
    required this.fromCurrency,
    required this.toCurrency,
    required this.rate,
    required this.originalAmount,
    required this.rateDate,
    required this.rateType,
    this.success = true,
    this.error,
  });

  /// إنشاء نتيجة ناجحة
  factory CurrencyConversionResult.success({
    required double amount,
    required String fromCurrency,
    required String toCurrency,
    required double rate,
    required double originalAmount,
    required DateTime rateDate,
    String rateType = 'SPOT',
  }) {
    return CurrencyConversionResult(
      amount: amount,
      fromCurrency: fromCurrency,
      toCurrency: toCurrency,
      rate: rate,
      originalAmount: originalAmount,
      rateDate: rateDate,
      rateType: rateType,
      success: true,
    );
  }

  /// إنشاء نتيجة فاشلة
  factory CurrencyConversionResult.failure({
    required String error,
    String fromCurrency = '',
    String toCurrency = '',
    double originalAmount = 0,
  }) {
    return CurrencyConversionResult(
      amount: 0,
      fromCurrency: fromCurrency,
      toCurrency: toCurrency,
      rate: 0,
      originalAmount: originalAmount,
      rateDate: DateTime.now(),
      rateType: 'SPOT',
      success: false,
      error: error,
    );
  }

  @override
  String toString() {
    if (!success) return '❌ $error';
    return '✅ $originalAmount $fromCurrency → $amount $toCurrency (rate: $rate)';
  }

  /// نص مع التنسيق
  String toStringFormatted(CurrencyModel? fromCurr, CurrencyModel? toCurr) {
    if (!success) return '⚠️ $error';
    final fromSymbol = fromCurr?.symbol ?? fromCurrency;
    final toSymbol = toCurr?.symbol ?? toCurrency;
    return '$originalAmount $fromSymbol → $amount $toSymbol (السعر: $rate)';
  }

  /// ✅ إضافة دالة للحصول على النتيجة كخريطة (للاستخدام في JSON)
  Map<String, dynamic> toJson() {
    return {
      'amount': amount,
      'fromCurrency': fromCurrency,
      'toCurrency': toCurrency,
      'rate': rate,
      'originalAmount': originalAmount,
      'rateDate': rateDate.toIso8601String(),
      'rateType': rateType,
      'success': success,
      if (error != null) 'error': error,
    };
  }

  /// ✅ إضافة دالة لإنشاء النتيجة من JSON
  factory CurrencyConversionResult.fromJson(Map<String, dynamic> json) {
    return CurrencyConversionResult(
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      fromCurrency: json['fromCurrency'] ?? '',
      toCurrency: json['toCurrency'] ?? '',
      rate: (json['rate'] as num?)?.toDouble() ?? 0,
      originalAmount: (json['originalAmount'] as num?)?.toDouble() ?? 0,
      rateDate: DateTime.tryParse(json['rateDate'] ?? '') ?? DateTime.now(),
      rateType: json['rateType'] ?? 'SPOT',
      success: json['success'] ?? true,
      error: json['error'],
    );
  }

  /// ✅ الحصول على النص المنسق مع العملات
  String get formattedResult {
    if (!success) return '⚠️ $error';
    return '$originalAmount $fromCurrency = $amount $toCurrency (${rate.toStringAsFixed(4)})';
  }

  /// ✅ الحصول على النص المنسق بدون الرموز
  String get simpleResult {
    if (!success) return 'tr_local_6957e8'.tr();
    return '$amount $toCurrency';
  }
}
