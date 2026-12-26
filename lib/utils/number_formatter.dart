// lib/utils/number_formatter.dart

import 'package:easy_localization/easy_localization.dart';
/// ============================================================
/// 📊 منسق الأرقام والعملات
/// ============================================================
class NumberFormatter {
  // ============================================================
  // إعدادات افتراضية
  // ============================================================
  static String _defaultCurrencySymbol = '_pdf_fragment_0130'.tr();
  static String _defaultCurrencyCode = 'YEM';
  static int _defaultDecimalDigits = 2;
  static String _defaultLocale = 'ar_SA';

  // ============================================================
  // تهيئة الإعدادات
  // ============================================================
  static void initialize({
    String? currencySymbol,
    String? currencyCode,
    int? decimalDigits,
    String? locale,
  }) {
    if (currencySymbol != null) _defaultCurrencySymbol = currencySymbol;
    if (currencyCode != null) _defaultCurrencyCode = currencyCode;
    if (decimalDigits != null) _defaultDecimalDigits = decimalDigits;
    if (locale != null) _defaultLocale = locale;
  }

  // ============================================================
  // دوال التنسيق الأساسية
  // ============================================================

  /// تنسيق رقم مع فواصل الآلاف
  static String format(double number, {int? decimalDigits}) {
    final digits = decimalDigits ?? _defaultDecimalDigits;
    final parts = number.toStringAsFixed(digits).split('.');
    final integerPart = parts[0];
    final decimalPart = parts.length > 1 ? parts[1] : '';

    final buffer = StringBuffer();
    int count = 0;

    for (int i = integerPart.length - 1; i >= 0; i--) {
      buffer.write(integerPart[i]);
      count++;
      if (count == 3 && i > 0) {
        buffer.write(',');
        count = 0;
      }
    }

    final formattedInteger = buffer.toString().split('').reversed.join();

    if (decimalPart.isNotEmpty) {
      return '$formattedInteger.$decimalPart';
    }
    return formattedInteger;
  }

  /// تنسيق رقم بدون فواصل (للاستخدام في PDF)
  static String formatPlain(double number, {int? decimalDigits}) {
    return number.toStringAsFixed(decimalDigits ?? _defaultDecimalDigits);
  }

  /// تنسيق رقم مع العملة
  static String formatWithCurrency(double number,
      {String? currencySymbol, int? decimalDigits}) {
    final symbol = currencySymbol ?? _defaultCurrencySymbol;
    return '${format(number, decimalDigits: decimalDigits)} $symbol';
  }

  /// تنسيق رقم مع العملة (العملة قبل الرقم - للاستخدام بالإنجليزية)
  static String formatWithCurrencyPrefix(double number,
      {String? currencySymbol, int? decimalDigits}) {
    final symbol = currencySymbol ?? _defaultCurrencySymbol;
    return '$symbol ${format(number, decimalDigits: decimalDigits)}';
  }

  /// تنسيق رقم مع رمز العملة فقط (بدون مسافة)
  static String formatWithCurrencyCompact(double number,
      {String? currencySymbol, int? decimalDigits}) {
    final symbol = currencySymbol ?? _defaultCurrencySymbol;
    return '${format(number, decimalDigits: decimalDigits)}$symbol';
  }

  // ============================================================
  // دوال التنسيق المحاسبي
  // ============================================================

  /// تنسيق رقم محاسبي (الأقواس للأرقام السالبة)
  static String formatAccounting(double number, {int? decimalDigits}) {
    if (number < 0) {
      return '(${format(number.abs(), decimalDigits: decimalDigits)})';
    }
    return format(number, decimalDigits: decimalDigits);
  }

  /// تنسيق رقم محاسبي مع العملة
  static String formatAccountingWithCurrency(double number,
      {String? currencySymbol, int? decimalDigits}) {
    final symbol = currencySymbol ?? _defaultCurrencySymbol;
    if (number < 0) {
      return '(${format(number.abs(), decimalDigits: decimalDigits)} $symbol)';
    }
    return '${format(number, decimalDigits: decimalDigits)} $symbol';
  }

  /// تنسيق رصيد (يظهر دائناً موجباً)
  static String formatBalance(double balance, String accountType,
      {String? currencySymbol, int? decimalDigits}) {
    final symbol = currencySymbol ?? _defaultCurrencySymbol;
    final isCreditNormal = accountType == 'liability' ||
        accountType == 'equity' ||
        accountType == 'revenue';

    double displayBalance = balance;
    if (isCreditNormal) {
      displayBalance = -balance;
    }

    return formatWithCurrency(displayBalance,
        currencySymbol: symbol, decimalDigits: decimalDigits);
  }

  // ============================================================
  // دوال تحويل النص إلى رقم
  // ============================================================

  /// تحويل نص منسق إلى رقم
  static double parse(String formattedNumber) {
    final cleaned =
        formattedNumber.replaceAll(',', '').replaceAll(RegExp(r'[^\d.-]'), '');
    return double.tryParse(cleaned) ?? 0;
  }

  /// تنظيف نص رقمي (إزالة الفواصل والرموز)
  static String cleanNumber(String text) {
    return text.replaceAll(',', '').replaceAll(RegExp(r'[^\d.-]'), '');
  }

  // ============================================================
  // دوال التنسيق للطباعة والتقارير
  // ============================================================

  /// تنسيق رقم للطباعة (بدون ألوان)
  static String formatForPrint(double number, {int? decimalDigits}) {
    return format(number, decimalDigits: decimalDigits);
  }

  /// تنسيق جدول (محاذاة لليمين)
  static String formatTableNumber(double number, {int? decimalDigits}) {
    return format(number, decimalDigits: decimalDigits).padLeft(12);
  }

  // ============================================================
  // دوال استعلام الإعدادات
  // ============================================================

  static String get defaultCurrencySymbol => _defaultCurrencySymbol;
  static String get defaultCurrencyCode => _defaultCurrencyCode;
  static int get defaultDecimalDigits => _defaultDecimalDigits;
  static String get defaultLocale => _defaultLocale;
}

// ============================================================
// 📅 منسق التواريخ
// ============================================================
class DateFormatter {
  static String _defaultLocale = 'ar';

  static void initialize({String? locale}) {
    if (locale != null) _defaultLocale = locale;
  }

  /// تنسيق تاريخ كامل
  static String format(DateTime date, {String? format}) {
    if (format == null) {
      return DateFormat.yMMMd(_defaultLocale).format(date);
    }
    return DateFormat(format, _defaultLocale).format(date);
  }

  /// تنسيق تاريخ قصير (yyyy-MM-dd)
  static String formatShort(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// تنسيق تاريخ مع اسم الشهر بالعربية
  static String formatArabic(DateTime date) {
    final months = [
      'tr_local_268db6'.tr(),
      'tr_local_00c75a'.tr(),
      'tr_local_1b4c6e'.tr(),
      'tr_local_be5752'.tr(),
      'tr_local_12b6fc'.tr(),
      'tr_local_168bed'.tr(),
      'tr_local_081d25'.tr(),
      'tr_local_ad5310'.tr(),
      'tr_local_827210'.tr(),
      'tr_local_be1964'.tr(),
      'tr_local_4f4173'.tr(),
      'tr_local_fcbc1f'.tr()
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  /// تنسيق تاريخ هجري (تبسيط)
  static String formatHijri(DateTime date) {
    // يمكن إضافة مكتبة للتاريخ الهجري لاحقاً
    return formatArabic(date);
  }

  /// تنسيق وقت
  static String formatTime(DateTime date) {
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  /// تنسيق تاريخ ووقت
  static String formatDateTime(DateTime date) {
    return '${formatShort(date)} ${formatTime(date)}';
  }

  /// تنسيق فترة
  static String formatPeriod(DateTime start, DateTime end) {
    return '${formatShort(start)} - ${formatShort(end)}';
  }

  /// تنسيق شهر وسنة
  static String formatMonthYear(DateTime date) {
    final months = [
      'tr_local_268db6'.tr(),
      'tr_local_00c75a'.tr(),
      'tr_local_1b4c6e'.tr(),
      'tr_local_be5752'.tr(),
      'tr_local_12b6fc'.tr(),
      'tr_local_168bed'.tr(),
      'tr_local_081d25'.tr(),
      'tr_local_ad5310'.tr(),
      'tr_local_827210'.tr(),
      'tr_local_be1964'.tr(),
      'tr_local_4f4173'.tr(),
      'tr_local_fcbc1f'.tr()
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  /// تنسيق للسنة المالية
  static String formatFiscalYear(int year) {
    return '$year/${(year + 1).toString().substring(2)}';
  }
}

// ============================================================
// 💰 إعدادات العملة
// ============================================================
class CurrencySettings {
  String code;
  String symbol;
  String name;
  String nameAr;
  int decimalDigits;
  String locale;

  CurrencySettings({
    required this.code,
    required this.symbol,
    required this.name,
    required this.nameAr,
    this.decimalDigits = 2,
    this.locale = 'ar',
  });

  /// العملات المدعومة
  static final Map<String, CurrencySettings> _currencies = {
    'SAR': CurrencySettings(
      code: 'SAR',
      symbol: '_pdf_fragment_0129'.tr(),
      name: 'Saudi Riyal',
      nameAr: 'tr_local_69582c'.tr(),
      decimalDigits: 2,
    ),
    'USD': CurrencySettings(
      code: 'USD',
      symbol: '\$',
      name: 'US Dollar',
      nameAr: 'tr_local_8f18ae'.tr(),
      decimalDigits: 2,
    ),
    'EUR': CurrencySettings(
      code: 'EUR',
      symbol: '€',
      name: 'Euro',
      nameAr: 'tr_local_a3e54b'.tr(),
      decimalDigits: 2,
    ),
    'YER': CurrencySettings(
      code: 'YER',
      symbol: '_pdf_fragment_0130'.tr(),
      name: 'Yemeni Rial',
      nameAr: 'tr_local_c52e48'.tr(),
      decimalDigits: 2,
    ),
    'AED': CurrencySettings(
      code: 'AED',
      symbol: 'tr_local_9f8d2c'.tr(),
      name: 'UAE Dirham',
      nameAr: 'tr_local_e8b3c7'.tr(),
      decimalDigits: 2,
    ),
    'EGP': CurrencySettings(
      code: 'EGP',
      symbol: 'tr_local_3c1111'.tr(),
      name: 'Egyptian Pound',
      nameAr: 'tr_local_214423'.tr(),
      decimalDigits: 2,
    ),
    'JOD': CurrencySettings(
      code: 'JOD',
      symbol: 'tr_local_a13e6d'.tr(),
      name: 'Jordanian Dinar',
      nameAr: 'tr_local_83c7ca'.tr(),
      decimalDigits: 3,
    ),
    'KWD': CurrencySettings(
      code: 'KWD',
      symbol: 'tr_local_e560a3'.tr(),
      name: 'Kuwaiti Dinar',
      nameAr: 'tr_local_6fa9aa'.tr(),
      decimalDigits: 3,
    ),
    'QAR': CurrencySettings(
      code: 'QAR',
      symbol: 'tr_local_1072f6'.tr(),
      name: 'Qatari Riyal',
      nameAr: 'tr_local_1b99db'.tr(),
      decimalDigits: 2,
    ),
    'BHD': CurrencySettings(
      code: 'BHD',
      symbol: 'tr_local_7be508'.tr(),
      name: 'Bahraini Dinar',
      nameAr: 'tr_local_bf73f2'.tr(),
      decimalDigits: 3,
    ),
    'OMR': CurrencySettings(
      code: 'OMR',
      symbol: 'tr_local_39c108'.tr(),
      name: 'Omani Rial',
      nameAr: 'tr_local_0139a5'.tr(),
      decimalDigits: 3,
    ),
  };

  static CurrencySettings get(String code) {
    return _currencies[code] ?? _currencies['SAR']!;
  }

  static CurrencySettings getByLocale(String locale) {
    switch (locale) {
      case 'ar_SA':
      case 'ar':
        return _currencies['SAR']!;
      case 'en_US':
        return _currencies['USD']!;
      default:
        return _currencies['SAR']!;
    }
  }

  static List<CurrencySettings> get all => _currencies.values.toList();
}

// ============================================================
// 🎯 خدمة التنسيق الموحدة
// ============================================================
class FormatService {
  static CurrencySettings _currentCurrency = CurrencySettings.get('SAR');
  static String _dateFormat = 'short';

  static void initialize({
    String? currencyCode,
    String? dateFormat,
  }) {
    if (currencyCode != null) {
      _currentCurrency = CurrencySettings.get(currencyCode);
    }
    if (dateFormat != null) {
      _dateFormat = dateFormat;
    }

    NumberFormatter.initialize(
      currencySymbol: _currentCurrency.symbol,
      currencyCode: _currentCurrency.code,
      decimalDigits: _currentCurrency.decimalDigits,
    );
  }

  static CurrencySettings get currentCurrency => _currentCurrency;
  static String get currencySymbol => _currentCurrency.symbol;
  static String get currencyCode => _currentCurrency.code;

  static String money(double amount) {
    return NumberFormatter.formatWithCurrency(amount);
  }

  static String date(DateTime date) {
    if (_dateFormat == 'arabic') {
      return DateFormatter.formatArabic(date);
    }
    return DateFormatter.formatShort(date);
  }

  static String dateTime(DateTime date) {
    return DateFormatter.formatDateTime(date);
  }

  static String number(double number) {
    return NumberFormatter.format(number);
  }
}
