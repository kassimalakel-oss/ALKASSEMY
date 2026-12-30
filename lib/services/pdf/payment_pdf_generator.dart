// lib/services/pdf/payment_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import '../../providers/settings_provider.dart';
import '../../models/payment_model.dart';
import 'base_pdf_generator.dart';

import 'package:easy_localization/easy_localization.dart';
class PaymentPdfGenerator extends BasePdfGenerator {
  /// إنشاء سند دفع (قبض/صرف) كملف PDF
  Future<Uint8List> generatePaymentVoucher({
    required PaymentModel payment,
    required SettingsProvider settingsProvider,
    Map<String, dynamic>? companyData,
    Map<String, dynamic>? branchData,
    Map<String, dynamic>? userData,
  }) async {
    // تحميل الخطوط العربية
    await BasePdfGenerator.loadArabicFonts();

    // جلب بيانات الشركة والفرع والمستخدم إذا لم تمرر
    companyData ??= await fetchCompanyData();
    branchData ??= await fetchBranchData();
    userData ??= await fetchUserData();

    // ✅ جلب الشعار الديناميكي
    final logo = await loadCompanyLogo();

    // الحصول على العملة المعروضة
    final displayCurrency = settingsProvider.displayCurrencyCode;

    // تحويل المبلغ إلى العملة المعروضة
    final displayAmount =
        settingsProvider.convertToDisplayCurrency(payment.amount);

    // إنشاء PDF
    final pdf = createPdfDocument();

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
        margin: BasePdfGenerator.pdfPageMargin,
        textDirection: pdfTextDirection,
        header: (_) => buildHeader(
          title: payment.isReceipt ? 'سند قبض' : '_pdf_dynamic_label_0250'.tr(),
          subtitle: payment.paymentNumber,
          company: companyData,
          branch: branchData,
          logo: logo,
        ),
        footer: (context) => buildFooter(context, user: userData),
        build: (_) => [
          _buildVoucherInfo(payment, settingsProvider, displayCurrency),
          pw.SizedBox(height: 12),
          _buildPartyInfo(payment),
          pw.SizedBox(height: 12),
          _buildPaymentDetails(
            payment, settingsProvider, displayCurrency, displayAmount,
          ),
          pw.SizedBox(height: 12),
          _buildAmountSummary(
            payment, settingsProvider, displayCurrency, displayAmount,
          ),
          if (payment.notes != null && payment.notes!.trim().isNotEmpty) ...[
            pw.SizedBox(height: 12),
            _buildNotes(payment.notes!),
          ],
          pw.SizedBox(height: 12),
          _buildSignatureSection(),
        ],
      ),
    );

    return await pdf.save();
  }

  /// ✅ معلومات السند
  pw.Widget _buildVoucherInfo(
      PaymentModel payment, SettingsProvider settings, String currency) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_dynamic_label_0334'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          buildDirectionalTable(
            columnWidths: {
              0: const pw.FlexColumnWidth(1),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(children: [
                _buildInfoCell('_pdf_dynamic_label_0237'.tr(), payment.paymentNumber),
                _buildInfoCell('_pdf_dynamic_label_0060'.tr(), payment.formattedDate),
                _buildInfoCell('_pdf_dynamic_label_0152'.tr(), payment.paymentTypeName),
                _buildInfoCell('_pdf_dynamic_label_0063'.tr(), _getStatusName(payment.paymentType)),
              ]),
            ],
          ),
        ],
      ),
    );
  }

  /// ✅ معلومات الجهة
  pw.Widget _buildPartyInfo(PaymentModel payment) {
    final party = payment.party;
    if (party == null) {
      return pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: MlText(
          '_pdf_fragment_0161'.tr(),
          style: getTextStyle(fontSize: 12, color: PdfColors.grey600),
          textDirection: pdfTextDirection,
        ,
        textAlign: pdfTextAlign,
      ),
      );
    }

    final isCustomer = party.isCustomer;
    final isSupplier = party.isSupplier;
    final partyType = isCustomer && isSupplier
        ? '_pdf_fragment_0149'.tr()
        : (isCustomer ? 'عميل' : (isSupplier ? 'مورد' : '_pdf_fragment_0109'.tr()));

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_fragment_0177'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          buildDirectionalTable(
            columnWidths: {
              0: const pw.FlexColumnWidth(1),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(children: [
                _buildInfoCell('_pdf_fragment_0032'.tr(), party.displayName),
                _buildInfoCell('_pdf_dynamic_label_0152'.tr(), partyType),
                _buildInfoCell('_pdf_fragment_0061'.tr(), party.code),
                _buildInfoCell('_pdf_fragment_0076'.tr(), party.phone ?? '---'),
              ]),
            ],
          ),
          if (party.email != null && party.email!.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 80,
                    child: MlText(
                      '_pdf_fragment_0035'.tr(),
                      style: getTextStyle(fontSize: 10, bold: true),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                  pw.Expanded(
                    child: MlText(
                      party.email!,
                      style: getTextStyle(fontSize: 10),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                ],
              ),
            ),
          if (party.address != null && party.address!.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 80,
                    child: MlText(
                      '_pdf_fragment_0055'.tr(),
                      style: getTextStyle(fontSize: 10, bold: true),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                  pw.Expanded(
                    child: MlText(
                      party.address!,
                      style: getTextStyle(fontSize: 10),
                      textDirection: pdfTextDirection,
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

  /// ✅ تفاصيل الدفع
  pw.Widget _buildPaymentDetails(PaymentModel payment,
      SettingsProvider settings, String currency, double displayAmount) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_fragment_0088'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          buildDirectionalTable(
            columnWidths: {
              0: const pw.FlexColumnWidth(1),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(children: [
                _buildInfoCell(
                    '_pdf_dynamic_label_0266'.tr(), getPaymentMethodName(payment.paymentMethod)),
                _buildInfoCell('_pdf_dynamic_label_0124'.tr(),
                    '${formatNumberDynamic(displayAmount)} $currency'),
                _buildInfoCell('_pdf_dynamic_label_0099'.tr(), currency),
                _buildInfoCell('_pdf_dynamic_label_0246'.tr(),
                    payment.exchangeRate?.toStringAsFixed(4) ?? '1.0000'),
              ]),
            ],
          ),
          if (payment.referenceNumber != null &&
              payment.referenceNumber!.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 80,
                    child: MlText(
                      '_pdf_fragment_0133'.tr(),
                      style: getTextStyle(fontSize: 10, bold: true),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                  pw.Expanded(
                    child: MlText(
                      payment.referenceNumber!,
                      style: getTextStyle(fontSize: 10),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                ],
              ),
            ),
          if (payment.bankName != null && payment.bankName!.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 80,
                    child: MlText(
                      '_pdf_fragment_0022'.tr(),
                      style: getTextStyle(fontSize: 10, bold: true),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                  pw.Expanded(
                    child: MlText(
                      payment.bankName!,
                      style: getTextStyle(fontSize: 10),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                ],
              ),
            ),
          if (payment.invoiceId != null || payment.purchaseId != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 80,
                    child: MlText(
                      '_pdf_fragment_0056'.tr(),
                      style: getTextStyle(fontSize: 10, bold: true),
                      textDirection: pdfTextDirection,
                    ,
        textAlign: pdfTextAlign,
      ),
                  ),
                  pw.Expanded(
                    child: MlText(
                      payment.invoiceId != null
                          ? 'فاتورة مبيعات: ${payment.invoice?.invoiceNumber ?? '---'}'
                          : 'فاتورة شراء: ${payment.purchase?.purchaseNumber ?? '---'}',
                      style: getTextStyle(fontSize: 10),
                      textDirection: pdfTextDirection,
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

  /// ✅ ملخص المبالغ
  pw.Widget _buildAmountSummary(PaymentModel payment, SettingsProvider settings,
      String currency, double displayAmount) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
        color: PdfColors.grey100,
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_fragment_0188'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          // ✅ صف المبلغ
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              MlText(
                payment.isReceipt ? 'المبلغ المقبوض' : '_pdf_dynamic_label_0126'.tr(),
                style: getTextStyle(fontSize: 14, bold: true),
                textDirection: pdfTextDirection,
              ,
        textAlign: pdfTextAlign,
      ),
              MlText(
                '${formatNumberDynamic(displayAmount)} $currency',
                style: getNumberStyle(
                  fontSize: 16,
                  bold: true,
                  color: payment.isReceipt ? PdfColors.green : PdfColors.red,
                ),
                textDirection: pw.TextDirection.ltr,
              ,
        textAlign: pdfTextAlign,
      ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Divider(color: PdfColors.grey300),
          pw.SizedBox(height: 4),
          // ✅ معلومات إضافية - استخدام paymentType بدلاً من paymentStatus
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              MlText(
                '_pdf_fragment_0200'.tr(),
                style: getTextStyle(fontSize: 11),
                textDirection: pdfTextDirection,
              ,
        textAlign: pdfTextAlign,
      ),
              MlText(
                payment.paymentTypeName,
                style: getTextStyle(
                  fontSize: 11,
                  bold: true,
                  color: payment.isReceipt ? PdfColors.green : PdfColors.red,
                ),
                textDirection: pdfTextDirection,
              ,
        textAlign: pdfTextAlign,
      ),
            ],
          ),
          if (payment.invoice != null) ...[
            pw.SizedBox(height: 2),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                MlText(
                  '_pdf_dynamic_label_0239'.tr(),
                  style: getTextStyle(fontSize: 11),
                  textDirection: pdfTextDirection,
                ,
        textAlign: pdfTextAlign,
      ),
                MlText(
                  payment.invoice!.invoiceNumber,
                  style: getTextStyle(fontSize: 11, bold: true),
                  textDirection: pdfTextDirection,
                ,
        textAlign: pdfTextAlign,
      ),
              ],
            ),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                MlText(
                  '_pdf_dynamic_label_0125'.tr(),
                  style: getTextStyle(fontSize: 11),
                  textDirection: pdfTextDirection,
                ,
        textAlign: pdfTextAlign,
      ),
                MlText(
                  '${formatNumberDynamic(settings.convertToDisplayCurrency(payment.invoice!.remainingAmount))} $currency',
                  style: getNumberStyle(fontSize: 11, color: PdfColors.red),
                  textDirection: pw.TextDirection.ltr,
                ,
        textAlign: pdfTextAlign,
      ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// ✅ الملاحظات
  pw.Widget _buildNotes(String notes) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            '_pdf_dynamic_label_0344'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 4),
          MlText(
            notes,
            style: getTextStyle(fontSize: 11),
            textDirection: pdfTextDirection,
            softWrap: true,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  /// ✅ التوقيعات
  pw.Widget _buildSignatureSection() {
    return pw.Column(
      children: [
        pw.Divider(color: PdfColors.grey300),
        pw.SizedBox(height: 8),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            buildSignatureItem('_pdf_fragment_0066'.tr(), null),
            buildSignatureItem('_pdf_fragment_0070'.tr(), null),
            buildSignatureItem('_pdf_fragment_0069'.tr(), null),
          ],
        ),
      ],
    );
  }

  /// ✅ خلية معلومات (صف في الجدول)
  pw.Widget _buildInfoCell(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText(
            label,
            style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 2),
          MlText(
            value,
            style: getTextStyle(fontSize: 11, bold: true),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  /// ✅ اسم الحالة
  String _getStatusName(String? status) {
    return getStatusName(status);
  }
}
