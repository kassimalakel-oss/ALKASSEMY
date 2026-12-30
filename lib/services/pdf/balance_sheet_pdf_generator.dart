// lib/services/pdf/balance_sheet_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/financial_report_model.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// مولد PDF للميزانية العمومية
class BalanceSheetPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // ✅ توليد PDF الميزانية العمومية
  // ============================================================
  Future<Uint8List> generateBalanceSheet({
    required BalanceSheet balanceSheet,
    required DateTime asOfDate,
    SettingsProvider? settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();
    final company = settingsProvider != null && settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ جلب الشعار
    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();

    // حساب الإجماليات
    final totalCurrentAssets = _sumRaw(balanceSheet.currentAssets);
    final totalFixedAssets = _sumItem(balanceSheet.fixedAssets);
    final totalAssets = totalCurrentAssets + totalFixedAssets;

    final totalCurrentLiabilities = _sumRaw(balanceSheet.currentLiabilities);
    final totalLongTermLiabilities = _sumItem(balanceSheet.longTermLiabilities);
    final totalLiabilities = totalCurrentLiabilities + totalLongTermLiabilities;

    final totalEquity = _sumRaw(balanceSheet.equity);
    final totalLiabilitiesEquity = totalLiabilities + totalEquity;

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_dynamic_label_0149'.tr(),
        subtitle: 'كما في ${formatDate(asOfDate)}',
        company: company,
        branch: branch,
        logo: logo, // ✅ تمرير الشعار
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [

        // ✅ تخطيط الأصول والخصوم جنباً إلى جنب
        pw.Row(
          crossAxisAlignment: pdfCrossAxisAlignment,
          children: [
            // عمود الأصول
            pw.Expanded(
              child: _buildAssetsSection(
                balanceSheet: balanceSheet,
                currencySymbol: currencySymbol,
                totalCurrentAssets: totalCurrentAssets,
                totalFixedAssets: totalFixedAssets,
                totalAssets: totalAssets,
              ),
            ),
            pw.SizedBox(width: 15),
            // عمود الخصوم وحقوق الملكية
            pw.Expanded(
              child: _buildLiabilitiesSection(
                balanceSheet: balanceSheet,
                currencySymbol: currencySymbol,
                totalCurrentLiabilities: totalCurrentLiabilities,
                totalLongTermLiabilities: totalLongTermLiabilities,
                totalLiabilities: totalLiabilities,
                totalEquity: totalEquity,
                totalLiabilitiesEquity: totalLiabilitiesEquity,
              ),
            ),
          ],
        ),

        pw.SizedBox(height: 25),

        // ✅ التحقق من توازن الميزانية
        _buildBalanceCheck(
          totalAssets: totalAssets,
          totalLiabilitiesEquity: totalLiabilitiesEquity,
          currencySymbol: currencySymbol,
        ),

        pw.SizedBox(height: 30),

        // توقيع
        _buildSignature(),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ قسم الأصول
  // ============================================================
  pw.Widget _buildAssetsSection({
    required BalanceSheet balanceSheet,
    required String currencySymbol,
    required double totalCurrentAssets,
    required double totalFixedAssets,
    required double totalAssets,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.green, width: 1.5),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          // عنوان الأصول
          _buildSectionHeader('_pdf_dynamic_label_0044'.tr(), PdfColors.green),
          pw.SizedBox(height: 12),

          // الأصول المتداولة
          _buildSubSectionTitle('_pdf_dynamic_label_0046'.tr()),
          pw.SizedBox(height: 8),
          ...balanceSheet.currentAssets.map(
            (i) => _buildItemRow(
              i.accountName,
              i.netClosingBalance.abs(),
              currencySymbol,
            ),
          ),
          _buildSubTotalRow(
            '_pdf_dynamic_label_0016'.tr(),
            totalCurrentAssets,
            currencySymbol,
          ),
          pw.SizedBox(height: 15),

          // الأصول الثابتة
          _buildSubSectionTitle('_pdf_dynamic_label_0045'.tr()),
          pw.SizedBox(height: 8),
          ...balanceSheet.fixedAssets.map(
            (i) => _buildItemRow(
              i.accountNameAr,
              i.amount,
              currencySymbol,
            ),
          ),
          _buildSubTotalRow(
            '_pdf_dynamic_label_0015'.tr(),
            totalFixedAssets,
            currencySymbol,
          ),

          pw.Divider(color: PdfColors.grey400),
          // إجمالي الأصول
          _buildTotalRow(
            '_pdf_dynamic_label_0014'.tr(),
            totalAssets,
            currencySymbol,
            PdfColors.green,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ قسم الخصوم وحقوق الملكية
  // ============================================================
  pw.Widget _buildLiabilitiesSection({
    required BalanceSheet balanceSheet,
    required String currencySymbol,
    required double totalCurrentLiabilities,
    required double totalLongTermLiabilities,
    required double totalLiabilities,
    required double totalEquity,
    required double totalLiabilitiesEquity,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.red, width: 1.5),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          // عنوان الخصوم
          _buildSectionHeader('_pdf_dynamic_label_0072'.tr(), PdfColors.red),
          pw.SizedBox(height: 12),

          // الخصوم المتداولة
          _buildSubSectionTitle('_pdf_dynamic_label_0070'.tr()),
          pw.SizedBox(height: 8),
          ...balanceSheet.currentLiabilities.map(
            (i) => _buildItemRow(
              i.accountName,
              i.netClosingBalance.abs(),
              currencySymbol,
            ),
          ),
          _buildSubTotalRow(
            '_pdf_dynamic_label_0021'.tr(),
            totalCurrentLiabilities,
            currencySymbol,
          ),
          pw.SizedBox(height: 15),

          // الخصوم طويلة الأجل
          _buildSubSectionTitle('_pdf_dynamic_label_0071'.tr()),
          pw.SizedBox(height: 8),
          ...balanceSheet.longTermLiabilities.map(
            (i) => _buildItemRow(
              i.accountNameAr,
              i.amount,
              currencySymbol,
            ),
          ),
          _buildSubTotalRow(
            '_pdf_dynamic_label_0022'.tr(),
            totalLongTermLiabilities,
            currencySymbol,
          ),

          pw.Divider(color: PdfColors.grey400),
          _buildTotalRow(
            '_pdf_dynamic_label_0020'.tr(),
            totalLiabilities,
            currencySymbol,
            PdfColors.red,
          ),
          pw.SizedBox(height: 15),

          // حقوق الملكية
          _buildSubSectionTitle('_pdf_dynamic_label_0217'.tr()),
          pw.SizedBox(height: 8),
          ...balanceSheet.equity.map(
            (i) => _buildItemRow(
              i.accountName,
              i.netClosingBalance.abs(),
              currencySymbol,
            ),
          ),
          _buildSubTotalRow(
            '_pdf_dynamic_label_0032'.tr(),
            totalEquity,
            currencySymbol,
          ),

          pw.Divider(color: PdfColors.blue900, thickness: 1.5),
          // إجمالي الخصوم وحقوق الملكية
          _buildTotalRow(
            '_pdf_dynamic_label_0023'.tr(),
            totalLiabilitiesEquity,
            currencySymbol,
            PdfColors.blue900,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ التحقق من توازن الميزانية
  // ============================================================
  pw.Widget _buildBalanceCheck({
    required double totalAssets,
    required double totalLiabilitiesEquity,
    required String currencySymbol,
  }) {
    final diff = (totalAssets - totalLiabilitiesEquity).abs();
    final isBalanced = diff <= 0.01;

    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: isBalanced ? PdfColors.green50 : PdfColors.red50,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(
          color: isBalanced ? PdfColors.green : PdfColors.red,
          width: 1.5,
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          MlText(
            isBalanced ? '✅ الميزانية متوازنة' : '_pdf_fragment_0208'.tr(),
            style: getTextStyle(
              fontSize: 13,
              bold: true,
              color: isBalanced ? PdfColors.green : PdfColors.red,
            ),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          if (!isBalanced) ...[
            pw.SizedBox(width: 8),
            MlText(
              'الفارق: ${formatCurrencyDynamic(diff, currencySymbol)}',
              style: getTextStyle(
                fontSize: 11,
                color: PdfColors.red,
              ),
              textDirection: pdfTextDirection,
            ,
        textAlign: pdfTextAlign,
      ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // ✅ عناوين الأقسام
  // ============================================================
  pw.Widget _buildSectionHeader(String title, PdfColor color) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(
          ((color.red * 255).toInt() << 24) |
              ((color.green * 255).toInt() << 16) |
              ((color.blue * 255).toInt() << 8) |
              30,
        ),
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border(
          bottom: pw.BorderSide(color: color, width: 2),
        ),
      ),
      child: MlText(
        title,
        style: getTextStyle(fontSize: 15, bold: true, color: color),
        textDirection: pdfTextDirection,
      ,
        textAlign: pdfTextAlign,
      ),
    );
  }

  pw.Widget _buildSubSectionTitle(String title) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: MlText(
        title,
        style: getTextStyle(fontSize: 11, bold: true, color: PdfColors.grey700),
        textDirection: pdfTextDirection,
      ,
        textAlign: pdfTextAlign,
      ),
    );
  }

  // ============================================================
  // ✅ صفوف البنود
  // ============================================================
  pw.Widget _buildItemRow(String name, double amount, String currencySymbol) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: MlText(
              name,
              style: getTextStyle(fontSize: 10),
              textDirection: pdfTextDirection,
              softWrap: true,
              maxLines: 2,
            ,
        textAlign: pdfTextAlign,
      ),
          ),
          pw.SizedBox(width: 8),
          MlText(
            formatCurrencyDynamic(amount, currencySymbol),
            style: getNumberStyle(fontSize: 10),
            textDirection: pw.TextDirection.ltr,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  pw.Widget _buildSubTotalRow(
      String label, double amount, String currencySymbol) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey300),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          MlText(
            label,
            style: getTextStyle(
                fontSize: 10, bold: true, color: PdfColors.grey700),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          MlText(
            formatCurrencyDynamic(amount, currencySymbol),
            style: getNumberStyle(
                fontSize: 10, bold: true, color: PdfColors.grey700),
            textDirection: pw.TextDirection.ltr,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  pw.Widget _buildTotalRow(
      String label, double amount, String currencySymbol, PdfColor color) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      margin: const pw.EdgeInsets.only(top: 4),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(
          ((color.red * 255).toInt() << 24) |
              ((color.green * 255).toInt() << 16) |
              ((color.blue * 255).toInt() << 8) |
              20,
        ),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          MlText(
            label,
            style: getTextStyle(fontSize: 12, bold: true, color: color),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          MlText(
            formatCurrencyDynamic(amount, currencySymbol),
            style: getNumberStyle(fontSize: 12, bold: true, color: color),
            textDirection: pw.TextDirection.ltr,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ دوال مساعدة للحسابات
  // ============================================================
  double _sumRaw(List<FinancialReportRaw>? items) {
    if (items == null) return 0;
    return items.fold(0.0, (sum, item) => sum + item.netClosingBalance.abs());
  }

  double _sumItem(List<BalanceSheetItem>? items) {
    if (items == null) return 0;
    return items.fold(0.0, (sum, item) => sum + item.amount);
  }

  // ============================================================
  // ✅ توقيع
  // ============================================================
  pw.Widget _buildSignature() {
    return pw.Column(
      children: [
        pw.SizedBox(height: 20),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            buildSignatureItem('_pdf_fragment_0066'.tr(), null),
            buildSignatureItem('_pdf_fragment_0070'.tr(), null),
            buildSignatureItem('_pdf_fragment_0069'.tr(), null),
          ],
        ),
        pw.SizedBox(height: 10),
        MlText(
          '_pdf_fragment_0094'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
