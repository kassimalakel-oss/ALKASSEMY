// lib/services/pdf/party_statement_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import '../../providers/settings_provider.dart';
import 'base_pdf_generator.dart';

import 'package:easy_localization/easy_localization.dart';
class PartyStatementPdfGenerator extends BasePdfGenerator {
  Future<Uint8List> generatePartyStatement({
    required Map<String, dynamic> statement,
    required SettingsProvider settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    // ✅ جلب البيانات من قاعدة البيانات
    final company = settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ إضافة الشعار الديناميكي

    final party = statement['party'] as Map<String, dynamic>?;
    final transactions =
        (statement['transactions'] as List?)?.cast<Map<String, dynamic>>() ??
            [];
    final summary = statement['summary'] as Map<String, dynamic>? ?? {};
    final partyRoles = statement['party_roles'] as List? ?? [];

    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
        margin: BasePdfGenerator.pdfPageMargin,
        textDirection: pdfTextDirection,
        header: (ctx) => buildHeader(
          title: '_pdf_dynamic_label_0295'.tr(),
          subtitle: party?['name'] ?? '',
          company: company,
          branch: branch,
          logo: logo, // ✅ تمرير الشعار
        ),
        // ✅ تمرير user إلى buildFooter
        footer: (ctx) => buildFooter(ctx, user: user),
        build: (ctx) => [
          _buildPartyInfoCard(party, partyRoles, settingsProvider),
          pw.SizedBox(height: 8),
          _buildSummarySection(summary, settingsProvider),
          pw.SizedBox(height: 8),
          _buildTransactionsTable(transactions, settingsProvider),
          pw.SizedBox(height: 10),
          _buildSignature(),
        ],
      ),
    );

    return await pdf.save();
  }

  pw.Widget _buildPartyInfoCard(
    Map<String, dynamic>? party,
    List partyRoles,
    SettingsProvider settings,
  ) {
    if (party == null) return pw.SizedBox();

    final isMultiRole = partyRoles.length > 1;
    final currencySymbol = settings.currencySymbol;
    final currentBalance = (party['current_balance'] ?? 0).toDouble();

    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          pw.Expanded(
            flex: 2,
            child: pw.Column(
              crossAxisAlignment: pdfCrossAxisAlignment,
              children: [
                MlText('_pdf_fragment_0177'.tr(),
                    style: getTextStyle(
                        fontSize: 12, bold: true, color: PdfColors.blue900),
                    textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                pw.SizedBox(height: 8),
                buildInfoRow('الاسم', party['name'] ?? '---'),
                buildInfoRow('الكود', party['code'] ?? '---'),
                if (party['phone']?.isNotEmpty == true)
                  buildInfoRow('الهاتف', party['phone']!),
                if (party['email']?.isNotEmpty == true)
                  buildInfoRow('البريد', party['email']!),
                if (isMultiRole)
                  buildInfoRow(
                      '_pdf_fragment_0023'.tr(),
                      partyRoles
                          .map((r) => _getRoleLabel(r.toString()))
                          .join(' + ')),
              ],
            ),
          ),
          pw.Expanded(
            flex: 1,
            child: pw.Column(
              crossAxisAlignment: pdfCrossAxisAlignment,
              children: [
                MlText('_pdf_dynamic_label_0081'.tr(),
                    style: getTextStyle(
                        fontSize: 12, bold: true, color: PdfColors.blue900),
                    textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                pw.SizedBox(height: 8),
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: currentBalance != 0
                        ? PdfColors.red100
                        : PdfColors.green100,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: MlText(
                    formatCurrencyDynamic(currentBalance, currencySymbol),
                    style: getNumberStyle(
                      fontSize: 18,
                      bold: true,
                      color:
                          currentBalance != 0 ? PdfColors.red : PdfColors.green,
                    ),
                    textDirection: pw.TextDirection.ltr,
                  ,
        textAlign: pdfTextAlign,
      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildSummarySection(
      Map<String, dynamic> summary, SettingsProvider settings) {
    final currencySymbol = settings.currencySymbol;
    final totalSales = (summary['total_sales'] ?? 0).toDouble();
    final totalPaid = (summary['total_paid'] ?? 0).toDouble();
    final totalRemaining = (summary['total_remaining'] ?? 0).toDouble();

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText('_pdf_fragment_0187'.tr(),
              style: getTextStyle(fontSize: 12, bold: true),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              _buildSummaryItem(
                  '_pdf_dynamic_label_0026'.tr(),
                  formatCurrencyDynamic(totalSales, currencySymbol),
                  PdfColors.blue),
              _buildSummaryItem(
                  '_pdf_fragment_0016'.tr(),
                  formatCurrencyDynamic(totalPaid, currencySymbol),
                  PdfColors.green),
              _buildSummaryItem(
                  '_pdf_dynamic_label_0130'.tr(),
                  formatCurrencyDynamic(totalRemaining, currencySymbol),
                  totalRemaining != 0 ? PdfColors.red : PdfColors.green),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _buildSummaryItem(String label, String value, PdfColor color) {
    return pw.Column(children: [
      MlText(value,
          style: getNumberStyle(fontSize: 16, bold: true, color: color),
        textAlign: pdfTextAlign,
      ),
      MlText(label,
          style: getTextStyle(fontSize: 10, color: PdfColors.grey600),
          textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
    ]);
  }

  pw.Widget _buildTransactionsTable(
      List<Map<String, dynamic>> transactions, SettingsProvider settings) {
    if (transactions.isEmpty) {
      return pw.Container(
        padding: const pw.EdgeInsets.all(32),
        child: pw.Center(
          child: MlText('_pdf_fragment_0162'.tr(),
              style: getTextStyle(fontSize: 14, color: PdfColors.grey500),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        ),
      );
    }

    final currencySymbol = settings.currencySymbol;

    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: const pw.BoxDecoration(
              color: PdfColors.blue50,
              borderRadius:
                  pw.BorderRadius.vertical(top: pw.Radius.circular(8)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                MlText('_pdf_fragment_0036'.tr(),
                    style: getTextStyle(
                        fontSize: 14, bold: true, color: PdfColors.blue900),
                    textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                MlText('pdf_transaction_count'.tr(namedArgs: {'count': transactions.length.toString()}),
                    style: getTextStyle(fontSize: 10, color: PdfColors.grey600),
                    textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
              ],
            ),
          ),
          _buildTable(transactions, currencySymbol),
        ],
      ),
    );
  }

  pw.Widget _buildTable(
      List<Map<String, dynamic>> transactions, String currencySymbol) {
    final headers = [
      '_pdf_dynamic_label_0060'.tr(),
      '_pdf_dynamic_label_0152'.tr(),
      '_pdf_dynamic_label_0139'.tr(),
      '_pdf_dynamic_label_0059'.tr(),
      '_pdf_dynamic_label_0319'.tr(),
      '_pdf_fragment_0127'.tr(),
      '_pdf_dynamic_label_0078'.tr()
    ];

    return buildDirectionalTable(
      columnWidths: {
        0: const pw.FlexColumnWidth(1),
        1: const pw.FlexColumnWidth(1.2),
        2: const pw.FlexColumnWidth(1.2),
        3: const pw.FlexColumnWidth(1.5),
        4: const pw.FlexColumnWidth(1),
        5: const pw.FlexColumnWidth(1),
        6: const pw.FlexColumnWidth(1.2),
      },
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: PdfColors.grey200),
        verticalInside: pw.BorderSide(color: PdfColors.grey200),
      ),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: headers.map((h) => _cell(h, bold: true)).toList(),
        ),
        ...transactions.map((t) {
          final isDebit = (t['debit'] as double) > 0;
          final debitAmount = (t['debit'] ?? 0).toDouble();
          final creditAmount = (t['credit'] ?? 0).toDouble();
          final balance = (t['balance'] ?? 0).toDouble();

          return pw.TableRow(children: [
            _cell((t['date'] as DateTime?)
                    ?.toLocal()
                    .toString()
                    .substring(0, 10) ??
                ''),
            _typeCell(t['type_name'] ?? '', t['type'] ?? ''),
            _cell(t['reference'] ?? ''),
            _cell(t['description'] ?? ''),
            _amountCell(
                isDebit
                    ? formatCurrencyDynamic(debitAmount, currencySymbol)
                    : '-',
                isDebit ? PdfColors.red : PdfColors.grey400),
            _amountCell(
                !isDebit
                    ? formatCurrencyDynamic(creditAmount, currencySymbol)
                    : '-',
                !isDebit ? PdfColors.green : PdfColors.grey400),
            _amountCell(formatCurrencyDynamic(balance, currencySymbol),
                balance != 0 ? PdfColors.black : PdfColors.grey400,
                bold: true),
          ]);
        }),
      ],
    );
  }

  pw.Widget _cell(String text, {bool bold = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      child: MlText(text,
          style: getTextStyle(fontSize: 8, bold: bold),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection),
    );
  }

  pw.Widget _typeCell(String typeName, String type) {
    final color = _typeColor(type);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      margin: const pw.EdgeInsets.all(4),
      decoration: pw.BoxDecoration(
          color: color, borderRadius: pw.BorderRadius.circular(4)),
      child: MlText(typeName,
          style: getTextStyle(fontSize: 8, bold: true, color: PdfColors.white),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection),
    );
  }

  pw.Widget _amountCell(String text, PdfColor color, {bool bold = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      child: MlText(text,
          style: getNumberStyle(fontSize: 8, bold: bold, color: color),
          textAlign: pw.TextAlign.center,
          textDirection: pw.TextDirection.ltr),
    );
  }

  PdfColor _typeColor(String? type) {
    switch (type) {
      case 'sales_invoice':
      case 'purchase_invoice':
        return PdfColors.blue;
      case 'sales_return':
      case 'purchase_return':
        return PdfColors.purple;
      case 'payment':
      case 'collection':
        return PdfColors.green;
      case 'salary':
      case 'advance':
        return PdfColors.orange;
      case 'opening_balance':
        return PdfColors.indigo;
      case 'adjustment':
        return PdfColors.brown;
      default:
        return PdfColors.grey;
    }
  }

  String _getRoleLabel(String role) {
    switch (role) {
      case 'customer':
        return '_pdf_fragment_0148'.tr();
      case 'supplier':
        return '_pdf_fragment_0195'.tr();
      default:
        return role;
    }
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
          ],
        ),
        pw.SizedBox(height: 10),
        MlText(
          '_pdf_fragment_0097'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
