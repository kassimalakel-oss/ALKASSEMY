// lib/services/pdf/ledger_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/account_model.dart';
import '../../models/ledger_entry.dart';
import '../../providers/settings_provider.dart';
import '../../models/party_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// مولد PDF لدفتر الأستاذ
class LedgerPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // ✅ توليد PDF دفتر الأستاذ
  // ============================================================
  Future<Uint8List> generateLedger({
    required AccountModel account,
    required List<LedgerEntry> entries,
    required double openingBalance,
    required double closingBalance,
    required double totalDebit,
    required double totalCredit,
    DateTime? startDate,
    DateTime? endDate,
    SettingsProvider? settingsProvider,
    PartyModel? party,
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
        title: '_pdf_dynamic_label_0229'.tr(),
        subtitle: '#${account.code}',
        company: company,
        branch: branch,
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [

        // معلومات الحساب والفترة
        _buildLedgerInfo(
          account: account,
          startDate: startDate,
          endDate: endDate,
          openingBalance: openingBalance,
          currencySymbol: currencySymbol,
        ),
        pw.SizedBox(height: 15),

        // جدول الحركات
        _buildEntriesTable(
          entries: entries,
          openingBalance: openingBalance,
          currencySymbol: currencySymbol,
        ),
        pw.SizedBox(height: 15),

        // ملخص المجاميع
        _buildTotalsSummary(
          openingBalance: openingBalance,
          closingBalance: closingBalance,
          totalDebit: totalDebit,
          totalCredit: totalCredit,
          currencySymbol: currencySymbol,
        ),
        pw.SizedBox(height: 20),

        // توقيع
        _buildSignature(),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ معلومات الدفتر
  // ============================================================
  pw.Widget _buildLedgerInfo({
    required AccountModel account,
    DateTime? startDate,
    DateTime? endDate,
    required double openingBalance,
    required String currencySymbol,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_fragment_0184'.tr(),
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
          pw.Row(
            crossAxisAlignment: pdfCrossAxisAlignment,
            children: [
              // العمود الأول
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    buildInfoRow(
                        '_pdf_dynamic_label_0066'.tr(),
                        account.nameAr.isNotEmpty
                            ? account.nameAr
                            : account.name),
                    buildInfoRow('_pdf_fragment_0160'.tr(), account.code),
                    if (account.typeNameAr.isNotEmpty)
                      buildInfoRow('_pdf_dynamic_label_0368'.tr(), account.typeNameAr),
                  ],
                ),
              ),
              // العمود الثاني
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    buildInfoRow(
                      '_pdf_dynamic_label_0114'.tr(),
                      startDate != null && endDate != null
                          ? '${formatDate(startDate)} - ${formatDate(endDate)}'
                          : 'filter_all_periods'.tr(),
                    ),
                    buildInfoRow(
                      '_pdf_dynamic_label_0079'.tr(),
                      formatCurrencyDynamic(openingBalance, currencySymbol),
                    ),
                    buildInfoRow(
                      '_pdf_dynamic_label_0265'.tr(),
                      account.isDebitNormal ? 'مدين' : '_pdf_fragment_0127'.tr(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ جدول الحركات
  // ============================================================
  pw.Widget _buildEntriesTable({
    required List<LedgerEntry> entries,
    required double openingBalance,
    required String currencySymbol,
  }) {
    double runningBalance = openingBalance;
    final balances = <double>[];
    for (var e in entries) {
      runningBalance += e.debit - e.credit;
      balances.add(runningBalance);
    }

    return pw.Column(
      crossAxisAlignment: pdfCrossAxisAlignment,
      children: [
        MlText(
          '_pdf_fragment_0110'.tr(),
          style: getTextStyle(fontSize: 12, bold: true),
          textDirection: pdfTextDirection,
        ,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 8),
        buildDirectionalTable(
          border: pw.TableBorder.all(color: PdfColors.grey400),
          columnWidths: {
            0: const pw.FixedColumnWidth(80), // التاريخ
            1: const pw.FixedColumnWidth(80), // المرجع
            2: const pw.FlexColumnWidth(3), // البيان
            3: const pw.FixedColumnWidth(90), // مدين
            4: const pw.FixedColumnWidth(90), // دائن
            5: const pw.FixedColumnWidth(100), // الرصيد
          },
          children: [
            // رأس الجدول
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey300),
              children: [
                buildTableHeaderCell('_pdf_dynamic_label_0060'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0139'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0059'.tr(), align: pw.TextAlign.right),
                buildTableHeaderCell('_pdf_dynamic_label_0319'.tr()),
                buildTableHeaderCell('_pdf_fragment_0127'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0078'.tr()),
              ],
            ),
            // صف الرصيد الافتتاحي
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey100),
              children: [
                buildTableCell('---'),
                buildTableCell('---'),
                buildTableCell('_pdf_dynamic_label_0079'.tr(), align: pw.TextAlign.right),
                buildTableCell(''),
                buildTableCell(''),
                buildNumberCell(
                  formatCurrencyDynamic(openingBalance, currencySymbol),
                  color: openingBalance >= 0 ? PdfColors.green : PdfColors.red,
                ),
              ],
            ),
            // صفوف الحركات
            ...entries.asMap().entries.map((e) {
              final entry = e.value;
              final balance = balances[e.key];
              return pw.TableRow(
                children: [
                  buildTableCell(formatDate(entry.date)),
                  buildTableCell(entry.reference ?? '---'),
                  buildFlexibleTextCell(
                    entry.description,
                    align: pw.TextAlign.right,
                    maxLines: 3,
                  ),
                  buildNumberCell(
                    entry.debit > 0
                        ? formatCurrencyDynamic(entry.debit, currencySymbol)
                        : '',
                    color: PdfColors.red,
                  ),
                  buildNumberCell(
                    entry.credit > 0
                        ? formatCurrencyDynamic(entry.credit, currencySymbol)
                        : '',
                    color: PdfColors.green,
                  ),
                  buildNumberCell(
                    formatCurrencyDynamic(balance, currencySymbol),
                    color: balance >= 0 ? PdfColors.green : PdfColors.red,
                  ),
                ],
              );
            }),
          ],
        ),
      ],
    );
  }

  // ============================================================
  // ✅ ملخص المجاميع
  // ============================================================
  pw.Widget _buildTotalsSummary({
    required double openingBalance,
    required double closingBalance,
    required double totalDebit,
    required double totalCredit,
    required String currencySymbol,
  }) {
    return pw.Container(
      alignment: pdfAlignmentCenterStart,
      child: pw.SizedBox(
        width: 300,
        child: pw.Column(
          crossAxisAlignment: pdfCrossAxisAlignment,
          children: [
            pw.Divider(color: PdfColors.grey400),
            pw.SizedBox(height: 10),
            buildAmountRow(
              '_pdf_fragment_0043'.tr(),
              formatCurrencyDynamic(openingBalance, currencySymbol),
              color: openingBalance >= 0 ? PdfColors.green : PdfColors.red,
            ),
            pw.SizedBox(height: 5),
            buildAmountRow(
              '_pdf_fragment_0020'.tr(),
              formatCurrencyDynamic(totalDebit, currencySymbol),
              color: PdfColors.red,
            ),
            pw.SizedBox(height: 5),
            buildAmountRow(
              '_pdf_fragment_0017'.tr(),
              formatCurrencyDynamic(totalCredit, currencySymbol),
              color: PdfColors.green,
            ),
            pw.SizedBox(height: 5),
            pw.Divider(color: PdfColors.grey400),
            pw.SizedBox(height: 5),
            buildAmountRow(
              '_pdf_fragment_0044'.tr(),
              formatCurrencyDynamic(closingBalance, currencySymbol),
              isTotal: true,
              color: closingBalance >= 0 ? PdfColors.green : PdfColors.red,
            ),
          ],
        ),
      ),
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
          ],
        ),
        pw.SizedBox(height: 10),
        MlText(
          '_pdf_fragment_0095'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
