// lib/services/pdf/employee_statement_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/employee_model.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// مولد PDF لكشف حساب الموظف
class EmployeeStatementPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // ✅ توليد PDF كشف حساب الموظف
  // ============================================================
  Future<Uint8List> generateEmployeeStatement({
    required EmployeeModel employee,
    required List<Map<String, dynamic>> payrollHistory,
    required List<Map<String, dynamic>> advances,
    required List<Map<String, dynamic>> installments,
    required List<Map<String, dynamic>> deductions,
    Map<String, dynamic>? statement,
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

    // حساب الإجماليات
    final totalSalaries = payrollHistory.fold(
        0.0, (sum, p) => sum + ((p['net_salary'] ?? 0) as num).toDouble());
    final totalAdvances = advances.fold(
        0.0, (sum, a) => sum + ((a['amount'] ?? 0) as num).toDouble());
    final totalRemainingAdvances = advances.fold(0.0,
        (sum, a) => sum + ((a['remaining_amount'] ?? 0) as num).toDouble());
    final totalPaidAdvances = totalAdvances - totalRemainingAdvances;
    final pendingInstallments =
        installments.where((i) => i['status'] == 'pending').length;

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_fragment_0158'.tr(),
        subtitle: '${employee.code} - ${employee.fullName}',
        company: company,
        branch: branch,
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [

        // بطاقة الموظف
        _buildEmployeeInfoCard(employee, currencySymbol),
        pw.SizedBox(height: 15),

        // إحصائيات سريعة
        _buildStatsSection(
          totalSalaries: totalSalaries,
          totalAdvances: totalAdvances,
          totalRemainingAdvances: totalRemainingAdvances,
          totalPaidAdvances: totalPaidAdvances,
          pendingInstallments: pendingInstallments,
          currencySymbol: currencySymbol,
        ),
        pw.SizedBox(height: 15),

        // تاريخ الرواتب
        if (payrollHistory.isNotEmpty) ...[
          _buildPayrollHistorySection(payrollHistory, currencySymbol),
          pw.SizedBox(height: 15),
        ],

        // السلف والأقساط
        if (advances.isNotEmpty) ...[
          _buildAdvancesSection(advances, installments, currencySymbol),
          pw.SizedBox(height: 15),
        ],

        // الخصومات
        if (deductions.isNotEmpty) ...[
          _buildDeductionsSection(deductions, currencySymbol),
          pw.SizedBox(height: 15),
        ],

        // ملخص الحسابات
        if (statement != null) ...[
          _buildAccountSummarySection(statement),
          pw.SizedBox(height: 20),
        ],

        // توقيع
        _buildSignature(),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ بطاقة معلومات الموظف
  // ============================================================
  pw.Widget _buildEmployeeInfoCard(EmployeeModel emp, String currencySymbol) {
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
            '_pdf_fragment_0183'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 12),
          pw.Row(
            crossAxisAlignment: pdfCrossAxisAlignment,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    buildInfoRow('_pdf_fragment_0032'.tr(), emp.fullName),
                    buildInfoRow('_pdf_fragment_0061'.tr(), emp.code),
                    buildInfoRow('_pdf_dynamic_label_0144'.tr(), emp.jobTitle ?? '---'),
                    buildInfoRow('_pdf_dynamic_label_0163'.tr(), emp.formattedHireDate),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    buildInfoRow('filter_branch'.tr(), emp.displayBranch),
                    buildInfoRow('_pdf_dynamic_label_0367'.tr(), emp.employmentTypeAr),
                    buildInfoRow('_pdf_dynamic_label_0063'.tr(), emp.employmentStatus),
                    buildInfoRow(
                      '_pdf_fragment_0042'.tr(),
                      formatCurrencyDynamic(emp.totalSalary, currencySymbol),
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
  // ✅ قسم الإحصائيات
  // ============================================================
  pw.Widget _buildStatsSection({
    required double totalSalaries,
    required double totalAdvances,
    required double totalRemainingAdvances,
    required double totalPaidAdvances,
    required int pendingInstallments,
    required String currencySymbol,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_fragment_0190'.tr(),
            style: getTextStyle(
                fontSize: 12, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _buildMiniStat(
                  '_pdf_fragment_0012'.tr(),
                  formatCurrencyDynamic(totalSalaries, currencySymbol),
                  PdfColors.blue),
              _buildMiniStat(
                  '_pdf_fragment_0013'.tr(),
                  formatCurrencyDynamic(totalAdvances, currencySymbol),
                  PdfColors.orange),
              _buildMiniStat(
                  '_pdf_dynamic_label_0130'.tr(),
                  formatCurrencyDynamic(totalRemainingAdvances, currencySymbol),
                  PdfColors.red),
              _buildMiniStat(
                  '_pdf_fragment_0009'.tr(), '$pendingInstallments', PdfColors.purple),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _buildMiniStat(String label, String value, PdfColor color) {
    return pw.Column(
      children: [
        MlText(value,
            style: getNumberStyle(fontSize: 14, bold: true, color: color),
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 2),
        MlText(label,
            style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      ],
    );
  }

  // ============================================================
  // ✅ تاريخ الرواتب
  // ============================================================
  pw.Widget _buildPayrollHistorySection(
      List<Map<String, dynamic>> payrolls, String currencySymbol) {
    return pw.Column(
      crossAxisAlignment: pdfCrossAxisAlignment,
      children: [
        _buildSectionTitle('_pdf_fragment_0081'.tr(), PdfColors.blue),
        pw.SizedBox(height: 8),
        buildDirectionalTable(
          border: pw.TableBorder.all(color: PdfColors.grey300),
          columnWidths: {
            0: const pw.FixedColumnWidth(100),
            1: const pw.FlexColumnWidth(2),
            2: const pw.FixedColumnWidth(80),
            3: const pw.FixedColumnWidth(80),
            4: const pw.FixedColumnWidth(90),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                buildTableHeaderCell('_pdf_fragment_0134'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0114'.tr(), align: pw.TextAlign.right),
                buildTableHeaderCell('_pdf_dynamic_label_0050'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0073'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0092'.tr()),
              ],
            ),
            ...payrolls.map((p) {
              return pw.TableRow(
                children: [
                  buildTableCell(p['payroll_number']?.toString() ?? '---'),
                  buildFlexibleTextCell(
                    '${p['period_start'] ?? ''} → ${p['period_end'] ?? ''}',
                    align: pw.TextAlign.right,
                  ),
                  buildNumberCell(
                    formatCurrencyDynamic(
                        (p['basic_salary'] ?? 0).toDouble() +
                            (p['allowances'] ?? 0).toDouble() +
                            (p['bonus'] ?? 0).toDouble(),
                        currencySymbol),
                  ),
                  buildNumberCell(
                    '- ${formatCurrencyDynamic(((p['deductions'] ?? 0).toDouble() + (p['advance_deductions'] ?? 0).toDouble() + (p['social_insurance_employee'] ?? 0).toDouble()), currencySymbol)}',
                    color: PdfColors.red,
                  ),
                  buildNumberCell(
                    formatCurrencyDynamic(
                        (p['net_salary'] ?? 0).toDouble(), currencySymbol),
                    bold: true,
                    color: PdfColors.green,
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
  // ✅ السلف والأقساط
  // ============================================================
  pw.Widget _buildAdvancesSection(
    List<Map<String, dynamic>> advances,
    List<Map<String, dynamic>> installments,
    String currencySymbol,
  ) {
    return pw.Column(
      crossAxisAlignment: pdfCrossAxisAlignment,
      children: [
        _buildSectionTitle('_pdf_fragment_0047'.tr(), PdfColors.orange),
        pw.SizedBox(height: 8),
        ...advances.map((a) {
          final advInstallments =
              installments.where((i) => i['advance_id'] == a['id']).toList();
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pdfCrossAxisAlignment,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    MlText(
                      a['type'] == 'advance' ? 'سلفة نقدية' : 'مشتريات',
                      style: getTextStyle(fontSize: 11, bold: true),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                    _buildStatusBadge(a['status']?.toString()),
                  ],
                ),
                pw.SizedBox(height: 8),
                buildAmountRow(
                    '_pdf_dynamic_label_0124'.tr(),
                    formatCurrencyDynamic(
                        (a['amount'] ?? 0).toDouble(), currencySymbol)),
                buildAmountRow(
                    '_pdf_fragment_0074'.tr(),
                    formatCurrencyDynamic(
                        ((a['amount'] ?? 0).toDouble() -
                            (a['remaining_amount'] ?? 0).toDouble()),
                        currencySymbol),
                    color: PdfColors.green),
                buildAmountRow(
                    '_pdf_dynamic_label_0130'.tr(),
                    formatCurrencyDynamic(
                        (a['remaining_amount'] ?? 0).toDouble(),
                        currencySymbol),
                    color: PdfColors.red),
                if (advInstallments.isNotEmpty) ...[
                  pw.SizedBox(height: 8),
                  MlText('_pdf_fragment_0105'.tr(),
                      style: getTextStyle(fontSize: 10, bold: true),
                      textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                  pw.SizedBox(height: 4),
                  buildDirectionalTable(
                    border: pw.TableBorder.all(color: PdfColors.grey200),
                    columnWidths: {
                      0: const pw.FixedColumnWidth(40),
                      1: const pw.FixedColumnWidth(80),
                      2: const pw.FixedColumnWidth(80),
                      3: const pw.FixedColumnWidth(60),
                    },
                    children: [
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                        children: [
                          buildTableHeaderCell('_pdf_fragment_0132'.tr()),
                          buildTableHeaderCell('_pdf_dynamic_label_0060'.tr()),
                          buildTableHeaderCell('_pdf_dynamic_label_0124'.tr()),
                          buildTableHeaderCell('_pdf_dynamic_label_0063'.tr()),
                        ],
                      ),
                      ...advInstallments.map((inst) {
                        final isPaid = inst['status'] == 'paid';
                        return pw.TableRow(
                          children: [
                            buildTableCell(
                                inst['installment_number']?.toString() ??
                                    '---'),
                            buildTableCell(inst['due_date']
                                    ?.toString()
                                    .substring(0, 10) ??
                                '---'),
                            buildNumberCell(
                                formatCurrencyDynamic(
                                    (inst['amount'] ?? 0).toDouble(),
                                    currencySymbol),
                                color: isPaid
                                    ? PdfColors.green
                                    : PdfColors.orange),
                            buildTableCell(isPaid ? 'مسدد' : '_pdf_dynamic_label_0330'.tr()),
                          ],
                        );
                      }),
                    ],
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  // ============================================================
  // ✅ الخصومات
  // ============================================================
  pw.Widget _buildDeductionsSection(
      List<Map<String, dynamic>> deductions, String currencySymbol) {
    return pw.Column(
      crossAxisAlignment: pdfCrossAxisAlignment,
      children: [
        _buildSectionTitle('_pdf_fragment_0041'.tr(), PdfColors.red),
        pw.SizedBox(height: 8),
        buildDirectionalTable(
          border: pw.TableBorder.all(color: PdfColors.grey300),
          columnWidths: {
            0: const pw.FlexColumnWidth(3),
            1: const pw.FixedColumnWidth(80),
            2: const pw.FixedColumnWidth(80),
            3: const pw.FixedColumnWidth(80),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                buildTableHeaderCell('_pdf_fragment_0032'.tr(), align: pw.TextAlign.right),
                buildTableHeaderCell('_pdf_dynamic_label_0152'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0124'.tr()),
                buildTableHeaderCell('_pdf_dynamic_label_0063'.tr()),
              ],
            ),
            ...deductions.map((d) {
              return pw.TableRow(
                children: [
                  buildFlexibleTextCell(d['name']?.toString() ?? '---',
                      align: pw.TextAlign.right),
                  buildTableCell(d['type'] == 'fixed' ? 'مبلغ ثابت' : 'نسبة'),
                  buildNumberCell(
                    '- ${formatCurrencyDynamic((d['amount'] ?? 0).toDouble(), currencySymbol)}',
                    color: PdfColors.red,
                  ),
                  buildTableCell(d['is_active'] == true ? 'نشط' : 'غير نشط'),
                ],
              );
            }),
          ],
        ),
      ],
    );
  }

  // ============================================================
  // ✅ ملخص الحسابات المحاسبية
  // ============================================================
  pw.Widget _buildAccountSummarySection(Map<String, dynamic> statement) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.blue200),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_fragment_0038'.tr(),
            style: getTextStyle(
                fontSize: 12, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          buildInfoRow(
              'حساب الرواتب', statement['salary_account']?.toString() ?? '---'),
          buildInfoRow(
              'حساب السلف', statement['advance_account']?.toString() ?? '---'),
          buildInfoRow('_pdf_fragment_0114'.tr(),
              statement['payable_account']?.toString() ?? '---'),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ دوال مساعدة
  // ============================================================
  pw.Widget _buildSectionTitle(String title, PdfColor color) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(
          ((color.red * 255).toInt() << 24) |
              ((color.green * 255).toInt() << 16) |
              ((color.blue * 255).toInt() << 8) |
              30,
        ),
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border(left: pw.BorderSide(color: color, width: 3)),
      ),
      child: MlText(
        title,
        style: getTextStyle(fontSize: 13, bold: true, color: color),
        textDirection: pdfTextDirection,
      ,
        textAlign: pdfTextAlign,
      ),
    );
  }

  pw.Widget _buildStatusBadge(String? status) {
    PdfColor color;
    String text;
    switch (status) {
      case 'approved':
        color = PdfColors.green;
        text = '_pdf_fragment_0174'.tr();
        break;
      case 'pending':
        color = PdfColors.orange;
        text = '_pdf_fragment_0175'.tr();
        break;
      case 'paid':
        color = PdfColors.blue;
        text = '_pdf_fragment_0171'.tr();
        break;
      case 'partially_paid':
        color = PdfColors.purple;
        text = '_pdf_fragment_0172'.tr();
        break;
      case 'rejected':
        color = PdfColors.red;
        text = '_pdf_fragment_0169'.tr();
        break;
      default:
        color = PdfColors.grey;
        text = status ?? '---';
    }

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(
          ((color.red * 255).toInt() << 24) |
              ((color.green * 255).toInt() << 16) |
              ((color.blue * 255).toInt() << 8) |
              30,
        ),
        borderRadius: pw.BorderRadius.circular(12),
      ),
      child: MlText(
        text,
        style: getTextStyle(fontSize: 9, bold: true, color: color),
        textDirection: pdfTextDirection,
      ,
        textAlign: pdfTextAlign,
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
            buildSignatureItem('_pdf_fragment_0167'.tr(), null),
            buildSignatureItem('_pdf_fragment_0070'.tr(), null),
          ],
        ),
        pw.SizedBox(height: 10),
        MlText(
          '_pdf_fragment_0098'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
