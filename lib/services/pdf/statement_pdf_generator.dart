// lib/services/pdf/statement_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/account_model.dart';
import '../../models/customer_model.dart';
import '../../models/supplier_model.dart';
import '../../models/journal_detail_model.dart';
import '../../models/ledger_entry.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// نوع كشف الحساب
enum StatementType { account, customer, supplier, ledger }

/// مولد PDF لكشوفات الحسابات ودفتر الأستاذ
class StatementPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // ✅ توليد PDF كشف حساب
  // ============================================================
  Future<Uint8List> generateStatement({
    required StatementType type,
    AccountModel? account,
    CustomerModel? customer,
    SupplierModel? supplier,
    required List<JournalDetailModel> entries,
    required double openingBalance,
    required double closingBalance,
    required double totalDebit,
    required double totalCredit,
    DateTime? startDate,
    DateTime? endDate,
    SettingsProvider? settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();
    final company = settingsProvider != null && settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ الشعار الديناميكي
    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();

    String title, accountName, accountCode;
    switch (type) {
      case StatementType.account:
        title = '_pdf_dynamic_label_0295'.tr();
        accountName = account?.nameAr ?? account?.name ?? '---';
        accountCode = account?.code ?? '---';
        break;
      case StatementType.customer:
        title = '_pdf_fragment_0156'.tr();
        accountName = customer?.name ?? '---';
        accountCode = customer?.code ?? '---';
        break;
      case StatementType.supplier:
        title = '_pdf_fragment_0157'.tr();
        accountName = supplier?.name ?? '---';
        accountCode = supplier?.code ?? '---';
        break;
      case StatementType.ledger:
        title = '_pdf_dynamic_label_0229'.tr();
        accountName = account?.nameAr ?? account?.name ?? '---';
        accountCode = account?.code ?? '---';
        break;
    }

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
          title: title,
          subtitle: '#$accountCode',
          company: company,
          branch: branch,
          logo: logo), // ✅ جديد
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [
        _buildStatementInfo(accountName, accountCode, startDate, endDate,
            openingBalance, currencySymbol),
        pw.SizedBox(height: 15),
        _buildEntriesTable(entries, openingBalance, currencySymbol),
        pw.SizedBox(height: 15),
        _buildTotalsSummary(openingBalance, closingBalance, totalDebit,
            totalCredit, currencySymbol),
        pw.SizedBox(height: 20),
        _buildSignature(),
      ],
    ));
    return pdf.save();
  }

  // ============================================================
  // ✅ توليد من LedgerEntry — يُفوّض تلقائيًا (لا تعديل مطلوب)
  // ============================================================
  Future<Uint8List> generateStatementFromLedger({
    required StatementType type,
    AccountModel? account,
    CustomerModel? customer,
    SupplierModel? supplier,
    required List<LedgerEntry> entries,
    required double openingBalance,
    required double closingBalance,
    required double totalDebit,
    required double totalCredit,
    DateTime? startDate,
    DateTime? endDate,
    SettingsProvider? settingsProvider,
  }) async {
    final details = entries
        .map((e) => JournalDetailModel(
            entryId: '',
            accountId: account?.id ?? '',
            debit: e.debit,
            credit: e.credit,
            description: e.description,
            createdAt: e.date))
        .toList();
    return generateStatement(
        type: type,
        account: account,
        customer: customer,
        supplier: supplier,
        entries: details,
        openingBalance: openingBalance,
        closingBalance: closingBalance,
        totalDebit: totalDebit,
        totalCredit: totalCredit,
        startDate: startDate,
        endDate: endDate,
        settingsProvider: settingsProvider);
  }

  // ============================================================
  // ✅ معلومات الكشف (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildStatementInfo(
      String accountName,
      String accountCode,
      DateTime? startDate,
      DateTime? endDate,
      double openingBalance,
      String currency) {
    return pw.Container(
        padding: const pw.EdgeInsets.all(16),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey300),
            borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Column(
            crossAxisAlignment: pdfCrossAxisAlignment,
            children: [
              MlText('_pdf_fragment_0181'.tr(),
                  style: getTextStyle(
                      fontSize: 14, bold: true, color: PdfColors.blue900),
                  textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
              pw.SizedBox(height: 15),
              pw.Row(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    pw.Expanded(
                        child: pw.Column(
                            crossAxisAlignment: pdfCrossAxisAlignment,
                            children: [
                          buildInfoRow('_pdf_dynamic_label_0066'.tr(), accountName),
                          buildInfoRow('_pdf_fragment_0160'.tr(), accountCode)
                        ])),
                    pw.Expanded(
                        child: pw.Column(
                            crossAxisAlignment: pdfCrossAxisAlignment,
                            children: [
                          buildInfoRow(
                              '_pdf_dynamic_label_0114'.tr(),
                              startDate != null && endDate != null
                                  ? '${formatDate(startDate)} - ${formatDate(endDate)}'
                                  : 'filter_all_periods'.tr()),
                          buildInfoRow('_pdf_dynamic_label_0079'.tr(),
                              formatCurrencyDynamic(openingBalance, currency))
                        ])),
                  ]),
            ]));
  }

  // ============================================================
  // ✅ جدول الحركات (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildEntriesTable(List<JournalDetailModel> entries,
      double openingBalance, String currency) {
    double runningBalance = openingBalance;
    final balances = <double>[];
    for (var e in entries) {
      runningBalance += e.debit - e.credit;
      balances.add(runningBalance);
    }

    return pw
        .Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
      MlText('_pdf_fragment_0110'.tr(),
          style: getTextStyle(fontSize: 12, bold: true),
          textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      pw.SizedBox(height: 8),
      buildDirectionalTable(
          border: pw.TableBorder.all(color: PdfColors.grey400),
          columnWidths: {
            0: const pw.FixedColumnWidth(80),
            1: const pw.FlexColumnWidth(3),
            2: const pw.FixedColumnWidth(90),
            3: const pw.FixedColumnWidth(90),
            4: const pw.FixedColumnWidth(100)
          },
          children: [
            pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey300),
                children: [
                  buildTableHeaderCell('_pdf_dynamic_label_0060'.tr()),
                  buildTableHeaderCell('_pdf_dynamic_label_0059'.tr(), align: pw.TextAlign.right),
                  buildTableHeaderCell('_pdf_dynamic_label_0319'.tr()),
                  buildTableHeaderCell('_pdf_fragment_0127'.tr()),
                  buildTableHeaderCell('_pdf_dynamic_label_0078'.tr())
                ]),
            pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                children: [
                  buildTableCell('---'),
                  buildTableCell('_pdf_dynamic_label_0079'.tr(), align: pw.TextAlign.right),
                  buildTableCell(''),
                  buildTableCell(''),
                  buildNumberCell(
                      formatCurrencyDynamic(openingBalance, currency),
                      color:
                          openingBalance >= 0 ? PdfColors.green : PdfColors.red)
                ]),
            ...entries.asMap().entries.map((e) => pw.TableRow(children: [
                  buildTableCell(
                      formatDate(e.value.createdAt ?? DateTime.now())),
                  buildFlexibleTextCell(e.value.displayDescription,
                      align: pw.TextAlign.right, maxLines: 3),
                  buildNumberCell(
                      e.value.debit > 0
                          ? formatCurrencyDynamic(e.value.debit, currency)
                          : '',
                      color: PdfColors.red),
                  buildNumberCell(
                      e.value.credit > 0
                          ? formatCurrencyDynamic(e.value.credit, currency)
                          : '',
                      color: PdfColors.green),
                  buildNumberCell(
                      formatCurrencyDynamic(balances[e.key], currency),
                      color: balances[e.key] >= 0
                          ? PdfColors.green
                          : PdfColors.red),
                ])),
          ]),
    ]);
  }

  // ============================================================
  // ✅ ملخص المجاميع (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildTotalsSummary(double opening, double closing, double debit,
      double credit, String currency) {
    return pw.Container(
        alignment: pdfAlignmentCenterStart,
        child: pw.SizedBox(
            width: 300,
            child: pw.Column(
                crossAxisAlignment: pdfCrossAxisAlignment,
                children: [
                  pw.Divider(color: PdfColors.grey400),
                  pw.SizedBox(height: 10),
                  buildAmountRow('_pdf_fragment_0043'.tr(),
                      formatCurrencyDynamic(opening, currency),
                      color: opening >= 0 ? PdfColors.green : PdfColors.red),
                  pw.SizedBox(height: 5),
                  buildAmountRow(
                      '_pdf_fragment_0020'.tr(), formatCurrencyDynamic(debit, currency),
                      color: PdfColors.red),
                  pw.SizedBox(height: 5),
                  buildAmountRow(
                      '_pdf_fragment_0017'.tr(), formatCurrencyDynamic(credit, currency),
                      color: PdfColors.green),
                  pw.SizedBox(height: 5),
                  pw.Divider(color: PdfColors.grey400),
                  pw.SizedBox(height: 5),
                  buildAmountRow('_pdf_fragment_0044'.tr(),
                      formatCurrencyDynamic(closing, currency),
                      isTotal: true,
                      color: closing >= 0 ? PdfColors.green : PdfColors.red),
                ])));
  }

  // ============================================================
  // ✅ توقيع (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildSignature() {
    return pw.Column(children: [
      pw.SizedBox(height: 20),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        buildSignatureItem('_pdf_fragment_0066'.tr(), null),
        buildSignatureItem('_pdf_fragment_0070'.tr(), null),
      ]),
      pw.SizedBox(height: 10),
      MlText('_pdf_fragment_0101'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true),
    ]);
  }
}
