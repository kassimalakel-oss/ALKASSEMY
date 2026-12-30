// lib/services/pdf/cash_flow_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/financial_report_model.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// مولد PDF لقائمة التدفقات النقدية
class CashFlowPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // ✅ توليد PDF قائمة التدفقات النقدية
  // ============================================================
  Future<Uint8List> generateCashFlowStatement({
    required CashFlowStatement cashFlow,
    required DateTime startDate,
    required DateTime endDate,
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
        title: '_pdf_dynamic_label_0290'.tr(),
        subtitle: '${formatDate(startDate)} - ${formatDate(endDate)}',
        company: company,
        branch: branch,
        logo: logo, // ✅ تمرير الشعار
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [

        // الأنشطة التشغيلية
        _buildActivitySection(
          title: '_pdf_fragment_0028'.tr(),
          items: cashFlow.operatingActivities,
          netAmount: cashFlow.netOperatingCashFlow,
          currencySymbol: currencySymbol,
          color: PdfColors.blue,
        ),
        pw.SizedBox(height: 20),

        // الأنشطة الاستثمارية
        _buildActivitySection(
          title: '_pdf_fragment_0027'.tr(),
          items: cashFlow.investingActivities,
          netAmount: cashFlow.netInvestingCashFlow,
          currencySymbol: currencySymbol,
          color: PdfColors.green,
        ),
        pw.SizedBox(height: 20),

        // الأنشطة التمويلية
        _buildActivitySection(
          title: '_pdf_fragment_0029'.tr(),
          items: cashFlow.financingActivities,
          netAmount: cashFlow.netFinancingCashFlow,
          currencySymbol: currencySymbol,
          color: PdfColors.purple,
        ),
        pw.SizedBox(height: 20),

        // ملخص التدفقات النقدية
        _buildCashFlowSummary(
          cashFlow: cashFlow,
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
  // ✅ قسم نشاط
  // ============================================================
  pw.Widget _buildActivitySection({
    required String title,
    required List<CashFlowItem> items,
    required double netAmount,
    required String currencySymbol,
    required PdfColor color,
  }) {
    // إنشاء لون فاتح للخلفية
    final lightColor = PdfColor.fromInt(
      ((color.red * 255).toInt() << 24) |
          ((color.green * 255).toInt() << 16) |
          ((color.blue * 255).toInt() << 8) |
          30, // alpha
    );

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          // عنوان القسم
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: pw.BoxDecoration(
              color: lightColor,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border(left: pw.BorderSide(color: color, width: 3)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                MlText(
                  title,
                  style: getTextStyle(fontSize: 14, bold: true, color: color),
                  textDirection: pdfTextDirection,
                ,
        textAlign: pdfTextAlign,
      ),
                MlText(
                  '${netAmount >= 0 ? '+' : ''}${formatCurrencyDynamic(netAmount, currencySymbol)}',
                  style: getNumberStyle(
                    fontSize: 14,
                    bold: true,
                    color: netAmount >= 0 ? PdfColors.green : PdfColors.red,
                  ),
                ,
        textAlign: pdfTextAlign,
      ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),

          // بنود النشاط
          if (items.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.all(16),
              child: MlText(
                '_pdf_dynamic_label_0305'.tr(),
                style: getTextStyle(fontSize: 10, color: PdfColors.grey600),
                textDirection: pdfTextDirection,
              ,
        textAlign: pdfTextAlign,
      ),
            )
          else
            buildDirectionalTable(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              columnWidths: {
                0: const pw.FlexColumnWidth(4),
                1: const pw.FixedColumnWidth(120),
              },
              children: [
                // رأس الجدول
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    buildTableHeaderCell('_pdf_dynamic_label_0059'.tr(), align: pw.TextAlign.right),
                    buildTableHeaderCell('_pdf_dynamic_label_0124'.tr()),
                  ],
                ),
                // صفوف البنود
                ...items.map((item) {
                  final isPositive = item.amount >= 0;
                  return pw.TableRow(
                    children: [
                      buildFlexibleTextCell(
                        item.description,
                        align: pw.TextAlign.right,
                        maxLines: 3,
                      ),
                      buildNumberCell(
                        '${isPositive ? '+' : ''}${formatCurrencyDynamic(item.amount, currencySymbol)}',
                        color: isPositive ? PdfColors.green : PdfColors.red,
                      ),
                    ],
                  );
                }),
              ],
            ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ ملخص التدفقات النقدية
  // ============================================================
  pw.Widget _buildCashFlowSummary({
    required CashFlowStatement cashFlow,
    required String currencySymbol,
  }) {
    final netCashFlow = cashFlow.netCashFlow;
    final isPositive = netCashFlow >= 0;

    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 2),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          // عنوان الملخص
          MlText(
            '_pdf_fragment_0186'.tr(),
            style: getTextStyle(
              fontSize: 14,
              bold: true,
              color: PdfColors.blue900,
            ),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 15),

          // الرصيد النقدي أول الفترة
          _buildSummaryRow(
            label: '_pdf_dynamic_label_0084'.tr(),
            value: formatCurrencyDynamic(
                cashFlow.beginningCashBalance, currencySymbol),
          ),
          pw.SizedBox(height: 8),

          // صافي التدفقات من الأنشطة
          _buildSummaryRow(
            label: '_pdf_fragment_0139'.tr(),
            value:
                '${cashFlow.netOperatingCashFlow >= 0 ? '+' : ''}${formatCurrencyDynamic(cashFlow.netOperatingCashFlow, currencySymbol)}',
            valueColor: cashFlow.netOperatingCashFlow >= 0
                ? PdfColors.green
                : PdfColors.red,
          ),
          pw.SizedBox(height: 4),
          _buildSummaryRow(
            label: '_pdf_fragment_0138'.tr(),
            value:
                '${cashFlow.netInvestingCashFlow >= 0 ? '+' : ''}${formatCurrencyDynamic(cashFlow.netInvestingCashFlow, currencySymbol)}',
            valueColor: cashFlow.netInvestingCashFlow >= 0
                ? PdfColors.green
                : PdfColors.red,
          ),
          pw.SizedBox(height: 4),
          _buildSummaryRow(
            label: '_pdf_fragment_0140'.tr(),
            value:
                '${cashFlow.netFinancingCashFlow >= 0 ? '+' : ''}${formatCurrencyDynamic(cashFlow.netFinancingCashFlow, currencySymbol)}',
            valueColor: cashFlow.netFinancingCashFlow >= 0
                ? PdfColors.green
                : PdfColors.red,
          ),
          pw.SizedBox(height: 8),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 8),

          // صافي التدفق النقدي
          _buildSummaryRow(
            label: '_pdf_dynamic_label_0256'.tr(),
            value:
                '${isPositive ? '+' : ''}${formatCurrencyDynamic(netCashFlow, currencySymbol)}',
            isBold: true,
            valueColor: isPositive ? PdfColors.green : PdfColors.red,
          ),
          pw.SizedBox(height: 12),

          // الرصيد النقدي آخر الفترة
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: PdfColors.blue900, width: 1),
            ),
            child: _buildSummaryRow(
              label: '_pdf_dynamic_label_0083'.tr(),
              value: formatCurrencyDynamic(
                  cashFlow.endingCashBalance, currencySymbol),
              isBold: true,
              valueSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ صف ملخص
  // ============================================================
  pw.Widget _buildSummaryRow({
    required String label,
    required String value,
    bool isBold = false,
    PdfColor? valueColor,
    double valueSize = 11,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        MlText(
          label,
          style: getTextStyle(
            fontSize: isBold ? 12 : 10,
            bold: isBold,
          ),
          textDirection: pdfTextDirection,
        ,
        textAlign: pdfTextAlign,
      ),
        MlText(
          value,
          style: getNumberStyle(
            fontSize: valueSize,
            bold: isBold,
            color: valueColor ?? PdfColors.black,
          ),
        ,
        textAlign: pdfTextAlign,
      ),
      ],
    );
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
          '_pdf_fragment_0096'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
