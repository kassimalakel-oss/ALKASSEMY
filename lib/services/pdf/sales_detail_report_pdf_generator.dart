import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import '../../providers/settings_provider.dart';
import 'base_pdf_generator.dart';

class SalesDetailReportPdfGenerator {
  Future<Uint8List> generate({
    required String companyId,
    required SettingsProvider settingsProvider,
    required String title,
    required String subtitle,
    required List<String> headers,
    required List<List<String>> rows,
    required List<String> summaryLines,
  }) async {
    await BasePdfGenerator.loadArabicFonts();
    final base = BasePdfGenerator()
      ..initContext(companyId: companyId);
    final company = base.getCompanyDataFromSettings(settingsProvider);
    final branch = await base.fetchBranchData();
    final user = await base.fetchUserData();
    final logo = await base.loadCompanyLogo();
    final pdf = pw.Document();
    final tableRows = <pw.TableRow>[
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.blue900),
        children: headers.map((value) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 8),
          child: MlText(
            base.sanitizePdfText(value),
            style: base.getTextStyle(
              fontSize: 8,
              bold: true,
              color: PdfColors.white,
            ),
            textDirection: base.pdfTextDirection,
            textAlign: pw.TextAlign.center,
            maxLines: 2,
          ),
        )).toList(),
      ),
      ...rows.map((row) => pw.TableRow(
        children: List.generate(headers.length, (index) {
          final value = index < row.length ? row[index] : '';
          return pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
            child: MlText(
              base.sanitizePdfText(value),
              style: base.getTextStyle(fontSize: 8, color: PdfColors.grey900),
              textDirection: base.pdfTextDirection,
              textAlign: pw.TextAlign.center,
              maxLines: 3,
            ),
          );
        }),
      )),
    ];

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
      pageFormat: PdfPageFormat.a4.landscape,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: base.pdfTextDirection,
      header: (_) => base.buildHeader(
        title: title,
        subtitle: subtitle,
        company: company,
        branch: branch,
        logo: logo,
      ),
      footer: (ctx) => base.buildFooter(ctx, user: user),
      build: (_) => [
        if (summaryLines.isNotEmpty) ...[
          pw.Wrap(
            spacing: 12,
            runSpacing: 6,
            children: summaryLines.map((line) => pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: MlText(
                base.sanitizePdfText(line),
                style: base.getTextStyle(fontSize: 9, bold: true),
                textDirection: base.pdfTextDirection,
                textAlign: base.pdfTextAlign,
              ),
            )).toList(),
          ),
          pw.SizedBox(height: 12),
        ],
        if (rows.isEmpty)
          MlText(
            'لا توجد بيانات للفترة المحددة',
            style: base.getTextStyle(fontSize: 11),
            textDirection: base.pdfTextDirection,
            textAlign: base.pdfTextAlign,
          )
        else
          base.buildDirectionalTable(
            children: tableRows,
            border: pw.TableBorder.all(color: PdfColors.grey300),
          ),
      ],
    ));
    return pdf.save();
  }
}
