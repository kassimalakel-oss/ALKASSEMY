// lib/services/pdf/trial_balance_pdf_generator.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/trial_balance_model.dart';
import '../../services/supabase_service.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// مولد PDF لميزان المراجعة
class TrialBalancePdfGenerator extends BasePdfGenerator {
  final SupabaseService _supabaseService = SupabaseService();

  // ============================================================
  // ✅ توليد PDF ميزان المراجعة
  // ============================================================
  Future<Uint8List> generateTrialBalance({
    required TrialBalanceSummary summary,
    bool showZeroBalance = true,
    SettingsProvider? settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();
    final company = settingsProvider != null && settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo();
    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();

    final items = showZeroBalance
        ? summary.items
        : summary.items
            .where((item) => item.hasBalance || item.hasMovement)
            .toList();

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4.landscape,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_dynamic_label_0359'.tr(),
        subtitle:
            '${formatDate(summary.startDate)} - ${formatDate(summary.endDate)}',
        company: company,
        branch: branch,
        logo: logo,
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [
        _buildStatisticsCard(summary, items.length),
        pw.SizedBox(height: 8),
        _buildTrialBalanceTable(items, currencySymbol),
        pw.SizedBox(height: 8),
        _buildTotalsSummary(summary, currencySymbol),
        pw.SizedBox(height: 10),
        _buildSignature(),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ جلب بيانات ميزان المراجعة
  // ============================================================
  Future<TrialBalanceSummary?> fetchTrialBalance({
    required String companyId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final params = {
        'p_company_id': companyId,
        if (startDate != null) 'p_start_date': startDate.toIso8601String(),
        if (endDate != null) 'p_end_date': endDate.toIso8601String(),
      };
      final response = await _supabaseService.rpc(
          function: 'get_trial_balance', params: params);
      if (response == null || response.isEmpty) return null;
      final items = (response as List)
          .map((item) =>
              TrialBalanceModel.fromRpcResult(item as Map<String, dynamic>))
          .toList();
      items.sort((a, b) => a.accountCode.compareTo(b.accountCode));
      return TrialBalanceSummary(
          items: items,
          startDate: startDate ?? DateTime.now(),
          endDate: endDate ?? DateTime.now());
    } catch (e) {
      debugPrint('❌ خطأ في جلب ميزان المراجعة: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ بطاقة الإحصائيات
  // ============================================================
  pw.Widget _buildStatisticsCard(
      TrialBalanceSummary summary, int displayedItems) {
    final stats = TrialBalanceStatistics.fromItems(summary.items);
    return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey300),
            borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              _buildStatItem('_pdf_fragment_0011'.tr(), '${summary.totalAccounts}'),
              _buildStatItem('_pdf_fragment_0117'.tr(), '$displayedItems'),
              _buildStatItem(
                  '_pdf_fragment_0115'.tr(), '${stats.accountsWithMovement}'),
              _buildStatItem('_pdf_fragment_0116'.tr(), '${stats.accountsWithBalance}'),
              pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: pw.BoxDecoration(
                      color: summary.isBalanced
                          ? PdfColors.green50
                          : PdfColors.red50,
                      borderRadius: pw.BorderRadius.circular(16)),
                  child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                    MlText(summary.isBalanced ? '✅' : '❌',
                        style: getTextStyle(fontSize: 12),
        textAlign: pdfTextAlign,
      ),
                    pw.SizedBox(width: 4),
                    MlText(summary.isBalanced ? 'pdf_balanced'.tr() : '_pdf_fragment_0150'.tr(),
                        style: getTextStyle(
                            fontSize: 11,
                            bold: true,
                            color: summary.isBalanced
                                ? PdfColors.green900
                                : PdfColors.red900),
                        textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                  ])),
            ]));
  }

  pw.Widget _buildStatItem(String label, String value) {
    return pw.Column(children: [
      MlText(label,
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      pw.SizedBox(height: 4),
      MlText(value,
          style:
              getTextStyle(fontSize: 14, bold: true, color: PdfColors.blue900),
          textDirection: pw.TextDirection.ltr,
        textAlign: pdfTextAlign,
      ),
    ]);
  }

  // ============================================================
  // ✅ جدول ميزان المراجعة
  // ============================================================
  pw.Widget _buildTrialBalanceTable(
      List<TrialBalanceModel> items, String? currencySymbol) {
    final currency = currencySymbol ?? '_pdf_fragment_0130'.tr();
    return pw
        .Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
      MlText('_pdf_fragment_0090'.tr(),
          style: getTextStyle(fontSize: 12, bold: true),
          textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      pw.SizedBox(height: 8),
      buildDirectionalTable(
          border: pw.TableBorder.all(color: PdfColors.grey400),
          columnWidths: const {
            0: pw.FixedColumnWidth(70),
            1: pw.FlexColumnWidth(2),
            2: pw.FixedColumnWidth(60),
            3: pw.FixedColumnWidth(85),
            4: pw.FixedColumnWidth(85),
            5: pw.FixedColumnWidth(85),
            6: pw.FixedColumnWidth(85),
            7: pw.FixedColumnWidth(85),
            8: pw.FixedColumnWidth(85),
          },
          children: [
            pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey300),
                children: [
                  _buildCompactHeaderCell('_pdf_fragment_0160'.tr()),
                  _buildCompactHeaderCell('_pdf_dynamic_label_0039'.tr(),
                      align: pw.TextAlign.right),
                  _buildCompactHeaderCell('_pdf_dynamic_label_0152'.tr()),
                  _buildCompactHeaderCell('_pdf_dynamic_label_0319'.tr()),
                  _buildCompactHeaderCell('_pdf_fragment_0127'.tr()),
                  _buildCompactHeaderCell('_pdf_dynamic_label_0319'.tr()),
                  _buildCompactHeaderCell('_pdf_fragment_0127'.tr()),
                  _buildCompactHeaderCell('_pdf_dynamic_label_0319'.tr()),
                  _buildCompactHeaderCell('_pdf_fragment_0127'.tr()),
                ]),
            pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  _buildCompactCell(''),
                  _buildCompactCell(''),
                  _buildCompactCell(''),
                  _buildCompactHeaderCell('_pdf_fragment_0033'.tr()),
                  _buildCompactCell(''),
                  _buildCompactHeaderCell('_pdf_fragment_0037'.tr()),
                  _buildCompactCell(''),
                  _buildCompactHeaderCell('_pdf_fragment_0039'.tr()),
                  _buildCompactCell(''),
                ]),
            ...items.map((item) {
              final bgColor = item.level == 0 || item.isParent
                  ? PdfColors.grey100
                  : (item.isContra ? PdfColors.red50 : null);
              return pw.TableRow(
                  decoration:
                      bgColor != null ? pw.BoxDecoration(color: bgColor) : null,
                  children: [
                    _buildCompactCell(item.accountCode, bold: item.isParent),
                    _buildFlexCell(
                        item.accountNameAr.isNotEmpty
                            ? item.accountNameAr
                            : item.accountName,
                        bold: item.isParent,
                        indent: item.level * 8),
                    _buildCompactCell(item.typeNameAr,
                        color: _getTypeColor(item.accountType)),
                    _buildNumCell(
                        item.openingBalanceDebit > 0
                            ? formatCurrencyDynamic(
                                item.openingBalanceDebit, currency)
                            : '',
                        color: PdfColors.red),
                    _buildNumCell(
                        item.openingBalanceCredit > 0
                            ? formatCurrencyDynamic(
                                item.openingBalanceCredit, currency)
                            : '',
                        color: PdfColors.green),
                    _buildNumCell(
                        item.periodDebit > 0
                            ? formatCurrencyDynamic(item.periodDebit, currency)
                            : '',
                        color: PdfColors.red),
                    _buildNumCell(
                        item.periodCredit > 0
                            ? formatCurrencyDynamic(item.periodCredit, currency)
                            : '',
                        color: PdfColors.green),
                    _buildNumCell(
                        item.closingBalanceDebit > 0
                            ? formatCurrencyDynamic(
                                item.closingBalanceDebit, currency)
                            : '',
                        color: PdfColors.red),
                    _buildNumCell(
                        item.closingBalanceCredit > 0
                            ? formatCurrencyDynamic(
                                item.closingBalanceCredit, currency)
                            : '',
                        color: PdfColors.green),
                  ]);
            }),
          ]),
    ]);
  }

  // ============================================================
  // ✅ دالة تحديد لون نوع الحساب
  // ============================================================
  PdfColor _getTypeColor(String? type) {
    switch (type?.toLowerCase()) {
      case 'asset':
      case 'assets':
        return PdfColors.blue800;
      case 'liability':
      case 'liabilities':
        return PdfColors.orange800;
      case 'equity':
        return PdfColors.purple800;
      case 'revenue':
      case 'income':
        return PdfColors.green800;
      case 'expense':
      case 'expenses':
        return PdfColors.red800;
      default:
        return PdfColors.grey800;
    }
  }

  // ============================================================
  // ✅ ملخص المجاميع
  // ============================================================
  pw.Widget _buildTotalsSummary(
      TrialBalanceSummary summary, String? currencySymbol) {
    final currency = currencySymbol ?? '_pdf_fragment_0130'.tr();
    return pw.Container(
        alignment: pdfAlignmentCenterStart,
        child: pw.SizedBox(
            width: 400,
            child: pw.Column(
                crossAxisAlignment: pdfCrossAxisAlignment,
                children: [
                  pw.Divider(color: PdfColors.grey400),
                  pw.SizedBox(height: 10),
                  MlText('_pdf_fragment_0024'.tr(),
                      style: getTextStyle(fontSize: 11, bold: true),
                      textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                  pw.SizedBox(height: 5),
                  pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        MlText('_pdf_fragment_0168'.tr(),
                            style: getTextStyle(fontSize: 10),
                            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                        MlText(
                            formatCurrencyDynamic(
                                summary.totalOpeningDebit, currency),
                            style: getNumberStyle(
                                fontSize: 10, color: PdfColors.red),
        textAlign: pdfTextAlign,
      ),
                        pw.SizedBox(width: 30),
                        MlText('_pdf_fragment_0128'.tr(),
                            style: getTextStyle(fontSize: 10),
                            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                        MlText(
                            formatCurrencyDynamic(
                                summary.totalOpeningCredit, currency),
                            style: getNumberStyle(
                                fontSize: 10, color: PdfColors.green),
        textAlign: pdfTextAlign,
      ),
                      ]),
                  pw.SizedBox(height: 8),
                  MlText('_pdf_fragment_0111'.tr(),
                      style: getTextStyle(fontSize: 11, bold: true),
                      textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                  pw.SizedBox(height: 5),
                  pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        MlText('_pdf_fragment_0168'.tr(),
                            style: getTextStyle(fontSize: 10),
                            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                        MlText(
                            formatCurrencyDynamic(
                                summary.totalPeriodDebit, currency),
                            style: getNumberStyle(
                                fontSize: 10, color: PdfColors.red),
        textAlign: pdfTextAlign,
      ),
                        pw.SizedBox(width: 30),
                        MlText('_pdf_fragment_0128'.tr(),
                            style: getTextStyle(fontSize: 10),
                            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                        MlText(
                            formatCurrencyDynamic(
                                summary.totalPeriodCredit, currency),
                            style: getNumberStyle(
                                fontSize: 10, color: PdfColors.green),
        textAlign: pdfTextAlign,
      ),
                      ]),
                  pw.SizedBox(height: 8),
                  MlText('_pdf_fragment_0025'.tr(),
                      style: getTextStyle(fontSize: 11, bold: true),
                      textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                  pw.SizedBox(height: 5),
                  pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        MlText('_pdf_fragment_0168'.tr(),
                            style: getTextStyle(fontSize: 10),
                            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                        MlText(
                            formatCurrencyDynamic(
                                summary.totalClosingDebit, currency),
                            style: getNumberStyle(
                                fontSize: 10, color: PdfColors.red),
        textAlign: pdfTextAlign,
      ),
                        pw.SizedBox(width: 30),
                        MlText('_pdf_fragment_0128'.tr(),
                            style: getTextStyle(fontSize: 10),
                            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                        MlText(
                            formatCurrencyDynamic(
                                summary.totalClosingCredit, currency),
                            style: getNumberStyle(
                                fontSize: 10, color: PdfColors.green),
        textAlign: pdfTextAlign,
      ),
                      ]),
                  if (!summary.isBalanced) ...[
                    pw.SizedBox(height: 10),
                    pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          MlText('_pdf_fragment_0059'.tr(),
                              style: getTextStyle(
                                  fontSize: 10,
                                  bold: true,
                                  color: PdfColors.red),
                              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                          MlText(
                              formatCurrencyDynamic(
                                  summary.difference, currency),
                              style: getNumberStyle(
                                  fontSize: 10,
                                  bold: true,
                                  color: PdfColors.red),
        textAlign: pdfTextAlign,
      ),
                        ])
                  ],
                  pw.SizedBox(height: 10),
                  pw.Container(
                      padding: const pw.EdgeInsets.all(8),
                      decoration: pw.BoxDecoration(
                          color: summary.isBalanced
                              ? PdfColors.green50
                              : PdfColors.red50,
                          borderRadius: pw.BorderRadius.circular(8),
                          border: pw.Border.all(
                              color: summary.isBalanced
                                  ? PdfColors.green
                                  : PdfColors.red,
                              width: 1)),
                      child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          children: [
                            MlText(
                                summary.isBalanced
                                    ? '_pdf_fragment_0206'.tr()
                                    : '_pdf_fragment_0218'.tr(),
                                style: getTextStyle(
                                    fontSize: 12,
                                    bold: true,
                                    color: summary.isBalanced
                                        ? PdfColors.green900
                                        : PdfColors.red900),
                                textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                          ])),
                ])));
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

  // ============================================================
  // ✅ دوال مساعدة لخلايا الجدول
  // ============================================================
  pw.Widget _buildCompactHeaderCell(String text,
      {pw.TextAlign align = pw.TextAlign.center}) {
    return pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        color: PdfColors.grey300,
        child: MlText(text,
            style: getTextStyle(fontSize: 9, bold: true),
            textAlign: align,
            textDirection: pdfTextDirection,
            softWrap: true));
  }

  pw.Widget _buildCompactCell(String text,
      {bool bold = false, PdfColor? color}) {
    return pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        alignment: pw.Alignment.center,
        child: MlText(text,
            style: getTextStyle(
                fontSize: 8, bold: bold, color: color ?? PdfColors.black),
            textAlign: pw.TextAlign.center,
            textDirection: pdfTextDirection));
  }

  pw.Widget _buildFlexCell(String text,
      {bool bold = false, double indent = 0, PdfColor? color}) {
    return pw.Container(
        padding:
            pw.EdgeInsets.only(right: 4 + indent, left: 4, top: 6, bottom: 6),
        alignment: pw.Alignment.centerRight,
        child: MlText(text,
            style: getTextStyle(
                fontSize: 8.5, bold: bold, color: color ?? PdfColors.black),
            textAlign: pw.TextAlign.right,
            textDirection: pdfTextDirection,
            softWrap: true));
  }

  pw.Widget _buildNumCell(String text, {PdfColor? color}) {
    if (text.isEmpty) {
      return pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        alignment: pw.Alignment.center,
        child: MlText('-',
            style: getTextStyle(fontSize: 8, color: PdfColors.grey400),
            textAlign: pw.TextAlign.center),
      );
    }

    final parts = text.trim().split(' ');
    final numberPart = parts.isNotEmpty ? parts[0] : text;
    final currencyPart = parts.length > 1 ? parts.sublist(1).join(' ') : '';

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      alignment: pw.Alignment.center,
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          if (currencyPart.isNotEmpty) ...[
            MlText(
              currencyPart,
              style:
                  getTextStyle(fontSize: 7.5, color: color ?? PdfColors.black),
              textDirection: pdfTextDirection,
            ,
        textAlign: pdfTextAlign,
      ),
            pw.SizedBox(width: 2),
          ],
          MlText(
            numberPart,
            style: getNumberStyle(fontSize: 8, color: color ?? PdfColors.black),
            textDirection: pw.TextDirection.ltr,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }
}
