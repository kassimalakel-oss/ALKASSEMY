// lib/services/pdf/base_pdf_generator.dart
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart' as intl;
import 'package:http/http.dart' as http;
import '../../services/supabase_service.dart';
import '../../config/supabase_config.dart';
import '../../providers/settings_provider.dart';
import '../../data/offline/offline_cache_repository.dart';

import 'package:easy_localization/easy_localization.dart';
enum PdfFontFamily { cairo, amiri, notoSans }

class BasePdfGenerator {
  final SupabaseService _supabaseService = SupabaseService();

  static const String systemName = 'ALQASEMYSOFT';
  static const String systemDescription = 'نظام إدارة الموارد المتكامل';
  static const String developerPhone = '773902584';
  static const String developerEmail = 'alakelalakel341@gmail.com';
  static const String copyright = '(C) 2026 ALQASEMYSOFT - جميع الحقوق محفوظة';

  Map<String, dynamic>? _cachedCompanyData;
  Map<String, dynamic>? _cachedBranchData;
  Map<String, dynamic>? _cachedUserData;

  /// كاش للشعار بعد تحميله (لتجنب تحميله في كل صفحة)
  pw.MemoryImage? _cachedLogo;
  bool _logoLoaded = false;

  String? _currentUserId;
  String? _currentCompanyId;
  String? _currentBranchId;

  static pw.Font? _cairoRegular;
  static pw.Font? _cairoBold;
  static pw.Font? _amiriRegular;
  static pw.Font? _amiriBold;
  static pw.Font? _notoSansRegular;
  static pw.Font? _notoSansBold;
  static bool _fontsLoaded = false;

  /// Direction follows the active EasyLocalization locale for every PDF.
  pw.TextDirection get pdfTextDirection =>
      intl.Intl.getCurrentLocale().toLowerCase().startsWith('ar')
          ? pw.TextDirection.rtl
          : pw.TextDirection.ltr;

  // ============================================================
  // ✅ إدارة السياق والكاش
  // ============================================================

  void initContext({String? userId, String? companyId, String? branchId}) {
    if (_currentCompanyId != companyId) {
      _cachedCompanyData = null;
      _cachedLogo = null;
      _logoLoaded = false;
    }
    if (_currentBranchId != branchId) {
      _cachedBranchData = null;
    }
    if (_currentUserId != userId) {
      _cachedUserData = null;
    }

    _currentUserId = userId;
    _currentCompanyId = companyId;
    _currentBranchId = branchId;
  }

  void clearCache() {
    _cachedCompanyData = null;
    _cachedBranchData = null;
    _cachedUserData = null;
    _cachedLogo = null;
    _logoLoaded = false;
    _currentUserId = null;
    _currentCompanyId = null;
    _currentBranchId = null;
  }

  // ============================================================
  // ✅ تحميل الخطوط
  // ============================================================

  static Future<void> loadArabicFonts() async {
    if (_fontsLoaded) return;
    try {
      _cairoRegular =
          pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
      _cairoBold =
          pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
      _amiriRegular =
          pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
      _amiriBold =
          pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
      _notoSansRegular = pw.Font.ttf(
          await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'));
      _notoSansBold = pw.Font.ttf(
          await rootBundle.load('assets/fonts/NotoSansArabic-Bold.ttf'));
      _fontsLoaded = true;
      debugPrint('✅ تم تحميل جميع الخطوط العربية بنجاح');
    } catch (e, stackTrace) {
      _cairoRegular = null;
      _cairoBold = null;
      _amiriRegular = null;
      _amiriBold = null;
      _notoSansRegular = null;
      _notoSansBold = null;
      _fontsLoaded = false;
      debugPrint('❌ تعذر تحميل خطوط PDF العربية: $e');
      Error.throwWithStackTrace(
        StateError('تعذر تحميل خطوط PDF المطلوبة؛ أُوقفت عملية إنشاء الملف لتجنب إخراج نص عربي تالف.'),
        stackTrace,
      );
    }
  }

  pw.Font _getFont(
      {PdfFontFamily family = PdfFontFamily.cairo, bool bold = false}) {
    if (!_fontsLoaded) {
      throw StateError('يجب تحميل خطوط PDF قبل إنشاء المستند.');
    }
    switch (family) {
      case PdfFontFamily.cairo:
        return bold ? _cairoBold! : _cairoRegular!;
      case PdfFontFamily.amiri:
        return bold ? _amiriBold! : _amiriRegular!;
      case PdfFontFamily.notoSans:
        return bold ? _notoSansBold! : _notoSansRegular!;
    }
  }

  /// قائمة الخطوط الاحتياطية لدعم جميع الرموز والعملات والحروف العربية والإنجليزية
  List<pw.Font> _buildFontFallbacks({bool bold = false}) {
    return [
      if (bold && _cairoBold != null) _cairoBold!,
      if (_cairoRegular != null) _cairoRegular!,
      if (bold && _notoSansBold != null) _notoSansBold!,
      if (_notoSansRegular != null) _notoSansRegular!,
      if (bold && _amiriBold != null) _amiriBold!,
      if (_amiriRegular != null) _amiriRegular!,
      bold ? pw.Font.helveticaBold() : pw.Font.helvetica(),
    ];
  }

  pw.TextStyle getTextStyle({
    double fontSize = 11,
    bool bold = false,
    PdfColor color = PdfColors.black,
    PdfFontFamily family = PdfFontFamily.cairo,
    double lineSpacing = 1.5,
  }) {
    return pw.TextStyle(
      font: _getFont(family: family, bold: bold),
      fontFallback: _buildFontFallbacks(bold: bold),
      fontSize: fontSize,
      color: color,
      lineSpacing: lineSpacing,
    );
  }

  pw.TextStyle getNumberStyle({
    double fontSize = 11,
    bool bold = false,
    PdfColor color = PdfColors.black,
    double lineSpacing = 1.2,
  }) {
    return pw.TextStyle(
      font: _getFont(family: PdfFontFamily.cairo, bold: bold),
      fontFallback: _buildFontFallbacks(bold: bold),
      fontSize: fontSize,
      color: color,
      lineSpacing: lineSpacing,
    );
  }

  // ============================================================
  // ✅ معالجة رموز العملات غير المدعومة في خطوط الـ PDF
  // ============================================================

  /// يحول رموز العملات الخاصة (مثل ﷼ U+FDFC أو ⃁ U+20C1) إلى نصوص مدعومة 100%
  String sanitizePdfText(String text) {
    if (text.isEmpty) return text;
    return text
        .replaceAll('\uFDFC', '_pdf_fragment_0130'.tr()) // رمز الريال المدمج ﷼
        .replaceAll('﷼', '_pdf_fragment_0130'.tr())
        .replaceAll('\u20C1', '_pdf_fragment_0129'.tr()) // رمز الريال السعودي الجديد
        .replaceAll('₪', '_pdf_fragment_0137'.tr())
        .replaceAll('€', 'EUR')
        .replaceAll('£', 'GBP')
        .replaceAll('¥', 'JPY');
  }

  String normalizeCurrencySymbol(String symbol, {String? currencyCode}) {
    final clean = symbol.trim();
    if (clean == '\uFDFC' || clean == '﷼') {
      if (currencyCode?.toUpperCase() == 'SAR') return 'ر.س';
      return '_pdf_fragment_0130'.tr();
    }
    if (clean == '\u20C1') return 'ر.س';
    return sanitizePdfText(clean);
  }

  // ============================================================
  // ✅ جلب البيانات من Supabase (مع كاش)
  // ============================================================

  Future<Map<String, dynamic>> fetchCompanyData() async {
    if (_cachedCompanyData != null) return _cachedCompanyData!;
    if (_currentCompanyId == null) return {};
    final cache = OfflineCacheRepository();
    try {
      final local = await cache.getByEntityId(
        entityType: 'companies',
        entityId: _currentCompanyId!,
      );
      if (local != null) {
        _cachedCompanyData = local.payload;
        return local.payload;
      }
    } catch (e) {
      debugPrint('Unable to read cached PDF company metadata: $e');
    }
    try {
      final data = await _supabaseService.getById(
          table: SupabaseConfig.tableCompanies, id: _currentCompanyId!).timeout(const Duration(seconds: 2));
      if (data != null) {
        _cachedCompanyData = Map<String, dynamic>.from(data);
        await cache.put(OfflineCacheRecord(
          companyId: _currentCompanyId!,
          entityType: 'companies',
          entityId: _currentCompanyId!,
          payload: _cachedCompanyData!,
          fetchedAt: DateTime.now().toUtc(),
        ));
        return _cachedCompanyData!;
      }
    } catch (e) {
      debugPrint('❌ خطأ في جلب بيانات الشركة: $e');
    }
    return {};
  }

  Future<Map<String, dynamic>?> fetchBranchData() async {
    if (_cachedBranchData != null) return _cachedBranchData;
    if (_currentBranchId == null) return null;
    final cache = OfflineCacheRepository();
    try {
      final local = await cache.getByEntityId(
        entityType: 'authorized_company_branches',
        entityId: _currentBranchId!,
      );
      if (local != null) {
        _cachedBranchData = local.payload;
        return local.payload;
      }
    } catch (e) {
      debugPrint('Unable to read cached PDF branch metadata: $e');
    }
    try {
      final data = await _supabaseService.getById(
          table: SupabaseConfig.tableBranches, id: _currentBranchId!).timeout(const Duration(seconds: 2));
      if (data != null) {
        _cachedBranchData = Map<String, dynamic>.from(data);
        final companyId = data['company_id']?.toString() ?? _currentCompanyId;
        if (companyId != null && companyId.isNotEmpty) {
          await cache.put(OfflineCacheRecord(
            companyId: companyId,
            entityType: 'authorized_company_branches',
            entityId: _currentBranchId!,
            payload: _cachedBranchData!,
            fetchedAt: DateTime.now().toUtc(),
          ));
        }
        return _cachedBranchData;
      }
    } catch (e) {
      debugPrint('❌ خطأ في جلب بيانات الفرع: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchUserData() async {
    if (_cachedUserData != null) return _cachedUserData;
    if (_currentUserId == null) return null;
    final cache = OfflineCacheRepository();
    try {
      final local = await cache.getByEntityId(
        entityType: 'user_profiles',
        entityId: _currentUserId!,
      );
      if (local != null) {
        _cachedUserData = local.payload;
        return local.payload;
      }
    } catch (e) {
      debugPrint('Unable to read cached PDF user metadata: $e');
    }
    try {
      final data = await _supabaseService.getById(
          table: SupabaseConfig.tableUserProfiles, id: _currentUserId!).timeout(const Duration(seconds: 2));
      if (data != null) {
        _cachedUserData = Map<String, dynamic>.from(data);
        final companyId = data['company_id']?.toString() ?? _currentCompanyId;
        if (companyId != null && companyId.isNotEmpty) {
          await cache.put(OfflineCacheRecord(
            companyId: companyId,
            entityType: 'user_profiles',
            entityId: _currentUserId!,
            payload: _cachedUserData!,
            fetchedAt: DateTime.now().toUtc(),
          ));
        }
        return _cachedUserData;
      }
    } catch (e) {
      debugPrint('❌ خطأ في جلب بيانات المستخدم: $e');
    }
    return null;
  }

  // ============================================================
  // ✅ شعار الشركة الديناميكي
  // ============================================================

  Future<pw.MemoryImage?> loadCompanyLogo({bool forceRefresh = false}) async {
    if (!forceRefresh && _logoLoaded) return _cachedLogo;

    _logoLoaded = true;
    _cachedLogo = null;

    try {
      final company = await fetchCompanyData();
      final logoUrl = (company['logo_url'] as String?)?.trim();

      if (logoUrl == null || logoUrl.isEmpty) {
        return null;
      }

      final response = await http.get(
        Uri.parse(logoUrl),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          'Accept':
              'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
        },
      ).timeout(const Duration(seconds: 2));

      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        _cachedLogo = pw.MemoryImage(response.bodyBytes);
        return _cachedLogo;
      }

      debugPrint('⚠️ تعذر تحميل الشعار (HTTP ${response.statusCode})');
    } catch (e) {
      debugPrint('❌ خطأ في تحميل الشعار: $e');
    }
    return null;
  }

  // ============================================================
  // ✅ بيانات الشركة من SettingsProvider (احتياطي)
  // ============================================================

  Map<String, dynamic> getCompanyDataFromSettings(SettingsProvider provider) {
    return {
      'name': provider.companyName,
      'tax_number': provider.taxNumber,
      'phone': provider.phone,
      'email': provider.email,
      'address': provider.address,
      'currency_symbol': normalizeCurrencySymbol(
        provider.currencySymbol,
        currencyCode: provider.currencyCode,
      ),
      'currency_code': provider.currencyCode,
    };
  }

  // ============================================================
  // ✅ دوال التنسيق (محمية ضد رموز العملات غير المدعومة)
  // ============================================================

  String formatCurrencyDynamic(double amount, String symbol) {
    final safeSymbol = normalizeCurrencySymbol(symbol);
    final formatted = intl.NumberFormat('#,##0.00', 'en').format(amount);
    return '$formatted $safeSymbol';
  }

  String formatNumberDynamic(double number) =>
      intl.NumberFormat('#,##0.00', 'en').format(number);

  String formatDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String formatDateTime(DateTime date) {
    final hour =
        date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '${date.year.toString().padLeft(4, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')} '
        '${hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')} '
        '$period';
  }

  String formatCurrency(double amount) =>
      '${intl.NumberFormat('#,##0.00', 'en').format(amount)} ${'tr_local_a293c3'.tr()}';

  String formatNumber(double number) =>
      intl.NumberFormat('#,##0.00', 'en').format(number);

  // ============================================================
  // ✅ رأس التقرير (مضمون هندسياً 100% وبدون مشكلة المربعات)
  // ============================================================

  pw.Widget buildHeader({
    required String title,
    String? subtitle,
    Map<String, dynamic>? company,
    Map<String, dynamic>? branch,
    pw.MemoryImage? logo,
    bool showCompanyName = true,
    bool showTaxNumber = true,
    bool showPhone = true,
    bool showAddress = true,
    bool showSystemNameUnderLogo = true,
  }) {
    final companyName = company?['name']?.toString().trim();
    final branchName = branch?['name']?.toString().trim();
    final taxNumber = company?['tax_number']?.toString().trim();
    final phone = company?['phone']?.toString().trim();
    final address = company?['address']?.toString().trim();

    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Table(
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            columnWidths: const {
              0: pw.FlexColumnWidth(1), // يمين (مساحة متناظرة مع اليسار)
              1: pw.FixedColumnWidth(120), // وسط ثابت (الشعار في المركز تماماً)
              2: pw.FlexColumnWidth(1), // يسار (مساحة متناظرة مع اليمين)
            },
            children: [
              pw.TableRow(
                children: [
                  // ============ 1. الخلية اليمنى: بيانات الشركة ============
                  pw.Container(
                    alignment: pw.Alignment.centerRight,
                    padding: const pw.EdgeInsets.only(left: 6),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        if (showCompanyName &&
                            companyName != null &&
                            companyName.isNotEmpty)
                          pw.Text(
                            companyName,
                            style: getTextStyle(
                              fontSize: 13,
                              bold: true,
                              color: PdfColors.blue900,
                              lineSpacing: 1.2,
                            ),
                            textAlign: pw.TextAlign.right,
                            textDirection: pdfTextDirection,
                            maxLines: 2,
                          ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          systemDescription,
                          style: getTextStyle(
                            fontSize: 8.5,
                            bold: true,
                            color: PdfColors.grey700,
                          ),
                          textAlign: pw.TextAlign.right,
                          textDirection: pdfTextDirection,
                        ),
                        if (branchName != null && branchName.isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Text(
                              'الفرع: $branchName',
                              style: getTextStyle(
                                fontSize: 8.5,
                                bold: true,
                                color: PdfColors.blueGrey800,
                              ),
                              textAlign: pw.TextAlign.right,
                              textDirection: pdfTextDirection,
                            ),
                          ),
                        if (showTaxNumber &&
                            taxNumber != null &&
                            taxNumber.isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Text(
                              'الرقم الضريبي: $taxNumber',
                              style: getTextStyle(
                                fontSize: 8,
                                color: PdfColors.grey700,
                              ),
                              textAlign: pw.TextAlign.right,
                              textDirection: pdfTextDirection,
                            ),
                          ),
                        if (showPhone && phone != null && phone.isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Text(
                              'هاتف: $phone',
                              style: getTextStyle(
                                fontSize: 8,
                                color: PdfColors.grey700,
                              ),
                              textAlign: pw.TextAlign.right,
                              textDirection: pdfTextDirection,
                            ),
                          ),
                        if (showAddress &&
                            address != null &&
                            address.isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Text(
                              address,
                              style: getTextStyle(
                                fontSize: 8,
                                color: PdfColors.grey600,
                              ),
                              textAlign: pw.TextAlign.right,
                              textDirection: pdfTextDirection,
                              maxLines: 1,
                            ),
                          ),
                      ],
                    ),
                  ),

                  // ============ 2. الخلية الوسطى: الشعار في المركز تماماً ============
                  pw.Container(
                    alignment: pw.Alignment.center,
                    child: pw.Column(
                      mainAxisSize: pw.MainAxisSize.min,
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        if (logo != null)
                          pw.Container(
                            height: 56,
                            width: 100,
                            alignment: pw.Alignment.center,
                            child: pw.Image(
                              logo,
                              fit: pw.BoxFit.contain,
                            ),
                          )
                        else
                          pw.Container(
                            height: 48,
                            width: 90,
                            alignment: pw.Alignment.center,
                            decoration: pw.BoxDecoration(
                              color: PdfColors.grey100,
                              border: pw.Border.all(
                                color: PdfColors.blue900,
                                width: 1,
                              ),
                              borderRadius: pw.BorderRadius.circular(6),
                            ),
                            child: pw.Text(
                              systemName,
                              style: getTextStyle(
                                fontSize: 8.5,
                                bold: true,
                                color: PdfColors.blue900,
                              ),
                              textDirection: pw.TextDirection.ltr,
                              textAlign: pw.TextAlign.center,
                            ),
                          ),
                        if (logo != null && showSystemNameUnderLogo) ...[
                          pw.SizedBox(height: 3),
                          pw.Text(
                            systemName,
                            style: getTextStyle(
                              fontSize: 8,
                              bold: true,
                              color: PdfColors.blueGrey800,
                            ),
                            textDirection: pw.TextDirection.ltr,
                            textAlign: pw.TextAlign.center,
                          ),
                        ],
                      ],
                    ),
                  ),

                  // ============ 3. الخلية اليسرى: عنوان التقرير والتاريخ ============
                  pw.Container(
                    alignment: pw.Alignment.centerLeft,
                    padding: const pw.EdgeInsets.only(right: 6),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        pw.Text(
                          title,
                          style: getTextStyle(
                            fontSize: 15,
                            bold: true,
                            color: PdfColors.blue900,
                            lineSpacing: 1.2,
                          ),
                          textAlign: pw.TextAlign.left,
                          textDirection: pdfTextDirection,
                          maxLines: 2,
                        ),
                        if (subtitle != null && subtitle.trim().isNotEmpty)
                          pw.Container(
                            margin: const pw.EdgeInsets.only(top: 4, bottom: 4),
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: pw.BoxDecoration(
                              color: PdfColors.grey200,
                              borderRadius: pw.BorderRadius.circular(4),
                              border: pw.Border.all(
                                color: PdfColors.grey400,
                                width: 0.5,
                              ),
                            ),
                            child: pw.Text(
                              sanitizePdfText(subtitle),
                              style: getTextStyle(
                                fontSize: 9.5,
                                bold: true,
                                color: PdfColors.blueGrey900,
                              ),
                              textDirection: pw.TextDirection.ltr,
                              textAlign: pw.TextAlign.center,
                            ),
                          ),
                        pw.SizedBox(height: 3),
                        pw.Row(
                          mainAxisSize: pw.MainAxisSize.min,
                          children: [
                            pw.Text(
                              '_pdf_fragment_0082'.tr(),
                              style: getTextStyle(
                                fontSize: 8.5,
                                color: PdfColors.grey700,
                              ),
                              textDirection: pdfTextDirection,
                            ),
                            pw.Text(
                              formatDate(DateTime.now()),
                              style: getTextStyle(
                                fontSize: 8.5,
                                bold: true,
                                color: PdfColors.grey800,
                              ),
                              textDirection: pw.TextDirection.ltr,
                            ),
                          ],
                        ),
                        if (!showSystemNameUnderLogo && logo != null) ...[
                          pw.SizedBox(height: 3),
                          pw.Text(
                            systemName,
                            style: getTextStyle(
                              fontSize: 7.5,
                              color: PdfColors.blue900,
                              bold: true,
                            ),
                            textDirection: pw.TextDirection.ltr,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Container(height: 2, color: PdfColors.blue900),
          pw.SizedBox(height: 1.5),
          pw.Container(height: 0.7, color: PdfColors.grey400),
          pw.SizedBox(height: 10),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ تذييل التقرير (مضمون هندسياً 100% وبدون مشكلة المربعات)
  // ============================================================

  pw.Widget buildFooter(
    pw.Context context, {
    Map<String, dynamic>? user,
    bool showDeveloperFooter = true,
  }) {
    final userName = user?['full_name']?.toString().trim();

    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.SizedBox(height: 8),

          // 1. الخط الفاصل المزدوج
          pw.Container(height: 0.7, color: PdfColors.grey400),
          pw.SizedBox(height: 1.5),
          pw.Container(height: 1.5, color: PdfColors.blue900),
          pw.SizedBox(height: 6),

          // 2. جدول التذييل (3 أعمدة متناظرة تماماً)
          pw.Table(
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            columnWidths: const {
              0: pw.FlexColumnWidth(1), // يمين: تاريخ ووقت الطباعة
              1: pw.FixedColumnWidth(160), // وسط: اسم المستخدم في المركز تماماً
              2: pw.FlexColumnWidth(1), // يسار: رقم الصفحة
            },
            children: [
              pw.TableRow(
                children: [
                  // أ. اليمين: تاريخ ووقت الطباعة
                  pw.Container(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Row(
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        pw.Text(
                          '_pdf_fragment_0082'.tr(),
                          style: getTextStyle(
                            fontSize: 8,
                            bold: true,
                            color: PdfColors.grey700,
                          ),
                          textDirection: pdfTextDirection,
                        ),
                        pw.Text(
                          formatDateTime(DateTime.now()),
                          style: getTextStyle(
                            fontSize: 8,
                            bold: true,
                            color: PdfColors.blueGrey800,
                          ),
                          textDirection: pw.TextDirection.ltr,
                        ),
                      ],
                    ),
                  ),

                  // ب. المنتصف: طُبع بواسطة
                  pw.Container(
                    alignment: pw.Alignment.center,
                    child: (userName != null && userName.isNotEmpty)
                        ? pw.Row(
                            mainAxisSize: pw.MainAxisSize.min,
                            mainAxisAlignment: pw.MainAxisAlignment.center,
                            children: [
                              pw.Text(
                                '_pdf_fragment_0143'.tr(),
                                style: getTextStyle(
                                  fontSize: 8,
                                  color: PdfColors.grey600,
                                ),
                                textDirection: pdfTextDirection,
                              ),
                              pw.Flexible(
                                child: pw.Text(
                                  userName,
                                  style: getTextStyle(
                                    fontSize: 8.5,
                                    bold: true,
                                    color: PdfColors.blue900,
                                  ),
                                  textDirection: pdfTextDirection,
                                  maxLines: 1,
                                ),
                              ),
                            ],
                          )
                        : pw.SizedBox(),
                  ),

                  // ج. اليسار: ترقيم الصفحات
                  pw.Container(
                    alignment: pw.Alignment.centerLeft,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        borderRadius: pw.BorderRadius.circular(4),
                        border: pw.Border.all(
                          color: PdfColors.grey400,
                          width: 0.5,
                        ),
                      ),
                      child: pw.Text(
                        'صفحة ${context.pageNumber} من ${context.pagesCount}',
                        style: getTextStyle(
                          fontSize: 8,
                          bold: true,
                          color: PdfColors.blue900,
                        ),
                        textDirection: pdfTextDirection,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 3. تذييل المطور وحقوق الملكية
          if (showDeveloperFooter) ...[
            pw.SizedBox(height: 5),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.only(top: 4),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  top: pw.BorderSide(
                    color: PdfColors.grey300,
                    width: 0.5,
                  ),
                ),
              ),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Text(
                    'Powered by $systemName  -  $developerPhone  -  $developerEmail',
                    style: getTextStyle(
                      fontSize: 7.5,
                      bold: true,
                      color: PdfColors.blueGrey700,
                    ),
                    textDirection: pw.TextDirection.ltr,
                    textAlign: pw.TextAlign.center,
                  ),
                  pw.SizedBox(height: 1.5),
                  pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Text(
                        '_pdf_fragment_0107'.tr(),
                        style: getTextStyle(
                          fontSize: 7,
                          color: PdfColors.grey500,
                        ),
                        textDirection: pdfTextDirection,
                      ),
                      pw.Text(
                        '(C) 2026 $systemName',
                        style: getTextStyle(
                          fontSize: 7,
                          bold: true,
                          color: PdfColors.grey600,
                        ),
                        textDirection: pw.TextDirection.ltr,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // ✅ بطاقة معلومات الشركة
  // ============================================================

  pw.Widget buildCompanyInfoCard(Map<String, dynamic> company) {
    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey300),
            borderRadius: pw.BorderRadius.circular(5)),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 2,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('_pdf_dynamic_label_0335'.tr(),
                      style: getTextStyle(fontSize: 12, bold: true),
                      textDirection: pdfTextDirection),
                  pw.SizedBox(height: 5),
                  if (company['name']?.isNotEmpty == true)
                    buildInfoRow('الاسم', company['name']!),
                  if (company['tax_number']?.isNotEmpty == true)
                    buildInfoRow('الرقم الضريبي', company['tax_number']!),
                ],
              ),
            ),
            pw.Expanded(
              flex: 2,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(height: 22),
                  if (company['phone']?.isNotEmpty == true)
                    buildInfoRow('الهاتف', company['phone']!),
                  if (company['email']?.isNotEmpty == true)
                    buildInfoRow('البريد', company['email']!),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ✅ بطاقة معلومات مزدوجة
  // ============================================================

  pw.Widget buildDoubleInfoCard({
    required Map<String, dynamic> rightData,
    required String rightTitle,
    required Map<String, String> leftData,
    required String leftTitle,
  }) {
    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey300),
            borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: const pw.BoxDecoration(
                    border: pw.Border(
                        left: pw.BorderSide(color: PdfColors.grey300))),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(rightTitle,
                        style: getTextStyle(
                            fontSize: 12, bold: true, color: PdfColors.blue900),
                        textDirection: pdfTextDirection),
                    pw.SizedBox(height: 8),
                    buildInfoRow('الاسم', rightData['name'] ?? '---'),
                    if (rightData['tax_number'] != null)
                      buildInfoRow('الرقم الضريبي', rightData['tax_number']!),
                    if (rightData['phone'] != null)
                      buildInfoRow('الهاتف', rightData['phone']!),
                  ],
                ),
              ),
            ),
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(leftTitle,
                        style: getTextStyle(
                            fontSize: 12, bold: true, color: PdfColors.blue900),
                        textDirection: pdfTextDirection),
                    pw.SizedBox(height: 8),
                    ...leftData.entries
                        .map((e) => buildInfoRow(e.key, e.value)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ✅ صف معلومات
  // ============================================================

  pw.Widget buildInfoRow(String label, String value) {
    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
                width: 90,
                child: pw.Text('$label:',
                    style: getTextStyle(
                        fontSize: 10, bold: true, color: PdfColors.blueGrey800),
                    textDirection: pdfTextDirection)),
            pw.Expanded(
                child: pw.Text(sanitizePdfText(value),
                    style: getTextStyle(fontSize: 10),
                    textDirection: pdfTextDirection,
                    softWrap: true)),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ✅ صف مبلغ
  // ============================================================

  pw.Widget buildAmountRow(String label, String amount,
      {bool isTotal = false, PdfColor? color}) {
    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.SizedBox(
                width: 120,
                child: pw.Text(label,
                    style: getTextStyle(
                        fontSize: isTotal ? 13 : 11, bold: isTotal),
                    textDirection: pdfTextDirection)),
            pw.Text(sanitizePdfText(amount),
                style: getNumberStyle(
                    fontSize: isTotal ? 13 : 11,
                    bold: isTotal,
                    color: color ?? PdfColors.black),
                textDirection: pdfTextDirection),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ✅ جدول ملخص المبالغ
  // ============================================================

  pw.Widget buildSummaryTable({
    required List<Map<String, String>> rows,
    required String currencySymbol,
    double tableWidth = 280,
  }) {
    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Container(
        alignment: pw.Alignment.centerLeft,
        child: pw.SizedBox(
          width: tableWidth,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: rows.map((row) {
              final isTotal = row['isTotal'] == 'true';
              final colorStr = row['color'];
              PdfColor? color;
              if (colorStr == 'red') color = PdfColors.red;
              if (colorStr == 'green') color = PdfColors.green;
              if (colorStr == 'blue') color = PdfColors.blue900;

              return pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(row['label']!,
                        style: getTextStyle(
                            fontSize: isTotal ? 13 : 11, bold: isTotal),
                        textDirection: pdfTextDirection),
                    pw.Text(sanitizePdfText(row['value']!),
                        style: getNumberStyle(
                            fontSize: isTotal ? 13 : 11,
                            bold: isTotal,
                            color: color ?? PdfColors.black),
                        textDirection: pdfTextDirection),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // ✅ خلايا الجدول
  // ============================================================

  pw.Widget buildTableHeaderCell(String text,
      {pw.TextAlign align = pw.TextAlign.center}) {
    return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        color: PdfColors.grey300,
        child: pw.Text(sanitizePdfText(text),
            style: getTextStyle(fontSize: 10, bold: true),
            textAlign: align,
            textDirection: pdfTextDirection,
            softWrap: true));
  }

  pw.Widget buildTableCell(String text,
      {bool isHeader = false,
      PdfColor textColor = PdfColors.black,
      pw.TextAlign align = pw.TextAlign.center}) {
    return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        child: pw.Text(sanitizePdfText(text),
            style: getTextStyle(
                fontSize: isHeader ? 11 : 9, bold: isHeader, color: textColor),
            textAlign: align,
            textDirection: pdfTextDirection,
            softWrap: true,
            maxLines: isHeader ? 2 : 3));
  }

  pw.Widget buildNumberCell(String text, {bool bold = false, PdfColor? color}) {
    final cleaned = sanitizePdfText(text);
    // إذا كان النص يحتوي على حروف عربية (مثل ر.ي) نستخدم RTL ليُشكَّل النص العربي بشكل صحيح
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(cleaned);
    return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        child: pw.Text(cleaned,
            style: getNumberStyle(
                fontSize: 9, bold: bold, color: color ?? PdfColors.black),
            textAlign: pw.TextAlign.center,
            textDirection:
                hasArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr,
            softWrap: true));
  }

  pw.Widget buildFlexibleTextCell(String text,
      {bool isHeader = false,
      PdfColor textColor = PdfColors.black,
      pw.TextAlign align = pw.TextAlign.right,
      int maxLines = 4}) {
    return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        child: pw.ConstrainedBox(
            constraints: const pw.BoxConstraints(minHeight: 20),
            child: pw.Text(sanitizePdfText(text),
                style: getTextStyle(
                    fontSize: isHeader ? 11 : 9,
                    bold: isHeader,
                    color: textColor,
                    lineSpacing: 1.4),
                textAlign: align,
                textDirection: pdfTextDirection,
                softWrap: true,
                maxLines: maxLines,
                overflow: pw.TextOverflow.visible)));
  }

  // ============================================================
  // ✅ قسم التوقيعات
  // ============================================================

  pw.Widget buildSignatureSection({required Map<String, String?> signatures}) {
    final items = <pw.Widget>[];
    signatures.forEach((title, userName) {
      items.add(pw.Expanded(
          child: pw.Column(children: [
        pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Text(
                userName ?? '.......................................',
                style: getTextStyle(
                    fontSize: 9,
                    bold: userName != null,
                    color: userName != null
                        ? PdfColors.blue900
                        : PdfColors.grey400),
                textAlign: pw.TextAlign.center,
                textDirection: pdfTextDirection)),
        pw.Container(height: 1, color: PdfColors.grey500),
        pw.SizedBox(height: 4),
        pw.Text(title,
            style:
                getTextStyle(fontSize: 9, bold: true, color: PdfColors.grey700),
            textAlign: pw.TextAlign.center,
            textDirection: pdfTextDirection),
      ])));
      items.add(pw.SizedBox(width: 20));
    });
    if (items.isNotEmpty) items.removeLast();

    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Column(children: [
        pw.SizedBox(height: 20),
        pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: items),
      ]),
    );
  }

  pw.Widget buildSignatureItem(String title, String? userName) {
    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: pw.Column(children: [
        pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 4),
            margin: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Text(
                userName ?? '...............................................',
                style: getTextStyle(
                    fontSize: 9,
                    bold: userName != null,
                    color: userName != null
                        ? PdfColors.blue900
                        : PdfColors.grey300),
                textAlign: pw.TextAlign.center,
                textDirection: pdfTextDirection)),
        pw.Container(height: 1, color: PdfColors.grey400),
        pw.SizedBox(height: 4),
        pw.Text(title,
            style: getTextStyle(
                fontSize: 10, bold: true, color: PdfColors.grey600),
            textAlign: pw.TextAlign.center,
            textDirection: pdfTextDirection),
      ]),
    );
  }

  // ============================================================
  // ✅ دوال تنسيق النصوص
  // ============================================================

  String getPaymentMethodName(String? method) {
    switch (method) {
      case 'cash':
        return '_pdf_dynamic_label_0365'.tr();
      case 'credit':
        return '_pdf_dynamic_label_0011'.tr();
      case 'bank':
        return '_pdf_dynamic_label_0172'.tr();
      case 'check':
        return '_pdf_dynamic_label_0254'.tr();
      default:
        return method ?? '---';
    }
  }

  String getStatusName(String? status) {
    switch (status) {
      case 'draft':
        return '_pdf_dynamic_label_0327'.tr();
      case 'confirmed':
        return '_pdf_fragment_0163'.tr();
      case 'completed':
        return '_pdf_fragment_0185'.tr();
      case 'cancelled':
        return '_pdf_fragment_0191'.tr();
      case 'posted':
        return '_pdf_dynamic_label_0322'.tr();
      case 'unpaid':
        return '_pdf_dynamic_label_0278'.tr();
      case 'partial':
        return '_pdf_dynamic_label_0316'.tr();
      case 'paid':
        return '_pdf_dynamic_label_0315'.tr();
      default:
        return status ?? '---';
    }
  }
}
