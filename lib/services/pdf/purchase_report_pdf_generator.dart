// lib/services/pdf/purchase_report_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import '../../providers/settings_provider.dart';
import 'base_pdf_generator.dart';

import 'package:easy_localization/easy_localization.dart';
class PurchaseReportPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // 📊 تقرير المشتريات
  // ============================================================
  Future<Uint8List> generatePurchaseReport({
    required List<Map<String, dynamic>> purchases,
    required Map<String, dynamic> summary,
    required SettingsProvider settingsProvider,
    String? subtitle,
  }) async {
    await BasePdfGenerator.loadArabicFonts();
    final company = getCompanyDataFromSettings(settingsProvider);
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ الشعار الديناميكي
    final pdf = pw.Document();

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4.landscape,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_dynamic_label_0184'.tr(),
        subtitle: subtitle,
        company: company,
        branch: branch,
        logo: logo, // ✅ جديد
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (context) => [
        _buildSummaryRow2(summary),
        pw.SizedBox(height: 16),
        _buildPurchaseTable(purchases: purchases),
        pw.SizedBox(height: 20),
        _buildSignature(),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // 📊 كشف حساب مورد
  // ============================================================
  Future<Uint8List> generateSupplierStatement({
    required Map<String, dynamic> statement,
    required SettingsProvider settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();
    final company = getCompanyDataFromSettings(settingsProvider);
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ الشعار الديناميكي
    final pdf = pw.Document();
    final supplier = (statement['supplier'] ?? statement['party']) as Map<String, dynamic>?;
    final transactions =
        (statement['transactions'] as List?)?.cast<Map<String, dynamic>>() ??
            [];
    final summary = statement['summary'] as Map<String, dynamic>? ?? {};

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_fragment_0157'.tr(),
        subtitle: supplier?['name'] ?? '',
        company: company,
        branch: branch,
        logo: logo, // ✅ جديد
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (context) => [
        if (supplier != null)
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    buildInfoRow(
                        'المورد', '${supplier['code']} - ${supplier['name']}'),
                    buildInfoRow('الهاتف', supplier['phone'] ?? '-'),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    buildInfoRow(
                      '_pdf_dynamic_label_0081'.tr(),
                      formatCurrencyDynamic(
                        (supplier['current_balance'] as num?)?.toDouble() ?? 0,
                        settingsProvider.currencySymbol,
                      ),
                    ),
                    buildInfoRow(
                        'عدد الفواتير', '${summary['purchase_count'] ?? 0}'),
                  ],
                ),
              ],
            ),
          ),
        pw.SizedBox(height: 16),
        _buildSupplierStatementTable(
          transactions: transactions,
          settingsProvider: settingsProvider,
        ),
        pw.SizedBox(height: 16),
        pw.Container(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 250,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                buildAmountRow(
                  'opening_balance'.tr(),
                  formatCurrencyDynamic(
                    (summary['opening_balance'] as num?)?.toDouble() ?? 0,
                    settingsProvider.currencySymbol,
                  ),
                ),
                buildAmountRow(
                  '_pdf_dynamic_label_0030'.tr(),
                  formatCurrencyDynamic(
                    (summary['total_purchases'] as num?)?.toDouble() ?? 0,
                    settingsProvider.currencySymbol,
                  ),
                ),
                buildAmountRow(
                  '_pdf_fragment_0015'.tr(),
                  formatCurrencyDynamic(
                    (summary['total_paid'] as num?)?.toDouble() ?? 0,
                    settingsProvider.currencySymbol,
                  ),
                  color: PdfColors.green,
                ),
                buildAmountRow(
                  '_pdf_dynamic_label_0130'.tr(),
                  formatCurrencyDynamic(
                    (summary['total_remaining'] as num?)?.toDouble() ?? 0,
                    settingsProvider.currencySymbol,
                  ),
                  isTotal: true,
                  color: PdfColors.red,
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 20),
        _buildSignature(),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ جدول المشتريات (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildPurchaseTable({
    required List<Map<String, dynamic>> purchases,
  }) {
    if (purchases.isEmpty) {
      return pw.Container(
        padding: BasePdfGenerator.pdfPageMargin,
        child: MlText('_pdf_dynamic_label_0303'.tr(),
            style: getTextStyle(fontSize: 12, color: PdfColors.grey600),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      );
    }

    final headers = [
      '_pdf_dynamic_label_0239'.tr(),
      '_pdf_dynamic_label_0060'.tr(),
      '_pdf_dynamic_label_0148'.tr(),
      '_pdf_dynamic_label_0050'.tr(),
      '_pdf_dynamic_label_0134'.tr(),
      '_pdf_dynamic_label_0130'.tr(),
      '_pdf_dynamic_label_0063'.tr()
    ];

    final List<pw.TableRow> rows = [];

    rows.add(
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.blue900),
        children: headers
            .map((header) => pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 6, vertical: 10),
                  child: MlText(
                    header,
                    style: getTextStyle(
                        fontSize: 9, bold: true, color: PdfColors.white),
                    textAlign: pw.TextAlign.center,
                    textDirection: pdfTextDirection,
                  ),
                ))
            .toList(),
      ),
    );

    for (var i = 0; i < purchases.length; i++) {
      final purchase = purchases[i];
      final totalAmount = (purchase['total_amount'] as num?)?.toDouble() ?? 0;
      final paidAmount = (purchase['paid_amount'] as num?)?.toDouble() ?? 0;
      final remainingAmount =
          (purchase['remaining_amount'] as num?)?.toDouble() ?? 0;
      final paymentStatusName = _safeString(purchase['payment_status_name']);
      final currency = _safeString(purchase['currency']).toUpperCase();

      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: i.isEven ? PdfColors.white : PdfColors.grey50,
          ),
          children: [
            _buildCell(_safeString(purchase['purchase_number'])),
            _buildCell(_formatDate(purchase['date'] as DateTime?)),
            _buildCell(_safeString(purchase['party_name'] ?? purchase['supplier_name'])),
            _buildCell(_formatCurrency(totalAmount, currency)),
            _buildCell(_formatCurrency(paidAmount, currency)),
            _buildCell(
                _formatCurrency(remainingAmount, currency),
                color: remainingAmount > 0 ? PdfColors.red : PdfColors.green),
            _buildCell(paymentStatusName),
          ],
        ),
      );
    }

    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: buildDirectionalTable(
        border: pw.TableBorder.all(color: PdfColors.grey300),
        columnWidths: {
          0: const pw.FixedColumnWidth(80),
          1: const pw.FixedColumnWidth(70),
          2: const pw.FlexColumnWidth(),
          3: const pw.FixedColumnWidth(80),
          4: const pw.FixedColumnWidth(80),
          5: const pw.FixedColumnWidth(80),
          6: const pw.FixedColumnWidth(60),
        },
        children: rows,
      ),
    );
  }

  // ============================================================
  // ✅ جدول كشف حساب المورد (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildSupplierStatementTable({
    required List<Map<String, dynamic>> transactions,
    required SettingsProvider settingsProvider,
  }) {
    if (transactions.isEmpty) {
      return pw.Container(
        padding: BasePdfGenerator.pdfPageMargin,
        child: MlText('_pdf_dynamic_label_0305'.tr(),
            style: getTextStyle(fontSize: 12, color: PdfColors.grey600),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      );
    }

    final headers = ['التاريخ', 'النوع', 'البيان', 'مدين', 'دائن', 'الرصيد'];

    final List<pw.TableRow> rows = [];

    rows.add(
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.blue900),
        children: headers
            .map((header) => pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 6, vertical: 10),
                  child: MlText(
                    header,
                    style: getTextStyle(
                        fontSize: 9, bold: true, color: PdfColors.white),
                    textAlign: pw.TextAlign.center,
                    textDirection: pdfTextDirection,
                  ),
                ))
            .toList(),
      ),
    );

    for (var i = 0; i < transactions.length; i++) {
      final t = transactions[i];
      final debit = (t['debit'] as num?)?.toDouble() ?? 0;
      final credit = (t['credit'] as num?)?.toDouble() ?? 0;

      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: i.isEven ? PdfColors.white : PdfColors.grey50,
          ),
          children: [
            _buildCell(_formatDate(t['date'] as DateTime?)),
            _buildCell(_safeString(t['type_name'])),
            _buildCell(_safeString(t['reference'])),
            _buildCell(debit > 0 ? debit.toStringAsFixed(2) : '-',
                color: PdfColors.red),
            _buildCell(credit > 0 ? credit.toStringAsFixed(2) : '-',
                color: PdfColors.green),
            _buildCell((t['balance'] as num?)?.toStringAsFixed(2) ?? '0'),
          ],
        ),
      );
    }

    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: buildDirectionalTable(
        border: pw.TableBorder.all(color: PdfColors.grey300),
        columnWidths: {
          0: const pw.FixedColumnWidth(70),
          1: const pw.FixedColumnWidth(80),
          2: const pw.FlexColumnWidth(),
          3: const pw.FixedColumnWidth(70),
          4: const pw.FixedColumnWidth(70),
          5: const pw.FixedColumnWidth(70),
        },
        children: rows,
      ),
    );
  }

  // ============================================================
  // 🛠️ دوال مساعدة (لم تُغيَّر)
  // ============================================================

  pw.Widget _buildCell(String text, {PdfColor? color}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: MlText(
        text,
        style: getTextStyle(fontSize: 8, color: color ?? PdfColors.black),
        textAlign: pw.TextAlign.center,
        textDirection: pdfTextDirection,
      ),
    );
  }

  pw.Widget _buildSummaryRow2(Map<String, dynamic> summary) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Wrap(
        alignment: pw.WrapAlignment.spaceAround,
        spacing: 14,
        runSpacing: 8,
        children: [
          _summaryItem('عدد الفواتير', '${summary['total_count'] ?? 0}',
              PdfColors.blue900),
          _summaryItem('مدفوعة', '${summary['paid_count'] ?? 0}',
              PdfColors.green),
          _summaryItem('جزئية', '${summary['partial_count'] ?? 0}',
              PdfColors.orange),
          _summaryItem('غير مدفوعة', '${summary['unpaid_count'] ?? 0}',
              PdfColors.red),
          _summaryItem(
            'إجمالي المشتريات حسب العملة',
            _formatCurrencyBreakdown(summary['amounts_by_currency']),
            PdfColors.blue900,
          ),
          _summaryItem(
            'المدفوع حسب العملة',
            _formatCurrencyBreakdown(summary['paid_by_currency']),
            PdfColors.green,
          ),
          _summaryItem(
            'المتبقي حسب العملة',
            _formatCurrencyBreakdown(summary['remaining_by_currency']),
            PdfColors.red,
          ),
        ],
      ),
    );
  }

  String _formatCurrency(dynamic amount, String currency) {
    final value = (amount as num?)?.toDouble() ?? 0;
    return '${value.toStringAsFixed(2)}${currency.isEmpty ? '' : ' $currency'}';
  }

  String _formatCurrencyBreakdown(dynamic values) {
    if (values is! Map || values.isEmpty) return '—';
    final entries = values.entries.toList()
      ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
    return entries.map((entry) {
      final amount = (entry.value as num?)?.toDouble() ?? 0;
      return '${entry.key}: ${amount.toStringAsFixed(2)}';
    }).join(' | ');
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _safeString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  pw.Widget _summaryItem(String label, String value, PdfColor color) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        MlText(label,
            style: getTextStyle(fontSize: 8, color: PdfColors.grey600),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 2),
        MlText(value,
            style: getTextStyle(fontSize: 11, bold: true, color: color),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      ],
    );
  }

  // ============================================================
  // ✅ توقيع (لم يُغيَّر)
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
          '_pdf_fragment_0100'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
