// lib/services/pdf/journal_pdf_generator.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'base_pdf_generator.dart';
import '../../models/journal_entry_model.dart';
import '../../models/journal_detail_model.dart';
import '../../services/supabase_service.dart';
import '../../config/supabase_config.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
class JournalPdfGenerator extends BasePdfGenerator {
  final SupabaseService _supabaseService = SupabaseService();

  // ============================================================
  // ✅ توليد PDF
  // ============================================================
  Future<Uint8List> generateJournalEntry({
    required CompleteJournalEntry entry,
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
    final userName = user?['full_name'] as String?;

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      textDirection: pdfTextDirection, // ✅ أساسي للغة العربية
      header: (ctx) => buildHeader(
        title: '_pdf_dynamic_label_0292'.tr(),
        subtitle: '#${entry.entry.displayNumber}',
        company: company,
        branch: branch,
        logo: logo, // ✅ تمرير الشعار
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [
        buildCompanyInfoCard(company),
        pw.SizedBox(height: 20),
        _buildEntryInfo(entry),
        pw.SizedBox(height: 20),
        _buildDetailsTable(entry, currencySymbol),
        pw.SizedBox(height: 20),
        _buildTotalsSummary(entry, currencySymbol),
        pw.SizedBox(height: 30),
        _buildSignature(userName),
      ],
    ));
    return pdf.save();
  }

  // ============================================================
  // ✅ جلب البيانات
  // ============================================================
  Future<CompleteJournalEntry?> fetchJournalEntry(String entryId) async {
    try {
      final entryData = await _supabaseService.getById(
          table: SupabaseConfig.tableJournalEntries, id: entryId);
      if (entryData == null) return null;
      final detailsData = await _supabaseService.query(
          table: SupabaseConfig.tableJournalDetails,
          filterColumn: 'entry_id',
          filterValue: entryId,
          orderColumn: 'created_at',
          ascending: true);
      return CompleteJournalEntry(
          entry: JournalEntryModel.fromJson(entryData),
          details:
              detailsData.map((e) => JournalDetailModel.fromJson(e)).toList());
    } catch (e) {
      debugPrint('❌ خطأ في جلب القيد: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ معلومات القيد
  // ============================================================
  pw.Widget _buildEntryInfo(CompleteJournalEntry e) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('_pdf_fragment_0180'.tr(),
              style: getTextStyle(
                  fontSize: 14, bold: true, color: PdfColors.blue900),
              textDirection: pdfTextDirection),
          pw.SizedBox(height: 15),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    buildInfoRow('_pdf_dynamic_label_0240'.tr(), e.entry.displayNumber),
                    buildInfoRow('_pdf_dynamic_label_0060'.tr(), e.entry.formattedDate),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    buildInfoRow('_pdf_dynamic_label_0063'.tr(), e.entry.isPosted ? 'مرحل' : '_pdf_dynamic_label_0327'.tr()),
                    buildInfoRow(
                      '_pdf_dynamic_label_0139'.tr(),
                      e.entry.reference?.isNotEmpty == true
                          ? e.entry.reference!
                          : '---',
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          _buildDescriptionRow('_pdf_dynamic_label_0155'.tr(), e.entry.description),
          if (e.entry.isPosted && e.entry.postedAt != null)
            buildInfoRow('_pdf_fragment_0080'.tr(), formatDate(e.entry.postedAt!)),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ صف الوصف - مع دعم التفاف النص الكامل
  // ============================================================
  pw.Widget _buildDescriptionRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 90,
            child: pw.Text(
              '$label:',
              style: getTextStyle(
                  fontSize: 10, bold: true, color: PdfColors.blueGrey800),
              textDirection: pdfTextDirection,
            ),
          ),
          pw.Expanded(
            child: pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey50,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                value,
                style: getTextStyle(fontSize: 10, lineSpacing: 1.5),
                textDirection: pdfTextDirection,
                softWrap: true,
                maxLines: 20,
                overflow: pw.TextOverflow.visible,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ جدول التفاصيل - مصحح RTL + ترويسة متكررة + نصوص غير مقصوصة
  // ============================================================
  pw.Widget _buildDetailsTable(CompleteJournalEntry e, String currency) {
    final headers = ['رقم الحساب', 'اسم الحساب', 'الوصف', 'مدين', 'دائن'];

    final List<pw.TableRow> rows = [];

    // ✅ صف الرأس مع repeat: true
    rows.add(
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.blue900),
        children: headers.map((header) {
          return pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: pw.Text(
              header,
              style:
                  getTextStyle(fontSize: 9, bold: true, color: PdfColors.white),
              textAlign: pw.TextAlign.center,
              textDirection: pdfTextDirection,
            ),
          );
        }).toList(),
      ),
    );

    // صفوف التفاصيل
    for (var i = 0; i < e.details.length; i++) {
      final d = e.details[i];
      final accountCode = d.account?.code ?? d.accountId;
      final accountName = d.account?.nameAr ?? d.account?.name ?? d.accountId;
      final desc = (d.description != null && d.description!.isNotEmpty)
          ? d.description!
          : '';

      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: i.isEven ? PdfColors.white : PdfColors.grey50,
          ),
          children: [
            _buildCell(accountCode),
            _buildFlexCell(accountName),
            _buildFlexCell(desc),
            _buildNumCell(
              d.debit > 0 ? formatCurrencyDynamic(d.debit, currency) : '',
              color: PdfColors.red,
            ),
            _buildNumCell(
              d.credit > 0 ? formatCurrencyDynamic(d.credit, currency) : '',
              color: PdfColors.green,
            ),
          ],
        ),
      );
    }

    // صف الإجمالي
    rows.add(
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
        children: [
          _buildCell(''),
          _buildCell(''),
          _buildCell('_pdf_dynamic_label_0050'.tr(), bold: true),
          _buildNumCell(formatCurrencyDynamic(e.totalDebit, currency),
              bold: true, color: PdfColors.red),
          _buildNumCell(formatCurrencyDynamic(e.totalCredit, currency),
              bold: true, color: PdfColors.green),
        ],
      ),
    );

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '_pdf_dynamic_label_0180'.tr(),
          style:
              getTextStyle(fontSize: 14, bold: true, color: PdfColors.blue900),
          textDirection: pdfTextDirection,
        ),
        pw.SizedBox(height: 10),
        // ✅ تغليف الجدول بـ Directionality لعكس الأعمدة
        pw.Directionality(
          textDirection: pdfTextDirection,
          child: pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400),
            columnWidths: {
              0: const pw.FixedColumnWidth(60),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(3), // ✅ عمود الوصف أعرض
              3: const pw.FixedColumnWidth(85),
              4: const pw.FixedColumnWidth(85),
            },
            children: rows,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ✅ خلايا الجدول
  // ============================================================
  pw.Widget _buildCell(String text, {bool bold = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: pw.Text(
        text,
        style: getTextStyle(fontSize: 8, bold: bold),
        textAlign: pw.TextAlign.center,
        textDirection: pdfTextDirection,
        softWrap: true,
        maxLines: 4,
        overflow: pw.TextOverflow.visible, // ✅ لا تقص النص
      ),
    );
  }

  pw.Widget _buildFlexCell(String text, {bool bold = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      constraints: const pw.BoxConstraints(minHeight: 20),
      child: pw.Text(
        text,
        style: getTextStyle(fontSize: 8, bold: bold, lineSpacing: 1.4),
        textAlign: pw.TextAlign.right,
        textDirection: pdfTextDirection,
        softWrap: true,
        maxLines: 20, // ✅ حد أعلى للأسطر
        overflow: pw.TextOverflow.visible, // ✅ إظهار النص كاملاً
      ),
    );
  }

  pw.Widget _buildNumCell(String text, {bool bold = false, PdfColor? color}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: pw.Text(
        text,
        style: getNumberStyle(
            fontSize: 8, bold: bold, color: color ?? PdfColors.black),
        textAlign: pw.TextAlign.center,
        textDirection: pw.TextDirection.ltr,
        softWrap: true,
      ),
    );
  }

  // ============================================================
  // ✅ ملخص المبالغ
  // ============================================================
  pw.Widget _buildTotalsSummary(CompleteJournalEntry e, String currency) {
    return pw.Container(
      alignment: pw.Alignment.centerLeft,
      child: pw.SizedBox(
        width: 350,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Divider(color: PdfColors.grey400),
            pw.SizedBox(height: 10),
            buildAmountRow(
                '_pdf_fragment_0020'.tr(), formatCurrencyDynamic(e.totalDebit, currency),
                color: PdfColors.red),
            pw.SizedBox(height: 5),
            buildAmountRow(
                '_pdf_fragment_0017'.tr(), formatCurrencyDynamic(e.totalCredit, currency),
                color: PdfColors.green),
            pw.SizedBox(height: 5),
            if (!e.isBalanced)
              buildAmountRow(
                  '_pdf_fragment_0059'.tr(), formatCurrencyDynamic(e.difference, currency),
                  color: PdfColors.red),
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: e.isBalanced ? PdfColors.green50 : PdfColors.red50,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(
                  color: e.isBalanced ? PdfColors.green : PdfColors.red,
                  width: 1,
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.center,
                children: [
                  pw.Text(
                    e.isBalanced ? '✅ القيد متوازن' : '_pdf_fragment_0207'.tr(),
                    style: getTextStyle(
                      fontSize: 13,
                      bold: true,
                      color:
                          e.isBalanced ? PdfColors.green900 : PdfColors.red900,
                    ),
                    textDirection: pdfTextDirection,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ✅ توقيع
  // ============================================================
  pw.Widget _buildSignature(String? userName) {
    return pw.Column(
      children: [
        pw.Divider(color: PdfColors.grey400),
        pw.SizedBox(height: 20),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            buildSignatureItem('_pdf_fragment_0066'.tr(), userName),
            buildSignatureItem('_pdf_fragment_0070'.tr(), null),
          ],
        ),
        pw.SizedBox(height: 15),
        pw.Text(
          '_pdf_fragment_0202'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
