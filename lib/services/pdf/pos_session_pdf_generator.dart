// lib/services/pdf/pos_session_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/pos_session_model.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
class PosSessionPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // ✅ توليد تقرير جلسة نقطة البيع
  // ============================================================
  Future<Uint8List> generateSessionReport({
    required PosSessionModel session,
    SettingsProvider? settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();
    final pdf = pw.Document();
    final company = settingsProvider != null && settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_fragment_0092'.tr(),
        subtitle: '#${session.sessionNumber}',
        company: company,
        branch: branch,
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [
        _buildSessionInfo(session, currencySymbol),
        pw.SizedBox(height: 20),
        _buildSalesSummary(session, currencySymbol),
        pw.SizedBox(height: 20),
        _buildPaymentBreakdown(session, currencySymbol),
        pw.SizedBox(height: 20),
        _buildCashReconciliation(session, currencySymbol),
        pw.SizedBox(height: 30),
        _buildSignature(),
      ],
    ));
    return pdf.save();
  }

  // ============================================================
  // ✅ معلومات الجلسة
  // ============================================================
  pw.Widget _buildSessionInfo(PosSessionModel s, String currency) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child:
          pw.Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
        MlText('_pdf_fragment_0176'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 15),
        pw.Row(crossAxisAlignment: pdfCrossAxisAlignment, children: [
          pw.Expanded(
              child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                buildInfoRow('_pdf_dynamic_label_0235'.tr(), s.sessionNumber),
                buildInfoRow('_pdf_dynamic_label_0167'.tr(), formatDateTime(s.openedAt)),
                buildInfoRow('_pdf_dynamic_label_0063'.tr(), s.isOpen ? '🔓 مفتوحة' : '_pdf_dynamic_label_0416'.tr()),
              ])),
          pw.Expanded(
              child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                buildInfoRow('_pdf_dynamic_label_0079'.tr(),
                    formatCurrencyDynamic(s.openingBalance, currency)),
                if (s.closedAt != null)
                  buildInfoRow('_pdf_fragment_0079'.tr(), formatDateTime(s.closedAt!)),
                buildInfoRow('_pdf_fragment_0145'.tr(), '${s.totalTransactions}'),
              ])),
        ]),
      ]),
    );
  }

  // ============================================================
  // ✅ ملخص المبيعات
  // ============================================================
  pw.Widget _buildSalesSummary(PosSessionModel s, String currency) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.green300, width: 1.5),
        borderRadius: pw.BorderRadius.circular(8),
        color: PdfColors.green50,
      ),
      child:
          pw.Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
        MlText('_pdf_fragment_0189'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.green900),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 15),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          MlText('_pdf_fragment_0014'.tr(),
              style: getTextStyle(fontSize: 12, bold: true),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          MlText(formatCurrencyDynamic(s.totalSales, currency),
              style: getNumberStyle(
                  fontSize: 14, bold: true, color: PdfColors.green900),
        textAlign: pdfTextAlign,
      ),
        ]),
        pw.SizedBox(height: 5),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          MlText('_pdf_fragment_0146'.tr(),
              style: getTextStyle(fontSize: 12),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          MlText('${s.totalTransactions}',
              style: getNumberStyle(fontSize: 12),
        textAlign: pdfTextAlign,
      ),
        ]),
      ]),
    );
  }

  // ============================================================
  // ✅ توزيع المدفوعات
  // ============================================================
  pw.Widget _buildPaymentBreakdown(PosSessionModel s, String currency) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child:
          pw.Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
        MlText('_pdf_fragment_0104'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 15),
        _buildPaymentRow('_pdf_dynamic_label_0365'.tr(), s.totalCash, currency, PdfColors.green),
        _buildPaymentRow('_pdf_fragment_0078'.tr(), s.totalCard, currency, PdfColors.blue),
        _buildPaymentRow('_pdf_fragment_0084'.tr(), s.totalTransfer, currency, PdfColors.purple),
        _buildPaymentRow('_pdf_dynamic_label_0314'.tr(), s.totalWallet, currency, PdfColors.orange),
        pw.Divider(color: PdfColors.grey400),
        _buildPaymentRow('_pdf_dynamic_label_0050'.tr(), s.totalSales, currency, PdfColors.blue900,
            isTotal: true),
      ]),
    );
  }

  pw.Widget _buildPaymentRow(
      String label, double amount, String currency, PdfColor color,
      {bool isTotal = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            MlText(label,
                style: getTextStyle(fontSize: isTotal ? 12 : 11, bold: isTotal),
                textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
            MlText(
                amount > 0 || isTotal
                    ? formatCurrencyDynamic(amount, currency)
                    : '-',
                style: getNumberStyle(
                    fontSize: isTotal ? 14 : 11, bold: isTotal, color: color),
        textAlign: pdfTextAlign,
      ),
          ]),
    );
  }

  // ============================================================
  // ✅ تسوية النقدية
  // ============================================================
  pw.Widget _buildCashReconciliation(PosSessionModel s, String currency) {
    final diff = s.cashDifference;
    final isBalanced = diff.abs() < 0.01;

    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(
            color: isBalanced ? PdfColors.green300 : PdfColors.red300,
            width: 1.5),
        borderRadius: pw.BorderRadius.circular(8),
        color: isBalanced ? PdfColors.green50 : PdfColors.red50,
      ),
      child:
          pw.Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
        MlText('_pdf_fragment_0085'.tr(),
            style: getTextStyle(
                fontSize: 14,
                bold: true,
                color: isBalanced ? PdfColors.green900 : PdfColors.red900),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 15),
        _buildReconciliationRow('_pdf_dynamic_label_0151'.tr(), s.expectedCash, currency),
        _buildReconciliationRow('_pdf_dynamic_label_0150'.tr(), s.actualCash, currency),
        pw.Divider(color: PdfColors.grey400),
        _buildReconciliationRow('_pdf_dynamic_label_0110'.tr(), diff, currency,
            isTotal: true, color: isBalanced ? PdfColors.green : PdfColors.red),
        pw.SizedBox(height: 10),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: isBalanced ? PdfColors.green100 : PdfColors.red100,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child:
              pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
            MlText(isBalanced ? 'pdf_cash_balanced'.tr() : '_pdf_fragment_0219'.tr(),
                style: getTextStyle(
                    fontSize: 12,
                    bold: true,
                    color: isBalanced ? PdfColors.green900 : PdfColors.red900),
                textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          ]),
        ),
      ]),
    );
  }

  pw.Widget _buildReconciliationRow(
      String label, double amount, String currency,
      {bool isTotal = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            MlText(label,
                style: getTextStyle(fontSize: isTotal ? 12 : 11, bold: isTotal),
                textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
            MlText(formatCurrencyDynamic(amount, currency),
                style: getNumberStyle(
                    fontSize: isTotal ? 14 : 11,
                    bold: isTotal,
                    color: color ?? PdfColors.black),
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
        _signatureItem('_pdf_fragment_0060'.tr()),
        _signatureItem('_pdf_fragment_0075'.tr()),
        _signatureItem('_pdf_fragment_0068'.tr()),
      ]),
      pw.SizedBox(height: 10),
      MlText('_pdf_fragment_0099'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection),
    ]);
  }

  pw.Widget _signatureItem(String title) {
    return pw.Column(children: [
      MlText(title,
          style: getTextStyle(fontSize: 11, bold: true),
          textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      pw.SizedBox(height: 25),
      MlText('_________________'.tr(), style: getTextStyle(fontSize: 10),
        textAlign: pdfTextAlign,
      ),
    ]);
  }
}
