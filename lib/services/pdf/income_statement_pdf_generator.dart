// lib/services/pdf/income_statement_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/financial_report_model.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// مولد PDF لقائمة الدخل
class IncomeStatementPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // ✅ توليد PDF قائمة الدخل
  // ============================================================
  Future<Uint8List> generateIncomeStatement({
    required IncomeStatement statement,
    SettingsProvider? settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();
    final company = settingsProvider != null && settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ إضافة الشعار الديناميكي
    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_dynamic_label_0291'.tr(),
        subtitle:
            '${formatDate(statement.startDate)} - ${formatDate(statement.endDate)}',
        company: company,
        branch: branch,
        logo: logo, // ✅ تمرير الشعار
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [
        _buildSectionTitle('_pdf_dynamic_label_0053'.tr(), PdfColors.green),
        pw.SizedBox(height: 10),
        _buildItemsList(statement.revenues, currencySymbol),
        pw.SizedBox(height: 5),
        _buildTotalRow('_pdf_dynamic_label_0017'.tr(), statement.totalRevenues,
            currencySymbol, PdfColors.green),
        pw.SizedBox(height: 20),
        _buildSectionTitle('_pdf_dynamic_label_0146'.tr(), PdfColors.red),
        pw.SizedBox(height: 10),
        _buildItemsList(statement.expenses, currencySymbol),
        pw.SizedBox(height: 5),
        _buildTotalRow('_pdf_dynamic_label_0031'.tr(), statement.totalExpenses,
            currencySymbol, PdfColors.red),
        pw.SizedBox(height: 15),
        pw.Divider(color: PdfColors.grey400),
        pw.SizedBox(height: 10),
        _buildNetIncomeCard(statement, currencySymbol),
        pw.SizedBox(height: 30),
        _buildSignature(),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ عنوان القسم
  // ============================================================
  pw.Widget _buildSectionTitle(String title, PdfColor color) {
    // إنشاء لون فاتح باستخدام PdfColor مباشرة
    final lightColor = PdfColor.fromInt(
      ((color.red * 255).toInt() << 24) |
          ((color.green * 255).toInt() << 16) |
          ((color.blue * 255).toInt() << 8) |
          30, // alpha
    );

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: pw.BoxDecoration(
        color: lightColor,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border(left: pw.BorderSide(color: color, width: 3)),
      ),
      child: MlText(
        title,
        style: getTextStyle(fontSize: 14, bold: true, color: color),
        textDirection: pdfTextDirection,
      ,
        textAlign: pdfTextAlign,
      ),
    );
  }

  // ============================================================
  // ✅ قائمة البنود
  // ============================================================
  pw.Widget _buildItemsList(List<IncomeStatementItem> items, String currency) {
    return pw.Column(
      children: items.map((item) => _buildItemRow(item, currency)).toList(),
    );
  }

  pw.Widget _buildItemRow(IncomeStatementItem item, String currency) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            flex: 3,
            child: MlText(
              '${item.accountCode} - ${item.accountNameAr.isNotEmpty ? item.accountNameAr : item.accountName}',
              style: getTextStyle(fontSize: 10),
              textDirection: pdfTextDirection,
              softWrap: true,
              maxLines: 2,
            ,
        textAlign: pdfTextAlign,
      ),
          ),
          pw.SizedBox(width: 20),
          MlText(
            formatCurrencyDynamic(item.amount, currency),
            style: getNumberStyle(fontSize: 10),
            textDirection: pw.TextDirection.ltr,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ صف الإجمالي
  // ============================================================
  pw.Widget _buildTotalRow(
      String label, double amount, String currency, PdfColor color) {
    final lightColor = PdfColor.fromInt(
      ((color.red * 255).toInt() << 24) |
          ((color.green * 255).toInt() << 16) |
          ((color.blue * 255).toInt() << 8) |
          15, // alpha
    );

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: pw.BoxDecoration(
        color: lightColor,
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          MlText(label,
              style: getTextStyle(fontSize: 12, bold: true, color: color),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          MlText(formatCurrencyDynamic(amount, currency),
              style: getNumberStyle(fontSize: 12, bold: true, color: color),
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ بطاقة صافي الربح/الخسارة
  // ============================================================
  pw.Widget _buildNetIncomeCard(IncomeStatement s, String currency) {
    final isProfit = s.isProfit;
    final color = isProfit ? PdfColors.green : PdfColors.red;
    final bgColor = isProfit ? PdfColors.green50 : PdfColors.red50;

    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: bgColor,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: color, width: 2),
      ),
      child: pw.Column(children: [
        MlText(
          isProfit ? 'صافي الربح' : '_pdf_fragment_0141'.tr(),
          style: getTextStyle(fontSize: 14, bold: true, color: color),
          textDirection: pdfTextDirection,
        ,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 8),
        MlText(
          formatCurrencyDynamic(s.netIncome.abs(), currency),
          style: getNumberStyle(fontSize: 22, bold: true, color: color),
          textDirection: pw.TextDirection.ltr,
        ,
        textAlign: pdfTextAlign,
      ),
      ]),
    );
  }

  // ============================================================
  // ✅ توقيع
  // ============================================================
  pw.Widget _buildSignature() {
    return pw.Column(children: [
      pw.SizedBox(height: 20),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        buildSignatureItem('_pdf_fragment_0066'.tr(), null),
        buildSignatureItem('_pdf_fragment_0070'.tr(), null),
        buildSignatureItem('_pdf_fragment_0069'.tr(), null),
      ]),
      pw.SizedBox(height: 10),
      MlText('_pdf_fragment_0100'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true),
    ]);
  }
}
