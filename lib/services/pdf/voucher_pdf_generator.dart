// lib/services/pdf/voucher_pdf_generator.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/payment_voucher_model.dart';
import '../../models/receipt_voucher_model.dart';
import '../../services/supabase_service.dart';
import '../../services/party_service.dart';
import '../../config/supabase_config.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// مولد PDF للسندات (دفع وقبض)
class VoucherPdfGenerator extends BasePdfGenerator {
  final SupabaseService _supabaseService = SupabaseService();
  final PartyService _partyService = PartyService();

  // ✅ دالة مساعدة آمنة لجلب اسم الجهة مع الحماية الكاملة من الأخطاء
  Future<String> _getPartyName(String? partyId) async {
    if (partyId == null || partyId.isEmpty) return '---';
    try {
      final party = await _partyService.getPartyById(partyId);
      final name = party?.displayName.trim();
      return (name != null && name.isNotEmpty) ? name : '---';
    } catch (e) {
      debugPrint('Error loading party in voucher pdf: $e');
      return '---';
    }
  }

  // ============================================================
  // ✅ سند دفع
  // ============================================================
  Future<Uint8List> generatePaymentVoucher({
    required PaymentVoucherModel voucher,
    SettingsProvider? settingsProvider,
    String? cashBoxName,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();

    Map<String, dynamic> company = {};
    try {
      company = settingsProvider != null && settingsProvider.hasSettings
          ? getCompanyDataFromSettings(settingsProvider)
          : await fetchCompanyData();
    } catch (e) {
      debugPrint('Error fetching company data: $e');
    }

    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo();

    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();
    final currencyCode = settingsProvider?.currencyCode ?? 'YER';
    final userName = user?['full_name'] as String?;
    final currencyDisplay = '$currencySymbol ($currencyCode)';

    final partyName = await _getPartyName(voucher.partyId);

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
        margin: BasePdfGenerator.pdfPageMargin,
        textDirection: pdfTextDirection,
        header: (ctx) => buildHeader(
          title: '_pdf_fragment_0136'.tr(),
          subtitle: '#${voucher.voucherNumber}',
          company: company,
          branch: branch,
          logo: logo,
        ),
        footer: (ctx) => buildFooter(ctx, user: user),
        build: (ctx) => [
          
          pw.SizedBox(height: 12),
          _buildCurrencyBar(currencyDisplay),
          pw.SizedBox(height: 16),
          _buildVoucherInfo(voucher, partyName),
          pw.SizedBox(height: 16),
          _buildAmountCard(voucher.amount, true, currencySymbol),
          pw.SizedBox(height: 16),
          _buildMethodDetails(
            paymentMethod: voucher.paymentMethod,
            bankName: voucher.bankName,
            cashBoxName: cashBoxName,
            isPayment: true,
          ),
          pw.SizedBox(height: 16),
          _buildNotes(voucher.notes),
          pw.SizedBox(height: 24),
          _buildSignature(userName),
        ],
      ),
    );

    return pdf.save();
  }

  // ============================================================
  // ✅ سند قبض
  // ============================================================
  Future<Uint8List> generateReceiptVoucher({
    required ReceiptVoucherModel voucher,
    SettingsProvider? settingsProvider,
    String? cashBoxName,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();

    Map<String, dynamic> company = {};
    try {
      company = settingsProvider != null && settingsProvider.hasSettings
          ? getCompanyDataFromSettings(settingsProvider)
          : await fetchCompanyData();
    } catch (e) {
      debugPrint('Error fetching company data: $e');
    }

    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo();

    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();
    final currencyCode = settingsProvider?.currencyCode ?? 'YER';
    final userName = user?['full_name'] as String?;
    final currencyDisplay = '$currencySymbol ($currencyCode)';

    final partyName = await _getPartyName(voucher.partyId);

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
        margin: BasePdfGenerator.pdfPageMargin,
        textDirection: pdfTextDirection,
        header: (ctx) => buildHeader(
          title: '_pdf_dynamic_label_0251'.tr(),
          subtitle: '#${voucher.voucherNumber}',
          company: company,
          branch: branch,
          logo: logo,
        ),
        footer: (ctx) => buildFooter(ctx, user: user),
        build: (ctx) => [
          
          pw.SizedBox(height: 12),
          _buildCurrencyBar(currencyDisplay),
          pw.SizedBox(height: 16),
          _buildReceiptInfo(voucher, partyName),
          pw.SizedBox(height: 16),
          _buildAmountCard(voucher.amount, false, currencySymbol),
          pw.SizedBox(height: 16),
          _buildMethodDetails(
            paymentMethod: voucher.paymentMethod,
            bankName: voucher.bankName,
            cashBoxName: cashBoxName,
            isPayment: false,
          ),
          pw.SizedBox(height: 16),
          _buildNotes(voucher.notes),
          pw.SizedBox(height: 24),
          _buildSignature(userName),
        ],
      ),
    );

    return pdf.save();
  }

  // ============================================================
  // ✅ شريط العملة
  // ============================================================
  pw.Widget _buildCurrencyBar(String currencyDisplay) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: pw.BoxDecoration(
        color: PdfColors.blue50,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColors.blue200),
      ),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          MlText('💰', style: const pw.TextStyle(fontSize: 12),
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(width: 6),
          MlText(
            'العملة: $currencyDisplay',
            style: getTextStyle(
                fontSize: 10, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ جلب البيانات من Supabase
  // ============================================================
  Future<PaymentVoucherModel?> fetchPaymentVoucher(String id) async {
    try {
      final data = await _supabaseService.getById(
        table: SupabaseConfig.tablePaymentVouchers,
        id: id,
      );
      if (data == null) return null;
      return PaymentVoucherModel.fromJson(data);
    } catch (e) {
      debugPrint('❌ خطأ في جلب سند الدفع: $e');
      return null;
    }
  }

  Future<ReceiptVoucherModel?> fetchReceiptVoucher(String id) async {
    try {
      final data = await _supabaseService.getById(
        table: SupabaseConfig.tableReceiptVouchers,
        id: id,
      );
      if (data == null) return null;
      return ReceiptVoucherModel.fromJson(data);
    } catch (e) {
      debugPrint('❌ خطأ في جلب سند القبض: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ معلومات سند الدفع
  // ============================================================
  pw.Widget _buildVoucherInfo(PaymentVoucherModel v, String partyName) {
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
            '_pdf_dynamic_label_0334'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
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
                    buildInfoRow('_pdf_dynamic_label_0237'.tr(), v.voucherNumber),
                    buildInfoRow('_pdf_dynamic_label_0060'.tr(), formatDate(v.date)),
                    buildInfoRow('_pdf_dynamic_label_0062'.tr(), partyName),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    buildInfoRow('_pdf_dynamic_label_0063'.tr(), getStatusName(v.status)),
                    buildInfoRow('_pdf_dynamic_label_0241'.tr(), v.referenceNumber ?? '---'),
                    buildInfoRow('_pdf_dynamic_label_0066'.tr(), v.accountId ?? '---'),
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
  // ✅ معلومات سند القبض
  // ============================================================
  pw.Widget _buildReceiptInfo(ReceiptVoucherModel v, String partyName) {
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
            '_pdf_dynamic_label_0334'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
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
                    buildInfoRow('_pdf_dynamic_label_0237'.tr(), v.voucherNumber),
                    buildInfoRow('_pdf_dynamic_label_0060'.tr(), formatDate(v.date)),
                    buildInfoRow('_pdf_dynamic_label_0062'.tr(), partyName),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pdfCrossAxisAlignment,
                  children: [
                    buildInfoRow('_pdf_dynamic_label_0063'.tr(), getStatusName(v.status)),
                    buildInfoRow('_pdf_dynamic_label_0241'.tr(), v.referenceNumber ?? '---'),
                    buildInfoRow('_pdf_dynamic_label_0066'.tr(), v.accountId ?? '---'),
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
  // ✅ بطاقة المبلغ
  // ============================================================
  pw.Widget _buildAmountCard(double amount, bool isPayment, String currency) {
    final color = isPayment ? PdfColors.red : PdfColors.green;
    final lightColor = isPayment ? PdfColors.red50 : PdfColors.green50;
    final darkColor = isPayment ? PdfColors.red900 : PdfColors.green900;

    return pw.Container(
      padding: BasePdfGenerator.pdfPageMargin,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: color, width: 2),
        borderRadius: pw.BorderRadius.circular(8),
        color: lightColor,
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          MlText(
            isPayment ? 'المبلغ المدفوع:' : '_pdf_fragment_0063'.tr(),
            style: getTextStyle(fontSize: 16, bold: true, color: darkColor),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(width: 20),
          MlText(
            formatCurrencyDynamic(amount, currency),
            style: getNumberStyle(fontSize: 22, bold: true, color: color),
            textDirection: pw.TextDirection.ltr,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ تفاصيل طريقة الدفع (موحّدة لسند الدفع وسند القبض)
  //    - تعرض: طريقة الدفع + البنك (إن وجد) + الصندوق (إن وجد)
  // ============================================================
  pw.Widget _buildMethodDetails({
    required String? paymentMethod,
    required String? bankName,
    required String? cashBoxName,
    required bool isPayment,
  }) {
    if (paymentMethod == null || paymentMethod.isEmpty) {
      return pw.SizedBox();
    }

    final isCash = paymentMethod == 'cash';
    final showBank = !isCash && bankName != null && bankName.isNotEmpty;
    final showCashBox = cashBoxName != null && cashBoxName.isNotEmpty;
    final cashBoxLabel =
        isPayment ? 'الصندوق (مدفوع منه)' : '_pdf_fragment_0049'.tr();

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
            '_pdf_fragment_0089'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 15),
          pw.Row(
            children: [
              pw.Expanded(
                child: buildInfoRow(
                  '_pdf_dynamic_label_0266'.tr(),
                  getPaymentMethodName(paymentMethod),
                ),
              ),
              if (showCashBox)
                pw.Expanded(
                  child: buildInfoRow(cashBoxLabel, cashBoxName),
                ),
              if (showBank)
                pw.Expanded(
                  child: buildInfoRow('_pdf_dynamic_label_0058'.tr(), bankName),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ ملاحظات
  // ============================================================
  pw.Widget _buildNotes(String? notes) {
    if (notes == null || notes.isEmpty) return pw.SizedBox();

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
            '_pdf_dynamic_label_0344'.tr(),
            style: getTextStyle(
                fontSize: 14, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
          ,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 10),
          MlText(
            notes,
            style: getTextStyle(fontSize: 11, lineSpacing: 1.5),
            textDirection: pdfTextDirection,
            softWrap: true,
            maxLines: 30,
            overflow: pw.TextOverflow.visible,
          ,
        textAlign: pdfTextAlign,
      ),
        ],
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
            buildSignatureItem('_pdf_fragment_0073'.tr(), null),
            buildSignatureItem('_pdf_fragment_0072'.tr(), userName),
            buildSignatureItem('_pdf_fragment_0068'.tr(), null),
          ],
        ),
      ],
    );
  }
}
