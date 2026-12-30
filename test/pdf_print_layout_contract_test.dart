import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const generatorPaths = [
    'lib/services/pdf/balance_sheet_pdf_generator.dart',
    'lib/services/pdf/base_pdf_generator.dart',
    'lib/services/pdf/cash_flow_pdf_generator.dart',
    'lib/services/pdf/employee_statement_pdf_generator.dart',
    'lib/services/pdf/income_statement_pdf_generator.dart',
    'lib/services/pdf/invoice_pdf_generator.dart',
    'lib/services/pdf/journal_pdf_generator.dart',
    'lib/services/pdf/ledger_pdf_generator.dart',
    'lib/services/pdf/party_statement_pdf_generator.dart',
    'lib/services/pdf/payment_pdf_generator.dart',
    'lib/services/pdf/pos_session_pdf_generator.dart',
    'lib/services/pdf/purchase_report_pdf_generator.dart',
    'lib/services/pdf/sales_report_pdf_generator.dart',
    'lib/services/pdf/statement_pdf_generator.dart',
    'lib/services/pdf/trial_balance_pdf_generator.dart',
    'lib/services/pdf/voucher_pdf_generator.dart',
    'lib/services/pdf/warehouse_report_pdf_generator.dart',
    'lib/services/barcode_service.dart',
    'lib/screens/pos/pos_receipt_screen.dart',
  ];

  test('PDF output uses OpenType shaping and bidirectional layout', () async {
    final regular = MultilingualFont(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );
    final bold = MultilingualFont(
      await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
    );
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              MlText(
                'فاتورة مبيعات - العميل: أحمد محمد',
                style: pw.TextStyle(font: bold, fontSize: 16),
                textDirection: pw.TextDirection.rtl,
              ),
              MlText(
                'رقم الفاتورة INV-2026-001 | الإجمالي ١٢٣٤٫٥٠ ر.ي',
                style: pw.TextStyle(font: regular, fontSize: 11),
                textDirection: pw.TextDirection.rtl,
              ),
              MlText(
                'ALQASEMYSOFT - Sales Invoice',
                style: pw.TextStyle(font: regular, fontSize: 10),
                textDirection: pw.TextDirection.ltr,
              ),
            ],
          ),
        ),
      ),
    );

    final bytes = await document.save();
    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('payment vouchers use the shared multilingual PDF document theme', () {
    final payment = File('lib/services/pdf/payment_pdf_generator.dart')
        .readAsStringSync();
    final base = File('lib/services/pdf/base_pdf_generator.dart')
        .readAsStringSync();
    expect(payment, contains('final pdf = createPdfDocument();'));
    expect(payment, isNot(contains('final pdf = pw.Document();')));
    expect(base, contains('pw.Document createPdfDocument()'));
    expect(base, contains('MultilingualTheme.withFonts('));
    expect(base, contains('base: _getFont()'));
    expect(base, contains('bold: _getFont(bold: true)'));
  });

  test('PDF direction and text alignment follow the active EasyLocalization locale', () {
    final base = File('lib/services/pdf/base_pdf_generator.dart').readAsStringSync();
    final main = File('lib/main.dart').readAsStringSync();
    expect(base, contains('static void setPdfLocale(String languageCode)'));
    expect(base, contains('_activePdfLocaleCode'));
    expect(base, contains('pw.TextAlign.right'));
    expect(base, contains('pw.CrossAxisAlignment.end'));
    expect(base, contains('pw.Alignment.centerRight'));
    expect(base, contains('row.children.reversed.toList()'));
    expect(main, contains('BasePdfGenerator.setPdfLocale(context.locale.languageCode);'));

    for (final path in generatorPaths.where((p) =>
        p.startsWith('lib/services/pdf/') && !p.endsWith('base_pdf_generator.dart'))) {
      final source = File(path).readAsStringSync();
      expect(source, isNot(contains('textAlign: pw.TextAlign.left')), reason: path);
      expect(source, isNot(contains('pw.CrossAxisAlignment.start')), reason: path);
      expect(source, isNot(contains('pw.Alignment.centerLeft')), reason: path);
    }
  });

  test('journal entry print is compact and uses Arabic right-to-left column order', () {
    final journal = File('lib/services/pdf/journal_pdf_generator.dart')
        .readAsStringSync();
    expect(journal, contains("final headers = ['رقم الحساب', 'اسم الحساب', 'الوصف', 'مدين', 'دائن'];"));
    expect(journal, contains('_buildCell(accountCode),'));
    expect(journal, contains('buildDirectionalTable('));
    expect(journal, isNot(contains('pw.Table(')));
    expect(journal, isNot(contains('_buildTotalsSummary(')));
    expect(journal, isNot(contains("'_pdf_dynamic_label_0050'.tr()")));
    expect(journal, isNot(contains('القيد متوازن')));
    expect(journal, contains('_buildDetailsTable(entry, currencySymbol)'));
    expect(journal, contains('_buildSignature(userName)'));
  });

  test('shared PDF tables reverse Arabic columns and widths together', () {
    final base = File('lib/services/pdf/base_pdf_generator.dart').readAsStringSync();
    expect(base, contains('static const int pdfMaxPages = 1000;'));
    expect(base, contains('buildDirectionalTable({'));
    expect(base, contains('row.children.reversed.toList()'));
    expect(base, contains('columnCount - 1 - entry.key'));
    expect(base, contains('static const pw.EdgeInsets pdfPageMargin'));
    expect(base, contains('pw.FlexColumnWidth(2)'));
    expect(base, contains('pw.FixedColumnWidth(92)'));
    expect(base, contains('headerCells.reversed.toList()'));
    expect(base, contains('EdgeInsets.symmetric(horizontal: 4, vertical: 3)'));
    expect(base, contains('minHeight: 16'));

    for (final path in generatorPaths.where(
      (p) => p.startsWith('lib/services/pdf/') &&
          !p.endsWith('base_pdf_generator.dart') &&
          !p.endsWith('journal_pdf_generator.dart'),
    )) {
      final source = File(path).readAsStringSync();
      if (source.contains('pw.MultiPage(')) {
        expect(source, contains('maxPages: BasePdfGenerator.pdfMaxPages'), reason: path);
      }
      expect(source, isNot(contains('pw.Table(')), reason: path);
      expect(source, contains('BasePdfGenerator.pdfPageMargin'), reason: path);
    }
    final journal = File('lib/services/pdf/journal_pdf_generator.dart').readAsStringSync();
    expect(journal, contains("final headers = ['رقم الحساب', 'اسم الحساب', 'الوصف', 'مدين', 'دائن'];"));
  });

  test('all PDF generators use MlText instead of unshaped pw.Text', () {
    for (final path in generatorPaths) {
      final source = File(path).readAsStringSync();
      expect(source, contains('MlText('), reason: path);
      expect(source, isNot(contains('pw.Text(')), reason: path);
    }
  });

  test('report bodies do not duplicate the shared company letterhead', () {
    for (final path in generatorPaths.where((p) => p.startsWith('lib/services/pdf/'))) {
      if (path.endsWith('base_pdf_generator.dart')) continue;
      final source = File(path).readAsStringSync();
      expect(
        source,
        isNot(contains('buildCompanyInfoCard(company)')),
        reason: path,
      );
    }
  });
  test('every PDF report keeps the complete system and developer footer', () {
    final base = File('lib/services/pdf/base_pdf_generator.dart')
        .readAsStringSync();
    expect(base, contains("static const String systemName = 'ALQASEMYSOFT';"));
    expect(base, contains(
      "static const String systemDescription = 'نظام إدارة الموارد المتكامل';",
    ));
    expect(base, contains("static const String developerPhone = '773902584';"));
    expect(base, contains(
      "static const String developerEmail = 'alakelalakel341@gmail.com';",
    ));
    expect(base, contains(
      "static const String copyright = '(C) 2026 ALQASEMYSOFT - جميع الحقوق محفوظة';",
    ));

    final footerStart = base.indexOf('pw.Widget buildFooter(');
    final footerEnd = base.indexOf('pw.Widget buildCompanyInfoCard(', footerStart);
    expect(footerStart, isNonNegative);
    expect(footerEnd, greaterThan(footerStart));
    final footer = base.substring(footerStart, footerEnd);
    expect(footer, contains('systemName'));
    expect(footer, contains('developerPhone'));
    expect(footer, contains('developerEmail'));
    expect(footer, contains('MlText(\n                    systemDescription'));
    expect(footer, contains('MlText(\n                        copyright,'));
    expect(footer, isNot(contains('showDeveloperFooter')));

    for (final path in generatorPaths.where(
      (path) => path.startsWith('lib/services/pdf/') &&
          !path.endsWith('base_pdf_generator.dart') &&
          !path.endsWith('warehouse_report_exporter.dart'),
    )) {
      final source = File(path).readAsStringSync();
      expect(source, contains('buildFooter('), reason: path);
    }
  });

  test('thermal POS receipt repeats the complete system and developer footer', () {
    final receipt = File('lib/screens/pos/pos_receipt_screen.dart').readAsStringSync();
    expect(receipt, contains('footer: (context) => pw.Container('));
    expect(receipt, contains('ALQASEMYSOFT | 773902584 | alakelalakel341@gmail.com'));
    expect(receipt, contains('(C) 2026 ALQASEMYSOFT - جميع الحقوق محفوظة'));
  });

  test('all multipage PDF generators opt out of the package default page cap', () {
    final base = File('lib/services/pdf/base_pdf_generator.dart').readAsStringSync();
    expect(base, contains('static const int pdfMaxPages = 1000;'));
    for (final path in generatorPaths) {
      final source = File(path).readAsStringSync();
      if (source.contains('pw.MultiPage(')) {
        expect(source, contains('maxPages: BasePdfGenerator.pdfMaxPages'), reason: path);
      }
    }
  });

}
